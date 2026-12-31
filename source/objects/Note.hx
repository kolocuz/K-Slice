package objects;

import haxe.ds.Vector;
import flixel.animation.FlxAnimationController;
import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxFrame.FlxFrameType;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.graphics.FlxGraphic;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

import objects.StrumNote;

import flixel.math.FlxRect;

using StringTools;

typedef EventNote = {
	strumTime:Float,
	event:String,
	value1:String,
	value2:String
}

typedef NoteSplashData = {
	disabled:Bool,
	texture:String,
	useGlobalShader:Bool, //breaks r/g/b but makes it copy default colors for your custom note
	useRGBShader:Bool,
	antialiasing:Bool,
	r:FlxColor,
	g:FlxColor,
	b:FlxColor,
	a:Float
}

typedef CastNote = {
	var strumTime:Float;
	var noteData:Int;
	@:optional var density:Null<Float>;
	@:optional var holdLength:Null<Float>;
	@:optional var holdEndTime:Null<Float>;
	@:optional var noteType:String;
	@:optional var cmpSpam:Array<Dynamic>;
	var doOppStuff:Bool;
}

typedef SpamNoteData = {
    var remaining:Float;
    var density:Float;
    var seedNote:CastNote;
};

var toBool = CoolUtil.bool;
var toInt = CoolUtil.int;

class Note extends FlxSprite
{
	public static final DEFAULT_NOTE_TYPES:Array<String> = [
		'',
		'Alt Animation',
		'Hey!',
		'Hurt Note',
		'GF Sing',
		'No Animation'
	];
	public static final defaultNoteTypes:Array<String> = DEFAULT_NOTE_TYPES;

	public static final DEFAULT_CAST:CastNote = {
		strumTime: 0,
		noteData: 0,
		density: 1,
		noteType: "",
		holdLength: 0,
		doOppStuff: false
	};

	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var strumTime:Float = 0;
	public var noteData:Int = 0;
	public var density:Float = 1;
	public var strum:StrumNote = null;

	public var mustPress:Bool = false;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;

	public var wasGoodHit:Bool = false;
	public var missed:Bool = false;

	public var ignoreNote:Bool = false;
	public var hitByOpponent:Bool = false;
	public var noteWasHit:Bool = false;

	public var prevNote:Note;
	public var nextNote:Note;
	public var spawned:Bool = false;

	public var tail:Array<Note> = [];
	public var parent:Note;
	
	public var blockHit:Bool = false;

	public var sustainLength:Float = 0;
	public var holdEndTime:Float = 0;
	public var sustainScale:Float = 1.0;
	public var isSustainNote:Bool = false;
	public var isSustainEnds:Bool = false;
	public var noteType(default, set):String = null;

	public var doOppStuff:Bool = false;

	public var eventName:String = '';
	public var eventLength:Int = 0;
	public var eventVal1:String = '';
	public var eventVal2:String = '';

	public var rgbShader:RGBShaderReference;
	public var colorSwap:Dynamic = {hue: 0.0, saturation: 0.0, brightness: 0.0};
	public var multSpeed(default, set):Float = 1;
	public var offsetAngle:Float = 0;
	public var copyScale:Bool = true;
	public static var globalRgbShaders:Array<RGBPalette> = [];
	public var inEditor:Bool = false;

	function set_multSpeed(value:Float):Float
	{
		if (value != multSpeed && multSpeed > 0 && value > 0 && !Math.isNaN(value))
		{
			try resizeByRatio(value / multSpeed) catch (e:Dynamic) {}
		}
		multSpeed = value;
		return value;
	}

	public var animSuffix:String = '';
	public var gfNote:Bool = false;
	public var earlyHitMult:Float = 1;
	public var lateHitMult:Float = 1;
	public var lowPriority:Bool = false;

	public static var isBotplay:Bool = false;

	public static final SUSTAIN_SIZE:Int = 44;
	public static final DEFAULT_NOTE_SKIN:String = 'noteSkins/NOTE_assets';
	public static final defaultNoteSkin:String = DEFAULT_NOTE_SKIN;

	var _lastSustainSpeed:Float = -1;
	var _lastSustainCrochet:Float = -1;
	var _lastSustainPixelZoom:Float = -1;
	var _lastSustainScale:Float = 1.0;

