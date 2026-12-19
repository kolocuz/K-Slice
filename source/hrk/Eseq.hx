package hrk;

#if sys
import mikolka.vslice.components.crash.Logger;
#end
import mikolka.compatibility.VsliceOptions;

class Eseq {
    public static var available = true;
    static final Escape = '\r';

    @:noCompletion
    static function writeStdout(s:String):Bool {
        #if sys
        if (!available || !Logger.consoleAvailable) return false;
        try {
            Sys.stdout().writeString(s);
            Sys.stdout().flush();
            return true;
        } catch (e:Dynamic) {
            available = false;
            Logger.consoleAvailable = false;
            return false;
        }
        #else
        return false;
        #end
    }

    public static function p(d:Dynamic = null) {
        #if sys
        if (Logger.logType & 1 > 0)
            writeStdout('$Escape$d');
        if (Logger.logType & 2 > 0) {
            @:privateAccess
            var file = Logger.file;
            if (file != null) {
                file.writeString('$Escape$d\n');
                file.flush();
            }
        }
        #end
    }

    /** Finishes a progress line. Safe replacement for `Sys.print("\n")`. */
    public static function nl() {
        writeStdout('\n');
    }

    public static function pln(d:Dynamic = null) { p('$d\n'); }
}
