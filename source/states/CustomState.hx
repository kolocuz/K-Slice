package states;

import backend.Achievements;
import backend.BaseStage;
import backend.ClientPrefs;
import backend.Conductor;
import backend.Controls;
import backend.CoolUtil;
import backend.Difficulty;
#if DISCORD_ALLOWED
import backend.Discord.DiscordClient;
#end
import backend.Highscore;
import backend.Language;
import backend.Mods;
import backend.MusicBeatState;
import backend.MusicBeatSubstate;
import backend.Paths;
import backend.PsychCamera;
import backend.Rating;
import backend.Song;
import backend.StageData;
import backend.WeekData;
import backend.ui.PsychUIBox;
import backend.ui.PsychUIButton;
import backend.ui.PsychUICheckBox;
import backend.ui.PsychUIDropDownMenu;
import backend.ui.PsychUIInputText;
import backend.ui.PsychUINumericStepper;
import backend.ui.PsychUIRadioGroup;
import backend.ui.PsychUISlider;
import backend.ui.PsychUITab;

import crowplexus.hscript.Expr;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Interp;
import crowplexus.hscript.Printer;
import crowplexus.hscript.Tools;
import crowplexus.iris.Iris;
import crowplexus.iris.IrisConfig;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxRuntimeShader;
import flixel.addons.effects.FlxSkewedSprite;
import flixel.addons.effects.FlxTrail;
import flixel.addons.transition.FlxTransitionableState;
import flixel.effects.FlxFlicker;
import flixel.effects.particles.FlxEmitter;
import flixel.effects.particles.FlxParticle;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRandom;
import flixel.math.FlxRect;
import flixel.sound.FlxSound;
import flixel.system.scaleModes.BaseScaleMode;
import flixel.system.scaleModes.FillScaleMode;
import flixel.system.scaleModes.FixedScaleMode;
import flixel.system.scaleModes.RatioScaleMode;
import flixel.system.scaleModes.StageSizeScaleMode;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.ui.FlxBar;
import flixel.ui.FlxButton;
import flixel.util.FlxAxes;
import flixel.util.FlxCollision;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;
import flixel.util.FlxSave;
import flixel.util.FlxSort;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;
import flixel.util.FlxTimer;

#if flxanimate
import flxanimate.PsychFlxAnimate as FlxAnimate;
#end

#if VIDEOS_ALLOWED
import hxvlc.flixel.FlxVideoSprite;
#end

import lime.app.Application;
import lime.system.Locale;
import lime.system.System;

import mikolka.compatibility.ModsHelper;
import mikolka.compatibility.VsliceOptions;
import mikolka.funkin.FunkinSprite;
import mikolka.funkin.custom.NativeFileSystem;
import mikolka.funkin.custom.mobile.MobileScaleMode;
import mikolka.vslice.StickerSubState;
import mikolka.vslice.freeplay.FreeplayState as NewFreeplayState;
import mikolka.vslice.ui.MainMenuState;
import mikolka.vslice.ui.StoryMenuState;
import mikolka.vslice.ui.title.TitleState;

import objects.Alphabet;
import objects.AttachedSprite;
import objects.AttachedText;
import objects.Bar;
import objects.BGSprite;
import objects.Character;
import objects.CheckboxThingie;
import objects.HealthIcon;
import objects.MenuCharacter;
import objects.MenuItem;
import objects.MusicPlayer;
import objects.Note;
import objects.StrumNote;
import objects.VideoSprite;

import openfl.Lib;
import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.filters.BlurFilter;
import openfl.filters.ColorMatrixFilter;
import openfl.filters.ShaderFilter;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;

import options.GameplayChangersSubstate;
import options.OptionsState;

import psychlua.CustomSubstate;
import psychlua.HScript.CustomFlxColor;
import psychlua.LuaUtils;

import shaders.AdjustColorShader;
import shaders.ColorSwap;
import shaders.DropShadowShader;
import shaders.Grayscale;
import shaders.HSVShader;
import shaders.MosaicEffect;
import shaders.PulseEffect;
import shaders.RGBPalette;
import shaders.RainShader;
import shaders.WiggleEffect;

import states.AchievementsMenuState;
import states.CreditsState;
import states.FreeplayState;
import states.LoadingState;
import states.ModsMenuState;
import states.PlayState;
import states.editors.MasterEditorMenu;

