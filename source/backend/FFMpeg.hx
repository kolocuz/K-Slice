#if (desktop || android)
package backend;

import lime.math.Rectangle;
import lime.graphics.Image;
import lime.ui.Window;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.crypto.Md5;
import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;
import sys.thread.Mutex;
import sys.thread.Thread;
import flixel.FlxG;
import options.GameRendererSettingsSubState;

#if desktop
import sys.io.Process;
#end

class FFMpeg
{
	static inline var PROBE_VERSION:Int = 2;
	static inline var RAW_PIX_FMT:String = 'rgba';

	var x:Int = 0;
	var y:Int = 0;
	var image:Image;
	var bytes:Bytes;
	var window:Window;
	var buffer:Rectangle;

	// Frame writer thread: keeps encoding / raw writing off the main thread.
	var writeQueue:Array<Bytes> = [];
	var freeBuffers:Array<Bytes> = [];
	var queueMutex:Mutex = new Mutex();
	var writerThread:Thread;
	var writerRunning:Bool = false;
	var writerThreadAlive:Bool = false;
	var writerError:String = null;
	var framesWritten:Int = 0;
	static inline var MAX_QUEUE:Int = 3;

	// Raw Mode (cross-platform fallback).
	public var usingRawMode:Bool = false;
	var rawDir:String = '';
	var rawOutput:FileOutput = null;
	var rawBytesWritten:Float = 0;
	var rawPixFmt:String = RAW_PIX_FMT;
	var rawFps:Float = 60;

	var oldMaxElapsed:Float = 0;
	var maxElapsedSaved:Bool = false;

	public var target = 'render_video';
	public var fileName = '';
	public var fileExts = '.mp4';
	public var wentPreview:String = null;

	#if desktop
	public var process:Process = null;
	#end

	public static var instance:FFMpeg;
	static var _probing:Bool = false;
	static var _ffmpegPath:String = null;
	static var _ffmpegChecked:Bool = false;

	public function new() {}