	public static var frameSafeZoneThreshold:Float = 0;
	public static var swagWidth:Float = 160 * 0.7;
	public static var originalWidth:Float = swagWidth;
	public static var originalHeight:Float = swagWidth;
	public static var colArray:Array<String> = ['purple', 'blue', 'green', 'red'];
	public static var chartArrowSkin:String = null;
	public static var pixelWidth:Vector<Int> = new Vector(2, 0);
	public static var pixelHeight:Vector<Int> = new Vector(2, 0);

	public var correctionOffset:Float = 55;

	public var noteSplashData:NoteSplashData = {
		disabled: false,
		texture: null,
		antialiasing: !PlayState.isPixelStage,
		useGlobalShader: false,
		useRGBShader: PlayState.SONG != null && !PlayState.SONG.disableNoteRGB && ClientPrefs.data.noteShaders,
		r: -1,
		g: -1,
		b: -1,
		a: ClientPrefs.data.splashAlpha
	};
	public var noteHoldSplash:SustainSplash;

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var multAlpha:Float = 1;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var copyAngle:Bool = true;
	public var copyAlpha:Bool = true;

	public var hitHealth:Float = 0.02;
	public var missHealth:Float = 0.1;
	public var rating:String = 'unknown';
	public var ratingMod:Float = 0;
	public var ratingDisabled:Bool = false;

	public var texture(default, set):String = null;

	public var noAnimation:Bool = false;
	public var noMissAnimation:Bool = false;
	public var hitCausesMiss:Bool = false;
	public var distance:Float = 2000;

	public var hitsoundDisabled:Bool = false;
	public var hitsoundChartEditor:Bool = true;
	public var hitsoundForce:Bool = false;
	public var hitsoundVolume(get, default):Float = 1.0;
	function get_hitsoundVolume():Float {
		if(ClientPrefs.data.hitsoundVolume > 0)
			return ClientPrefs.data.hitsoundVolume;
		return hitsoundForce ? 1.0 : 0.0;
	}
	public var hitsound:String = 'hitsound';

	inline public function resizeByRatio(ratio:Float)
	{
		if(isSustainNote && animation != null && animation.curAnim != null && !animation.curAnim.name.endsWith('end'))
		{
			scale.y *= ratio;
			updateHitbox();
		}
	}

	static var noteFramesCollection:FlxFramesCollection;
	static var noteFramesAnimation:FlxAnimationController;
	
	private function set_texture(value:String):String {
		if (value == null || value.length == 0) {
			value = DEFAULT_NOTE_SKIN + getNoteSkinPostfix();
		}
		if(texture != value) {
			if (!Paths.noteSkinFramesMap.exists(value)) inline Paths.initNote(value);

			noteFramesCollection = Paths.noteSkinFramesMap.get(value);
			noteFramesAnimation = Paths.noteSkinAnimsMap.get(value);
			if (noteFramesCollection == null || noteFramesAnimation == null) return value;
			if (frames != noteFramesCollection) frames = noteFramesCollection;
			if (animation != noteFramesAnimation) animation.copyFrom(noteFramesAnimation);
			
			antialiasing = ClientPrefs.data.antialiasing;
			if (originalWidth != width || originalHeight != height) {
				setGraphicSize(Std.int(width * 0.7));
				updateHitbox();
				originalWidth = width;
				originalHeight = height;
			}
		} else return value;
		texture = value;
		return value;
	}

	static var colArr:Array<FlxColor>;
	public function defaultRGB()
	{
		var laneArr = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
		colArr = (laneArr != null && noteData > -1 && noteData < laneArr.length) ? laneArr[noteData] : null;

		if (colArr != null && colArr.length > 2 && rgbShader != null)
		{
			rgbShader.r = colArr[0];
			rgbShader.g = colArr[1];
			rgbShader.b = colArr[2];
		}
		else if (rgbShader != null)
		{
			rgbShader.r = 0xFFFF0000;
			rgbShader.g = 0xFF00FF00;
			rgbShader.b = 0xFF0000FF;
		}
	}