import substates.GameOverSubstate;
import substates.PauseSubState;
import substates.ResetScoreSubState;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

using StringTools;

@:access(crowplexus.iris.Iris)
class CustomState extends MusicBeatState
{
	public static var instance:CustomState = null;

	/** Was the previous menu a "data" (gallery/credits) select screen. */
	public static var dataSelect:Bool = false;

	public var scriptPath:String = null;
	public var script:Iris = null;

	/** Automatically crops wide 1280x720 content to fill non-16:9 windows without black bars. */
	public var autoCropWindow:Bool = true;
	private var _lastCropMult:Float = 1.0;
	private var _baseZoom:Float = 1.0;

	var started:Bool = false;
	private var _errorActive:Bool = false;

	private static var _previousStateClass:Class<Dynamic> = null;
	private static var _previousStateScriptPath:String = null;
	private static var _previousStateValid:Bool = false;

	/** Legacy Psych Engine import aliases, shared with psychlua.HScript so both lists stay in sync. */
	public static final CLASS_REDIRECTS:Map<String, String> = psychlua.HScript.CLASS_REDIRECTS;

	public function new(?scriptPath:String = null)
	{
		super();
		this.scriptPath = scriptPath;
		instance = this;
	}

	public function setScriptPath(path:String):Void
	{
		scriptPath = path;
	}

	/** Convenience: open a state defined by an HScript file. */
	public static function switchTo(?scriptPath:String = null)
	{
		if (scriptPath == null || scriptPath.length == 0 || !NativeFileSystem.exists(scriptPath))
		{
			trace('CustomState: script not found: $scriptPath');
			return;
		}
		MusicBeatState.switchState(new CustomState(scriptPath));
	}

	/** Remembers only the previous valid state's class/script path, never its instance. */
	public static function rememberPreviousState(state:FlxState):Void
	{
		_previousStateClass = null;
		_previousStateScriptPath = null;
		_previousStateValid = false;

		if (state == null)
			return;

		if (Std.isOfType(state, CustomState))
		{
			var custom:CustomState = cast state;
			if (custom._errorActive || custom.scriptPath == null || custom.scriptPath.length == 0)
				return;
			_previousStateScriptPath = custom.scriptPath;
			_previousStateValid = true;
			return;
		}

		var cls:Class<Dynamic> = cast Type.getClass(state);
		if (cls == null)
			return;
		var name:String = Type.getClassName(cls);
		if (name == null)
			return;
		// Transient/startup states are not useful return targets.
		if (name == 'flixel.FlxState'
			|| name == 'states.InitState'
			|| name == 'states.FlashingState'
			|| name == 'states.LoadingState'
			|| name == 'states.WarningState'
			|| name == 'states.OutdatedState')
			return;

		_previousStateClass = cls;
		_previousStateValid = true;
	}

	static function canReturnFromError(scriptPath:String):Bool
	{
		if (!_previousStateValid)
			return false;
		if (_previousStateScriptPath != null)
			return _previousStateScriptPath != scriptPath;
		return _previousStateClass != null;
	}

	static function restorePreviousState(failedScriptPath:String):Bool
	{
		if (!canReturnFromError(failedScriptPath))
			return false;

		var previousScript:String = _previousStateScriptPath;
		var previousClass:Class<Dynamic> = _previousStateClass;
		_previousStateClass = null;
		_previousStateScriptPath = null;
		_previousStateValid = false;

		try
		{
			if (previousScript != null)
			{
				FlxG.switchState(new CustomState(previousScript));
				return true;
			}
			if (previousClass != null)
			{
				var obj:Dynamic = Type.createInstance(previousClass, []);
				if (obj != null && Std.isOfType(obj, FlxState))
				{
					FlxG.switchState(cast obj);
					return true;
				}
			}
		}
		catch (e:Dynamic)
		{
			trace('CustomState: failed to restore previous state: $e');
		}
		return false;
	}

	override function create()
	{
		super.create();
		instance = this;
		if (FlxG.camera != null)
			_baseZoom = FlxG.camera.zoom;
		runScript();
	}

	static function preprocessCode(raw:String):String
	{
		return psychlua.HScript.preprocessCode(raw);
	}

