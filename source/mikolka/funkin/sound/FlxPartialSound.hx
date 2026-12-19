package mikolka.funkin.sound;

import flixel.FlxG;
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.Path;
import lime.app.Future;
import lime.app.Promise;
import lime.media.AudioBuffer;
import lime.net.HTTPRequest;
import lime.net.HTTPRequestHeader;
import openfl.media.Sound;
import openfl.utils.Assets;
#if (target.threaded && sys)
import lime.system.ThreadPool;
#end
#if sys
import sys.io.File;
import sys.FileSystem;
#end
#if lime_vorbis
import lime.media.vorbis.VorbisFile;
#end

using StringTools;

class FlxPartialSound
{
	public static function partialLoadAndPlayFile(path:String, ?rangeStart:Float = 0, ?rangeEnd:Float = 1):Future<Sound>
	{
		return partialLoadFromFile(path, rangeStart, rangeEnd).future.onComplete(function(sound:Sound)
		{
			FlxG.sound.play(sound);
		});
	}

	public static function partialLoadFromFile(audioPath:String, ?rangeStart:Float = 0, ?rangeEnd:Float = 1, ?paddedIntro:Bool = false):Promise<Sound>
	{
		var promise:Promise<Sound> = new Promise<Sound>();
		var cacheName:String = audioPath + ".partial-" + rangeStart + "-" + rangeEnd;

		#if sys
		if (FileSystem.exists(getCacheDir() + cacheName.replace(':', '/') + '.ogg') && !Assets.cache.hasSound(cacheName))
		{
			var oggFullBytes:Bytes = File.getBytes(getCacheDir() + cacheName.replace(':', '/') + '.ogg');
			var audioBuffer:AudioBuffer = parseBytesOgg(oggFullBytes, true);
			Assets.cache.setSound(cacheName, Sound.fromAudioBuffer(audioBuffer));
		}
		#end

		if (Assets.cache.hasSound(cacheName))
		{
			promise.complete(Assets.cache.getSound(cacheName));
			return promise;
		}

		#if web
		partialLoadHttp(audioPath, promise, rangeStart, rangeEnd, cacheName);
		#else
		if (!FileSystem.exists(audioPath) && !Assets.exists(audioPath))
		{
			FlxG.log.warn("Could not find audio file for partial playback: " + audioPath);
			return null;
		}

		#if (lime_vorbis && !windows)
		var vorb:VorbisFile = VorbisFile.fromFile(audioPath);
		var snd = Sound.fromAudioBuffer(AudioBuffer.fromVorbisFile(vorb));
		promise.complete(snd);
		#else
		var byteNum:Int = 0;
		loadBytes(audioPath).onComplete(function(data:Bytes)
		{
			var input = new BytesInput(data);

			#if !hl
			@:privateAccess
			var size = input.b.length;
			#else
			var size = input.length;
			#end

			switch (Path.extension(audioPath))
			{
				case "ogg":
					var oggBytesAsync = new Future<Bytes>(function()
					{
						var oggBytesIntro = Bytes.alloc(16 * 400);
						while (byteNum < 16 * 400)
						{
							oggBytesIntro.set(byteNum, input.readByte());
							byteNum++;
						}
						return cleanOggBytes(oggBytesIntro);
					}, true);

					oggBytesAsync.onComplete(function(oggBytesIntro:Bytes)
					{
						var oggRangeMin:Float = rangeStart * size;
						var oggRangeMax:Float = rangeEnd * size;
						var oggBytesFull = Bytes.alloc(Std.int(oggRangeMax - oggRangeMin));

						byteNum = 0;

						input.position = Std.int(oggRangeMin);

						var fullBytesAsync = new Future<Bytes>(function()
						{
							while (byteNum < oggRangeMax - oggRangeMin)
							{
								oggBytesFull.set(byteNum, input.readByte());
								byteNum++;
							}

							return cleanOggBytes(oggBytesFull);
						}, true);

						fullBytesAsync.onComplete(function(fullAssOgg:Bytes)
						{
							var oggFullBytes = Bytes.alloc(oggBytesIntro.length + fullAssOgg.length);
							oggFullBytes.blit(0, oggBytesIntro, 0, oggBytesIntro.length);
							oggFullBytes.blit(oggBytesIntro.length, fullAssOgg, 0, fullAssOgg.length);
							input.close();

							FileSystem.createDirectory(Path.directory(getCacheDir() + audioPath.replace(':', '/')));
							File.saveBytes(getCacheDir() + cacheName.replace(':', '/') + '.ogg', oggFullBytes);

							var audioBuffer:AudioBuffer = parseBytesOgg(oggFullBytes, true);
							var sndShit = Sound.fromAudioBuffer(audioBuffer);
							Assets.cache.setSound(cacheName, sndShit);
							promise.complete(sndShit);
						});
					});

				default:
					promise.error("Unsupported file type: " + Path.extension(audioPath));
			}
		});
		#end
		#end
		return promise;
	}

