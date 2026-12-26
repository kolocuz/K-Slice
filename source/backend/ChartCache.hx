package backend;

import backend.Song.SwagSong;
#if (desktop && sys && cpp && !mobile && CHART_CACHE_NATIVE)
import external.chartcache.ChartCacheNative;
#end

/**
 * Local desktop-only cache for streamed chart note data.
 *
 * Only active on cpp desktop builds (defined CHART_CACHE_NATIVE, non-mobile).
 * On mobile / non-desktop every method is a stub: the cache is completely
 * ignored and Song.hx keeps using its standard streaming route.
 *
 * Cache key: path hash + source file size + mtime + cache version + note type
 * name table. Payload is LZMA-compressed via the native bridge.
 */
class ChartCache
{
	public static inline var CACHE_VERSION:Int = 1;
	static inline var MAGIC:Int = 0x4B534331; // "KSC1"
	static inline var MAX_PAYLOAD:Int = 512 * 1024 * 1024;

	#if (desktop && sys && cpp && !mobile && CHART_CACHE_NATIVE)

	static function cacheDir():String
	{
		var base:Null<String> = null;
		#if windows
		base = Sys.getEnv('LOCALAPPDATA');
		if (base == null || base.length == 0) base = Sys.getEnv('APPDATA');
		if (base == null || base.length == 0) base = Sys.getEnv('USERPROFILE');
		if (base == null || base.length == 0) base = '.';
		return base.replace('\\', '/') + '/K-Slice/chartcache';
		#elseif mac
		base = Sys.getEnv('HOME');
		if (base == null || base.length == 0) base = '.';
		return base + '/Library/Caches/K-Slice/chartcache';
		#else
		base = Sys.getEnv('XDG_CACHE_HOME');
		if (base != null && base.length > 0)
			return base + '/K-Slice/chartcache';
		base = Sys.getEnv('HOME');
		if (base == null || base.length == 0) base = '.';
		return base + '/.cache/K-Slice/chartcache';
		#end
	}

	static function fnv1a(s:String, seed:Int):Int
	{
		var h:Int = seed;
		for (i in 0...s.length)
		{
			h = (h ^ s.charCodeAt(i)) * 16777619;
		}
		return h;
	}

	static function hashBytes(bytes:haxe.io.Bytes):Int
	{
		var h:Int = -2128831035;
		for (i in 0...bytes.length)
		{
			h = (h ^ bytes.get(i)) * 16777619;
		}
		return h;
	}

	static function hashTypes(types:Array<String>):Int
	{
		var h:Int = 5381;
		for (t in types)
		{
			h = fnv1a(t == null ? '' : t, h);
			h = (h ^ 0x1F) * 16777619;
		}
		return h;
	}

	static function hashPath(path:String):Array<Int>
	{
		var norm:String = path.replace('\\', '/').toLowerCase();
		return [fnv1a(norm, -2128831035), fnv1a(norm, 5381)];
	}

	static function hex8(v:Int):String
	{
		return StringTools.hex(v, 8).toLowerCase();
	}

	static function pathPrefix(path:String):String
	{
		var h = hashPath(path);
		return hex8(h[0]) + hex8(h[1]) + '-';
	}

	static function cacheFile(path:String):Null<String>
	{
		try
		{
			var st = sys.FileSystem.stat(path);
			var h = hashPath(path);
			var key = h[0] + '|' + h[1] + '|' + Std.string(st.size) + '|' + Std.string(Math.round(st.mtime.getTime())) + '|' + CACHE_VERSION;
			var fh = fnv1a(key, -2128831035);
			return cacheDir() + '/' + pathPrefix(path) + hex8(fh) + '.ksc';
		}
		catch (e:Dynamic) return null;
	}

	static function readU32LE(bytes:haxe.io.Bytes, offset:Int):Int
	{
		return bytes.get(offset) | (bytes.get(offset + 1) << 8) | (bytes.get(offset + 2) << 16) | (bytes.get(offset + 3) << 24);
	}

	static function writeU32LE(bytes:haxe.io.Bytes, offset:Int, v:Int):Void
	{
		bytes.set(offset, v & 0xFF);
		bytes.set(offset + 1, (v >> 8) & 0xFF);
		bytes.set(offset + 2, (v >> 16) & 0xFF);
		bytes.set(offset + 3, (v >>> 24) & 0xFF);
	}