	/**
	 * Loads an HScript file and prepares the shared script environment.
	 * Throws when the file can't be read or the script fails to execute.
	 */
	public static function createScript(scriptPath:String, target:Dynamic, ?extraVars:Map<String, Dynamic>):Iris
	{
		if (scriptPath == null || scriptPath.length == 0)
			throw 'No script path';

		var code:String = null;
		try
		{
			code = NativeFileSystem.getContent(scriptPath);
		}
		catch (e:Dynamic)
		{
			throw 'Could not read "$scriptPath": ' + e;
		}
		if (code == null)
			throw 'File not found: ' + scriptPath;

		code = preprocessCode(code);

		var script:Iris = new Iris(code, new IrisConfig(scriptPath, false, false));
		var customInterp:CustomStateInterp = new CustomStateInterp();
		customInterp.parentInstance = target;
		customInterp.showPosOnLog = false;
		script.interp = customInterp;

		setupEnvironment(script, target);

		if (extraVars != null)
		{
			for (key => value in extraVars)
				script.set(key, value);
		}

		try
		{
			script.execute();
		}
		catch (e:Dynamic)
		{
			try script.destroy() catch (_:Dynamic) {}
			throw e;
		}
		return script;
	}

	/** Shared globals for state and substate scripts. */
	public static function setupEnvironment(script:Iris, target:Dynamic):Void
	{
		// Core context
		script.set('game', target);
		script.set('state', target);
		script.set('this', target);
		script.set('controls', Controls.instance);
		script.set('customState', target);

		// Standard Haxe, Lime & OpenFL
		script.set('Type', Type);
		script.set('Reflect', Reflect);
		script.set('Std', Std);
		script.set('Math', Math);
		script.set('Date', Date);
		script.set('DateTools', DateTools);
		script.set('StringTools', StringTools);
		script.set('Json', haxe.Json);
		script.set('Xml', Xml);
		script.set('Lib', Lib);
		script.set('Application', Application);
		script.set('Locale', {
                    currentLocale: Locale.currentLocale,
                    systemLocale: Locale.systemLocale
                });
		script.set('System', System);
		script.set('BitmapData', BitmapData);
		script.set('Point', Point);
		script.set('Rectangle', Rectangle);
		script.set('Matrix', Matrix);
		script.set('ShaderFilter', ShaderFilter);
		script.set('BlurFilter', BlurFilter);
		script.set('ColorMatrixFilter', ColorMatrixFilter);
		script.set('BlendMode', {
			NORMAL: BlendMode.NORMAL,
			ADD: BlendMode.ADD,
			MULTIPLY: BlendMode.MULTIPLY,
			SCREEN: BlendMode.SCREEN,
			OVERLAY: BlendMode.OVERLAY,
			DARKEN: BlendMode.DARKEN,
			LIGHTEN: BlendMode.LIGHTEN,
			DIFFERENCE: BlendMode.DIFFERENCE,
			INVERT: BlendMode.INVERT,
			ALPHA: BlendMode.ALPHA,
			ERASE: BlendMode.ERASE,
			SHADER: BlendMode.SHADER,
			SUBTRACT: BlendMode.SUBTRACT,
			HARDLIGHT: BlendMode.HARDLIGHT
		});
		#if sys
		script.set('Sys', Sys);
		script.set('File', File);
		script.set('FileSystem', FileSystem);
		script.set('NativeFileSystem', NativeFileSystem);
		#end

		// Flixel Core, ScaleModes & Addons
		script.set('FlxG', FlxG);
		script.set('FlxBasic', FlxBasic);
		script.set('FlxObject', FlxObject);
		script.set('FlxSprite', FlxSprite);
		script.set('FlxSkewedSprite', FlxSkewedSprite);
		script.set('FlxTrail', FlxTrail);
		script.set('FlxCamera', FlxCamera);
		script.set('PsychCamera', PsychCamera);
		script.set('FlxGroup', FlxGroup);
		script.set('FlxTypedGroup', FlxTypedGroup);
		script.set('FlxSpriteGroup', FlxSpriteGroup);
		script.set('FlxText', FlxText);
		script.set('FlxTextBorderStyle', {
			NONE: FlxTextBorderStyle.NONE,
			SHADOW: FlxTextBorderStyle.SHADOW,
			OUTLINE: FlxTextBorderStyle.OUTLINE,
			OUTLINE_FAST: FlxTextBorderStyle.OUTLINE_FAST
		});
		script.set('FlxButton', FlxButton);
		script.set('FlxTimer', FlxTimer);
		script.set('FlxTween', FlxTween);
		script.set('FlxEase', FlxEase);
		script.set('FlxMath', FlxMath);
		script.set('FlxRandom', FlxRandom);
		script.set('FlxPoint', CustomFlxPoint);
		script.set('FlxRect', CustomFlxRect);
		script.set('FlxSound', FlxSound);
		script.set('FlxBar', FlxBar);
		script.set('FlxAxes', {
			X: FlxAxes.X,
			Y: FlxAxes.Y,
			XY: FlxAxes.XY,
			NONE: FlxAxes.NONE
		});
		script.set('FlxColor', CustomFlxColor);
		script.set('FlxSave', FlxSave);
		script.set('FlxSort', FlxSort);
		script.set('FlxCollision', FlxCollision);
		script.set('FlxDestroyUtil', FlxDestroyUtil);
		script.set('FlxSpriteUtil', FlxSpriteUtil);
		script.set('FlxStringUtil', FlxStringUtil);
		script.set('FlxFlicker', FlxFlicker);
		script.set('FlxEmitter', FlxEmitter);
		script.set('FlxParticle', FlxParticle);
		script.set('FlxBackdrop', FlxBackdrop);
		script.set('FlxTransitionableState', FlxTransitionableState);
		script.set('FlxRuntimeShader', FlxRuntimeShader);
		script.set('BaseScaleMode', BaseScaleMode);
		script.set('FillScaleMode', FillScaleMode);
		script.set('FixedScaleMode', FixedScaleMode);
		script.set('RatioScaleMode', RatioScaleMode);
		script.set('StageSizeScaleMode', StageSizeScaleMode);
		script.set('MobileScaleMode', MobileScaleMode);
		#if flxanimate
		script.set('FlxAnimate', FlxAnimate);
		#end
		#if VIDEOS_ALLOWED
		script.set('FlxVideoSprite', FlxVideoSprite);
		#end

// Extra Libraries (3D, Perspective, Physics, HaxeUI)
script.set('StateOverrides', StateOverrides);
#if flixel3d
script.set('Flx3DScene', flixel3d.Flx3DScene);
script.set('Flx3DModel', flixel3d.Flx3DModel);
script.set('Flx3DCamera', flixel3d.Flx3DCamera);
script.set('Flx3DShadelessColorMaterial', flixel3d.materials.Flx3DShadelessColorMaterial);
#end
#if flixel_perspective
script.set('PerspectiveSprite', flixel.perspective.PerspectiveSprite);
script.set('PerspectiveText', flixel.perspective.PerspectiveText);
script.set('PerspectiveGroup', flixel.perspective.PerspectiveGroup);
script.set('PerspectiveState', flixel.perspective.PerspectiveState);
#end
#if nape_haxe4
script.set('FlxNapeSpace', flixel.addons.nape.FlxNapeSpace);
script.set('FlxNapeSprite', flixel.addons.nape.FlxNapeSprite);
script.set('Body', nape.phys.Body);
script.set('BodyType', nape.phys.BodyType);
script.set('Vec2', nape.geom.Vec2);
#end

#if haxeui_core
script.set('Toolkit', haxe.ui.Toolkit);
script.set('ComponentBuilder', haxe.ui.ComponentBuilder);
script.set('RuntimeComponentBuilder', haxe.ui.RuntimeComponentBuilder);
script.set('HaxeUIScreen', haxe.ui.core.Screen);
#end

		// Built-in Shaders
		script.set('AdjustColorShader', AdjustColorShader);
		script.set('ColorSwap', ColorSwap);
		script.set('DropShadowShader', DropShadowShader);
		script.set('Grayscale', Grayscale);
		script.set('HSVShader', HSVShader);
		script.set('MosaicEffect', MosaicEffect);
		script.set('PulseEffect', PulseEffect);
		script.set('RGBPalette', RGBPalette);
		script.set('RainShader', RainShader);
		script.set('WiggleEffect', WiggleEffect);

		// Engine Backend & UI
		script.set('Paths', Paths);
		script.set('ClientPrefs', ClientPrefs);
		script.set('Conductor', Conductor);
		script.set('CoolUtil', CoolUtil);
		script.set('Controls', Controls);
		script.set('Difficulty', Difficulty);
		script.set('Highscore', Highscore);
		script.set('Language', Language);
		script.set('Mods', Mods);
		script.set('ModsHelper', ModsHelper);
		script.set('VsliceOptions', VsliceOptions);
		script.set('Song', Song);
		script.set('StageData', StageData);
		script.set('WeekData', WeekData);
		script.set('Rating', Rating);
		script.set('Achievements', Achievements);
		script.set('PsychUIBox', PsychUIBox);
		script.set('PsychUIButton', PsychUIButton);
		script.set('PsychUICheckBox', PsychUICheckBox);
		script.set('PsychUIDropDownMenu', PsychUIDropDownMenu);
		script.set('PsychUIInputText', PsychUIInputText);
		script.set('PsychUINumericStepper', PsychUINumericStepper);
		script.set('PsychUIRadioGroup', PsychUIRadioGroup);
		script.set('PsychUISlider', PsychUISlider);
		script.set('PsychUITab', PsychUITab);
		#if DISCORD_ALLOWED
		script.set('DiscordClient', DiscordClient);
		script.set('Discord', DiscordClient);
		#else
		script.set('DiscordClient', {changePresence: function(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic) {}, resetClientID: function() {}});
		script.set('Discord', {changePresence: function(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic) {}, resetClientID: function() {}});
		#end

		// States & Substates (with legacy Psych Engine aliases)
		script.set('MusicBeatState', MusicBeatState);
		script.set('MusicBeatSubstate', MusicBeatSubstate);
		script.set('CustomState', CustomState);
		script.set('CustomSubstate', CustomSubstate);
		script.set('StickerSubState', StickerSubState);
		script.set('PlayState', PlayState);
		script.set('LoadingState', LoadingState);
		script.set('MainMenuState', MainMenuState);
		script.set('StoryMenuState', StoryMenuState);
		script.set('TitleState', TitleState);
		script.set('FreeplayState', FreeplayState);
		script.set('NewFreeplayState', NewFreeplayState);
		script.set('CreditsState', CreditsState);
                #if MODS_ALLOWED
		script.set('ModsMenuState', ModsMenuState);
                #end
		script.set('AchievementsMenuState', AchievementsMenuState);
		script.set('OptionsState', OptionsState);
		script.set('MasterEditorMenu', MasterEditorMenu);
		script.set('MasterEditorState', MasterEditorMenu);
		script.set('GameplayChangersSubstate', GameplayChangersSubstate);
		script.set('GameplayChangersSubState', GameplayChangersSubstate);
		script.set('PauseSubState', PauseSubState);
		script.set('GameOverSubstate', GameOverSubstate);
		script.set('ResetScoreSubState', ResetScoreSubState);

		// Game Objects
		script.set('Alphabet', Alphabet);
		script.set('AttachedSprite', AttachedSprite);
		script.set('AttachedText', AttachedText);
		script.set('Bar', Bar);
		script.set('BGSprite', BGSprite);
		script.set('Character', Character);
		script.set('CheckboxThingie', CheckboxThingie);
		script.set('FunkinSprite', FunkinSprite);
		script.set('HealthIcon', HealthIcon);
		script.set('MenuCharacter', MenuCharacter);
		script.set('MenuItem', MenuItem);
		script.set('MusicPlayer', MusicPlayer);
		script.set('Note', Note);
		script.set('StrumNote', StrumNote);
		script.set('VideoSprite', VideoSprite);

		// Shared Script API (matching PlayState)
		script.set('Function_Stop', LuaUtils.Function_Stop);
		script.set('Function_Continue', LuaUtils.Function_Continue);
		script.set('Function_StopHScript', LuaUtils.Function_StopHScript);
		script.set('Function_StopAll', LuaUtils.Function_StopAll);

		script.set('setVar', function(name:String, value:Dynamic) {
			MusicBeatState.getVariables().set(name, value);
			return value;
		});
		script.set('getVar', function(name:String):Dynamic {
			return MusicBeatState.getVariables().exists(name) ? MusicBeatState.getVariables().get(name) : null;
		});
		script.set('removeVar', function(name:String):Bool {
			return MusicBeatState.getVariables().remove(name);
		});
		script.set('addHaxeLibrary', function(libName:String, ?libPackage:String = '') {
			var full:String = (libPackage != null && libPackage.length > 0) ? (libPackage + '.' + libName) : libName;
			if (CLASS_REDIRECTS.exists(full))
				full = CLASS_REDIRECTS.get(full);
			var cls:Dynamic = Type.resolveClass(full);
			if (cls == null)
				cls = Type.resolveEnum(full);
			if (cls != null && script != null)
				script.set(libName, cls);
		});

		// State helpers
		script.set('add', function(obj:Dynamic) target.add(obj));
		script.set('remove', function(obj:Dynamic, splice:Bool = true) target.remove(obj, splice));
		script.set('insert', function(pos:Int, obj:Dynamic) target.insert(pos, obj));
		script.set('removeAll', function() target.clear());
		script.set('openSubState', function(subState:Dynamic) target.openSubState(subState));
		script.set('closeSubState', function() target.closeSubState());
		script.set('initPsychCamera', function() return new PsychCamera());
		script.set('createGroup', function() return new FlxSpriteGroup());
	}