	static function partialLoadHttp(audioPath:String, promise:Promise<Sound>, rangeStart:Float, rangeEnd:Float, cacheName:String)
	{
		requestContentLength(audioPath).onComplete(function(contentLength:Int)
		{
			var startByte:Int = Std.int(contentLength * rangeStart);
			var endByte:Int = Std.int(contentLength * rangeEnd);
			var byteRange:String = startByte + '-' + endByte;

			if (Path.extension(audioPath) == "ogg")
				byteRange = '0-' + Std.string(16 * 400);

			var rangeHeader:HTTPRequestHeader = new HTTPRequestHeader("Range", "bytes=" + byteRange);
			var http = new HTTPRequest<Bytes>(audioPath);
			http.headers.push(rangeHeader);

			http.load().onComplete(function(data:Bytes)
			{
				switch (Path.extension(audioPath))
				{
					case "mp3":
						var mp3Data = parseBytesMp3(data, startByte);
						var snd = Sound.fromAudioBuffer(mp3Data.buf);
						Assets.cache.setSound(cacheName, snd);
						PartialSoundMetadata.instance.set(audioPath + rangeStart, {kbps: mp3Data.kbps, introOffsetMs: mp3Data.introLengthMs});
						promise.complete(snd);

					case "ogg":
						rangeHeader = new HTTPRequestHeader("Range", "bytes=" + startByte + '-' + endByte);

						var httpFull = new HTTPRequest<Bytes>(audioPath);
						httpFull.headers.push(rangeHeader);
						httpFull.load().onComplete(function(fullOggData)
						{
							var cleanIntroBytes = cleanOggBytes(data);
							var cleanFullBytes = cleanOggBytes(fullOggData);
							var fullBytes = Bytes.alloc(cleanIntroBytes.length + cleanFullBytes.length);
							fullBytes.blit(0, cleanIntroBytes, 0, cleanIntroBytes.length);
							fullBytes.blit(cleanIntroBytes.length, cleanFullBytes, 0, cleanFullBytes.length);

							var snd = Sound.fromAudioBuffer(parseBytesOgg(fullBytes, true));
							Assets.cache.setSound(cacheName, snd);
							promise.complete(snd);
						});

					default:
						promise.error("Unsupported file type: " + Path.extension(audioPath));
				}
			});
		});
	}

	static function requestContentLength(path:String):Future<Int>
	{
		var promise:Promise<Int> = new Promise<Int>();
		var httpFileLength = new HTTPRequest<Bytes>(path);
		httpFileLength.headers.push(new HTTPRequestHeader("Accept-Ranges", "bytes"));
		httpFileLength.method = HEAD;
		httpFileLength.enableResponseHeaders = true;

		httpFileLength.load(path).onComplete(_ ->
		{
			var contentLengthHeader:HTTPRequestHeader = httpFileLength.responseHeaders.filter(function(header:HTTPRequestHeader)
			{
				return header.name == "content-length";
			})[0];

			promise.complete(Std.parseInt(contentLengthHeader.value));
		});

		return promise.future;
	}

	public static function parseBytesMp3(data:Bytes, ?startByte:Int = 0):{buf:AudioBuffer, ?kbps:Int, ?introLengthMs:Int}
	{
		var frameSyncBytePos = -1;
		var lastFrameSyncBytePos = 0;
		var byteInput:BytesInput = new BytesInput(data);
		var frameCount:Int = 0;
		var bitrateAvg:Map<Int, Int> = new Map();

		for (byte in 0...data.length)
		{
			var byteValue = byteInput.readByte();
			var nextByte = data.get(byte + 1);

			if (byteValue == 255)
			{
				var mpegVersion = (nextByte & 0x18) >> 3;
				var nextFrameSync = (nextByte & 0xE0) >> 5;

				if (nextFrameSync == 7 && (nextByte == 251 || nextByte == 250 || nextByte == 243))
				{
					frameCount++;

					var byte2 = data.get(byte + 2);
					var bitrateIndex = (byte2 & 0xF0) >> 4;
					var bitrateArray = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
					var bitrate = bitrateArray[bitrateIndex];

					var samplingRateIndex = (byte2 & 0x0C) >> 2;
					var sampleRateArray = [44100, 48000, 32000];
					var sampleRate = sampleRateArray[samplingRateIndex];

					bitrateAvg[bitrate] = bitrateAvg.exists(bitrate) ? bitrateAvg.get(bitrate) + 1 : 1;

					if (frameSyncBytePos == -1)
						frameSyncBytePos = byte;

					lastFrameSyncBytePos = byte;
				}
			}
		}

		var outputInfo:Dynamic = {};

		var mostCommonBitrate = 0;
		for (bitrate in bitrateAvg.keys())
		{
			if (bitrateAvg.get(bitrate) > bitrateAvg.get(mostCommonBitrate))
				mostCommonBitrate = bitrate;
		}

		var introLengthMs:Int = Math.round(startByte / (mostCommonBitrate / 8));
		var frameLengthMs:Float = 26;
		var framesNeeded = Math.floor(introLengthMs / frameLengthMs);

		outputInfo.introLengthMs = introLengthMs;
		outputInfo.kbps = mostCommonBitrate;

		var bytesLength = lastFrameSyncBytePos - frameSyncBytePos;
		var bufferBytes = Bytes.alloc(bytesLength + 1);
		bufferBytes.blit(0, data, frameSyncBytePos, bytesLength);

		outputInfo.buf = AudioBuffer.fromBytes(bufferBytes);
		return outputInfo;
	}

