package backend;

import haxe.ds.Vector;
import backend.Song.SwagSong;

/**
 * Hybrid streaming chart parser (used for forPlay == true).
 */
class ChartStreamParser
{
	static final CHUNK_SIZE:Int = 131072; // 128 KB

	public static var hasCustomNotes:Bool = false;
	/** JSON skeleton from the last successful streamed parse (used by desktop chart cache). */
	public static var lastSkeleton:String = null;

	#if sys
	static function estimateNoteCount(path:String, fileSize:Float):Int
	{
		var fallback:Int = Std.int(fileSize / 12) + 16;
		try
		{
			var tailSize:Int = 65536;
			if (fileSize > 1048576) tailSize = 1048576;
			if (fileSize > tailSize * 2)
			{
				var fi = sys.io.File.read(path, true);
				var probe:haxe.io.Bytes = null;
				try {
					fi.seek(Std.int(fileSize - tailSize), sys.io.FileSeek.SeekBegin);
					probe = fi.read(tailSize);
				} catch (e:Dynamic) {
					probe = null;
				}
				fi.close();
				if (probe != null)
				{
					var tail = probe.toString();
					var cut:Int = tail.lastIndexOf('"sectionNotes"');
					if (cut >= 0)
					{
						tail = tail.substr(cut);
						var close:Int = tail.lastIndexOf(']');
						if (close > 1) tail = tail.substr(0, close + 1);
					}
					else return fallback;

					var noteStarts:Int = 0;
					var depth:Int = 0;
					var inStr:Bool = false;
					var esc:Bool = false;
					for (i in 0...tail.length)
					{
						var c:Int = tail.charCodeAt(i);
						if (inStr) {
							if (esc) esc = false;
							else if (c == 92) esc = true;
							else if (c == 34) inStr = false;
							continue;
						}
						if (c == 34) inStr = true;
						else if (c == 91) { if (depth == 0) noteStarts++; depth++; }
						else if (c == 93) depth--;
						else if (c == 123) depth++;
						else if (c == 125) depth--;
					}
					if (noteStarts >= 50)
					{
						var bytesPerNote:Float = tail.length / noteStarts;
						if (bytesPerNote > 0)
						{
							var est:Int = Std.int(fileSize / bytesPerNote * 1.05) + 32;
							if (est < 256) est = 256;
							if (est > 2147483640) est = 2147483640;
							return est;
						}
					}
					return fallback;
				}
			}
		}
		catch (e:Dynamic) {}
		return fallback;
	}
	#end

	static inline var META:Int = 0;
	static inline var STR:Int = 1;
	static inline var NUM:Int = 2;
	static inline var NOTES:Int = 3;

