package mikolka.vslice.components.crash;

import haxe.Exception;
import flixel.system.debug.log.LogStyle;
import mikolka.compatibility.VsliceOptions;
#if sys
import haxe.PosInfos;
import openfl.display.Sprite;
import haxe.Log;

class Logger {
    private static var file:FileOutput;
    public static var enforceLogSettings:Bool = false;
    public static function startLogging() {
        #if LEGACY_PSYCH
            file = File.write("latest.log");
        #else
        try{
            file = File.write(StorageUtil.getStorageDirectory()+"/latest.log");
        } catch(x:Exception) {
            #if (LEGACY_PSYCH)
            FlxG.stage.window.alert(x.message, "File logging failed to init");
            #else
            #if macos
            if(StorageUtil.getStorageDirectory().contains("AppTranslocation"))
                CoolUtil.showPopUp("MacOS decided to isolate H-Slice+JS from the rest of your system!"+
                "As such, you need to move it away from the \"Downloads\" folder into either your applications, or another folder.","File logging failed to init");
            else
            #end
            CoolUtil.showPopUp(x.message,"File logging failed to init");
            #end
        }
        #if debug LogStyle.WARNING.onLog.add(log); #end
        LogStyle.ERROR.onLog.add(log);
        #end
        Log.trace = log;
    }
    
    public static var logType(default, null) = 1;

    /**
     * False once stdout proved unusable. A windowed cpp build launched without a
     * console (double click, launcher) has an invalid stdout handle, and hxcpp
     * throws `[file_flush,stdout]` on the first flush. Logging must never crash
     * the game, so console output simply turns itself off.
     */
    public static var consoleAvailable:Bool = true;

    public static function print(v:Dynamic):Void {
        if (!consoleAvailable) return;
        try Sys.print(v) catch (e:Dynamic) consoleAvailable = false;
    }

    public static function println(v:Dynamic):Void {
        if (!consoleAvailable) return;
        try Sys.println(v) catch (e:Dynamic) consoleAvailable = false;
    }

    public static function updateLogType() {
        logType = switch (VsliceOptions.LOGGING) {
            case "Console & File": 3;
            case "File": 2;
            case "Console": 1;
            case _: 0;
        }
        println('Updated Logging Type: ${VsliceOptions.LOGGING}');
    }

    private static function log(v:Dynamic, ?infos:PosInfos):Void {
        if (logType == 0) return;
        var str = Log.formatOutput(v,infos);
        if (logType & 1 > 0) println(str);
        if (logType & 2 > 0) {
            if (file != null) {
                file.writeString(str+"\n");
                file.flush();
            }
        }
    }
}
#end