	static function writeString(out:haxe.io.BytesOutput, s:String):Void
	{
		var b = haxe.io.Bytes.ofString(s == null ? '' : s);
		out.writeInt32(b.length);
		out.writeBytes(b, 0, b.length);
	}

	static function readString(input:haxe.io.BytesInput):String
	{
		var len = input.readInt32();
		if (len < 0 || len > MAX_PAYLOAD) throw 'chartcache: bad string length';
		return input.read(len).toString();
	}

	static function compressBytes(raw:haxe.io.Bytes):Null<haxe.io.Bytes>
	{
		var srcLen = raw.length;
		if (srcLen <= 0) return null;
		var cap = srcLen + (srcLen >> 1) + 65536;
		var dst = haxe.io.Bytes.alloc(cap);
		var outLen = ChartCacheNative.compress(raw.getData(), srcLen, dst.getData(), cap);
		if (outLen <= 0 || outLen > cap) return null;
		return dst.sub(0, outLen);
	}

	static function decompressBytes(comp:haxe.io.Bytes, rawLen:Int):Null<haxe.io.Bytes>
	{
		if (comp == null || comp.length <= 0 || rawLen <= 0 || rawLen > MAX_PAYLOAD) return null;
		var dst = haxe.io.Bytes.alloc(rawLen);
		var res = ChartCacheNative.decompress(comp.getData(), comp.length, dst.getData(), rawLen);
		if (res != rawLen) return null;
		return dst;
	}

	/**
	 * Try to build a streamed chart from the local cache.
	 * Returns null on miss, stale key or any error (caller falls back to parser).
	 */
	public static function load(path:String, nameForError:String):SwagSong
	{
		var touched:Bool = false;
		try
		{
			var file = cacheFile(path);
			if (file == null || !sys.FileSystem.exists(file)) return null;
			var bytes = sys.io.File.getBytes(file);
			if (bytes == null || bytes.length < 8) return null;

			var rawLen = readU32LE(bytes, 0);
			var rawHash = readU32LE(bytes, 4);
			if (rawLen <= 0 || rawLen > MAX_PAYLOAD) return null;
			var comp = bytes.sub(8, bytes.length - 8);
			var raw = decompressBytes(comp, rawLen);
			if (raw == null || hashBytes(raw) != rawHash) return null;

			var input = new haxe.io.BytesInput(raw);
			input.bigEndian = false;
			if (input.readInt32() != MAGIC) return null;
			if (input.readInt32() != CACHE_VERSION) return null;

			var st = sys.FileSystem.stat(path);
			var h = hashPath(path);
			if (input.readInt32() != h[0] || input.readInt32() != h[1]) return null;
			var size = input.readDouble();
			var mtime = input.readDouble();
			if (Math.abs(size - st.size) > 0.5 || Math.abs(mtime - st.mtime.getTime()) > 0.5) return null;

			var typesHash = input.readInt32();
			var typeCount = input.readInt32();
			if (typeCount < 0 || typeCount > 100000) return null;
			var types:Array<String> = [];
			for (i in 0...typeCount) types.push(readString(input));
			if (hashTypes(types) != typesHash) return null;

			var skeleton = readString(input);
			if (skeleton.length == 0) return null;
			var noteCount = input.readInt32();
			var secCount = input.readInt32();
			if (noteCount < 0 || noteCount > 50000000 || secCount < 0 || secCount > 10000000) return null;

			var strumCap = noteCount < 16 ? 16 : noteCount;
			var strum = new FBuf(strumCap);
			var datas = new IBuf(strumCap);
			var sus = new FBuf(strumCap);
			var typeIdx = new IBuf(strumCap);
			var secIdx = new IBuf(secCount < 16 ? 16 : secCount);

			for (i in 0...noteCount) strum.push(input.readDouble());
			for (i in 0...noteCount) datas.push(input.readInt32());
			for (i in 0...noteCount) sus.push(input.readDouble());
			for (i in 0...noteCount)
			{
				var ti = input.readInt32();
				if (ti < 0 || ti > typeCount) return null;
				typeIdx.push(ti);
			}
			var prev:Int = 0;
			for (i in 0...secCount)
			{
				var si = input.readInt32();
				if (si < prev || si > noteCount) return null;
				prev = si;
				secIdx.push(si);
			}

			touched = true;
			Song.clearStreamedNotes();
			for (t in types) Song.internNoteType(t);
			Song.streamStrumTimes = strum;
			Song.streamNoteDatas = datas;
			Song.streamSustainLengths = sus;
			Song.streamNoteTypeIdx = typeIdx;
			Song.streamSectionIndices = secIdx;
			Song._streamNoteCount = noteCount;
			ChartStreamParser.hasCustomNotes = false;
			ChartStreamParser.lastSkeleton = skeleton;

			var song = Song.parseJSON(skeleton, nameForError);
			if (song == null)
			{
				Song.clearStreamedNotes();
				return null;
			}
			return song;
		}
		catch (e:Dynamic)
		{
			if (touched)
			{
				try Song.clearStreamedNotes() catch (e2:Dynamic) {}
			}
			return null;
		}
	}