	public static function parse(path:String, nameForError:String):SwagSong
	{
		lastSkeleton = null;
		#if !sys
		hasCustomNotes = true;
		return null;
		#else
		Song.clearStreamedNotes();
		hasCustomNotes = false;

		var fileSize:Float = sys.FileSystem.stat(path).size;
		var estimate:Int = estimateNoteCount(path, fileSize);
		Song.streamStrumTimes = new FBuf(estimate);
		Song.streamNoteDatas = new IBuf(estimate);
		Song.streamSustainLengths = new FBuf(estimate);
		Song.streamNoteTypeIdx = new IBuf(estimate);
		Song.streamSectionIndices = new IBuf(Std.int(estimate / 64) + 4);

		var skeleton = new StringBuf();
		var mode:Int = META;
		var depth:Int = 0;
		var escaped:Bool = false;
		var inString:Bool = false;
		var strBuf = new StringBuf();
		var numBuf = new StringBuf();
		var lastSig:Int = '{'.code;
		var isKey:Bool = false;
		var curStrum:Float = 0;
		var curData:Int = 0;
		var curSustain:Float = 0;
		var curTypeIdx:Int = 0;
		var fieldIdx:Int = 0;
		var skipDepth:Int = 0;
		var noteHasData:Bool = false;
		var isObj:Bool = false;
		var readVal:Bool = false;

		var input = sys.io.File.read(path, true);
		var chunk = haxe.io.Bytes.alloc(CHUNK_SIZE);
		var pendingBytes = haxe.io.Bytes.alloc(0);
		var pending:String = "";
		var eof:Bool = false;

		function decodePending():Void
		{
			var b = pendingBytes;
			var safe:Int = b.length;
			if (!eof && safe > 0)
			{
				var back:Int = 0;
				while (back < 4 && back < safe)
				{
					var cb:Int = b.get(safe - 1 - back);
					if ((cb & 0xC0) != 0x80)
					{
						if (cb >= 0x80)
						{
							var expected:Int = cb >= 0xF0 ? 4 : (cb >= 0xE0 ? 3 : 2);
							if (back + 1 < expected) safe -= back + 1;
						}
						break;
					}
					back++;
				}
			}
			pending += b.getString(0, safe);
			pendingBytes = b.sub(safe, b.length - safe);
		}

		while (true)
		{
			if (!eof)
			{
				var read = input.readBytes(chunk, 0, CHUNK_SIZE);
				if (read < CHUNK_SIZE) eof = true;
				var grown = haxe.io.Bytes.alloc(pendingBytes.length + read);
				grown.blit(0, pendingBytes, 0, pendingBytes.length);
				grown.blit(pendingBytes.length, chunk, 0, read);
				pendingBytes = grown;
			}
			decodePending();
			var data:String = pending;
			var len:Int = data.length;
			var limit:Int = eof ? len : (len > 512 ? len - 512 : 0);
			var i:Int = 0;
			while (i < limit)
			{
				var c:Int = StringTools.fastCodeAt(data, i++);
				switch (mode)
				{
					case META:
						if (c == '"'.code)
						{
							isKey = (lastSig == '{'.code || lastSig == ','.code);
							strBuf = new StringBuf();
							mode = STR;
						}
						else
						{
							skeleton.addChar(c);
							if (c != ' '.code && c != '\r'.code && c != '\n'.code && c != '\t'.code)
								lastSig = c;
						}
					case STR:
						if (escaped) { strBuf.addChar(c); escaped = false; }
						else if (c == '\\'.code) escaped = true;
						else if (c == '"'.code)
						{
							var s:String = strBuf.toString();
							if (isKey && s == 'sectionNotes')
							{
								skeleton.add('"sectionNotes"');
								var found:Bool = false;
								while (i < limit)
								{
									var c2:Int = StringTools.fastCodeAt(data, i);
									if (c2 == '['.code) { found = true; i++; break; }
									if (c2 != ' '.code && c2 != '\r'.code && c2 != '\n'.code && c2 != '\t'.code && c2 != ':'.code)
										break;
									skeleton.addChar(c2);
									lastSig = c2;
									i++;
								}
								if (found)
								{
									skeleton.add('[]');
									lastSig = ']'.code;
									mode = NOTES;
									depth = 1;
									Song.streamSectionIndices.push(Song.streamStrumTimes.len);
									fieldIdx = 0;
									curStrum = 0; curData = 0; curSustain = 0; curTypeIdx = 0;
									inString = false; skipDepth = 0;
								}
								else
								{
									mode = META;
								}
							}
							else
							{
								skeleton.addChar('"'.code);
								skeleton.add(s);
								skeleton.addChar('"'.code);
								lastSig = '"'.code;
								mode = META;
							}
						}
						else strBuf.addChar(c);
					case NUM:
						if ((c >= '0'.code && c <= '9'.code) || c == '-'.code || c == '+'.code || c == '.'.code || c == 'e'.code || c == 'E'.code)
							numBuf.addChar(c);
						else
						{
							var ns:String = numBuf.toString();
							var nv:Float = Std.parseFloat(ns);
							switch (fieldIdx)
							{
								case 0: curStrum = nv;
								case 1: curData = Std.int(nv);
								case 2: curSustain = nv;
								case 3:
									var typeId:Int = Std.int(nv);
									if (typeId >= 1 && typeId < objects.Note.DEFAULT_NOTE_TYPES.length)
										curTypeIdx = Song.internNoteType(objects.Note.DEFAULT_NOTE_TYPES[typeId]);
							}
							numBuf = new StringBuf();
							mode = NOTES;
							i--;
							noteHasData = true;
						}
					case NOTES:
						if (inString)
						{
							if (escaped) { strBuf.addChar(c); escaped = false; }
							else if (c == '\\'.code) escaped = true;
							else if (c == '"'.code)
							{
								inString = false;
								var sVal:String = strBuf.toString();
								if (isObj && !readVal)
								{
									fieldIdx = resolveField(sVal);
									if (fieldIdx < 0) hasCustomNotes = true;
									readVal = true;
								}
								else
								{
									if (fieldIdx == 3)
										curTypeIdx = Song.internNoteType(sVal);
									noteHasData = true;
									readVal = false;
								}
								strBuf = new StringBuf();
							}
							else strBuf.addChar(c);
						}
						else switch (c)
						{
							case ' '.code, '\r'.code, '\n'.code, '\t'.code, ':'.code:
							case ','.code:
								if (skipDepth == 0 && depth == 2) {
									if (isObj) readVal = false;
									else {
										fieldIdx++;
										if (fieldIdx > 3) hasCustomNotes = true;
									}
								}
							case '"'.code:
								inString = true;
								escaped = false;
								strBuf = new StringBuf();
							case '['.code:
								if (skipDepth == 0 && depth == 1)
								{
									depth = 2;
									isObj = false;
									readVal = false;
									fieldIdx = 0;
									curStrum = 0; curData = 0; curSustain = 0; curTypeIdx = 0;
									noteHasData = false;
								}
								else skipDepth++;
							case '{'.code:
								if (skipDepth == 0 && depth == 1)
								{
									depth = 2;
									isObj = true;
									readVal = false;
									fieldIdx = 0;
									curStrum = 0; curData = 0; curSustain = 0; curTypeIdx = 0;
									noteHasData = false;
								}
								else skipDepth++;
							case ']'.code, '}'.code:
								if (skipDepth > 0) skipDepth--;
								else if (depth == 2)
								{
									isObj = false;
									readVal = false;
									if (!noteHasData) { depth = 1; fieldIdx = 0; continue; }
									Song.streamStrumTimes.push(curStrum);
									Song.streamNoteDatas.push(curData);
									Song.streamSustainLengths.push(curSustain);
									Song.streamNoteTypeIdx.push(curTypeIdx);
									Song._streamNoteCount++;
									depth = 1;
									fieldIdx = 0;
								}
								else if (depth == 1)
								{
									mode = META;
									lastSig = ']'.code;
								}
							default:
								if ((c >= '0'.code && c <= '9'.code) || c == '-'.code || c == '+'.code || c == '.'.code)
								{
									numBuf.addChar(c);
									mode = NUM;
								}
						}

				}
			}
			if (eof) break;
			pending = data.substr(limit);
		}
		input.close();

		lastSkeleton = skeleton.toString();
		return Song.parseJSON(lastSkeleton, nameForError);
		#end
	}

	static function resolveField(key:String):Int {
		if (key == "t" || key == "strumTime") return 0;
		if (key == "d" || key == "noteData") return 1;
		if (key == "l" || key == "sustainLength") return 2;
		return (key == "k" || key == "type" || key == "kind") ? 3 : -1;
	}
}