	function runScript()
	{
		if (scriptPath == null || scriptPath.length == 0)
			return;

		try
		{
			script = createScript(scriptPath, this);
		}
		catch (e:Dynamic)
		{
			trace('CustomState: failed to run "$scriptPath": $e');
			script = null;
			showError('CustomState: failed to run "' + scriptPath + '"\n' + e);
			return;
		}

		started = true;
		if (hasFunction('onCreate'))
			callScript('onCreate');
		syncFlags();
		updateAutoCrop();
		if (hasFunction('onCreatePost'))
			callScript('onCreatePost');
	}

	function showError(message:String):Void
	{
		_errorActive = true;

		var errText:FlxText = new FlxText(0, 0, FlxG.width, message, 16);
		errText.setFormat(null, 16, FlxColor.RED, CENTER);
		errText.screenCenter();
		errText.borderStyle = FlxTextBorderStyle.OUTLINE;
		errText.borderColor = FlxColor.BLACK;
		errText.borderSize = 2;
		add(errText);

		var hintText:FlxText = new FlxText(0, 0, FlxG.width, canReturnFromError(scriptPath) ? 'Press BACK to return' : 'Press BACK to exit', 16);
		hintText.setFormat(null, 16, FlxColor.WHITE, CENTER);
		hintText.screenCenter();
		hintText.y = FlxG.height - hintText.height - 28;
		hintText.borderStyle = FlxTextBorderStyle.OUTLINE;
		hintText.borderColor = FlxColor.BLACK;
		hintText.borderSize = 2;
		add(hintText);
	}