	private function set_noteType(value:String):String {
		noteSplashData.texture = (PlayState.SONG != null && PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) ? PlayState.SONG.splashSkin : NoteSplash.defaultNoteSplash + NoteSplash.getSplashSkinPostfix();
		if (rgbShader != null && rgbShader.enabled) defaultRGB();

		if (noteData > -1) {
			if (value == 'Hurt Note') {
				ignoreNote = mustPress && isBotplay;

				if (rgbShader != null && rgbShader.enabled) {
					rgbShader.r = 0xFF101010;
					rgbShader.g = 0xFFFF0000;
					rgbShader.b = 0xFF990022;
				} else {
					try {
						reloadNote('HURTNOTE_assets');
					} catch (e) {alpha = 0.5; }
				}

				noteSplashData.r = 0xFFFF0000;
				noteSplashData.g = 0xFF101010;
				noteSplashData.texture = 'noteSplashes/noteSplashes-electric';

				lowPriority = true;
				missHealth = isSustainNote ? 0.25 : 0.1;
				hitCausesMiss = true;
				hitsound = 'cancelMenu';
				hitsoundChartEditor = false;
			}
			if (value == 'Alt Animation') animSuffix = '-alt';
			else if (value == 'No Animation') noAnimation = noMissAnimation = true;
			else if (value == 'GF Sing') gfNote = true;
			if (value != null && value.length > 1) NoteTypesConfig.applyNoteTypeData(this, value);
			if (hitsound != 'hitsound' && hitsoundVolume > 0) Paths.sound(hitsound);
			noteType = value;
		}
		return value;
	}