	public static function parseBytesOgg(data:Bytes, skipCleaning:Bool = false):AudioBuffer
	{
		var cleanedBytes = skipCleaning ? data : cleanOggBytes(data);
		return AudioBuffer.fromBytes(cleanedBytes);
	}

	static function cleanOggBytes(data:Bytes):Bytes
	{
		var byteInput:BytesInput = new BytesInput(data);
		var firstByte:Int = -1;
		var lastByte:Int = -1;
		var oggString:String = "";

		for (byte in 0...data.length)
		{
			var byteValue = byteInput.readByte();

			if (byteValue == "O".code || byteValue == "g".code || byteValue == "S".code)
				oggString += String.fromCharCode(byteValue);
			else
				oggString = "";

			if (oggString == "OggS")
			{
				if (firstByte == -1)
				{
					firstByte = byte - 3;
					data.set(byte + 2, 2);
				}

				lastByte = byte - 3;

				var version = data.get(byte + 1);
				var headerType = data.get(byte + 2);
			}
		}

		var byteLength = lastByte - firstByte;
		var output = Bytes.alloc(byteLength + 1);
		output.blit(0, data, firstByte, byteLength);

		return output;
	}

	#if (target.threaded && sys)
	public static function loadBytes(path:String):Future<Bytes>
	{
		var promise = new Promise<Bytes>();
		var threadPool = new ThreadPool();
		var bytes:Null<Bytes> = null;

		function doWork(state:Dynamic)
		{
			var fileExists:Bool = FileSystem.exists(path);
			if ((!fileExists && !Assets.exists(path)) || path == null)
				threadPool.sendError({path: path, promise: promise, error: "ERROR: Failed to load bytes for Asset " + path + " Because it dosen't exist."});
			else
			{
				if (fileExists)
				{
					bytes = File.getBytes(path);
				}
				else
				{
					bytes = Assets.getBytes(path);
				}

				if (bytes != null)
				{
					threadPool.sendProgress({
						path: path,
						promise: promise,
						bytesLoaded: bytes.length,
						bytesTotal: bytes.length
					});

					threadPool.sendComplete({path: path, promise: promise, result: bytes});
				}
				else
				{
					threadPool.sendError({path: path, promise: promise, error: "Cannot load file: " + path});
				}
			}
		}

		function onProgress(state:Dynamic)
		{
			if (promise.isComplete || promise.isError)
				return;
			promise.progress(state.bytesLoaded, state.bytesTotal);
		}

		function onComplete(state:Dynamic)
		{
			if (promise.isError)
				return;
			promise.complete(bytes);
		}

		threadPool.doWork.add(doWork);
		threadPool.onProgress.add(onProgress);
		threadPool.onComplete.add(onComplete);
		threadPool.onError.add((state:Dynamic) -> promise.error({error: state.error, responseData: null}));

		threadPool.queue({});

		return promise.future;
	}
	#end

	static function getCacheDir():String
	{
		#if sys
		#if windows
		return Path.addTrailingSlash(Sys.getEnv("TEMP"));
		#elseif (android || iphoneos)
		return Path.addTrailingSlash(PathTool.getCacheDirectory());
		#elseif mac
		return Path.addTrailingSlash(Sys.getEnv("TMPDIR"));
		#elseif linux
		return "/tmp/";
		#else
		return ".cache/";
		#end
		#else
		return ".cache/";
		#end
	}
}

#if (android || (iphoneos && cpp))
#if (iphoneos && cpp)
@:buildXml('<include name="${haxelib:FlxPartialSound}/extern/Build.xml" />')
@:include('PathTool.hpp')
@:unreflective
#end
private #if (iphoneos && cpp) extern #end class PathTool
{
	#if (iphoneos && cpp)
	@:native('getCacheDirectory')
	static function getCacheDirectory():cpp.ConstCahrStar;
	#end

	#if android
	@:noCompletion
	public static inline function getCacheDirectory():String
	{
		var context:Dynamic = lime.system.JNI.createStaticField('org/libsdl/app/SDL', 'mContext', 'Landroid/content/Context;').get();
		var dir:Dynamic = lime.system.JNI.callMember(lime.system.JNI.createMemberMethod('android/content/Context', 'getCacheDir', '()Ljava/io/File;'),
			context, []);
		return getAbsolutePath(dir);
	}

	@:noCompletion
	private static inline function getAbsolutePath(file:Dynamic):String
	{
		return lime.system.JNI.callMember(lime.system.JNI.createMemberMethod('java/io/File', 'getAbsolutePath', '()Ljava/lang/String;'), file, []);
	}
	#end
}
#end