	function handleErrorInput():Void
	{
		var backPressed:Bool = false;
		if (controls.BACK)
			backPressed = true;
		if (FlxG.keys.justPressed.ESCAPE)
			backPressed = true;
		#if android
		if (FlxG.android.justPressed.BACK)
			backPressed = true;
		#end
		if (FlxG.mouse.justPressed)
			backPressed = true;
		if (!backPressed)
			return;

		if (restorePreviousState(scriptPath))
			return;
		System.exit(0);
	}

	function updateAutoCrop():Void
	{
		if (!autoCropWindow || FlxG.camera == null)
			return;

		var winW:Float = Lib.application.window.width;
		var winH:Float = Lib.application.window.height;
		if (winW <= 0 || winH <= 0)
			return;

		var baseAspect:Float = FlxG.width / FlxG.height;
		var winAspect:Float = winW / winH;
		var targetMult:Float = 1.0;

		if (winAspect < baseAspect - 0.01)
			targetMult = baseAspect / winAspect;
		else if (winAspect > baseAspect + 0.01)
			targetMult = winAspect / baseAspect;

		if (Math.abs(targetMult - _lastCropMult) > 0.001)
		{
			_lastCropMult = targetMult;
			FlxG.camera.zoom = _baseZoom * _lastCropMult;
		}
	}

