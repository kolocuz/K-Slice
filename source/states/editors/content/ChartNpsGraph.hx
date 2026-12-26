package states.editors.content;

import flixel.FlxG;
import flixel.FlxSprite;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

/**
 * NPS-by-section histogram for the Chart Editor.
 * Recomputes only when marked dirty (on note edits), never every frame.
 * Downsampled to MAX_POINTS for huge charts; click seeks to the matching section.
 */
class ChartNpsGraph extends FlxSprite
{
	public static inline var MAX_POINTS:Int = 1000;
	public static inline var GRAPH_WIDTH:Int = 260;
	public static inline var GRAPH_HEIGHT:Int = 60;

	public var values:Array<Float> = [];
	public var sectionCount:Int = 0;
	public var maxValue:Float = 0;
	public var graphDirty:Bool = true;
	public var curSec:Int = 0;
	public var onSeek:Int->Void;

	var _canvas:BitmapData;
	var _points:Int = 0;

	public function new(x:Float = 0, y:Float = 0)
	{
		super(x, y);
		_canvas = new BitmapData(GRAPH_WIDTH, GRAPH_HEIGHT, true, 0xAA101018);
		loadGraphic(_canvas);
		scrollFactor.set();
		antialiasing = false;
	}

	public function markDirty():Void
	{
		graphDirty = true;
	}

	/**
	 * Rebuilds the NPS array from sectionNotes and section timings (BPM-aware),
	 * then redraws the bitmap. Call only when graphDirty or timings changed.
	 */
	public function refresh(songNotes:Array<Dynamic>, sectionTimes:Array<Float>, ?sectionCrochets:Array<Float>):Void
	{
		graphDirty = false;
		values = [];
		maxValue = 0;
		_points = 0;
		sectionCount = songNotes != null ? songNotes.length : 0;
		if(sectionCount == 0 || sectionTimes == null || sectionTimes.length < 2)
		{
			redraw();
			return;
		}

		var counts:Array<Float> = [];
		counts.resize(sectionCount);
		for(s in 0...sectionCount)
		{
			var count:Float = 0;
			var sec:Dynamic = songNotes[s];
			if(sec != null && sec.sectionNotes != null)
			{
				var secNotes:Array<Dynamic> = cast sec.sectionNotes;
				for(n in secNotes)
				{
					if(n == null) continue;
					count += 1;
				}
			}
			counts[s] = count;
		}

		for(s in 0...sectionCount)
		{
			var start:Float = sectionTimes[s];
			var end:Float = (s + 1 < sectionTimes.length) ? sectionTimes[s + 1] : start + 2.0;
			var dur:Float = end - start;
			if(dur <= 0.0001)
				dur = (sectionCrochets != null && s < sectionCrochets.length && sectionCrochets[s] > 0) ? sectionCrochets[s] : 0.0001;
			values.push(counts[s] / dur);
		}

		if(values.length > MAX_POINTS)
		{
			var out:Array<Float> = [];
			var bucketSize:Float = values.length / MAX_POINTS;
			for(i in 0...MAX_POINTS)
			{
				var start:Int = Std.int(i * bucketSize);
				var end:Int = Std.int((i + 1) * bucketSize);
				if(end <= start) end = start + 1;
				if(end > values.length) end = values.length;
				var m:Float = 0;
				for(j in start...end)
					if(values[j] > m) m = values[j];
				out.push(m);
			}
			values = out;
			_points = MAX_POINTS;
		}
		else _points = values.length;

		for(v in values)
			if(v > maxValue) maxValue = v;
		if(maxValue < 1) maxValue = 1;
		redraw();
	}

	public function redraw():Void
	{
		if(_canvas == null) return;
		_canvas.fillRect(new Rectangle(0, 0, GRAPH_WIDTH, GRAPH_HEIGHT), 0xCC101018);
		_canvas.fillRect(new Rectangle(0, GRAPH_HEIGHT - 2, GRAPH_WIDTH, 2), 0xFF404050);
		if(_points > 0)
		{
			var barW:Float = GRAPH_WIDTH / _points;
			var w:Int = Std.int(Math.max(1, Math.ceil(barW)));
			for(i in 0..._points)
			{
				var h:Int = Math.round((values[i] / maxValue) * (GRAPH_HEIGHT - 5));
				if(h > 0)
					_canvas.fillRect(new Rectangle(Math.floor(i * barW), GRAPH_HEIGHT - 2 - h, w, h), 0xFF4FC3F7);
			}
			if(sectionCount > 0)
			{
				var rel:Float = sectionCount > 1 ? Math.min(curSec, sectionCount - 1) / (sectionCount - 1) : 0;
				var px:Int = Math.floor(rel * (GRAPH_WIDTH - 2));
				_canvas.fillRect(new Rectangle(px, 0, 2, GRAPH_HEIGHT), 0xFFFFD54F);
			}
		}
		dirty = true; // FlxSprite texture refresh
	}

	public function setCurrentSection(sec:Int):Void
	{
		if(sec == curSec) return;
		curSec = sec;
		redraw();
	}

	public function handleClick(mouseX:Float, mouseY:Float):Bool
	{
		if(!visible || sectionCount <= 0) return false;
		if(mouseX >= x && mouseX < x + GRAPH_WIDTH && mouseY >= y && mouseY < y + GRAPH_HEIGHT)
		{
			var rel:Float = FlxMath.bound((mouseX - x) / GRAPH_WIDTH, 0, 0.999999);
			var idx:Int = Std.int(rel * sectionCount);
			if(idx < 0) idx = 0;
			if(idx >= sectionCount) idx = sectionCount - 1;
			if(onSeek != null) onSeek(idx);
			return true;
		}
		return false;
	}
}
