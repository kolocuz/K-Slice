package backend;

import haxe.ds.Vector;
import haxe.Json;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.zip.Reader;
import backend.SongJson;
import backend.FBuf;
import backend.IBuf;
import lime.utils.Assets;

import objects.Note;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var events:Array<Array<Dynamic>>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;
	var offset:Float;

	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;
	var format:String;

	@:optional var isOldVersion:Bool;

	@:optional var gameOverChar:String;
	@:optional var gameOverSound:String;
	@:optional var gameOverLoop:String;
	@:optional var gameOverEnd:String;
	
	@:optional var disableNoteRGB:Bool;
	@:optional var screwYou:String;

	@:optional var arrowSkin:String;
	@:optional var splashSkin:String;
}

typedef SwagSection =
{
	var sectionNotes:Array<Dynamic>;
	var sectionBeats:Float;
	var mustHitSection:Bool;
	@:optional var altAnim:Bool;
	@:optional var gfSection:Bool;
	@:optional var bpm:Float;
	@:optional var changeBPM:Bool;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var events:Array<Array<Dynamic>>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var arrowSkin:String;
	public var splashSkin:String;
	public var gameOverChar:String;
	public var gameOverSound:String;
	public var gameOverLoop:String;
	public var gameOverEnd:String;
	public var disableNoteRGB:Bool = false;
	public var speed:Float = 1;
	public var stage:String;
	public var player1:String = 'bf';
	public var player2:String = 'dad';
	public var gfVersion:String = 'gf';
	public var format:String = 'psych_v1';

	public static function normalizeNote(note:Dynamic):Array<Dynamic>
	{
		if (note == null) return null;
		if (Std.isOfType(note, Array)) return cast note;
		var t:Dynamic = Reflect.field(note, 'strumTime');
		if (t == null) t = Reflect.field(note, 't');
		var d:Dynamic = Reflect.field(note, 'noteData');
		if (d == null) d = Reflect.field(note, 'd');
		var l:Dynamic = Reflect.field(note, 'sustainLength');
		if (l == null) l = Reflect.field(note, 'l');
		var k:Dynamic = Reflect.field(note, 'type');
		if (k == null) k = Reflect.field(note, 'kind');
		if (k == null) k = Reflect.field(note, 'k');
		var arr:Array<Dynamic> = [t, d, l, k];
		var spam:Dynamic = Reflect.field(note, 'cmpSpam');
		if (spam != null) arr.push(spam);
		return arr;
	}

	public static function convert(songJson:Dynamic) // Convert old charts to psych_v1 format
	{
		if(songJson == null) return;
		if(songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			if(Reflect.hasField(songJson, 'player3')) Reflect.deleteField(songJson, 'player3');
		}

		if(songJson.notes == null) songJson.notes = [];

		// Legacy charts (Psych 0.1-0.5) store events as notes with negative noteData.
		// Always extract them, even if the chart already has an "events" array.
		if(songJson.events == null) songJson.events = [];
		for (secNum in 0...songJson.notes.length)
		{
			var sec:SwagSection = songJson.notes[secNum];
			if (sec == null || sec.sectionNotes == null) continue;

			var notes:Array<Dynamic> = sec.sectionNotes;
			var len:Int = notes.length;
			var write:Int = 0;
			for (read in 0...len)
			{
				var note:Array<Dynamic> = normalizeNote(notes[read]);
				if (note == null) continue;
				var nd:Dynamic = note.length > 1 ? note[1] : null;
				if (Std.isOfType(nd, String)) nd = Std.parseFloat(nd);
				if (nd != null && !Math.isNaN(nd) && nd < 0)
				{
					var evName:Dynamic = note.length > 2 && note[2] != null ? note[2] : '';
					var evValue1:Dynamic = note.length > 3 && note[3] != null ? note[3] : '';
					var evValue2:Dynamic = note.length > 4 && note[4] != null ? note[4] : '';
					songJson.events.push([note[0], [[evName, evValue1, evValue2]]]);
				}
				else
				{
					notes[write++] = note;
				}
			}
			if(write < len) notes.resize(write);
		}

		var sectionsData:Array<SwagSection> = songJson.notes;
		if(sectionsData == null)
		{
			#if debug trace('Song.convert: chart has no "notes" array, skipping conversion'); #end
			songJson.notes = [];
			return;
		}

		for (section in sectionsData)
		{
			if (section == null) continue;
			var beats:Null<Float> = cast section.sectionBeats;
			if (beats == null || Math.isNaN(beats))
			{
				var steps:Null<Float> = null;
				if (Reflect.hasField(section, 'lengthInSteps'))
				{
					var rawSteps:Dynamic = Reflect.field(section, 'lengthInSteps');
					if (rawSteps != null)
					{
						if (Std.isOfType(rawSteps, Int) || Std.isOfType(rawSteps, Float))
							steps = rawSteps;
						else
							steps = Std.parseFloat(Std.string(rawSteps));
					}
				}
				if (steps != null && !Math.isNaN(steps) && steps > 0)
					section.sectionBeats = steps / 4.0;
				else
					section.sectionBeats = 4;
			}
			if (Reflect.hasField(section, 'lengthInSteps')) Reflect.deleteField(section, 'lengthInSteps');

			var secNotes:Array<Dynamic> = section.sectionNotes;
			if (secNotes == null)
			{
				secNotes = [];
				section.sectionNotes = secNotes;
			}

			var isMustHit:Bool = (section.mustHitSection == true);
			for (read in 0...secNotes.length)
			{
				var note:Array<Dynamic> = normalizeNote(secNotes[read]);
				if (note == null || note.length < 2) continue;
				secNotes[read] = note;
				var rawData:Dynamic = note[1];
				if (!Std.isOfType(rawData, Int) && !Std.isOfType(rawData, Float))
					rawData = Std.parseFloat(Std.string(rawData));
				if (rawData == null || Math.isNaN(rawData)) rawData = 0;
				note[1] = rawData;
				if (note[1] < 0) continue; // event note not moved because events already existed

				var gottaHitNote:Bool = (note[1] < 4) ? isMustHit : !isMustHit;
				note[1] = (note[1] % 4) + (gottaHitNote ? 0 : 4);

				var t:Dynamic = note.length > 3 ? note[3] : null;
				if(t != null && (Std.isOfType(t, Int) || Std.isOfType(t, Float)))
				{
					var typeIdx:Int = Std.int(t);
					if (typeIdx >= 0 && typeIdx < Note.DEFAULT_NOTE_TYPES.length)
						note[3] = Note.DEFAULT_NOTE_TYPES[typeIdx]; //compatibility with Week 7 and 0.1-0.3 psych charts
				}
			}
		}
	}

	public static var chartPath:String;
	public static var loadedSongName:String;
	public static function loadFromJson(jsonInput:String, ?forPlay:Dynamic, ?folder:String):SwagSong
	{
		// Backwards compatibility with Psych's loadFromJson(jsonInput, folder) signature.
		if (Std.isOfType(forPlay, String) && folder == null)
		{
			folder = cast forPlay;
			forPlay = null;
		}
		var playMode:Bool = forPlay == true;
		folder = folder ?? jsonInput;
		SongJson.skipChart = false;
		var checkPath:String = Paths.json('${Paths.formatToSongPath(folder)}/${Paths.formatToSongPath(jsonInput)}');
		#if windows
		checkPath = checkPath.replace('/', '\\');
		#end
		if (playMode && PlayState.SONG != null && PlayState.loadedSong == checkPath && PlayState.unspawnNotes.length > 0 && hasStreamedNotes())
			return PlayState.SONG;
		PlayState.SONG = getChartStreamed(jsonInput, folder);
		if (PlayState.SONG != null)
		{
			if (!playMode)
			{
				materializeStreamedSections(PlayState.SONG);
				clearStreamedNotes();
			}
			loadedSongName = folder;
			chartPath = _lastPath;
			#if windows
			chartPath = chartPath.replace('/', '\\');
			#end
			StageData.loadDirectory(PlayState.SONG);
			return PlayState.SONG;
		}
		loadedSongName = folder;
		chartPath = _lastPath != null ? _lastPath : checkPath;
		#if windows
		chartPath = chartPath.replace('/', '\\');
		#end
		PlayState.SONG = null;
		throw new haxe.Exception('Chart not found: ' + chartPath);
	}

	static var _lastPath:String;

	static var _rawCache:Map<String, String> = new Map();
	static var _preparseRunning:Map<String, Bool> = new Map();
	static var _preparseStarted:Map<String, Float> = new Map();

	static inline var PREPARSE_TIMEOUT:Float = 8.0;

	public static function preparseChartAsync(jsonInput:String, ?folder:String)
	{
		if (folder == null) folder = jsonInput;
		var path = Paths.json('${Paths.formatToSongPath(folder)}/${Paths.formatToSongPath(jsonInput)}');
		if (!ClientPrefs.data.cacheAllowed) return;
		if (_rawCache.exists(path) || _preparseRunning.exists(path))
			return;
		#if (cpp && MULTITHREADED_LOADING && sys)
		_preparseRunning.set(path, true);
		_preparseStarted.set(path, haxe.Timer.stamp());
		sys.thread.Thread.create(() -> {
			var data:String = null;
			try {
				if (NativeFileSystem.exists(path))
					data = NativeFileSystem.getContent(path);
			} catch (e:Dynamic) {}
			if (data != null)
			{
				_preparseMutex.acquire();
				_preparseResults.push([path, data]);
				_preparseRunning.remove(path);
				_preparseStarted.remove(path);
				_preparseMutex.release();
			}
			else
			{
				_preparseMutex.acquire();
				_preparseRunning.remove(path);
				_preparseStarted.remove(path);
				_preparseMutex.release();
			}
		});
		#end
	}

	static var _preparseResults:Array<Array<Dynamic>> = [];
	#if sys
	static var _preparseMutex:sys.thread.Mutex = new sys.thread.Mutex();
	#end

	public static function invalidateChartCache(?path:String)
	{
		if (path == null)
		{
			_rawCache.clear();
			_preparseRunning.clear();
			return;
		}
		_rawCache.remove(path);
		_preparseRunning.remove(path);
		_preparseStarted.remove(path);
		#if (desktop && sys && cpp && !mobile && CHART_CACHE_NATIVE)
		ChartCache.invalidate(path);
		#end
	}

	static function drainPreparseCache()
	{
		#if sys
		_preparseMutex.acquire();
		if (_preparseResults.length > 0)
		{
			for (pair in _preparseResults)
			{
				if (pair[1] != null)
					_rawCache.set(pair[0], pair[1]);
				_preparseRunning.remove(pair[0]);
			}
			_preparseResults.resize(0);
		}
		_preparseMutex.release();
		#end
	}

	public static function isPreparsePending():Bool
	{
		var now:Float = haxe.Timer.stamp();
		for (path => running in _preparseRunning)
		{
			if (!running) continue;
			if (!_preparseStarted.exists(path) || now - _preparseStarted.get(path) < PREPARSE_TIMEOUT)
				return true;
		}
		return false;
	}

	public static function getChart(jsonInput:String, ?folder:String, ?forceFullConvert:Bool = false):SwagSong
	{
		if(folder == null) folder = jsonInput;
		var rawData:String = null;

		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		_lastPath = Paths.json('$formattedFolder/$formattedSong');

		drainPreparseCache();
		if (_rawCache.exists(_lastPath))
			rawData = _rawCache.get(_lastPath);

		if (rawData == null && NativeFileSystem.exists(_lastPath))
			rawData = NativeFileSystem.getContent(_lastPath);

		if (rawData == null)
			rawData = findChartInArchives(formattedFolder, formattedSong);

		return rawData != null ? parseJSON(rawData, jsonInput, null, forceFullConvert) : null;
	}

	static final ARCHIVE_EXTENSIONS:Array<String> = ['.zip', '.7z', '.tar.xz', '.tar.gz', '.tgz', '.tar'];

	static function findChartInArchives(formattedFolder:String, formattedSong:String):Null<String>
	{
		for (ext in ARCHIVE_EXTENSIONS)
		{
			var archivePath:String = Paths.getPath('data/$formattedFolder/$formattedSong$ext');
			if (!NativeFileSystem.exists(archivePath))
			{
				archivePath = Paths.getPath('data/$formattedFolder/$formattedFolder$ext');
				if (!NativeFileSystem.exists(archivePath)) continue;
			}
			var result:String = readJsonFromZip(archivePath, formattedSong + '.json');
			if (result != null) return result;
		}
		return null;
	}

	static function readJsonFromZip(zipPath:String, fileName:String):Null<String>
	{
		var zipBytes:Bytes = NativeFileSystem.getBytes(zipPath);
		if (zipBytes == null) return null;

		try
		{
			var entries = Reader.readZip(new haxe.io.BytesInput(zipBytes));

			for (entry in entries)
				if (entry.fileName == fileName || entry.fileName.endsWith('/' + fileName))
					return (entry.compressed ? inflateRaw(entry.data) : entry.data).toString();

			var jsonEntry:String = null;
			for (entry in entries)
			{
				if (!entry.fileName.endsWith('.json')) continue;
				if (jsonEntry != null) { jsonEntry = null; break; }
				jsonEntry = entry.fileName;
			}
			if (jsonEntry != null)
				for (entry in entries)
					if (entry.fileName == jsonEntry)
						return (entry.compressed ? inflateRaw(entry.data) : entry.data).toString();
		}
		catch (e:Dynamic)
		{
			#if debug trace('readJsonFromZip failed: $zipPath - $e'); #end
		}
		return null;
	}

	static function inflateRaw(data:Bytes):Bytes
	{
		#if cpp
		var u = new haxe.zip.Uncompress(-15);
		var tmp = Bytes.alloc(1 << 16);
		var buffer = new BytesBuffer();
		var pos:Int = 0;
		u.setFlushMode(haxe.zip.FlushMode.SYNC);
		while (true)
		{
			var r = u.execute(data, pos, tmp, 0);
			buffer.addBytes(tmp, 0, r.write);
			pos += r.read;
			if (r.done) break;
		}
		u.close();
		return buffer.getBytes();
		#else
		return haxe.zip.Uncompress.run(data);
		#end
	}

	public static function parseJSON(rawData:String, ?nameForError:String = null, ?convertTo:String = 'psych_v1', ?forceFullConvert:Bool = false):SwagSong
	{
		var isOldVer:Vector<Bool> = new Vector(2);
		var songJson:SwagSong = cast SongJson.parse(rawData);

		if(songJson == null) return null;
		// Initialize events after conversion; convert() always extracts inline
		// negative-note events from legacy charts on its own.
		if(Reflect.hasField(songJson, 'song'))
		{
			isOldVer[0] = true;
			var subSong:SwagSong = Reflect.field(songJson, 'song');
			if(subSong != null && Type.typeof(subSong) == TObject)
				songJson = subSong;
		} else isOldVer[0] = false;

		// Old Psych charts (0.1-0.5) store GF in "player3" instead of "gfVersion".
		// Do this before conversion because the streamed fast-path skips convert().
		if(songJson.gfVersion == null && Reflect.hasField(songJson, 'player3'))
		{
			var oldGf:Dynamic = Reflect.field(songJson, 'player3');
			if(oldGf != null) songJson.gfVersion = Std.string(oldGf);
			Reflect.deleteField(songJson, 'player3');
		}

		if(convertTo != null && convertTo.length > 0)
		{
			var fmt:String = songJson.format;
			if(fmt == null)
			{
				fmt = songJson.format = 'unknown';
				isOldVer[1] = true;
				if (isOldVer[0] && isOldVer[1]) songJson.isOldVersion = true;
			}

			switch(convertTo)
			{
				case 'psych_v1':
					if(!fmt.startsWith('psych_v1')) //Convert to Psych 1.0 format
					{
						#if debug trace('converting chart $nameForError with format $fmt to psych_v1 format...'); #end
						songJson.format = 'psych_v1_convert';
						if (hasStreamedNotes() && !forceFullConvert)
							convertStreamed(songJson);
						else
							convert(songJson);
					}
			}
		}
		if (songJson.events == null) songJson.events = [];
		return songJson;
	}

	public static function convertStreamed(songJson:SwagSong):Void
	{
		if (songJson == null || songJson.notes == null) return;
		if (streamNoteDatas == null || streamSectionIndices == null) return;

		var secIdx:Int = 0;
		for (section in songJson.notes)
		{
			if (section == null) { secIdx++; continue; }
			var beats:Null<Float> = cast section.sectionBeats;
			if (beats == null || Math.isNaN(beats))
			{
				var steps:Null<Float> = null;
				if (Reflect.hasField(section, 'lengthInSteps'))
				{
					var rawSteps:Dynamic = Reflect.field(section, 'lengthInSteps');
					if (rawSteps != null)
					{
						if (Std.isOfType(rawSteps, Int) || Std.isOfType(rawSteps, Float))
							steps = rawSteps;
						else
							steps = Std.parseFloat(Std.string(rawSteps));
					}
				}
				if (steps != null && !Math.isNaN(steps) && steps > 0)
					section.sectionBeats = steps / 4.0;
				else
					section.sectionBeats = 4;
			}
			Reflect.deleteField(section, 'lengthInSteps');

			var isMustHit:Bool = (section.mustHitSection == true);
			var start:Int = secIdx < streamSectionIndices.len ? streamSectionIndices.get(secIdx) : 0;
			var end:Int = (secIdx + 1) < streamSectionIndices.len ? streamSectionIndices.get(secIdx + 1) : streamNoteDatas.len;
			for (j in start...end)
			{
				var rawData:Int = streamNoteDatas.get(j);
				if (rawData < 0) continue;
				var gottaHitNote:Bool = (rawData < 4) ? isMustHit : !isMustHit;
				streamNoteDatas.data[j] = (rawData % 4) + (gottaHitNote ? 0 : 4);
			}
			secIdx++;
		}
	}

	public static var streamStrumTimes:FBuf;
	public static var streamNoteDatas:IBuf;
	public static var streamSustainLengths:FBuf;
	public static var streamNoteTypeIdx:IBuf;
	public static var streamNoteTypes:Array<String> = [];
	public static var streamSectionIndices:IBuf;
	static var _streamTypeMap:Map<String, Int> = new Map();
	public static var _streamNoteCount:Int = 0;

	public static function internNoteType(t:String):Int
	{
		if (t == null || t.length == 0) return 0;
		var idx:Null<Int> = _streamTypeMap.get(t);
		if (idx == null)
		{
			idx = streamNoteTypes.length + 1;
			streamNoteTypes.push(t);
			_streamTypeMap.set(t, idx);
		}
		return idx;
	}

	public static function hasStreamedNotes():Bool
		return _streamNoteCount > 0;

	public static function clearStreamedNotes()
	{
		_streamNoteCount = 0;
		streamStrumTimes = null;
		streamNoteDatas = null;
		streamSustainLengths = null;
		streamNoteTypeIdx = null;
		streamSectionIndices = null;
		streamNoteTypes.resize(0);
		_streamTypeMap.clear();
	}

	public static function adoptSections(sections:Array<SwagSection>):Bool
	{
		if (sections == null || sections.length == 0) return false;
		clearStreamedNotes();

		var estimate:Int = 0;
		for (section in sections)
		{
			if (section == null || section.sectionNotes == null) continue;
			for (note in section.sectionNotes)
			{
				if (note == null) continue;
				if (!Std.isOfType(note, Array)) return false;
				if (note.length < 3) continue;
				estimate++;
				// Keep custom/object/numeric note data on the regular path.
				if (note.length > 4) return false;
				var t:Dynamic = note.length > 3 ? note[3] : null;
				if (t != null && !Std.isOfType(t, String)) return false;
			}
		}
		if (estimate <= 0) return false;

		streamStrumTimes = new FBuf(estimate);
		streamNoteDatas = new IBuf(estimate);
		streamSustainLengths = new FBuf(estimate);
		streamNoteTypeIdx = new IBuf(estimate);
		streamSectionIndices = new IBuf(sections.length + 1);

		for (section in sections)
		{
			streamSectionIndices.push(streamStrumTimes.len);
			if (section == null || section.sectionNotes == null) continue;

			for (note in section.sectionNotes)
			{
				if (note == null || note.length < 3) continue;

				var strum:Dynamic = note[0];
				var data:Dynamic = note[1];
				var sus:Dynamic = note[2];
				var type:Dynamic = note.length > 3 ? note[3] : null;

				streamStrumTimes.push(strum == null ? 0 : (strum : Float));
				streamNoteDatas.push(data == null ? 0 : Std.int(data));
				streamSustainLengths.push(sus == null ? 0 : (sus : Float));
				streamNoteTypeIdx.push(internNoteType(Std.isOfType(type, String) ? (type : String) : null));
				_streamNoteCount++;
			}
		}
		return _streamNoteCount > 0;
	}

	public static function materializeStreamedSections(song:SwagSong):Void
	{
		if (song == null || song.notes == null || _streamNoteCount <= 0 || streamSectionIndices == null)
			return;

		var bufEnd:Int = streamStrumTimes.len;
		var idx:Int = 0;
		for (section in song.notes)
		{
			var start:Int = idx < streamSectionIndices.len ? streamSectionIndices.get(idx) : bufEnd;
			var end:Int = (idx + 1) < streamSectionIndices.len ? streamSectionIndices.get(idx + 1) : bufEnd;
			++idx;

			if (section == null) continue;

			var arr:Array<Dynamic> = section.sectionNotes;
			if (arr == null)
			{
				arr = [];
				section.sectionNotes = arr;
			}
			else arr.resize(0);

			var j:Int = start;
			while (j < end)
			{
				var t:Int = streamNoteTypeIdx.get(j);
				arr.push([
					streamStrumTimes.get(j),
					streamNoteDatas.get(j),
					streamSustainLengths.get(j),
					t > 0 ? streamNoteTypes[t - 1] : null
				]);
				++j;
			}
		}
	}

	public static function getChartStreamed(jsonInput:String, ?folder:String):SwagSong
	{
		if (folder == null) folder = jsonInput;
		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		_lastPath = Paths.json('$formattedFolder/$formattedSong');
		if (!NativeFileSystem.exists(_lastPath))
		{
			SongJson.skipChart = false;
			return getChart(jsonInput, folder);
		}
		try
		{
			#if (desktop && sys && cpp && !mobile && CHART_CACHE_NATIVE)
			var cachedSong:SwagSong = ChartCache.load(_lastPath, jsonInput);
			if (cachedSong != null) return cachedSong;
			#end
			var song:SwagSong = ChartStreamParser.parse(_lastPath, jsonInput);
			if (ChartStreamParser.hasCustomNotes)
			{
				#if debug trace('chart uses custom note data, falling back to full parse'); #end
				clearStreamedNotes();
				SongJson.skipChart = false;
				return getChart(jsonInput, folder);
			}
			#if (desktop && sys && cpp && !mobile && CHART_CACHE_NATIVE)
			// Legacy charts are converted in place by convertStreamed(), so their streamed
			// buffers are already normalized and cannot be replayed through parseJSON again.
			if (ChartStreamParser.lastSkeleton != null && !ChartStreamParser.hasCustomNotes
				&& song != null && song.format != 'psych_v1_convert')
				ChartCache.save(_lastPath, ChartStreamParser.lastSkeleton, jsonInput);
			#end
			return song;
		}
		catch (e:Dynamic)
		{
			#if debug trace('streaming chart parse failed, falling back: $e'); #end
			clearStreamedNotes();
			SongJson.skipChart = false;
			return getChart(jsonInput, folder);
		}
	}
}