	public function callScript(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (script == null || !started)
			return null;
		try
		{
			var res = script.call(name, args);
			return res == null ? null : res.returnValue;
		}
		catch (e:Dynamic)
		{
			trace('CustomState ($scriptPath) error in $name: $e');
			return null;
		}
	}

	function hasFunction(name:String):Bool
	{
		return script != null && started && script.exists(name) && Reflect.isFunction(script.get(name));
	}

	function syncFlags():Void
	{
		if (script == null)
			return;
		var pu:Dynamic = script.get('persistentUpdate');
		if (pu != null)
			persistentUpdate = pu;
		var pd:Dynamic = script.get('persistentDraw');
		if (pd != null)
			persistentDraw = pd;
		var ac:Dynamic = script.get('autoCropWindow');
		if (ac != null)
			autoCropWindow = ac;
	}

	override function update(elapsed:Float)
	{
		if (_errorActive)
		{
			handleErrorInput();
			super.update(elapsed);
			return;
		}

		if (script != null && started)
		{
			if (hasFunction('onUpdate'))
				callScript('onUpdate', [elapsed]);
			syncFlags();
			updateAutoCrop();
		}
		super.update(elapsed);
		if (script != null && started && hasFunction('onUpdatePost'))
			callScript('onUpdatePost', [elapsed]);
	}

