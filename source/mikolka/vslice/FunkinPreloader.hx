package mikolka.vslice;

import hrk.Eseq;
import mikolka.funkin.custom.NativeFileSystem;
import mikolka.vslice.freeplay.DifficultyStars;
#if sys import mikolka.vslice.components.crash.Logger; #end
import mikolka.funkin.utils.MathUtil;
import openfl.Assets;
import openfl.utils.Promise;
import lime.app.Future;
import openfl.events.MouseEvent;
import flash.display.Bitmap;
import flash.display.BitmapData;
import flash.Lib;
import flixel.system.FlxBasePreloader;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;
import shaders.VFDOverlay;
#if !LEGACY_PSYCH
import backend.Paths;
#end

using StringTools;

@:bitmap("art/banner.png")
class LogoImage extends BitmapData
{
}

#if TOUCH_HERE_TO_PLAY
@:bitmap('art/touchHereToPlay.png')
class TouchHereToPlayImage extends BitmapData
{
}
#end

/**
 * This preloader displays a logo while the game downloads assets.
 */
class FunkinPreloader extends FlxBasePreloader
{
	static final BASE_WIDTH:Float = 1280;
	static final BAR_PADDING:Float = 20;
	static final BAR_HEIGHT:Int = 12;
	static final LOGO_FADE_TIME:Float = 2.5;

	var ratio:Float = 0;
	var currentState:FunkinPreloaderState = FunkinPreloaderState.NotStarted;

	private var downloadingAssetsPercent:Float = -1;
	private var downloadingAssetsComplete:Bool = false;

	private var preloadingPlayAssetsPercent:Float = -1;
	private var preloadingPlayAssetsStartTime:Float = -1;
	private var preloadingPlayAssetsComplete:Bool = false;

	private var cachingGraphicsPercent:Float = -1;
	private var cachingGraphicsStartTime:Float = -1;
	private var cachingGraphicsComplete:Bool = false;

	private var cachingAudioPercent:Float = -1;
	private var cachingAudioStartTime:Float = -1;
	private var cachingAudioComplete:Bool = false;

	private var cachingDataPercent:Float = -1;
	private var cachingDataStartTime:Float = -1;
	private var cachingDataComplete:Bool = false;

	private var parsingSpritesheetsPercent:Float = -1;
	private var parsingSpritesheetsStartTime:Float = -1;
	private var parsingSpritesheetsComplete:Bool = false;

	private var parsingStagesPercent:Float = -1;
	private var parsingStagesStartTime:Float = -1;
	private var parsingStagesComplete:Bool = false;

	private var parsingCharactersPercent:Float = -1;
	private var parsingCharactersStartTime:Float = -1;
	private var parsingCharactersComplete:Bool = false;

	private var parsingSongsPercent:Float = -1;
	private var parsingSongsStartTime:Float = -1;
	private var parsingSongsComplete:Bool = false;

	private var initializingScriptsPercent:Float = -1;
	private var cachingCoreAssetsPercent:Float = -1;

	private var completeTime:Float = -1;

	// Graphics
	var logo:Bitmap;
	#if TOUCH_HERE_TO_PLAY
	var touchHereToPlay:Bitmap;
	var touchHereSprite:Sprite;
	#end
	var progressBarPieces:Array<Sprite>;
	var progressBar:Bitmap;
	var progressLeftText:TextField;
	var progressRightText:TextField;

	var dspText:TextField;
	var fnfText:TextField;
	var enhancedText:TextField;
	var stereoText:TextField;

	#if !html5
	var vfdShader:VFDOverlay;
	var vfdBitmap:Bitmap;
	#end
	var box:Sprite;
	var progressLines:Sprite;

	public function new()
	{
		super(0.0, ["psych-slice.github.io", FlxBasePreloader.LOCAL]);
		trace('Initializing custom preloader...');
		this.siteLockTitleText = "You Loser!";
	}

