package objects;

import backend.animation.PsychAnimationController;
import objects.Note.CastNote;
import flixel.math.FlxRandom;

class SustainSplash extends FlxSprite
{
	public static var frameRate = 24;
	private var noShader:Bool = false;
	
	public var startCrochet = 0.0;
	public var endTime = 0.0;
	public var holding = false;
	public var ending = false;
	public var note:Note;

	var rnd:FlxRandom;
	var timer:FlxTimer;
	var animId:String;
	var splashShader:objects.NoteSplash.PixelSplashShaderRef;

	public function new():Void
	{
		super();
		holding = ending = false;
		note = new Note();
		note.visible = false;
		timer = new FlxTimer();

		animation = new PsychAnimationController(this);

		x = -50000;
		rnd = new FlxRandom();

		frames = Paths.getSparrowAtlas('holdCovers/holdCover-' + ClientPrefs.data.holdSkin);
		noShader = ClientPrefs.data.holdSkin.toLowerCase().contains('classic');

		if (noShader) {
			// Load anims for without color shader
			for (i => str in Note.colArray) {
				var pascalCase = str.substr(0, 1).toUpperCase() + str.substr(1).toLowerCase();
				animation.addByPrefix('hold$i', 'holdCover${pascalCase}0', 24, true);
				animation.addByPrefix('end$i', 'holdCoverEnd${pascalCase}0', 24, false);
				animation.addByPrefix('start$i', 'holdCoverStart${pascalCase}0', 24, false);

				// Check the added anims exist in memory
				if(!animation.getNameList().contains('start$i')) trace('Hold splash is missing \'start$i\' anim!');
				if(!animation.getNameList().contains('hold$i')) trace('Hold splash is missing \'hold$i\' anim!');
				if(!animation.getNameList().contains('end$i')) trace('Hold splash is missing \'end$i\' anim!');
			}
		} else {
			// Load anims for with color shader
			animation.addByPrefix('hold', 'holdCover0', 24, true);
			animation.addByPrefix('end', 'holdCoverEnd0', 24, false);
			animation.addByPrefix('start', 'holdCoverStart0', 24, false);

			// Check the added anims exist in memory
			if(!animation.getNameList().contains("start")) trace("Hold splash is missing 'start' anim!");
			if(!animation.getNameList().contains("hold")) trace("Hold splash is missing 'hold' anim!");
			if(!animation.getNameList().contains("end")) trace("Hold splash is missing 'end' anim!");
		}
	}

	override function update(elapsed)
	{
		if (!alive || !exists) return;
		if (holding && (note == null || !note.exists || note.strum == null))
		{
			kill();
			return;
		}
		if (holding && endTime > 0 && Conductor.songPosition > endTime + Conductor.stepCrochet * 1.5)
		{
			showEndSplash();
			if (!alive || !exists) return;
		}
		super.update(elapsed);
		
		if (note.exists && note.strum != null)
		{
			setPosition(note.strum.x, note.strum.y);
			visible = note.strum.visible;
			alpha = ClientPrefs.data.holdSplashAlpha - (1 - note.strum.alpha);
		}
	}

	public function setupSusSplash(daNote:Note, ?playbackRate:Float = 1):Void
	{
		// A sustain tail reached without an active hold splash has nothing to finish.
		if (daNote.isSustainEnds && !holding)
		{
			timer.cancel();
			return;
		}

		this.revive();
		var castNote:CastNote = daNote.toCastNote();
		this.note.recycleNote(castNote);
		note.strum = daNote.strum;
		// trace(note.isSustainEnds);
		timer.cancel();
		
		if (!note.isSustainEnds) {
			holding = true;
			ending = false;
			endTime = note.holdEndTime > 0 ? note.holdEndTime : (note.sustainLength > 0 ? note.strumTime + note.sustainLength : 0);

			if (note.strum != null)
			{
				setPosition(note.strum.x, note.strum.y);
				visible = note.strum.visible;
			}
			else visible = true;
			animId = noShader ? Std.string((note?.noteData ?? 0) % Note.colArray.length) : '';
			if (!animation.exists('start$animId'))
			{
				kill();
				return;
			}

			animation.play('start$animId', true);

			if (animation.curAnim != null)
			{
				animation.curAnim.looped = false;
				animation.curAnim.frameRate = frameRate;
				animation.finishCallback = a -> {
					if (animation.exists('hold$animId'))
					{
						animation.play('hold$animId', true);
						if (animation.curAnim != null)
						{
							animation.curAnim.frameRate = frameRate;
							animation.curAnim.looped = true;
						}
					}
					else kill();
				};
			}

			clipRect = new flixel.math.FlxRect(0, !PlayState.isPixelStage ? 0 : -210, frameWidth, frameHeight);

			if (note.shader != null && note.rgbShader != null && note.rgbShader.enabled)
			{
				if (splashShader == null) splashShader = new objects.NoteSplash.PixelSplashShaderRef();
				shader = splashShader.shader;
				shader.data.r.value = note.shader.data.r.value;
				shader.data.g.value = note.shader.data.g.value;
				shader.data.b.value = note.shader.data.b.value;
				shader.data.mult.value = note.shader.data.mult.value;
			}
			else
			{
				shader = null;
			}

			alpha = ClientPrefs.data.holdSplashAlpha - (1 - (note.strum != null ? note.strum.alpha : 1));
			offset.set(PlayState.isPixelStage ? 112.5 : 106.25, 100);
		} else if (holding) {
			endTime = note.strumTime;
			if (animation != null) animation.finishCallback = null;
			startCrochet = (Conductor.stepCrochet - Conductor.songPosition + note.strumTime) * 0.001 / playbackRate;
			if (startCrochet <= 0.01)
			{
				if (animation != null) animation.finishCallback = null;
				showEndSplash();
			}
			else
			{
				timer.start(startCrochet, t -> {
					if (alive && exists && holding && !ending && timer == t) showEndSplash();
				});
			}
		}
	}

	public function isTimerWorking() {
		return timer.active;
	}

	public function showEndSplash() {
		if (!alive || !exists || ending) return;
		if (timer != null) timer.cancel();
		holding = false; ending = true;
		if (animation != null && note != null && note.strum != null && animation.exists('end$animId'))
		{
			alpha = ClientPrefs.data.holdSplashAlpha - (1 - note?.strum?.alpha);
			animation.play('end$animId', true, false, 0);
			if (animation.curAnim != null)
			{
				animation.curAnim.looped = false;
				animation.curAnim.frameRate = rnd.int(22, 26);
			}
			clipRect = null;
			animation.finishCallback = idkEither -> kill();
			return;
		} else {
			kill();
		}
	}

	override function kill() {
		holding = false;
		ending = false;
		endTime = 0;
		visible = false;
		clipRect = null;
		if (note != null) note.exists = false;
		if (timer != null) timer.cancel();
		if (animation != null) animation.finishCallback = null;
		super.kill();
	}
}
