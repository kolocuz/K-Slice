#if desktop
package backend;

import lime.math.Rectangle;
import haxe.io.Bytes;
import haxe.ds.Vector;
import lime.app.Application;
import lime.graphics.Image;
import flixel.FlxG;
import lime.ui.Window;
import sys.FileSystem;
import sys.thread.Mutex;
import sys.thread.Thread;
import options.GameRendererSettingsSubState;

class FFMpeg {
    var x:Int;
    var y:Int;
    var width:Int;
    var height:Int;
    var image:Image;
    var bytes:Bytes;
    var window:Window;
    var buffer:Rectangle;

    // Frame writer thread: keeps the encode pipeline off the main thread
    var writeQueue:Array<Bytes> = [];
    var queueMutex:Mutex = new Mutex();
    var writerThread:Thread;
    var writerRunning:Bool = false;
    var writerThreadAlive:Bool = false;
    var framesWritten:Int = 0;
    static inline var MAX_QUEUE:Int = #if linux 45 #else 15 #end;

    public var target = "render_video";
    public var fileName = '';
    public var fileExts = '.mp4';
    public var wentPreview:String;
    public var process:Process;

    public static var instance:FFMpeg;

    public function new() {}

    public function init() {
        if (NativeFileSystem.exists(target)) {
            if (!NativeFileSystem.isDirectory(target)) {
                NativeFileSystem.deleteFile(target);
                NativeFileSystem.createDirectory(target);
            }
        } else NativeFileSystem.createDirectory(target);

        window = FlxG.stage.application.window;

        x = window.width;
        y = window.height;
    }

    public function setup(testMode:Bool = false) {
        var executable:String = #if windows 'ffmpeg.exe' #else 'ffmpeg' #end;
        var found:Bool = FileSystem.exists(executable);
        if (!found)
        {
            var pathEnv:String = Sys.getEnv('PATH');
            if (pathEnv != null)
            {
                for (dir in pathEnv.split(#if windows ';' #else ':' #end))
                {
                    if (dir == null || dir.length == 0) continue;
                    if (FileSystem.exists(dir + '/' + executable))
                    {
                        executable = dir + '/' + executable;
                        found = true;
                        break;
                    }
                }
            }
        }
        if (!found) {
            if (testMode) {
                throw "not found ffmpeg";
            } {
                trace('"$executable" not found, turning on preview mode...');
                ClientPrefs.data.previewRender = true;

                FlxG.sound.play(Paths.sound('cancelMenu'), ClientPrefs.data.sfxVolume);
                wentPreview = executable + " was not found";
                return;
            }
        }
        var curCodec:String = ClientPrefs.data.codec;

        var isGPU:Bool = CoolUtil.searchFromStrings(curCodec, ['QSV', 'NVENC', 'AMF' ,'VAAPI']);
        if (CoolUtil.searchFromString(curCodec, 'VP')) fileExts = ".webm";

        if (!testMode) {
            fileName = target + '/' + Paths.formatToSongPath(testMode ? "test" : PlayState.SONG.song);
            if (FileSystem.exists(fileName + fileExts)) {
                var millis = CoolUtil.fillNumber(Std.int(haxe.Timer.stamp() * 1000.0) % 1000, 3, 48);
                fileName += "-" + DateTools.format(Date.now(), "%Y-%m-%d_%H-%M-%S-") + millis;
            }
        } else {
            fileName = target + '/test-codec-' + curCodec;
        }

        var arguments:Array<String> = [
            '-v', 'quiet', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgba',
            '-s', x + 'x' + y, '-r', Std.string(ClientPrefs.data.targetFPS), '-i', '-',
            '-c:v', GameRendererSettingsSubState.codecMap[curCodec]
        ];
        switch (ClientPrefs.data.encodeMode) {
            case "CRF/CQP":
                arguments.push('-b:v');
                arguments.push('0');
                arguments.push(isGPU ? '-qp' : '-crf');
                arguments.push(Std.string(ClientPrefs.data.constantQuality));
            case 'VBR', 'CBR':
                arguments.push('-b:v');
                arguments.push(Std.string(ClientPrefs.data.bitrate * 1_000_000));
                if (ClientPrefs.data.encodeMode == 'CBR') {
                    arguments.push('-maxrate');
                    arguments.push(Std.string(ClientPrefs.data.bitrate * 1_000_000));
                    arguments.push('-minrate');
                    arguments.push(Std.string(ClientPrefs.data.bitrate * 1_000_000));
                }
        }
        arguments.push(fileName + fileExts);
        
        if (!ClientPrefs.data.previewRender && !testMode) trace("running " + arguments);
        process = new Process(executable, arguments);

        buffer = new Rectangle(0, 0, x, y);
        FlxG.autoPause = false;

        writeQueue = [];
        framesWritten = 0;
        writerRunning = true;
        writerThread = Thread.create(writerLoop);
        FlxG.maxElapsed = 1 / 60;

        // ready to render video
        if (!testMode) FlxG.sound.play(Paths.sound('confirmMenu'), ClientPrefs.data.sfxVolume);
    }

    function writerLoop():Void
    {
        writerThreadAlive = true;
        while (writerRunning || writeQueue.length > 0)
        {
            var frame:Bytes = null;
            queueMutex.acquire();
            if (writeQueue.length > 0) frame = writeQueue.shift();
            queueMutex.release();

            if (frame != null)
            {
                if (process == null || process.exitCode(false) != null) break;
                process.stdin.writeBytes(frame, 0, frame.length);
                framesWritten++;
            }
            else Sys.sleep(0.003);
        }

        try
        {
            if (process != null && process.stdin != null) process.stdin.close();
        }
        catch (e:Dynamic) {}
        writerThreadAlive = false;
    }

    function enqueueFrame(data:Bytes):Void
    {
        var added:Bool = false;
        while (!added)
        {
            if (!writerRunning || process == null || process.exitCode(false) != null) break;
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
        if (process == null) return;

        image = window.readPixels();
        bytes = image.getPixels(buffer);

        var copy:Bytes = Bytes.alloc(bytes.length);
        copy.blit(0, bytes, 0, bytes.length);
        enqueueFrame(copy);
    }

    public function destroy():Void
    {
        writerRunning = false;
        queueMutex.acquire();
        writeQueue = [];
        queueMutex.release();

        if (writerThread != null)
        {
            // sys.thread.Thread has no join(); wait until the writer loop exits.
            while (writerThreadAlive) Sys.sleep(0.001);
            writerThread = null;
        }

        if (process != null){
            if (process.stdin != null)
            {
                try process.stdin.close() catch (e:Dynamic) {}
            }
            try process.close() catch (e:Dynamic) {}
            try process.kill() catch (e:Dynamic) {}
        }

        FlxG.autoPause = ClientPrefs.data.autoPause;
    }
}
#end