	override function create():Void
	{
		super.create();

		Lib.current.stage.color = 0xFF000000;
		Lib.current.stage.frameRate = 30;

		this._width = Lib.current.stage.stageWidth;
		this._height = Lib.current.stage.stageHeight;

		Main.loadGameEarly();

		ratio = this._width / BASE_WIDTH / 2.0;

		logo = createBitmap(LogoImage, function(bmp:Bitmap)
		{
			bmp.scaleX = bmp.scaleY = ratio;
			bmp.x = (this._width - bmp.width) / 2;
			bmp.y = (this._height - bmp.height) / 2;
		});

		var amountOfPieces:Int = 16;
		progressBarPieces = [];
		var maxBarWidth = this._width - BAR_PADDING * 2;
		var pieceWidth = maxBarWidth / amountOfPieces;
		var pieceGap:Int = 8;

		progressLines = new openfl.display.Sprite();
		progressLines.graphics.lineStyle(2, 0xFFA4FF11);
		progressLines.graphics.drawRect(-2, this._height - BAR_PADDING - BAR_HEIGHT - 208, this._width + 4, 30);
		addChild(progressLines);

		for (i in 0...amountOfPieces)
		{
			var piece = new Sprite();
			piece.graphics.beginFill(0xFFA4FF11);
			piece.graphics.drawRoundRect(0, 0, pieceWidth - pieceGap, BAR_HEIGHT, 4, 4);
			piece.graphics.endFill();

			piece.x = i * (piece.width + pieceGap);
			piece.y = this._height - BAR_PADDING - BAR_HEIGHT - 200;
			addChild(piece);
			progressBarPieces.push(piece);
		}

		progressLeftText = new TextField();
		dspText = new TextField();
		fnfText = new TextField();
		enhancedText = new TextField();
		stereoText = new TextField();

		var progressLeftTextFormat = new TextFormat("DS-Digital", 32, 0xFFA4FF11, true);
		progressLeftTextFormat.align = TextFormatAlign.LEFT;
		progressLeftText.defaultTextFormat = progressLeftTextFormat;

		progressLeftText.selectable = false;
		progressLeftText.width = this._width - BAR_PADDING * 2;
		progressLeftText.text = backend.Language.getPhrase('downloading_assets', 'Downloading assets...');
		progressLeftText.x = BAR_PADDING;
		progressLeftText.y = this._height - BAR_PADDING - BAR_HEIGHT - 290;
		addChild(progressLeftText);

		progressRightText = new TextField();

		var progressRightTextFormat = new TextFormat("DS-Digital", 16, 0xFFA4FF11, true);
		progressRightTextFormat.align = TextFormatAlign.RIGHT;
		progressRightText.defaultTextFormat = progressRightTextFormat;

		progressRightText.selectable = false;
		progressRightText.width = this._width - BAR_PADDING * 2;
		progressRightText.text = '0%';
		progressRightText.x = BAR_PADDING;
		progressRightText.y = this._height - BAR_PADDING - BAR_HEIGHT - 16 - 4;
		addChild(progressRightText);

		box = new Sprite();
		box.graphics.beginFill(0xFFA4FF11, 1);
		box.graphics.drawRoundRect(0, 0, 64, 20, 5, 5);
		box.graphics.drawRoundRect(70, 0, 58, 20, 5, 5);
		box.graphics.endFill();
		box.graphics.beginFill(0xFFA4FF11, 0.1);
		box.graphics.drawRoundRect(0, 0, 128, 20, 5, 5);
		box.graphics.endFill();
		box.x = this._width - BAR_PADDING - BAR_HEIGHT - 432;
		box.y = this._height - BAR_PADDING - BAR_HEIGHT - 244;
		addChild(box);

		dspText.selectable = false;
		dspText.textColor = 0x000000;
		dspText.width = this._width;
		dspText.height = 30;
		dspText.text = 'DSP';
		dspText.x = 10;
		dspText.y = -7;
		box.addChild(dspText);

		fnfText.selectable = false;
		fnfText.textColor = 0x000000;
		fnfText.width = this._width;
		fnfText.height = 30;
		fnfText.x = 78;
		fnfText.y = -7;
		fnfText.text = 'FNF';
		box.addChild(fnfText);

		enhancedText.selectable = false;
		enhancedText.textColor = 0xFFA4FF11;
		enhancedText.width = this._width;
		enhancedText.height = 100;
		enhancedText.text = 'ENHANCED';
		enhancedText.x = -100;
		enhancedText.y = 0;
		box.addChild(enhancedText);

		stereoText.selectable = false;
		stereoText.textColor = 0xFFA4FF11;
		stereoText.width = this._width;
		stereoText.height = 100;
		stereoText.text = 'STEREO';
		stereoText.x = 0;
		stereoText.y = -40;
		box.addChild(stereoText);

		// Avoid full-screen BitmapData + custom shader allocation on HTML5 to save WebGL RAM
		#if !html5
		vfdBitmap = new Bitmap(new BitmapData(this._width, this._height, true, 0xFFFFFFFF));
		addChild(vfdBitmap);

		vfdShader = new VFDOverlay();
		vfdBitmap.shader = vfdShader;
		#end

		#if TOUCH_HERE_TO_PLAY
		touchHereToPlay = createBitmap(TouchHereToPlayImage, function(bmp:Bitmap)
		{
			bmp.scaleX = bmp.scaleY = ratio;
			bmp.x = (this._width - bmp.width) / 2;
			bmp.y = (this._height - bmp.height) / 2;
		});
		touchHereToPlay.alpha = 0.0;

		touchHereSprite = new Sprite();
		touchHereSprite.buttonMode = false;
		touchHereSprite.addChild(touchHereToPlay);
		addChild(touchHereSprite);
		#end
	}

