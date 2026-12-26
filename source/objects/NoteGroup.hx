package objects;

import haxe.ds.ArraySort;
import objects.Note.CastNote;

class NoteGroup extends FlxTypedGroup<Note>
{
    var pool:Array<Note> = [];
    var _ecyc_e:Note;
    var living:Int = 0;

    /** Per-frame draw telemetry (reset in draw()). */
    public var drawnInFrame:Int = 0;
    public var skippedInFrame:Int = 0;

    /** Registers a note as alive (O(1) countLiving support). Call after recycleNote(), when density is set. */
    public function trackNote(n:Note) {
        if (n == null || n.counted) return;
        n.counted = true;
        living += Std.int(n.density);
    }

    /** Removes a note from the alive counter. Safe to call more than once. */
    public function untrackNote(n:Note) {
        if (n == null || !n.counted) return;
        n.counted = false;
        living -= Std.int(n.density);
        if (living < 0) living = 0;
    }

    /** Re-syncs cached member indices after members[] was reordered by a sort. */
    public function refreshIndices() {
        for (i in 0...members.length) {
            var n = members[i];
            if (n != null) n.cachedIndex = i;
        }
    }
    
    // for sorting
    var sortArr:Array<Note> = [];
    var indexArr:Array<Int> = [];
    var range:Int = 0;

    public function push(n:Note) {
        pool.push(n);
    }

    public function spawnNote(castNote:CastNote) {
        if (pool.length > 0) {
            _ecyc_e = pool.pop();
            _ecyc_e.exists = true;
        } else {
            _ecyc_e = new Note();
            members.push(_ecyc_e);
            _ecyc_e.cachedIndex = members.length - 1;
            ++length;
        }
        var result = _ecyc_e.recycleNote(castNote);
        trackNote(_ecyc_e); // density is only valid after recycleNote()
        return result;
    }

    override function update(elapsed:Float) {
		if (PlayState.inPlayState && PlayState.instance.cpuControlled) return;
		// Cache safeZone threshold per frame to avoid per-note computation of safeZone * 20 + 50
		Note.frameSafeZoneThreshold = Conductor.safeZoneOffset * 20 + 50;
        super.update(elapsed);
    }

    /**
     * Hot-path draw override for very large note counts.
     *
     * The default `FlxTypedGroup.draw()` sets `FlxCamera._defaultCameras`, then
     * for each member does a virtual `draw()` which loops over every camera,
     * runs `isOnScreen()` (a full bounds computation) and branches on
     * `isSimpleRender()`. For 20 000+ notes that overhead dominates actual
     * rendering. PlayState already culls notes that are off screen, so here we
     * resolve the camera once and push each live note straight into it.
     */
    override public function draw():Void
    {
        final cams = cameras;
        if (cams == null || cams.length == 0) return;

        final cam = cams[0];
        if (cam == null || !cam.visible || !cam.exists) return;

        final list = members;
        var note:Note;
        var drawLimit:Int = 0;
        if (PlayState.inPlayState && PlayState.instance != null)
            drawLimit = PlayState.instance.renderDrawLimit;

        var drawn:Int = 0;
        var skipped:Int = 0;
        for (i in 0...list.length)
        {
            note = list[i];
            if (note == null || !note.exists || !note.alive) continue;

            if (note.skipDraw)
            {
                ++skipped;
                continue;
            }

            if (!note.visible || note.alpha <= 0) continue;

            // Visual budget: skip only standard notes; modded visuals always draw.
            if (drawLimit > 0 && drawn >= drawLimit && note.isVisuallyStandard())
            {
                ++skipped;
                continue;
            }

            note.drawToCamera(cam);
            ++drawn;
        }
        drawnInFrame = drawn;
        skippedInFrame = skipped;
    }

    public function fasterSort(reverse:Bool = false) {
        // sortArr = members.filter(note -> note.visible);
        range = 0;
        for (i => note in members) {
            if (note.visible) {
                sortArr[range] = note;
                indexArr[range++] = i;
            }
        }

        if (sortArr.length > range) {
            sortArr.resize(range);
            indexArr.resize(range);
        }
        
        ArraySort.sort(sortArr, reverse ? noteSortReverse : noteSort);
        indexArr.sort(intAsc);

        for (index => i in indexArr) members[i] = sortArr[index];
        refreshIndices();
    }

    public static function noteSortReverse(a:Note, b:Note):Int {
        return noteSort(b, a);
    }

    static function intAsc(a:Int, b:Int):Int {
        return a - b;
    }

    public static function noteSort(a:Note, b:Note):Int {
        return if (a.strumTime != b.strumTime) {
            a.strumTime > b.strumTime ? -1 : 1;
        } else if (a.isSustainNote != b.isSustainNote) {
            a.isSustainNote ? -1 : 1;
        } else 0;
    }

    public function debugInfo():Array<Float> {
        return [living, length, living * 100.0 / Math.max(length, 1), length];
    }

    override public function countLiving():Int
    {
        if (members.length == 0) return -1; // keep FlxGroup semantics for empty groups
        return living;
    }

    override public function remove(basic:Note, splice:Bool = false):Note {
        if (basic != null) untrackNote(basic);
        return super.remove(basic, splice);
    }

    override public function clear():Void {
        for (n in members) {
            if (n != null) {
                n.counted = false;
                n.cachedIndex = -1;
            }
        }
        living = 0;
        pool.resize(0); // pooled notes are no longer members; don't revive them later
        _ecyc_e = null;
        super.clear();
    }
}