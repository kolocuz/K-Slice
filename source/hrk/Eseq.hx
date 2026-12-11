package hrk;

import mikolka.vslice.components.crash.Logger;
import mikolka.compatibility.VsliceOptions;

class Eseq {
    public static var available = true;
    static final Escape = '\r';

    /**
     * Writes to stdout without ever letting a dead console handle crash the game.
     * A windowed cpp build started without a console (double click, launcher)
     * still has a `stdout` FILE*, but flushing it fails and hxcpp throws
     * `[file_flush,stdout]`. First failure disables console output for good.
     */
    @:noCompletion
    static function writeStdout(s:String):Bool {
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
    }

    public static function p(d:Dynamic = null) {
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
    }

    /** Finishes a progress line. Safe replacement for `Sys.print("\n")`. */
    public static function nl() {
        writeStdout('\n');
    }

    public static function pln(d:Dynamic = null) { p('$d\n'); }
}