	/** Store the currently streamed parse result (skeleton + buffers) if source file matches. */
	public static function save(path:String, skeleton:String, nameForError:String):Void
	{
		var tmpFile:String = null;
		try
		{
			if (skeleton == null || skeleton.length == 0) return;
			if (!Song.hasStreamedNotes()) return;
			if (Song.streamStrumTimes == null || Song.streamNoteDatas == null || Song.streamSustainLengths == null
				|| Song.streamNoteTypeIdx == null || Song.streamSectionIndices == null) return;

			var noteCount = Song.streamStrumTimes.len;
			if (Song.streamNoteDatas.len != noteCount || Song.streamSustainLengths.len != noteCount || Song.streamNoteTypeIdx.len != noteCount)
				return;

			var st = sys.FileSystem.stat(path);
			var h = hashPath(path);
			var types:Array<String> = Song.streamNoteTypes;

			var out = new haxe.io.BytesOutput();
			out.bigEndian = false;
			out.writeInt32(MAGIC);
			out.writeInt32(CACHE_VERSION);
			out.writeInt32(h[0]);
			out.writeInt32(h[1]);
			out.writeDouble(st.size);
			out.writeDouble(st.mtime.getTime());
			out.writeInt32(hashTypes(types));
			out.writeInt32(types.length);
			for (t in types) writeString(out, t);
			writeString(out, skeleton);
			out.writeInt32(noteCount);
			out.writeInt32(Song.streamSectionIndices.len);
			for (i in 0...noteCount) out.writeDouble(Song.streamStrumTimes.get(i));
			for (i in 0...noteCount) out.writeInt32(Song.streamNoteDatas.get(i));
			for (i in 0...noteCount) out.writeDouble(Song.streamSustainLengths.get(i));
			for (i in 0...noteCount) out.writeInt32(Song.streamNoteTypeIdx.get(i));
			for (i in 0...Song.streamSectionIndices.len) out.writeInt32(Song.streamSectionIndices.get(i));

			var raw = out.getBytes();
			var comp = compressBytes(raw);
			if (comp == null) return;

			var fileBytes = haxe.io.Bytes.alloc(8 + comp.length);
			writeU32LE(fileBytes, 0, raw.length);
			writeU32LE(fileBytes, 4, hashBytes(raw));
			fileBytes.blit(8, comp, 0, comp.length);

			var dir = cacheDir();
			try sys.FileSystem.createDirectory(dir) catch (e:Dynamic) {}
			var file = cacheFile(path);
			if (file == null) return;

			tmpFile = file + '.tmp';
			sys.io.File.saveBytes(tmpFile, fileBytes);
			if (sys.FileSystem.exists(file))
			{
				try sys.FileSystem.deleteFile(file) catch (e:Dynamic) {}
			}
			sys.FileSystem.rename(tmpFile, file);
			tmpFile = null;
		}
		catch (e:Dynamic)
		{
			if (tmpFile != null)
			{
				try
				{
					if (sys.FileSystem.exists(tmpFile)) sys.FileSystem.deleteFile(tmpFile);
				}
				catch (e2:Dynamic) {}
			}
		}
	}

	public static function invalidate(?path:String):Void
	{
		if (path == null || path.length == 0) return;
		try
		{
			var dir = cacheDir();
			if (!sys.FileSystem.isDirectory(dir)) return;
			var prefix = pathPrefix(path);
			for (f in sys.FileSystem.readDirectory(dir))
			{
				if (StringTools.startsWith(f, prefix) && StringTools.endsWith(f, '.ksc'))
				{
					try sys.FileSystem.deleteFile(dir + '/' + f) catch (e:Dynamic) {}
				}
			}
		}
		catch (e:Dynamic) {}
	}

	#else

	public static function load(path:String, nameForError:String):SwagSong return null;
	public static function save(path:String, skeleton:String, nameForError:String):Void {}
	public static function invalidate(?path:String):Void {}

	#end
}