	override function stepHit()
	{
		super.stepHit();
		if (hasFunction('onStepHit'))
			callScript('onStepHit');
	}

	override function beatHit()
	{
		super.beatHit();
		if (hasFunction('onBeatHit'))
			callScript('onBeatHit');
	}

	override function destroy()
	{
		if (script != null)
		{
			try
			{
				if (started && hasFunction('onDestroy'))
					callScript('onDestroy');
			}
			catch (e:Dynamic)
				trace('CustomState: onDestroy error: $e');

			try
			{
				script.destroy();
			}
			catch (e:Dynamic) {}

			script = null;
		}

		if (instance == this)
			instance = null;

		if (FlxG.camera != null && _lastCropMult != 1.0)
			FlxG.camera.zoom = _baseZoom;

		super.destroy();
	}
}

class CustomFlxPoint
{
	public static function get(x:Float = 0, y:Float = 0):FlxPoint
		return FlxPoint.get(x, y);

	public static function weak(x:Float = 0, y:Float = 0):FlxPoint
		return FlxPoint.weak(x, y);
}

class CustomFlxRect
{
	public static function get(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0):FlxRect
		return FlxRect.get(x, y, width, height);

	public static function weak(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0):FlxRect
		return FlxRect.weak(x, y, width, height);
}

class CustomStateInterp extends Interp
{
	public var parentInstance(default, set):Dynamic = null;
	private var _instanceFields:Array<String> = [];

	function set_parentInstance(inst:Dynamic):Dynamic
	{
		parentInstance = inst;
		if (parentInstance == null)
		{
			_instanceFields = [];
			return inst;
		}
		_instanceFields = Type.getInstanceFields(Type.getClass(inst));
		return inst;
	}

	public function new()
	{
		super();
	}

	override function resolve(id:String):Dynamic
	{
		if (locals.exists(id))
			return locals.get(id).r;

		if (variables.exists(id))
			return variables.get(id);

		if (imports.exists(id))
			return imports.get(id);

		if (parentInstance != null && _instanceFields.contains(id))
			return Reflect.getProperty(parentInstance, id);

		var resolvedName:String = CustomState.CLASS_REDIRECTS.exists(id) ? CustomState.CLASS_REDIRECTS.get(id) : id;
		var cls:Dynamic = Type.resolveClass(resolvedName);
		if (cls != null)
		{
			variables.set(id, cls);
			return cls;
		}

		var enm:Dynamic = Type.resolveEnum(resolvedName);
		if (enm != null)
		{
			variables.set(id, enm);
			return enm;
		}

		error(EUnknownVariable(id));
		return null;
	}

	override function assign(e1:Expr, e2:Expr):Dynamic
	{
		var v:Dynamic = expr(e2);
		switch (Tools.expr(e1))
		{
			case EIdent(id):
				var l = locals.get(id);
				if (l == null && parentInstance != null && _instanceFields.contains(id))
				{
					Reflect.setProperty(parentInstance, id, v);
				}
				else if (l == null)
				{
					setVar(id, v);
				}
				else
				{
					if (l.const != true)
						l.r = v;
					else
						warn(ECustom("Cannot reassign final, for constant expression -> " + id));
				}
			case EField(e, f, s):
				var obj:Dynamic = expr(e);
				if (obj == null)
				{
					if (!s)
						error(EInvalidAccess(f));
					else
						return null;
				}
				v = set(obj, f, v);
			case EArray(e, index):
				var arr:Dynamic = expr(e);
				var idx:Dynamic = expr(index);
				if (isMap(arr))
					setMapValue(arr, idx, v);
				else
					arr[idx] = v;
			default:
				error(EInvalidOp("="));
		}
		return v;
	}
}
