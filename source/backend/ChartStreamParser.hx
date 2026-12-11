package backend;

import haxe.ds.Vector;
import backend.Song.SwagSong;

/**
 * Hybrid streaming chart parser (used for forPlay == true).
 * Reads the chart file in 128 KB chunks and never loads the whole file into a String.
 * Everything outside sectionNotes arrays is copied into a compact JSON skeleton which
 * is then parsed by the regular SongJson.parse(); sectionNotes contents are parsed
 * directly into flat typed buffers on Song (no Array<Dynamic>, no boxed floats).
 */
class ChartStreamParser
{
	static final CHUNK_SIZE:Int = 131072; // 128 KB

	static inline var META:Int = 0;   // copying to skeleton
	static inline var STR:Int = 1;    // inside a string (meta)
	static inline var NUM:Int = 2;    // inside a number (notes)
	static inline var NOTES:Int = 3;  // inside sectionNotes array

	public static function parse(path:String, nameForError:String):SwagSong
	{
		Song.clearStreamedNotes();

		var fileSize:Float = sys.FileSystem.stat(path).size;
		var estimate:Int = Std.int(fileSize / 40) + 16;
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

		var input = sys.io.File.read(path, true);
		var chunk = haxe.io.Bytes.alloc(CHUNK_SIZE);
		var pendingBytes = haxe.io.Bytes.alloc(0);
		var pending:String = "";
		var eof:Bool = false;

		// Decode only complete UTF-8 sequences; hold back trailing bytes that
		// may be a multibyte char split across chunk boundaries.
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
					if ((cb & 0xC0) != 0x80) // not a continuation byte
					{
						if (cb >= 0x80) // lead byte: check expected sequence length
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
								if (fieldIdx == 3)
									curTypeIdx = Song.internNoteType(strBuf.toString());
								noteHasData = true;
								strBuf = new StringBuf();
							}
							else strBuf.addChar(c);
						}
						else switch (c)
						{
							case ' '.code, '\r'.code, '\n'.code, '\t'.code:
							case ','.code:
								// Comma between fields of one note: [strum, data, sustain, type]
								if (skipDepth == 0 && depth == 2) fieldIdx++;
							case '"'.code:
								inString = true;
								escaped = false;
								strBuf = new StringBuf();
							case '['.code:
								if (skipDepth == 0 && depth == 1)
								{
									depth = 2;
									fieldIdx = 0;
									curStrum = 0; curData = 0; curSustain = 0; curTypeIdx = 0;
									noteHasData = false;
								}
								else skipDepth++;
							case '{'.code:
								skipDepth++;
							case ']'.code, '}'.code:
								if (skipDepth > 0) skipDepth--;
								else if (depth == 2)
								{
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
								if ((c >= '0'.code && c <= '9'.code) || c == '-'.code)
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

		return Song.parseJSON(skeleton.toString(), nameForError);
	}
}