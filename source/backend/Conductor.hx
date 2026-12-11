package backend;

import objects.SustainSplash;
import backend.Song;
import objects.Note;

typedef BPMChangeEvent =
{
	var stepTime:Int;
	var songTime:Float;
	var bpm:Float;
	@:optional var stepCrochet:Float;
}

class Conductor
{
	public static var bpm(default, set):Float = 100;
	public static var crochet:Float = ((60 / bpm) * 1000); // beats in milliseconds
	public static var stepCrochet:Float = crochet / 4; // steps in milliseconds
	public static var songPosition:Float = 0;
	public static var offset:Float = 0;

	//public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = 0; // is calculated in create(), is safeFrames in milliseconds

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	// OPTIMIZATION: Binary search cache for O(log n) BPM lookup instead of O(n)
	static var _lastBPMIndex:Int = 0;
	static var _lastBPMTime:Float = -1;
	static var _cachedBPMEvent:BPMChangeEvent;

	static var judgeData:Array<Rating> = [];
	public static function judgeNote(arr:Array<Rating>, diff:Float=0):Rating // die
	{
		judgeData = arr;
		if (judgeData.length == 0)
			return null;
		for(i in 0...judgeData.length-1) //skips last window (Shit)
			if (diff <= judgeData[i].hitWindow)
				return judgeData[i];

		return judgeData[judgeData.length - 1];
	}

	static var lastChangeEvent:BPMChangeEvent;
	public static function getCrotchetAtTime(time:Float){
		lastChangeEvent = getBPMFromSeconds(time);
		return lastChangeEvent.stepCrochet*4;
	}

	/**
	 * OPTIMIZED: Binary search for BPM change event at given time.
	 * O(log n) instead of O(n) linear search.
	 * Caches last result for sequential access patterns (common in gameplay).
	 */
	public static function getBPMFromSeconds(time:Float):BPMChangeEvent
	{
		var map = bpmChangeMap;
		if (map.length == 0) {
			if (_cachedBPMEvent == null) {
				_cachedBPMEvent = {
					stepTime: 0,
					songTime: 0,
					bpm: bpm,
					stepCrochet: stepCrochet
				};
			}
			return _cachedBPMEvent;
		}

		// Time is before the first BPM change: return the initial BPM event
		if (time < map[0].songTime) {
			if (_cachedBPMEvent == null) {
				_cachedBPMEvent = {
					stepTime: 0,
					songTime: 0,
					bpm: bpm,
					stepCrochet: stepCrochet
				};
			}
			return _cachedBPMEvent;
		}

		// Fast path: time is same or increasing sequentially (common in update loop)
		if (time >= _lastBPMTime) {
			var idx = _lastBPMIndex;
			// Scan forward from last position
			while (idx + 1 < map.length && time >= map[idx + 1].songTime) {
				idx++;
			}
			_lastBPMIndex = idx;
			_lastBPMTime = time;
			return map[idx];
		}

		// Binary search for arbitrary time access
		var low = 0;
		var high = map.length - 1;
		var result = map[0];

		while (low <= high) {
			var mid = (low + high) >> 1;
			if (time >= map[mid].songTime) {
				result = map[mid];
				low = mid + 1;
			} else {
				high = mid - 1;
			}
		}

		_lastBPMIndex = low > 0 ? low - 1 : 0;
		_lastBPMTime = time;
		return result;
	}

	public static function getBPMFromStep(step:Float){
		lastChangeEvent = {
			stepTime: 0,
			songTime: 0,
			bpm: bpm,
			stepCrochet: stepCrochet
		}
		for (i in 0...Conductor.bpmChangeMap.length)
		{
			if (Conductor.bpmChangeMap[i].stepTime<=step)
				lastChangeEvent = Conductor.bpmChangeMap[i];
		}

		return lastChangeEvent;
	}

	static var step:Float;
	public static function beatToSeconds(beat:Float): Float{
		step = beat * 4;
		lastChangeEvent = getBPMFromStep(step);
		return lastChangeEvent.songTime + ((step - lastChangeEvent.stepTime) / (lastChangeEvent.bpm / 60)/4) * 1000; // TODO: make less shit and take BPM into account PROPERLY
	}

	public static function getStep(time:Float){
		lastChangeEvent = getBPMFromSeconds(time);
		return lastChangeEvent.stepTime + (time - lastChangeEvent.songTime) / lastChangeEvent.stepCrochet;
	}

	public static function getStepRounded(time:Float){
		lastChangeEvent = getBPMFromSeconds(time);
		return lastChangeEvent.stepTime + Math.floor((time - lastChangeEvent.songTime) / lastChangeEvent.stepCrochet);
	}

	public static function getBeat(time:Float){
		return getStep(time)/4;
	}

	public static function getBeatRounded(time:Float):Int{
		return Math.floor(getStepRounded(time)/4);
	}

	static var curBPM:Float;
	static var totalSteps:Int;
	static var totalPos:Float;
	static var deltaSteps:Int;
	public static function mapBPMChanges(song:SwagSong)
	{
		bpmChangeMap = [];

		// OPTIMIZATION: Reset BPM lookup cache when map is rebuilt
		_lastBPMIndex = 0;
		_lastBPMTime = -1;
		_cachedBPMEvent = null;

		curBPM = song.bpm;
		totalSteps = 0;
		totalPos = 0;
		
		for (i in 0...song.notes.length)
		{
			if(song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				lastChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM,
					stepCrochet: calculateCrochet(curBPM)/4
				};
				bpmChangeMap.push(lastChangeEvent);
			}

			deltaSteps = Math.round(getSectionBeats(song, i) * 4);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
		#if debug trace("new BPM map BUDDY " + bpmChangeMap); #end
	}

	static var sectionValue:Null<Float>;
	static function getSectionBeats(song:SwagSong, section:Int)
	{
		sectionValue = null;
		if(song.notes[section] != null) sectionValue = song.notes[section].sectionBeats;
		return sectionValue != null ? sectionValue : 4;
	}

	inline public static function calculateCrochet(bpm:Float){
		return (60/bpm)*1000;
	}

	public static function set_bpm(newBPM:Float):Float {
		bpm = newBPM;
		crochet = calculateCrochet(bpm);
		stepCrochet = crochet / 4;
		_cachedBPMEvent = null; // bpm/stepCrochet changed, cached initial event is stale
		if (ClientPrefs.data.holdSplashAlpha != 0) {
			SustainSplash.frameRate = Math.floor(24 / 100 * bpm);
		}

		return bpm = newBPM;
	}
}