	public function new(?strumTime:Float = 0, ?noteData:Int = 0, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		super();
		antialiasing = ClientPrefs.data.antialiasing;

		if (prevNote == null)
			prevNote = this;
		this.prevNote = prevNote;
		if (prevNote != this) prevNote.nextNote = this;
		this.isSustainNote = sustainNote;
		this.inEditor = inEditor;
		this.noteData = noteData;

		y -= 2000;

		this.strumTime = strumTime;
		if (!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		try {
			rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			if (PlayState.SONG != null && PlayState.SONG.disableNoteRGB || !ClientPrefs.data.noteShaders) rgbShader.enabled = false;
		} catch (e) { rgbShader = null; }
	}

	public static function initializeGlobalRGBShader(noteData:Int)
	{
		if (noteData < 0) noteData = 0;
		while (globalRgbShaders.length <= noteData) globalRgbShaders.push(null);
		if(globalRgbShaders[noteData] == null)
		{
			var newRGB = new RGBPalette();
			globalRgbShaders[noteData] = newRGB;

			var laneArr2 = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel : ClientPrefs.data.arrowRGB;
			colArr = (laneArr2 != null && noteData < laneArr2.length) ? laneArr2[noteData] : null;
			
			if (colArr != null && colArr.length > 2)
			{
				newRGB.r = colArr[0];
				newRGB.g = colArr[1];
				newRGB.b = colArr[2];
			}
			else
			{
				newRGB.r = 0xFFFF0000;
				newRGB.g = 0xFF00FF00;
				newRGB.b = 0xFF0000FF;
			}
		}
		return globalRgbShaders[noteData];
	}

	var rSkin:String;
	var rAnimName:String;

	var rSkinPixel:String;
	var rLastScaleY:Float;
	var rSkinPostfix:String;
	var rCustomSkin:String;
	var rPath:String;

	var rGraphic:FlxGraphic;

	static var _lastValidChecked:String;
	public function reloadNote(texture:String = '', postfix:String = '') {
		if(texture == null) texture = '';
		if(postfix == null) postfix = '';

		rSkin = texture + postfix;
		if(texture.length < 1)
		{
			rSkin = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
			if(rSkin == null || rSkin.length < 1)
				rSkin = DEFAULT_NOTE_SKIN + postfix;
		}
		else if (rgbShader != null && ((PlayState.SONG != null && PlayState.SONG.disableNoteRGB) || !ClientPrefs.data.noteShaders)) rgbShader.enabled = false;

		rAnimName = null;
		if(animation.curAnim != null) {
			rAnimName = animation.curAnim.name;
		}

		rPath = PlayState.isPixelStage ? 'pixelUI/' : '';
		rSkinPixel = rPath + rSkin;
		rLastScaleY = scale.y;
		rSkinPostfix = getNoteSkinPostfix();
		rCustomSkin = rSkin + rSkinPostfix;

		if (rCustomSkin == _lastValidChecked || Paths.fileExists('images/' + rPath + rCustomSkin + '.png', IMAGE))
		{
			rSkin = rCustomSkin;
			_lastValidChecked = rCustomSkin;
		}
		else rSkinPostfix = '';

		if (PlayState.isPixelStage) {
			rGraphic = Paths.image(rSkinPixel + (isSustainNote ? 'ENDS' : '') + rSkinPostfix);
			loadGraphic(rGraphic, true, Math.floor(rGraphic.width / 4), Math.floor(rGraphic.height / (isSustainNote ? 2 : 5)));
			
			setGraphicSize(Std.int(width * PlayState.daPixelZoom));
			loadPixelNoteAnims();
			antialiasing = false;
			
			pixelWidth[isSustainNote ? 1:0] = frameWidth;
			pixelHeight[isSustainNote ? 1:0] = frameHeight;
		} else {
			frames = Paths.getSparrowAtlas(rSkin);
			loadNoteAnims();
			if(!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}

		if(isSustainNote) {
			scale.y = rLastScaleY;
		}
		updateHitbox();

		if(rAnimName != null)
			animation.play(rAnimName, true);
	}

	static var skin:String = '';
	public static function getNoteSkinPostfix()
	{
		skin = '';
		if(ClientPrefs.data.noteSkin != ClientPrefs.defaultData.noteSkin)
			skin = '-' + ClientPrefs.data.noteSkin.trim().toLowerCase().replace(' ', '_');
		return skin;
	}

	function loadNoteAnims() {
		if (colArray[noteData] == null)
			return;

		if (isSustainNote)
		{
			attemptToAddAnimationByPrefix('purpleholdend', 'pruple end hold', 24, true);
			animation.addByPrefix(colArray[noteData] + 'holdend', colArray[noteData] + ' hold end', 24, true);
			animation.addByPrefix(colArray[noteData] + 'hold', colArray[noteData] + ' hold piece', 24, true);
		}
		else animation.addByPrefix(colArray[noteData] + 'Scroll', colArray[noteData] + '0');

		setGraphicSize(Std.int(width * 0.7));
		updateHitbox();
	}

	function loadPixelNoteAnims() {
		if (colArray[noteData] == null)
			return;

		if(isSustainNote)
		{
			animation.add(colArray[noteData] + 'holdend', [noteData + 4], 24, true);
			animation.add(colArray[noteData] + 'hold', [noteData], 24, true);
		} else animation.add(colArray[noteData] + 'Scroll', [noteData + 4], 24, true);
	}

	function attemptToAddAnimationByPrefix(name:String, prefix:String, framerate:Float = 24, doLoop:Bool = true)
	{
		if (frames == null || frames.frames == null) return;
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, prefix);
		if(animFrames.length < 1) return;

		animation.addByPrefix(name, prefix, framerate, doLoop);
	}


	var songTime:Float = 0;
	var safeZone:Float = 0;

	public var counted:Bool = false;
	public var cachedIndex:Int = -1;

	override function update(elapsed:Float)
	{
		if (isBotplay) return;
		songTime = Conductor.songPosition;
		safeZone = Conductor.safeZoneOffset;
		if (!inEditor && (strumTime - songTime) > Note.frameSafeZoneThreshold) return;

		if (isSustainNote || (animation != null && animation.curAnim != null && animation.curAnim.numFrames > 1))
			super.update(elapsed);

		if (mustPress)
		{
			canBeHit = (strumTime > songTime - (safeZone * lateHitMult) &&
						strumTime < songTime + (safeZone * earlyHitMult));

			if (strumTime < songTime - safeZone && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (!wasGoodHit && strumTime <= songTime)
			{
				if(!isSustainNote || !ignoreNote)
					wasGoodHit = true;
			}
		}

		if (tooLate && !inEditor)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}

	override public function destroy()
	{
		super.destroy();
		_lastValidChecked = '';
	}
	
	var angleDir:Float;
	var angleRad:Float;

	var lastAngleDir:Float = Math.NaN;
	var cachedCos:Float = 1;
	var cachedSin:Float = 0;

	/** Visual-only skip flag: hit logic, sustains and botplay keep running. */
	public var skipDraw:Bool = false;
	/** Set when scripts override visual fields; such notes are never visually skipped. */
	public var visualModded:Bool = false;
	var baseOffsetX:Float = 0;
	var baseOffsetY:Float = 0;

	public function isVisuallyStandard():Bool
	{
		if (visualModded) return false;
		var strumAlpha:Float = strum != null ? strum.alpha : 1;
		if (Math.abs(alpha - multAlpha * strumAlpha) > 0.001) return false;
		if (PlayState.isPixelStage)
		{
			if (Math.abs(scale.x - PlayState.daPixelZoom) > 0.01) return false;
		}
		else
		{
			if (Math.abs(scale.x - 0.7) > 0.01) return false;
			if (!isSustainNote && Math.abs(scale.y - 0.7) > 0.01) return false;
		}
		if (Math.abs(offsetX - baseOffsetX) > 0.01 || Math.abs(offsetY - baseOffsetY) > 0.01) return false;
		return true;
	}

	public inline function drawToCamera(cam:FlxCamera):Void
	{
		if (skipDraw)
			return;
		if (graphic == null)
			return;

		// Notes bypass FlxSprite.draw(), where clipRect is normally baked into _frame
		// via checkClipRect(). Bake it here so sustain clipping actually takes effect.
		checkClipRect();

		if (dirty)
			calcFrame(useFramePixels);

		final fr = _frame;
		if (fr == null)
			return;

		if (fr.type == FlxFrameType.EMPTY)
			return;

		fr.prepareMatrix(_matrix, FlxFrameAngle.ANGLE_0, checkFlipX(), checkFlipY());
		_matrix.translate(-origin.x, -origin.y);
		_matrix.scale(scale.x, scale.y);

		if (angle != 0 && bakedRotationAngle <= 0)
		{
			updateTrig();
			_matrix.rotateWithTrig(_cosAngle, _sinAngle);
		}

		_point.set(x - cam.scroll.x * scrollFactor.x - offset.x + origin.x,
			y - cam.scroll.y * scrollFactor.y - offset.y + origin.y);

		_matrix.translate(_point.x, _point.y);

		if (isPixelPerfectRender(cam))
		{
			_matrix.tx = Math.floor(_matrix.tx);
			_matrix.ty = Math.floor(_matrix.ty);
		}

		cam.drawPixels(fr, framePixels, _matrix, colorTransform, blend, antialiasing, shader);
	}

	inline function getStrumVisualWidth():Float
	{
		if (PlayState.isPixelStage)
		{
			var pW:Float = (strum != null && strum.frameWidth > 0) ? strum.frameWidth : 17;
			return pW * PlayState.daPixelZoom;
		}
		return Note.swagWidth;
	}

	public function followStrumNote(songSpeed:Float = 1, distance:Float = 0)
	{
		if (isSustainNote)
		{
			flipY = strum.downScroll;

			if (songSpeed != this._lastSustainSpeed || Conductor.stepCrochet != this._lastSustainCrochet || sustainScale != this._lastSustainScale)
			{
				if (PlayState.isPixelStage)
				{
					var pH:Float = frameHeight > 0 ? frameHeight : 6;
					scale.set(
						PlayState.daPixelZoom,
						isSustainEnds ? PlayState.daPixelZoom : (Conductor.stepCrochet * 0.45 * songSpeed) / pH
					);
				}
				else
				{
					scale.set(0.7, isSustainEnds ? 0.7 : Conductor.stepCrochet * 0.0105 * songSpeed * sustainScale);
				}
				this._lastSustainSpeed = songSpeed;
				this._lastSustainCrochet = Conductor.stepCrochet;
				this._lastSustainScale = sustainScale;
				updateHitbox();
			}
			else if (PlayState.isPixelStage)
			{
				scale.x = PlayState.daPixelZoom;
			}

			if (PlayState.isPixelStage) this._lastSustainPixelZoom = PlayState.daPixelZoom;
		}

		// Sustains are tiled per-step pieces: each one must keep its own scroll
		// offset (distance comes from its own strumTime), otherwise every piece
		// piles up at the receptor and a long hold collapses into a one-step stub.
		this.distance = -distance * multSpeed;

		angleDir = strum.direction + (strum.downScroll ? 180 : 0);
		if (angleDir != lastAngleDir)
		{
			lastAngleDir = angleDir;
			angleRad = angleDir * Math.PI / 180;
			cachedCos = Math.cos(angleRad);
			cachedSin = Math.sin(angleRad);
		}
		if (copyAngle)
			angle = (isSustainNote ? strum.direction - 90 : strum.angle) + offsetAngle;

		if (copyAlpha)
			alpha = strum.alpha * multAlpha;


		if (copyX)
		{
			x = strum.x + cachedCos * this.distance;
			if (isSustainNote)
			{
				var refWidth:Float = getStrumVisualWidth();
				var curWidth:Float = frameWidth * Math.abs(scale.x);
				x += (refWidth - curWidth) * 0.5;
			}
			else
			{
				x += offsetX;
			}
		}

		if (copyY)
		{
			y = strum.y + offsetY + cachedSin * this.distance;
			if (isSustainNote)
			{
				if (strum.downScroll)
				{
					if (isSustainEnds)
					{
						y += 10.5 * (Conductor.stepCrochet / 400) * 1.5 * songSpeed + (46 * (songSpeed - 1));
						y -= 46 * (1 - (Conductor.stepCrochet / 600)) * songSpeed;
						if (PlayState.isPixelStage)
							y += 8 + (6 - originalHeight) * PlayState.daPixelZoom;
						else
							y -= 19;
					}
					y += (Note.swagWidth / 2) - (60.5 * (songSpeed - 1));
					var songBpm:Float = PlayState.SONG != null ? PlayState.SONG.bpm : 100;
					y += 27.5 * ((songBpm / 100) - 1) * (songSpeed - 1);
				}
				else
				{
					y += Note.swagWidth / 2;
				}
			}
		}
		if (copyScale && strum != null)
		{
			var changed:Bool = scale.x != strum.scale.x || (!isSustainNote && scale.y != strum.scale.y);
			if (changed)
			{
				scale.x = strum.scale.x;
				if (!isSustainNote) scale.y = strum.scale.y;
				updateHitbox();
			}
		}
	}

	var swagRect:FlxRect;
	public function clipToStrumNote()
	{
		if((mustPress || !ignoreNote) && (wasGoodHit || hitByOpponent || !canBeHit))
		{
			var center:Float = strum.y + offsetY + Note.swagWidth / 2;
			if (swagRect == null) {
				swagRect = new FlxRect(0, 0, frameWidth, frameHeight);
			} else {
				swagRect.set(0, 0, frameWidth, frameHeight);
			}

			if (strum.downScroll)
			{
				if (y - offset.y * scale.y + height >= center)
				{
					swagRect.height = (center - y) / scale.y;
					swagRect.y = frameHeight - swagRect.height;
				}
			}
			else
			{
				if (y + offset.y * scale.y <= center)
				{
					swagRect.y = (center - y) / scale.y;
					swagRect.height = frameHeight - swagRect.y;
				}
			}

if (swagRect.y > 0 || swagRect.height < frameHeight)
{
    @:bypassAccessor clipRect = null;
    clipRect = swagRect;
}
else
{
    @:bypassAccessor clipRect = null;
}

		}
	}

	override function kill() {
		active = visible = false;
		skipDraw = false;
		visualModded = false;
		clipRect = null;
		super.kill();
	}
	
	var initSkin:String = Note.DEFAULT_NOTE_SKIN + getNoteSkinPostfix();
	var playbackRate:Float;
	var correctWidth:Float;

	public function recycleNote(target:CastNote) {
		if (target == null)
			target = DEFAULT_CAST;
		wasGoodHit = hitByOpponent = tooLate = false;
		canBeHit = missed = flipY = false;
		skipDraw = false;
		visualModded = false;
		offset.set(0, 0);
		hitHealth = 0.02; missHealth = 0.1;
		lowPriority = hitCausesMiss = ratingDisabled = false;
		offsetX = offsetY = angle = offsetAngle = 0; @:bypassAccessor multSpeed = 1;
		prevNote = nextNote = null;
		spawned = false;
		copyX = copyY = copyAngle = copyAlpha = copyScale = true;
		earlyHitMult = lateHitMult = 1; hitsound = 'hitsound'; hitsoundForce = false;
		noteSplashData.disabled = false; noteSplashData.r = -1; noteSplashData.g = -1; noteSplashData.b = -1;
		noteSplashData.a = ClientPrefs.data.splashAlpha; extraData.clear();
		exists = true;

		isBotplay = PlayState.instance != null ? PlayState.instance.cpuControlled : false;

		strumTime = target.strumTime;
		if (!inEditor) strumTime += ClientPrefs.data.noteOffset;

		mustPress = toBool(target.noteData & (1<<8));
		isSustainNote = toBool(target.noteData & (1<<9));
		isSustainEnds = toBool(target.noteData & (1<<10));
		gfNote = toBool(target.noteData & (1<<11));
		animSuffix = toBool(target.noteData & (1<<12)) ? "-alt" : "";
		noAnimation = noMissAnimation = toBool(target.noteData & (1<<13));
		blockHit = toBool(target.noteData & (1<<14));
		ignoreNote = toBool(target.noteData & (1<<15));
		this._lastSustainSpeed = -1;
		this._lastSustainCrochet = -1;
		this._lastSustainScale = -1;
		noteData = target.noteData & 3;
		if (rgbShader != null)
		{
			rgbShader.reset(this, initializeGlobalRGBShader(noteData));
			rgbShader.enabled = !((PlayState.SONG != null && PlayState.SONG.disableNoteRGB) || !ClientPrefs.data.noteShaders);
		}
		density = target.density ?? 1;
		doOppStuff = target.doOppStuff ?? false;

		hitsoundDisabled = isSustainNote;

		if (!PlayState.isPixelStage) {
			if (!CoolUtil.notBlank(chartArrowSkin)) texture = chartArrowSkin = initSkin;
			else if (chartArrowSkin != texture) texture = chartArrowSkin;
		} else reloadNote(texture);

		try {
			if (target.noteType is String) noteType = target.noteType;
			else noteType = DEFAULT_NOTE_TYPES[Std.parseInt(target.noteType)];
		} catch (e:Dynamic) {}

		sustainLength = target.holdLength ?? 0;
		holdEndTime = 0;
		if (target.holdEndTime != null)
			holdEndTime = target.holdEndTime + (strumTime - target.strumTime);
		else if (sustainLength > 0)
			holdEndTime = strumTime + sustainLength;

		// Must reset BEFORE animation.play(): set_frame bakes the current clipRect
		// into the fresh _frame, so a stale clip from a previous life would survive
		// (shrinking the frame to EMPTY and hiding the note).
		clipRect = null;

		if (!isSustainNote){
			animation.play(colArray[noteData % colArray.length] + 'Scroll', true);
			offsetX = 0;
		}

		if (isSustainNote)
		{
			flipY = ClientPrefs.data.downScroll;
			alpha = multAlpha = 0.6;

			if (PlayState.isPixelStage) {
				offsetX = Note.swagWidth * 0.5;
				scale.set(PlayState.daPixelZoom, PlayState.daPixelZoom);
				animation.play(colArray[noteData % colArray.length] + (isSustainEnds ? 'holdend' : 'hold'));
				updateHitbox();
				offset.set(0, 0);
				origin.set(0, 0);
				offsetX -= width * 0.5;
				sustainScale = 1;
			} else {
				offset.set(0, 0);
				origin.set(0, 0);
				offsetX += Note.swagWidth * 0.5;
				animation.play(colArray[noteData % colArray.length] + (isSustainEnds ? 'holdend' : 'hold'));
				updateHitbox();
				offsetX -= width * 0.5;

				if (!isSustainEnds) sustainScale = Note.SUSTAIN_SIZE / frameHeight;
				else sustainScale = 1;
			}
		} else {
			alpha = multAlpha = sustainScale = 1;

			if (!PlayState.isPixelStage) 
			{
				scale.set(0.7, 0.7);
				width = originalWidth;
				height = originalHeight;

				centerOffsets(true);
				centerOrigin();
			} else scale.set(PlayState.daPixelZoom, PlayState.daPixelZoom);
		}

		if (sustainScale != 1 && !isSustainEnds)
			resizeByRatio(sustainScale);
		
		this._lastSustainSpeed = -1;
		this._lastSustainCrochet = -1;
		this._lastSustainScale = -1;
		this._lastSustainPixelZoom = -1;
		dirty = true;
		calcFrame();
		baseOffsetX = offsetX;
		baseOffsetY = offsetY;
		x += offsetX;
		return this;
	}

	public function toCastNote():CastNote {
		var lmfao:Int = 
			this.noteData & 255 |
			toInt(mustPress) << 8 |
			toInt(isSustainNote) << 9 |
			toInt(isSustainEnds) << 10 |
			toInt(gfNote) << 11 |
			toInt(animSuffix != "")	<< 12 |
			toInt(noAnimation) << 13 |
			toInt(blockHit) << 14 |
			toInt(ignoreNote) << 15;
		
		var converted:CastNote = {
			strumTime: this.strumTime,
			noteData: lmfao,
			density: 1,
			noteType: this.noteType,
			holdLength: this.sustainLength,
			holdEndTime: this.holdEndTime,
			doOppStuff: this.doOppStuff
		};

		return converted;
	}
}