	public static function findFFmpeg():String
	{
		if (_ffmpegChecked) return _ffmpegPath;
		_ffmpegChecked = true;
		var exeName:String = #if windows 'ffmpeg.exe' #else 'ffmpeg' #end;
		var candidates:Array<String> = [];

		// First: next to the game executable.
		try
		{
			var programPath:String = Sys.programPath();
			if (programPath != null && programPath.length > 0)
			{
				var dir:String = Path.directory(programPath);
				if (dir != null && dir.length > 0) candidates.push(Path.join([dir, exeName]));
			}
		}
		catch (e:Dynamic) {}

		try
		{
			var cwd:String = Sys.getCwd();
			if (cwd != null && cwd.length > 0) candidates.push(Path.join([cwd, exeName]));
		}
		catch (e:Dynamic) {}

		var pathEnv:String = Sys.getEnv('PATH');
		if (pathEnv != null)
		{
			for (dir in pathEnv.split(#if windows ';' #else ':' #end))
			{
				if (dir == null || dir.length == 0) continue;
				candidates.push(Path.join([dir, exeName]));
			}
		}

		for (candidate in candidates)
		{
			try
			{
				if (FileSystem.exists(candidate) && !FileSystem.isDirectory(candidate))
				{
					_ffmpegPath = candidate;
					return _ffmpegPath;
				}
			}
			catch (e:Dynamic) {}
		}
		_ffmpegPath = null;
		return null;
	}

	public static function getAvailableCodecs():Array<String>
	{
		var result:Array<String> = [];
		var working:Array<String> = ClientPrefs.data.workingCodecs;
		if (working != null && working.length > 0)
		{
			for (c in working)
				if (c == 'Raw Mode' || GameRendererSettingsSubState.codecMap.exists(c))
					if (result.indexOf(c) < 0) result.push(c);
		}
		if (result.length == 0)
			for (c in GameRendererSettingsSubState.codecList)
				if (c != 'Raw Mode' && result.indexOf(c) < 0) result.push(c);
		if (result.indexOf('Raw Mode') < 0) result.push('Raw Mode');
		return result;
	}

	public static function selectedCodecIsValid(codec:String):Bool
	{
		if (codec == 'Raw Mode') return true;
		if (!GameRendererSettingsSubState.codecMap.exists(codec)) return false;
		var working:Array<String> = ClientPrefs.data.workingCodecs;
		return working != null && working.length > 0 && working.indexOf(codec) >= 0;
	}

	static function gpuVendor():String
	{
		#if (desktop || android)
		try
		{
			var gl = lime.graphics.opengl.GL;
			if (gl != null)
			{
				var v:Dynamic = gl.getParameter(gl.VENDOR);
				if (v != null) return Std.string(v);
			}
		}
		catch (e:Dynamic) {}
		#end
		return '';
	}

	public static function buildHardwareHash(ffmpegPath:String):String
	{
		var parts:Array<String> = [];
		parts.push('schema=' + PROBE_VERSION);
		parts.push('os=' + Sys.systemName());
		#if cpp
		var arch:String = Sys.getEnv('PROCESSOR_ARCHITECTURE');
		if (arch != null) parts.push('arch=' + arch);
		#end
		try
		{
			var gl = lime.graphics.opengl.GL;
			if (gl != null)
			{
				parts.push('glv=' + Std.string(gl.getParameter(gl.VENDOR)));
				parts.push('glr=' + Std.string(gl.getParameter(gl.RENDERER)));
				parts.push('glver=' + Std.string(gl.getParameter(gl.VERSION)));
			}
		}
		catch (e:Dynamic) {}

		if (ffmpegPath != null && ffmpegPath.length > 0)
		{
			try
			{
				if (FileSystem.exists(ffmpegPath))
				{
					var st = FileSystem.stat(ffmpegPath);
					parts.push('ff=' + ffmpegPath);
					parts.push('ffsize=' + st.size);
					parts.push('ffmtime=' + st.mtime.getTime());
				}
			}
			catch (e:Dynamic) {}
		}
		return Md5.encode(parts.join('|'));
	}

	public static function selectBestWorking(working:Array<String>):String
	{
		if (working == null || working.length == 0) return 'Raw Mode';
		var vendor:String = gpuVendor().toLowerCase();
		var preferred:Array<String> = [];
		if (vendor.indexOf('nvidia') >= 0) preferred = ['H.264 NVENC', 'H.265 NVENC', 'AV1 NVENC'];
		else if (vendor.indexOf('amd') >= 0 || vendor.indexOf('ati') >= 0) preferred = ['H.264 AMF', 'H.265 AMF'];
		else if (vendor.indexOf('intel') >= 0) preferred = ['H.264 QSV', 'H.265 QSV'];
		for (c in preferred)
			if (working.indexOf(c) >= 0) return c;
		var fallback:Array<String> = ['H.264', 'H.265', 'VP9', 'VP8', 'AV1'];
		for (c in fallback)
			if (working.indexOf(c) >= 0) return c;
		for (c in working)
			if (c != 'Raw Mode') return c;
		return 'Raw Mode';
	}

	#if desktop
	static function appendEncoderArgs(args:Array<String>, codec:String, encoder:String, isGPU:Bool, testMode:Bool):Array<String>
	{
		var result:Array<String> = args.copy();
		result.push('-c:v');
		result.push(encoder);
		if (codec.indexOf('VAAPI') >= 0)
		{
			#if linux
			result.push('-vaapi_device');
			result.push('/dev/dri/renderD128');
			result.push('-vf');
			result.push('format=nv12,hwupload');
			#end
		}
		if (!isGPU)
		{
			result.push('-pix_fmt');
			result.push('yuv420p');
		}
		if (!testMode)
		{
			switch (ClientPrefs.data.encodeMode)
			{
				case 'CRF/CQP':
					result.push('-b:v');
					result.push('0');
					result.push(isGPU ? '-qp' : '-crf');
					result.push(Std.string(ClientPrefs.data.constantQuality));
				case 'VBR', 'CBR':
					var bits:String = Std.string(ClientPrefs.data.bitrate * 1_000_000);
					result.push('-b:v');
					result.push(bits);
					if (ClientPrefs.data.encodeMode == 'CBR')
					{
						result.push('-maxrate');
						result.push(bits);
						result.push('-minrate');
						result.push(bits);
					}
			}
		}
		return result;
	}

	public static function probeCodec(codec:String, ffmpegPath:String):Bool
	{
		if (codec == 'Raw Mode') return true;
		if (ffmpegPath == null || ffmpegPath.length == 0) return false;
		var encoder:String = GameRendererSettingsSubState.codecMap.get(codec);
		if (encoder == null || encoder.length == 0) return false;
		var isGPU:Bool = CoolUtil.searchFromStrings(codec, ['QSV', 'NVENC', 'AMF', 'VAAPI']);
		var args:Array<String> = [
			'-hide_banner', '-loglevel', 'error', '-y',
			'-f', 'rawvideo', '-pix_fmt', RAW_PIX_FMT,
			'-s', '64x64', '-r', '30', '-i', '-',
			'-frames:v', '1'
		];
		args = appendEncoderArgs(args, codec, encoder, isGPU, true);
		args.push('-f');
		args.push('null');
		args.push('-');

		var p:Process = null;
		try
		{
			p = new Process(ffmpegPath, args);
			var frame:Bytes = Bytes.alloc(64 * 64 * 4);
			for (i in 0...frame.length) frame.set(i, 0);
			p.stdin.writeBytes(frame, 0, frame.length);
			p.stdin.close();
			var started:Float = Sys.time();
			var exitCode:Null<Int> = p.exitCode(false);
			while (exitCode == null && Sys.time() - started < 4.0)
			{
				Sys.sleep(0.01);
				exitCode = p.exitCode(false);
			}
			if (exitCode == null)
			{
				try p.kill() catch (e:Dynamic) {}
				try p.close() catch (e:Dynamic) {}
				return false;
			}
			try p.close() catch (e:Dynamic) {}
			return exitCode == 0;
		}
		catch (e:Dynamic)
		{
			try if (p != null) p.close() catch (e2:Dynamic) {}
			return false;
		}
	}
	#else
	public static function probeCodec(codec:String, ffmpegPath:String):Bool
	{
		return codec == 'Raw Mode';
	}
	#end

	public static function probeAll(?ffmpegPath:String):Array<String>
	{
		var ffmpeg:String = ffmpegPath != null ? ffmpegPath : findFFmpeg();
		var working:Array<String> = [];
		#if desktop
		if (ffmpeg != null)
		{
			for (c in GameRendererSettingsSubState.codecList)
				if (c != 'Raw Mode' && probeCodec(c, ffmpeg)) working.push(c);
		}
		#end
		if (working.indexOf('Raw Mode') < 0) working.push('Raw Mode');
		return working;
	}

	public static function startProbeIfNeeded(?force:Bool = false):Void
	{
		if (_probing) return;
		_probing = true;
		try
		{
			Thread.create(function()
			{
				try
				{
					var ffmpeg:String = findFFmpeg();
					var hash:String = buildHardwareHash(ffmpeg);
					var cached:Array<String> = ClientPrefs.data.workingCodecs;
					var cacheValid:Bool = !force && hash == ClientPrefs.data.cachedHWHash && ClientPrefs.data.lastProbeVersion == PROBE_VERSION
						&& cached != null && cached.length > 0;
					if (!cacheValid)
					{
						var working:Array<String> = probeAll(ffmpeg);
						ClientPrefs.data.workingCodecs = working;
						ClientPrefs.data.cachedHWHash = hash;
						ClientPrefs.data.lastProbeVersion = PROBE_VERSION;
						if (working.indexOf(ClientPrefs.data.codec) < 0)
							ClientPrefs.data.codec = selectBestWorking(working);
					}
					else if (ClientPrefs.data.codec != 'Raw Mode' && !selectedCodecIsValid(ClientPrefs.data.codec))
						ClientPrefs.data.codec = selectBestWorking(cached);
				}
				catch (e:Dynamic)
				{
					if (ClientPrefs.data.workingCodecs == null || ClientPrefs.data.workingCodecs.length == 0)
						ClientPrefs.data.workingCodecs = ['Raw Mode'];
					if (ClientPrefs.data.codec == null || ClientPrefs.data.codec.length == 0)
						ClientPrefs.data.codec = 'Raw Mode';
				}
				_probing = false;
			});
		}
		catch (e:Dynamic)
		{
			_probing = false;
		}
	}

	public static function isProbing():Bool return _probing;

	public function init():Void
	{
		if (!FileSystem.exists(target))
			FileSystem.createDirectory(target);

		window = FlxG.stage.application.window;
		x = window.width;
		y = window.height;
		buffer = new Rectangle(0, 0, x, y);
	}

	function saveMaxElapsed():Void
	{
		if (!maxElapsedSaved)
		{
			oldMaxElapsed = FlxG.maxElapsed;
			maxElapsedSaved = true;
		}
		FlxG.maxElapsed = 1 / Math.max(1, ClientPrefs.data.targetFPS);
	}

	function restoreMaxElapsed():Void
	{
		if (maxElapsedSaved)
		{
			FlxG.maxElapsed = oldMaxElapsed;
			maxElapsedSaved = false;
		}
	}

	function uniqueBaseName(suffix:String):String
	{
		var base:String = target + '/' + Paths.formatToSongPath(PlayState.SONG != null ? PlayState.SONG.song : "video");
		if (suffix != null && suffix.length > 0) base += '-' + suffix;
		var counter:Int = 1;
		var result:String = base;
		while (FileSystem.exists(result + fileExts) || FileSystem.exists(result))
		{
			result = base + '-' + DateTools.format(Date.now(), "%Y-%m-%d_%H-%M-%S") + '-' + counter;
			counter++;
		}
		return result;
	}

	public function setup(testMode:Bool = false):Void
	{
		writerError = null;
		usingRawMode = false;
		wentPreview = null;
		fileExts = '.mp4';

		var ffmpeg:String = findFFmpeg();
		var curCodec:String = ClientPrefs.data.codec;
		if (curCodec == null || curCodec.length == 0) curCodec = 'H.264';

		if (!testMode && (curCodec == 'Raw Mode' || ffmpeg == null))
		{
			setupRawMode();
			return;
		}

		#if desktop
		if (ffmpeg == null)
		{
			if (testMode) throw 'not found ffmpeg';
			setupRawMode();
			return;
		}
		if (GameRendererSettingsSubState.codecMap.get(curCodec) == null)
		{
			curCodec = 'H.264';
			ClientPrefs.data.codec = curCodec;
		}

		var isGPU:Bool = CoolUtil.searchFromStrings(curCodec, ['QSV', 'NVENC', 'AMF', 'VAAPI']);
		if (CoolUtil.searchFromString(curCodec, 'VP')) fileExts = '.webm';

		fileName = testMode ? (target + '/test-codec-' + curCodec) : uniqueBaseName('');
		var arguments:Array<String> = [
			'-v', 'quiet', '-y',
			'-f', 'rawvideo', '-pix_fmt', RAW_PIX_FMT,
			'-s', x + 'x' + y, '-r', Std.string(ClientPrefs.data.targetFPS), '-i', '-'
		];
		arguments = appendEncoderArgs(arguments, curCodec, GameRendererSettingsSubState.codecMap.get(curCodec), isGPU, testMode);
		arguments.push(fileName + fileExts);

		if (!ClientPrefs.data.previewRender && !testMode) trace("running " + arguments);
		process = new Process(ffmpeg, arguments);

		FlxG.autoPause = false;
		saveMaxElapsed();
		resetWriterState();
		writerThreadAlive = true;
		writerRunning = true;
		writerThread = Thread.create(writerLoop);
		if (!testMode) FlxG.sound.play(Paths.sound('confirmMenu'), ClientPrefs.data.sfxVolume);
		#else
		setupRawMode();
		#end
	}

	function setupRawMode():Void
	{
		usingRawMode = true;
		fileExts = '.rgba';
		rawDir = uniqueBaseName('');
		FileSystem.createDirectory(rawDir);
		fileName = rawDir + '/video';
		rawPixFmt = RAW_PIX_FMT;
		rawFps = Math.max(1, ClientPrefs.data.targetFPS);
		rawBytesWritten = 0;
		rawOutput = null;

		FlxG.autoPause = false;
		saveMaxElapsed();
		resetWriterState();
		writerRunning = false;
		writerThreadAlive = false;
		writerThread = null;
		trace('Raw Mode enabled: $rawDir');
	}

	function resetWriterState():Void
	{
		queueMutex.acquire();
		writeQueue = [];
		freeBuffers = [];
		queueMutex.release();
		framesWritten = 0;
		writerError = null;
	}

	function recycleFrame(frame:Bytes):Void
	{
		if (frame == null) return;
		queueMutex.acquire();
		if (freeBuffers.length <= MAX_QUEUE) freeBuffers.push(frame);
		queueMutex.release();
	}

	function hasQueuedFrames():Bool
	{
		queueMutex.acquire();
		var has:Bool = writeQueue.length > 0;
		queueMutex.release();
		return has;
	}

	function writerLoop():Void
	{
		try
		{
			while (true)
			{
				if (writerError != null) break;
				var frame:Bytes = null;
				queueMutex.acquire();
				if (writeQueue.length > 0) frame = writeQueue.shift();
				queueMutex.release();

				if (frame == null)
				{
					if (!writerRunning && !hasQueuedFrames()) break;
					Sys.sleep(0.003);
					continue;
				}

				if (usingRawMode)
				{
					if (rawOutput == null)
					{
						var seg:String = rawDir + '/video.rgba';
						rawOutput = File.write(seg, true);
					}
					rawOutput.write(frame);
					rawBytesWritten += frame.length;
					framesWritten++;
				}
				#if desktop
				else
				{
					if (process == null || process.exitCode(false) != null)
					{
						writerError = 'FFMpeg process exited';
						break;
					}
					process.stdin.writeBytes(frame, 0, frame.length);
					framesWritten++;
				}
				#end
				recycleFrame(frame);
			}
		}
		catch (e:Dynamic)
		{
			writerError = Std.string(e);
		}

		try
		{
			if (usingRawMode && rawOutput != null)
			{
				rawOutput.flush();
				rawOutput.close();
				rawOutput = null;
			}
		}
		catch (e:Dynamic)
		{
			writerError = Std.string(e);
		}
		#if desktop
		try
		{
			if (process != null && process.stdin != null) process.stdin.close();
		}
		catch (e:Dynamic) {}
		#end
		writerThreadAlive = false;
	}

	function enqueueFrame(data:Bytes):Void
	{
		var added:Bool = false;
		while (!added)
		{
			if (writerError != null || !writerRunning) break;
			queueMutex.acquire();
			if (writeQueue.length < MAX_QUEUE)
			{
				writeQueue.push(data);
				added = true;
			}
			queueMutex.release();
			if (!added) Sys.sleep(0.002);
		}
	}

	public function pipeFrame():Void
	{
		if (writerError != null) return;

		#if desktop
		if (!usingRawMode && process == null) return;
		#else
		if (!usingRawMode) return;
		#end

		image = window.readPixels();
		bytes = image.getPixels(buffer);
		if (bytes == null) return;

		if (usingRawMode)
		{
			try
			{
				if (rawOutput == null) rawOutput = File.write(rawDir + '/video.rgba', true);
				rawOutput.write(bytes);
				rawBytesWritten += bytes.length;
				framesWritten++;
				if (framesWritten % 30 == 0) rawOutput.flush();
			}
			catch (e:Dynamic)
			{
				writerError = Std.string(e);
			}
			return;
		}

		var copy:Bytes = null;
		queueMutex.acquire();
		if (freeBuffers.length > 0) copy = freeBuffers.pop();
		queueMutex.release();
		if (copy == null || copy.length != bytes.length) copy = Bytes.alloc(bytes.length);
		copy.blit(0, bytes, 0, bytes.length);
		enqueueFrame(copy);
	}

	static function jsonEscape(s:String):String
	{
		if (s == null) return '';
		return StringTools.replace(StringTools.replace(StringTools.replace(s, '\\', '\\\\'), '"', '\\"'), '\n', '\\n');
	}

	function writeRawManifestAndScripts():Void
	{
		try
		{
			var manifest:String = '{\n'
				+ '  "version": 1,\n'
				+ '  "width": ' + x + ',\n'
				+ '  "height": ' + y + ',\n'
				+ '  "pixFmt": "' + rawPixFmt + '",\n'
				+ '  "fps": ' + rawFps + ',\n'
				+ '  "frameCount": ' + framesWritten + ',\n'
				+ '  "chunks": ["video.rgba"],\n'
				+ '  "song": "' + jsonEscape(PlayState.SONG != null ? PlayState.SONG.song : '') + '",\n'
				+ '  "createdAt": "' + DateTools.format(Date.now(), "%Y-%m-%d %H:%M:%S") + '"\n'
				+ '}\n';
			File.saveContent(rawDir + '/manifest.json', manifest);

			var inArgs:String = '-f rawvideo -pix_fmt ' + rawPixFmt + ' -s ' + x + 'x' + y + ' -r ' + rawFps + ' -i video.rgba';
			var outArgs:String = '-c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p -movflags +faststart output.mp4';
			var bat:String = '@echo off\r\nsetlocal\r\ncd /d "%~dp0"\r\nffmpeg ' + inArgs + ' ' + outArgs + '\r\npause\r\n';
			File.saveContent(rawDir + '/encode.bat', bat);
			var sh:String = '#!/usr/bin/env sh\nset -e\nDIR=@D@(dirname "@D@0")\ncd "@D@DIR"\nffmpeg ' + inArgs + ' ' + outArgs + '\n';
			sh = StringTools.replace(sh, '@D@', String.fromCharCode(36));
			File.saveContent(rawDir + '/encode.sh', sh);
			#if (mac || linux)
			try Sys.command('chmod', ['+x', rawDir + '/encode.sh']) catch (e:Dynamic) {}
			#end
			trace('Raw video saved: $rawDir (frames: $framesWritten)');
		}
		catch (e:Dynamic)
		{
			trace('Raw manifest write error: ' + Std.string(e));
		}
	}

	public function destroy():Void
	{
		writerRunning = false;
		if (writerThread != null)
		{
			var started:Float = Sys.time();
			while (writerThreadAlive && Sys.time() - started < 15.0) Sys.sleep(0.002);
			writerThread = null;
		}

		if (usingRawMode)
		{
			if (rawOutput != null)
			{
				try
				{
					rawOutput.flush();
					rawOutput.close();
				}
				catch (e:Dynamic) {}
				rawOutput = null;
			}
			writeRawManifestAndScripts();
			usingRawMode = false;
		}

		#if desktop
		if (process != null)
		{
			if (process.stdin != null)
			{
				try process.stdin.close() catch (e:Dynamic) {}
			}
			var started:Float = Sys.time();
			var exitCode:Null<Int> = null;
			while (Sys.time() - started < 10.0)
			{
				try exitCode = process.exitCode(false) catch (e:Dynamic) { exitCode = 1; }
				if (exitCode != null) break;
				Sys.sleep(0.01);
			}
			if (exitCode == null)
			{
				try process.kill() catch (e:Dynamic) {}
			}
			try process.close() catch (e:Dynamic) {}
			process = null;
		}
		#end

		restoreMaxElapsed();
		FlxG.autoPause = ClientPrefs.data.autoPause;
	}
}
#end
