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

	public static function convert(songJson:Dynamic) // Convert old charts to psych_v1 format
	{
		if(songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			if(Reflect.hasField(songJson, 'player3')) Reflect.deleteField(songJson, 'player3');
		}

		if(songJson.events == null)
		{
			songJson.events = [];
			for (secNum in 0...songJson.notes.length)
			{
				var sec:SwagSection = songJson.notes[secNum];

				var notes:Array<Dynamic> = sec.sectionNotes;
				var len:Int = notes.length;
				// Single-pass compaction instead of notes.remove(), which rescanned
				// the array from the start every time (O(n^2) per section): events go
				// to songJson.events, event notes are dropped, the rest are shifted
				// left keeping their original order.
				var write:Int = 0;
				for (read in 0...len)
				{
					var note:Array<Dynamic> = notes[read];
					if(note[1] < 0)
						songJson.events.push([note[0], [[note[2], note[3], note[4]]]]);
					else
						notes[write++] = note;
				}
				if(write < len) notes.resize(write);
			}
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
			var beats:Null<Float> = cast section.sectionBeats;
			if (beats == null || Math.isNaN(beats))
			{
				section.sectionBeats = 4;
				if(Reflect.hasField(section, 'lengthInSteps')) Reflect.deleteField(section, 'lengthInSteps');
			}

			var isMustHit:Bool = (section.mustHitSection == true);
			for (note in section.sectionNotes)
			{
				var gottaHitNote:Bool = (note[1] < 4) ? isMustHit : !isMustHit;
				note[1] = (note[1] % 4) + (gottaHitNote ? 0 : 4);

				if(note[3] != null && !Std.isOfType(note[3], String) && !Std.isOfType(note[3], Array) && note[3].cmpSpam == null)
					note[3] = Note.DEFAULT_NOTE_TYPES[note[3]]; //compatibility with Week 7 and 0.1-0.3 psych charts
			}
		}
	}

	public static var chartPath:String;
	public static var loadedSongName:String;
	public static function loadFromJson(jsonInput:String, ?forPlay:Bool, ?folder:String):SwagSong
	{
		folder = folder ?? jsonInput;
		// skipChart is a metadata-only scrape mode (BPMCache uses it): the parser
		// drops the whole "notes" array in it. A real chart load always needs the
		// sections, so the flag is forced off here for every path below.
		SongJson.skipChart = false;
		var checkPath:String = Paths.json('${Paths.formatToSongPath(folder)}/${Paths.formatToSongPath(jsonInput)}');
		#if windows
		checkPath = checkPath.replace('/', '\\');
		#end
		if (forPlay == true && PlayState.SONG != null && PlayState.loadedSong == checkPath && PlayState.unspawnNotes.length > 0 && hasStreamedNotes())
			return PlayState.SONG;
		// Streaming parser runs for EVERY chart load:
		// notes land in flat typed buffers (no Array<Dynamic>, no boxed values).
		// Array-based consumers (chart editor, playtest from the editor) get their
		// sectionNotes rebuilt from those buffers and the buffers are dropped again.
		// Charts with custom note fields/object notes fall back to the classic parser.
		PlayState.SONG = getChartStreamed(jsonInput, folder);
		if (PlayState.SONG != null)
		{
			if (forPlay != true)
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
		// getChartStreamed() already falls back to the classic parser (missing file,
		// custom note data, parse error), so a null here means the chart genuinely
		// could not be loaded. Report it instead of handing null to PlayState, which
		// used to end in a black screen / soft lock.
		loadedSongName = folder;
		chartPath = _lastPath != null ? _lastPath : checkPath;
		#if windows
		chartPath = chartPath.replace('/', '\\');
		#end
		PlayState.SONG = null;
		throw new haxe.Exception('Chart not found: ' + chartPath);
	}

	static var _lastPath:String;

	// Cache of raw chart file contents, optionally filled by a background thread
	// (file IO is pure and safe off the main thread; parsing stays on the main thread).
	static var _rawCache:Map<String, String> = new Map();
	static var _preparseRunning:Map<String, Bool> = new Map();
	static var _preparseStarted:Map<String, Float> = new Map();

	/** Safety net: a background read older than this is treated as finished (thread died / stuck). */
	static inline var PREPARSE_TIMEOUT:Float = 8.0;

	/** Starts reading the chart file in a background thread so getChart() later hits the cache. */
	public static function preparseChartAsync(jsonInput:String, ?folder:String)
	{
		if (folder == null) folder = jsonInput;
		var path = Paths.json('${Paths.formatToSongPath(folder)}/${Paths.formatToSongPath(jsonInput)}');
		// Caching is on by default for experienced users; the user can disable it
		// entirely to keep RAM flat.
		if (!ClientPrefs.data.cacheAllowed) return;
		if (_rawCache.exists(path) || _preparseRunning.exists(path))
			return;
		#if (cpp && MULTITHREADED_LOADING)
		_preparseRunning.set(path, true);
		_preparseStarted.set(path, haxe.Timer.stamp());
		sys.thread.Thread.create(() -> {
			var data:String = null;
			try {
				if (NativeFileSystem.exists(path))
					data = NativeFileSystem.getContent(path);
			} catch (e:Dynamic) {}
			// Never cache a failed read as "the chart is empty": getChart() would then
			// return null and the editor would show no notes at all.
			if (data != null)
			{
				_preparseMutex.acquire();
				_preparseResults.push([path, data]);
				// The thread is finished: stop reporting the chart as "pending".
				// Otherwise LoadingState.checkLoaded() waits for a flag that only
				// getChart() (i.e. PlayState) would clear - a deadlock.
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

	// [path, rawData] pairs produced by background threads; drained in update/ getChart on the main thread.
	static var _preparseResults:Array<Array<Dynamic>> = [];
	static var _preparseMutex:sys.thread.Mutex = new sys.thread.Mutex();

	/**
	 * Drops cached raw chart data so the next getChart() re-reads the file.
	 * Call this after anything writes a chart to disk (editor save, etc.).
	 * Passing null clears every cached chart.
	 */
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
	}

	static function drainPreparseCache()
	{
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
	}

	/** True while any chart file is still being read on a background thread. */
	public static function isPreparsePending():Bool
	{
		var now:Float = haxe.Timer.stamp();
		for (path => running in _preparseRunning)
		{
			if (!running) continue;
			// A dead or wedged thread must never freeze the loading screen forever.
			if (!_preparseStarted.exists(path) || now - _preparseStarted.get(path) < PREPARSE_TIMEOUT)
				return true;
		}
		return false;
	}

	public static function getChart(jsonInput:String, ?folder:String):SwagSong
	{
		if(folder == null) folder = jsonInput;
		var rawData:String = null;

		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		_lastPath = Paths.json('$formattedFolder/$formattedSong');

		drainPreparseCache();
		if (_rawCache.exists(_lastPath))
			rawData = _rawCache.get(_lastPath);

		// Fall back to the real file if the cached entry is missing or empty.
		if (rawData == null && NativeFileSystem.exists(_lastPath))
			rawData = NativeFileSystem.getContent(_lastPath);

		// Last resort: the chart may be packed inside an archive (.zip/.7z/.tar*)
		if (rawData == null)
			rawData = findChartInArchives(formattedFolder, formattedSong);

		return rawData != null ? parseJSON(rawData, jsonInput) : null;
	}

	static final ARCHIVE_EXTENSIONS:Array<String> = ['.zip', '.7z', '.tar.xz', '.tar.gz', '.tgz', '.tar'];

	/** Scans the song folder for an archive that contains the chart json. */
	static function findChartInArchives(formattedFolder:String, formattedSong:String):Null<String>
	{
		for (ext in ARCHIVE_EXTENSIONS)
		{
			var archivePath:String = Paths.getPath('data/$formattedFolder/$formattedSong$ext');
			if (!NativeFileSystem.exists(archivePath))
			{
				// Some packs ship the archive under the folder name only
				archivePath = Paths.getPath('data/$formattedFolder/$formattedFolder$ext');
				if (!NativeFileSystem.exists(archivePath)) continue;
			}
			var result:String = readJsonFromZip(archivePath, formattedSong + '.json');
			if (result != null) return result;
		}
		return null;
	}

	/** Reads a json entry straight out of a ZIP archive using pure Haxe. */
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

			// Fallback: a single *.json entry inside the archive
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

	/** Inflates raw DEFLATE data (window bits -15), as used by ZIP entries. */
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

	public static function parseJSON(rawData:String, ?nameForError:String = null, ?convertTo:String = 'psych_v1'):SwagSong
	{
		var isOldVer:Vector<Bool> = new Vector(2);
		var songJson:SwagSong = cast SongJson.parse(rawData);

		if(Reflect.hasField(songJson, 'song'))
		{
			isOldVer[0] = true;
			var subSong:SwagSong = Reflect.field(songJson, 'song');
			if(subSong != null && Type.typeof(subSong) == TObject)
				songJson = subSong;
		} else isOldVer[0] = false;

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
						if (hasStreamedNotes())
							convertStreamed(songJson);
						else
							convert(songJson);
					}
			}
		}
		return songJson;
	}

	/**
	 * Remaps streamed note columns to the psych_v1 convention (0..3 = BF, 4..7 = opponent)
	 * based on each section's mustHitSection, so old charts and duets read correctly.
	 */
	public static function convertStreamed(songJson:SwagSong):Void
	{
		if (songJson == null || songJson.notes == null) return;
		if (streamNoteDatas == null || streamSectionIndices == null) return;

		var secIdx:Int = 0;
		for (section in songJson.notes)
		{
			if (section == null) { secIdx++; continue; }
			if (Math.isNaN(section.sectionBeats))
			{
				section.sectionBeats = 4;
				Reflect.deleteField(section, 'lengthInSteps');
			}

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

	// --- Hybrid streaming chart parser (forPlay only) ---
	// Flat typed buffers filled by ChartStreamParser; consumed by PlayState.generateSong().
	public static var streamStrumTimes:FBuf;
	public static var streamNoteDatas:IBuf;
	public static var streamSustainLengths:FBuf;
	public static var streamNoteTypeIdx:IBuf;
	public static var streamNoteTypes:Array<String> = [];
	public static var streamSectionIndices:IBuf; // start offset of each section in the flat buffers
	static var _streamTypeMap:Map<String, Int> = new Map();
	public static var _streamNoteCount:Int = 0;

	/** Interns a noteType string: returns its index in streamNoteTypes (0 == null). */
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

	/**
	 * Fallback for charts that never went through ChartStreamParser
	 * (e.g. PlayState.SONG built by a script): fills the flat buffers from
	 * `section.sectionNotes` so generateSong() can use the single fast path.
	 * Returns true when at least one note was adopted.
	 */
	public static function adoptSections(sections:Array<SwagSection>):Bool
	{
		if (sections == null || sections.length == 0) return false;
		clearStreamedNotes();

		var estimate:Int = 0;
		for (section in sections)
			if (section != null && section.sectionNotes != null)
				estimate += section.sectionNotes.length;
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

	/**
	 * Rebuilds `section.sectionNotes` from the flat buffers. Needed by the chart
	 * editor and anything else that still edits the classic array layout.
	 */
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
			// Keep sectionNotes: generateSong() adopts them when no buffers exist.
			SongJson.skipChart = false;
			return getChart(jsonInput, folder); // no file -> native logic
		}
		try
		{
			var song:SwagSong = ChartStreamParser.parse(_lastPath, jsonInput);
			// Custom note properties (5th+ fields) or object-shaped notes cannot be
			// represented in the flat buffers: use the full parser for this chart.
			if (ChartStreamParser.hasCustomNotes)
			{
				#if debug trace('chart uses custom note data, falling back to full parse'); #end
				clearStreamedNotes();
				SongJson.skipChart = false;
				return getChart(jsonInput, folder);
			}
			return song;
		}
		catch (e:Dynamic)
		{
			#if debug trace('streaming chart parse failed, falling back: $e'); #end
			clearStreamedNotes();
			// Full parse, sectionNotes included: generateSong() adopts them.
			SongJson.skipChart = false;
			return getChart(jsonInput, folder);
		}
	}
}