	var lastElapsed:Float = 0.0;

	override function update(percent:Float):Void
	{
		var elapsed:Float = (Date.now().getTime() - this._startTime) / 1000.0;

		#if !html5
		if (vfdShader != null) vfdShader.update(elapsed * 100);
		#end

		downloadingAssetsPercent = percent;
		var loadPercent:Float = updateState(percent, elapsed);
		updateGraphics(loadPercent, elapsed);

		lastElapsed = elapsed;
	}

	function updateState(percent:Float, elapsed:Float):Float
	{
		switch (currentState)
		{
			case FunkinPreloaderState.NotStarted:
				if (downloadingAssetsPercent > 0.0)
					currentState = FunkinPreloaderState.DownloadingAssets;

				return percent;

			case FunkinPreloaderState.DownloadingAssets:
				if (downloadingAssetsPercent >= 1.0 || (elapsed > 0.0 && downloadingAssetsComplete))
					currentState = FunkinPreloaderState.PreloadingPlayAssets;

				return percent;

			case FunkinPreloaderState.PreloadingPlayAssets:
				if (preloadingPlayAssetsPercent < 0.0)
				{
					preloadingPlayAssetsStartTime = elapsed;
					preloadingPlayAssetsPercent = 0.0;

					NativeFileSystem.openFlAssets = Assets.list();

					preloadingPlayAssetsPercent = 1.0;
					preloadingPlayAssetsComplete = true;
					return 0.0;
				}
				{
					if (preloadingPlayAssetsComplete)
						currentState = FunkinPreloaderState.InitializingScripts;
				}

				return preloadingPlayAssetsPercent;

			case FunkinPreloaderState.InitializingScripts:
				if (initializingScriptsPercent < 0.0)
				{
					initializingScriptsPercent = 0.0;
					initializingScriptsPercent = 1.0;
					currentState = FunkinPreloaderState.CachingGraphics;
					return 0.0;
				}

				return initializingScriptsPercent;

			case CachingGraphics:
				if (cachingGraphicsPercent < 0)
				{
					cachingGraphicsPercent = 0.0;
					cachingGraphicsStartTime = elapsed;
					#if (!LEGACY_PSYCH && !html5)
					var assetsToCache:Array<String> = [
						#if TOUCH_CONTROLS_ALLOWED
						'mobile/images/touchpad/bg.png', 'mobile/images/touchpad/A.png', 'mobile/images/touchpad/B.png', 'mobile/images/touchpad/BACK.png',
						'mobile/images/touchpad/PAUSE.png', 'mobile/images/touchpad/X.png', 'mobile/images/touchpad/Y.png', 'mobile/images/touchpad/UP.png',
						'mobile/images/touchpad/DOWN.png', 'mobile/images/touchpad/LEFT.png', 'mobile/images/touchpad/RIGHT.png',
						#end
						"images/fonts/capsule-text.png",
						"images/fonts/freeplay-clear.png",
						"images/charSelect/lockedChill/spritemap1.png",
						"images/freeplay/albumRoll/volume4.png"
					];

					var promise = new Promise<Any>();
					new Future(() ->
					{
						for (index => item in assetsToCache)
						{
							try
							{
								if (Paths.cacheBitmap(item) != null)
								{
									#if debug trace("Cached: " + item); #end
									Paths.excludeAsset(item);
								}
								else
								{
									trace("Failed to cache: " + item);
								}
							}
							catch (x:Exception)
								trace("Exception when caching: " + x.message);
							promise.progress(index + 1, assetsToCache.length);
						}
						promise.complete(null);
					}, #if mac false #else true #end);

					promise.future.onProgress((loaded:Int, total:Int) ->
					{
						cachingGraphicsPercent = loaded / total;
					});
					promise.future.onComplete((_result) ->
					{
						cachingGraphicsComplete = true;
						trace('Completed caching graphics.');
					});
					#else
					// Skip eager BitmapData GPU upload on HTML5 to prevent massive RAM usage at boot
					cachingGraphicsComplete = true;
					cachingGraphicsPercent = 1.0;
					#end

					return 0.0;
				}
				else
				{
					if (cachingGraphicsComplete)
					{
						currentState = FunkinPreloaderState.CachingAudio;
						return 0.0;
					}
					{
						return cachingGraphicsPercent;
					}
				}

			case CachingAudio:
				if (cachingAudioPercent < 0)
				{
					cachingAudioPercent = 0.0;
					cachingAudioStartTime = elapsed;
					cachingAudioPercent = 1.0;
					cachingAudioComplete = true;
					return 0.0;
				}
				{
					if (cachingAudioComplete)
					{
						currentState = FunkinPreloaderState.CachingData;
						return 0.0;
					}
					{
						return cachingAudioPercent;
					}
				}

			case CachingData:
				if (cachingDataPercent < 0)
				{
					cachingDataPercent = 0.0;
					cachingDataStartTime = elapsed;
					#if (!LEGACY_PSYCH && !html5)
					var assetsToCache:Array<String> = [
						"freeplay/freeplayStars",
						"freeplay/albumRoll/freeplayAlbum",
						"freeplay/sortedLetters",
						"charSelect/charSelectStage"
					];

					trace("Load misc");
					var promise = new Promise<Any>();
					new Future(() ->
					{
						for (index => item in assetsToCache)
						{
							try
							{
								var text = NativeFileSystem.getContent('assets/shared/images/${item}/Animation.json');
								var jsonBlob = haxe.Json.parse(text);
								if (jsonBlob != null)
								{
									#if debug trace("Cached JSON: " + item); #end
									mikolka.funkin.FlxAtlasSprite.ANIMATION_OBJECTS.set(item, jsonBlob);
								}
								else
									trace("JSON is null: " + item);
							}
							catch (x:Exception)
								trace("Exception when caching Anim JSON: " + x.message);
							promise.progress(index + 1, assetsToCache.length);
						}
						promise.complete(null);
					}, true);

					promise.future.onProgress((loaded:Int, total:Int) ->
					{
						cachingDataPercent = loaded / total;
					});
					promise.future.onComplete((_result) ->
					{
						cachingDataComplete = true;
						trace('Completed caching JSONs.');
					});
					#else
					// Load heavy FlxAtlasSprite JSONs lazily when entering Freeplay/CharSelect on HTML5
					cachingDataComplete = true;
					cachingDataPercent = 1.0;
					#end
					return 0.0;
				}
				else
				{
					if (cachingDataComplete)
					{
						currentState = FunkinPreloaderState.ParsingSpritesheets;
						return 0.0;
					}
				}

				return cachingDataPercent;

			case ParsingSpritesheets:
				if (parsingSpritesheetsPercent < 0)
				{
					parsingSpritesheetsPercent = 0.0;
					parsingSpritesheetsStartTime = elapsed;
					parsingSpritesheetsPercent = 1.0;
					parsingSpritesheetsComplete = true;
					return 0.0;
				}
				{
					if (parsingSpritesheetsComplete)
					{
						currentState = FunkinPreloaderState.ParsingStages;
						return 0.0;
					}
				}

				return parsingSpritesheetsPercent;

			case ParsingStages:
				if (parsingStagesPercent < 0)
				{
					parsingStagesPercent = 0.0;
					parsingStagesStartTime = elapsed;
					parsingStagesPercent = 1.0;
					parsingStagesComplete = true;
					return 0.0;
				}
				{
					if (parsingStagesComplete)
					{
						currentState = FunkinPreloaderState.ParsingCharacters;
						return 0.0;
					}
				}

				return parsingStagesPercent;

			case ParsingCharacters:
				if (parsingCharactersPercent < 0)
				{
					parsingCharactersPercent = 0.0;
					parsingCharactersStartTime = elapsed;
					parsingCharactersPercent = 1.0;
					parsingCharactersComplete = true;
					return 0.0;
				}
				{
					if (parsingStagesComplete)
					{
						currentState = FunkinPreloaderState.ParsingSongs;
						return 0.0;
					}
				}

				return parsingCharactersPercent;

			case ParsingSongs:
				if (parsingSongsPercent < 0)
				{
					parsingSongsPercent = 0.0;
					parsingSongsStartTime = elapsed;
					parsingSongsPercent = 1.0;
					parsingSongsComplete = true;
					return 0.0;
				}
				{
					if (parsingSongsComplete)
					{
						currentState = FunkinPreloaderState.Complete;
						return 0.0;
					}
					{
						return parsingSongsPercent;
					}
				}
			case FunkinPreloaderState.Complete:
				if (completeTime < 0)
				{
					completeTime = elapsed;
				}

				return 1.0;
			#if TOUCH_HERE_TO_PLAY
			case FunkinPreloaderState.TouchHereToPlay:
				if (completeTime < 0)
				{
					completeTime = elapsed;
				}

				if (touchHereToPlay.alpha < 1.0)
				{
					touchHereSprite.buttonMode = true;
					touchHereToPlay.alpha = 1.0;
					#if !html5
					if (vfdBitmap != null && vfdBitmap.parent != null)
						removeChild(vfdBitmap);
					#end

					addEventListener(MouseEvent.CLICK, onTouchHereToPlay);
					touchHereSprite.addEventListener(MouseEvent.MOUSE_OVER, overTouchHereToPlay);
					touchHereSprite.addEventListener(MouseEvent.MOUSE_DOWN, mouseDownTouchHereToPlay);
					touchHereSprite.addEventListener(MouseEvent.MOUSE_OUT, outTouchHereToPlay);
				}

				return 1.0;
			#end

			default:
		}

		return 0.0;
	}

	#if TOUCH_HERE_TO_PLAY
	function overTouchHereToPlay(e:MouseEvent):Void
	{
		touchHereToPlay.scaleX = touchHereToPlay.scaleY = ratio * 1.1;
		touchHereToPlay.x = (this._width - touchHereToPlay.width) / 2;
		touchHereToPlay.y = (this._height - touchHereToPlay.height) / 2;
	}

	function outTouchHereToPlay(e:MouseEvent):Void
	{
		touchHereToPlay.scaleX = touchHereToPlay.scaleY = ratio * 1;
		touchHereToPlay.x = (this._width - touchHereToPlay.width) / 2;
		touchHereToPlay.y = (this._height - touchHereToPlay.height) / 2;
	}

	function mouseDownTouchHereToPlay(e:MouseEvent):Void
	{
		touchHereToPlay.y += 10;
	}

	function onTouchHereToPlay(e:MouseEvent):Void
	{
		touchHereToPlay.x = (this._width - touchHereToPlay.width) / 2;
		touchHereToPlay.y = (this._height - touchHereToPlay.height) / 2;

		removeEventListener(MouseEvent.CLICK, onTouchHereToPlay);
		touchHereSprite.removeEventListener(MouseEvent.MOUSE_OVER, overTouchHereToPlay);
		touchHereSprite.removeEventListener(MouseEvent.MOUSE_OUT, outTouchHereToPlay);
		touchHereSprite.removeEventListener(MouseEvent.MOUSE_DOWN, mouseDownTouchHereToPlay);

		immediatelyStartGame();
	}
	#end

	static var currentSteps:Int = -1;
	static var previousSteps:Int = 0;
	static final TOTAL_STEPS:Int = 11;
	static final ELLIPSIS_TIME:Float = 0.5;

	function updateGraphics(percent:Float, elapsed:Float):Void
	{
		var ellipsisCount:Int = Std.int(elapsed / ELLIPSIS_TIME) % 3 + 1;
		var ellipsis:String = '';
		for (i in 0...ellipsisCount)
			ellipsis += '.';

		var newPercent = (previousSteps + percent) / (TOTAL_STEPS + 1);
		var percentage = CoolUtil.floatToStringPrecision(newPercent * 100.0, 1);
		var loadTime:Float = CoolUtil.floorDecimal(elapsed, 3);
		previousSteps = currentSteps;

		switch (currentState)
		{
			default:
				currentSteps = 0;
				updateProgressLeftText('Loading 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.DownloadingAssets:
				currentSteps = 1;
				updateProgressLeftText('Downloading assets 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.PreloadingPlayAssets:
				currentSteps = 2;
				updateProgressLeftText('Preloading assets 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.InitializingScripts:
				currentSteps = 3;
				updateProgressLeftText('Initializing scripts 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.CachingGraphics:
				currentSteps = 4;
				updateProgressLeftText('Caching graphics 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.CachingAudio:
				currentSteps = 5;
				updateProgressLeftText('Caching audio 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.CachingData:
				currentSteps = 6;
				updateProgressLeftText('Caching data 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.ParsingSpritesheets:
				currentSteps = 7;
				updateProgressLeftText('Parsing spritesheets 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.ParsingStages:
				currentSteps = 8;
				updateProgressLeftText('Parsing stages 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.ParsingCharacters:
				currentSteps = 9;
				updateProgressLeftText('Parsing characters 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.ParsingSongs:
				currentSteps = 10;
				updateProgressLeftText('Parsing songs 
$currentSteps/$TOTAL_STEPS $ellipsis');
			case FunkinPreloaderState.Complete:
				currentSteps = TOTAL_STEPS;
				updateProgressLeftText('Finishing up 
$currentSteps/$TOTAL_STEPS $ellipsis');
			#if TOUCH_HERE_TO_PLAY
			case FunkinPreloaderState.TouchHereToPlay:
				updateProgressLeftText(null);
			#end
		}

		if (previousSteps != currentSteps)
			Eseq.p('Preloader state ($currentSteps/$TOTAL_STEPS) $currentState ($percentage%, ${loadTime}s)
');

		progressRightText.text = '$percentage%';

		if (completeTime > 0.0)
		{
			var elapsedFinished:Float = renderLogoFadeOut(elapsed);
			if (elapsedFinished > LOGO_FADE_TIME)
			{
				#if TOUCH_HERE_TO_PLAY
				currentState = FunkinPreloaderState.TouchHereToPlay;
				#else
				immediatelyStartGame();
				#end
			}
		}
		else
		{
			renderLogoFadeIn(elapsed);

			var piecesToRender:Int = Std.int(newPercent * progressBarPieces.length);

			for (i => piece in progressBarPieces)
			{
				piece.alpha = i <= piecesToRender ? 0.9 : 0.1;
			}
		}

		super.update(percent);
	}

	function updateProgressLeftText(text:Null<String>):Void
	{
		if (progressLeftText != null)
		{
			if (text == null)
			{
				progressLeftText.alpha = 0.0;
			}
			else if (progressLeftText.text != text)
			{
				var progressLeftTextFormat = new TextFormat("DS-Digital", 32, 0xFFA4FF11, true);
				progressLeftTextFormat.align = TextFormatAlign.LEFT;
				progressLeftText.defaultTextFormat = progressLeftTextFormat;
				progressLeftText.text = text;

				dspText.defaultTextFormat = new TextFormat("Quantico", 20, 0x000000, false);
				dspText.text = 'DSP';
				dspText.textColor = 0x000000;

				fnfText.defaultTextFormat = new TextFormat("Quantico", 20, 0x000000, false);
				fnfText.text = 'FNF';
				fnfText.textColor = 0x000000;

				enhancedText.defaultTextFormat = new TextFormat("Inconsolata Black", 16, 0xFFA4FF11, false);
				enhancedText.text = 'ENHANCED';
				enhancedText.textColor = 0xFFA4FF11;

				stereoText.defaultTextFormat = new TextFormat("Inconsolata Bold", 36, 0xFFA4FF11, false);
				stereoText.text = 'NATURAL STEREO';
			}
		}
	}

	function immediatelyStartGame():Void
	{
		_loaded = true;
	}

	function renderLogoFadeOut(elapsed:Float):Float
	{
		var elapsedFinished = elapsed - completeTime;

		logo.alpha = 1.0 - MathUtil.easeInOutCirc(elapsedFinished / LOGO_FADE_TIME);
		logo.scaleX = (1.0 - MathUtil.easeInBack(elapsedFinished / LOGO_FADE_TIME)) * ratio;
		logo.scaleY = (1.0 - MathUtil.easeInBack(elapsedFinished / LOGO_FADE_TIME)) * ratio;
		logo.x = (this._width - logo.width) / 2;
		logo.y = (this._height - logo.height) / 2;

		progressLeftText.alpha = logo.alpha;
		progressRightText.alpha = logo.alpha;
		box.alpha = logo.alpha;
		dspText.alpha = logo.alpha;
		fnfText.alpha = logo.alpha;
		enhancedText.alpha = logo.alpha;
		stereoText.alpha = logo.alpha;
		progressLines.alpha = logo.alpha;

		for (piece in progressBarPieces)
			piece.alpha = logo.alpha;

		return elapsedFinished;
	}

	function renderLogoFadeIn(elapsed:Float):Void
	{
		logo.alpha = MathUtil.easeInOutCirc(elapsed / LOGO_FADE_TIME);
		logo.scaleX = MathUtil.easeOutBack(elapsed / LOGO_FADE_TIME) * ratio;
		logo.scaleY = MathUtil.easeOutBack(elapsed / LOGO_FADE_TIME) * ratio;
		logo.x = (this._width - logo.width) / 2;
		logo.y = (this._height - logo.height) / 2;
	}

	#if html5
	override function createSiteLockFailureScreen():Void
	{
	}

	override function adjustSiteLockTextFields(titleText:TextField, bodyText:TextField, hyperlinkText:TextField):Void
	{
		var titleFormat = titleText.defaultTextFormat;
		titleFormat.align = TextFormatAlign.CENTER;
		titleFormat.color = 0xCCCCCC;
		titleText.setTextFormat(titleFormat);

		var bodyFormat = bodyText.defaultTextFormat;
		bodyFormat.align = TextFormatAlign.CENTER;
		bodyFormat.color = 0xCCCCCC;
		bodyText.setTextFormat(bodyFormat);

		var hyperlinkFormat = hyperlinkText.defaultTextFormat;
		hyperlinkFormat.align = TextFormatAlign.CENTER;
		hyperlinkFormat.color = 0xEEB211;
		hyperlinkText.setTextFormat(hyperlinkFormat);
	}
	#end

	override function destroy():Void
	{
		if (logo != null)
		{
			if (logo.parent != null)
				removeChild(logo);
			if (logo.bitmapData != null)
				logo.bitmapData.dispose();
			logo = null;
		}

		#if !html5
		if (vfdBitmap != null)
		{
			if (vfdBitmap.parent != null)
				removeChild(vfdBitmap);
			if (vfdBitmap.bitmapData != null)
				vfdBitmap.bitmapData.dispose();
			vfdBitmap = null;
		}
		vfdShader = null;
		#end

		if (progressBarPieces != null)
		{
			for (piece in progressBarPieces)
			{
				if (piece != null && piece.parent != null)
					removeChild(piece);
			}
			progressBarPieces = null;
		}

		super.destroy();
	}

	override function onLoaded():Void
	{
		super.onLoaded();
		_loaded = false;
		downloadingAssetsComplete = true;
	}
}

enum FunkinPreloaderState
{
	NotStarted;
	DownloadingAssets;
	PreloadingPlayAssets;
	InitializingScripts;
	CachingGraphics;
	CachingAudio;
	CachingData;
	ParsingSpritesheets;
	ParsingStages;
	ParsingCharacters;
	ParsingSongs;
	Complete;
	#if TOUCH_HERE_TO_PLAY
	TouchHereToPlay;
	#end
}
