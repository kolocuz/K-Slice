package psychlua;

import objects.Character;
import psychlua.LuaUtils;
import psychlua.CustomSubstate;

#if LUA_ALLOWED
import psychlua.FunkinLua;
#end

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import crowplexus.iris.IrisConfig;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;

typedef HScriptInfos = {
	> haxe.PosInfos,
	var ?funcName:String;
	var ?showLine:Null<Bool>;
	#if LUA_ALLOWED
	var ?isLua:Null<Bool>;
	#end
}

@:access(crowplexus.iris.Iris)
class HScript extends Iris
{
	public var filePath:String;
	public var modFolder:String;
	public var returnValue:Dynamic;
	// @:structInit class — instantiate via object literal, fields are filled in call().
	var _callResult:IrisCall = {funName: '', signature: null, returnValue: null};

	public static final CLASS_REDIRECTS:Map<String, String> = [
		'backend.Discord' => 'backend.DiscordClient',
		'substates.GameplayChangersSubstate' => 'options.GameplayChangersSubstate',
		'substates.GameplayChangersSubState' => 'options.GameplayChangersSubstate',
		'states.MainMenuState' => 'mikolka.vslice.ui.MainMenuState',
		'states.StoryMenuState' => 'mikolka.vslice.ui.StoryMenuState',
		'states.TitleState' => 'mikolka.vslice.ui.title.TitleState',
		'editors.MasterEditorMenu' => 'states.editors.MasterEditorMenu',
		'states.MasterEditorState' => 'states.editors.MasterEditorMenu'
	];

	// Script preprocessing cache: raw source -> preprocessed source.
	// The source itself is the key (no collisions), the size is bounded by
	// _maxCacheSize entries, and very long scripts are not cached at all so they
	// are not duplicated in RAM.
	public static var _preprocessCache:Map<String, String> = new Map<String, String>();
	// Haxe Map has no size(), so the entry count is tracked manually
	static var _preprocessCacheCount:Int = 0;
	public static var _maxCacheSize:Int = 64;
	public static var _maxCacheLineLen:Int = 2500;

	public static function preprocessCode(raw:String):String
	{
		if (raw == null) return '';

		// Don't cache long scripts: saving RAM matters more than skipping a re-run
		if (raw.length > _maxCacheLineLen) return _preprocess(raw);

		var cached:String = _preprocessCache.get(raw);
		if (cached != null) return cached;

		var result:String = _preprocess(raw);

		// Simplest eviction: drop the oldest entry (insertion order)
		while (_preprocessCacheCount >= _maxCacheSize)
		{
			var keys:Iterator<String> = _preprocessCache.keys();
			_preprocessCache.remove(keys.next());
			_preprocessCacheCount--;
		}
		_preprocessCache.set(raw, result);
		_preprocessCacheCount++;

		return result;
	}

	static function _preprocess(raw:String):String
	{
		var lines:Array<String> = raw.split('\n');
		var out:Array<String> = [];
		for (line in lines)
		{
			var trimmed:String = line.trim();
			if (trimmed.startsWith('using ') && trimmed.indexOf(';') > 0)
			{
				out.push('// ' + line);
				continue;
			}
			if (trimmed.startsWith('import ') && trimmed.indexOf(';') > 0)
			{
				var semi:Int = trimmed.indexOf(';');
				var imp:String = trimmed.substr(7, semi - 7).trim();
				if (CLASS_REDIRECTS.exists(imp))
				{
					var rest:String = trimmed.substr(semi + 1).trim();
					out.push('import ' + CLASS_REDIRECTS.get(imp) + ';' + (rest.length > 0 ? ' ' + rest : ''));
					continue;
				}
			}
			out.push(line);
		}
		return out.join('\n');
	}

	#if LUA_ALLOWED
	public var parentLua:FunkinLua;
	public static function initHaxeModule(parent:FunkinLua)
	{
		if(parent.hscript == null)
		{
			#if debug trace('initializing haxe interp for: ${parent.scriptName}'); #end
			parent.hscript = new HScript(parent);
		}
	}

	public static function initHaxeModuleCode(parent:FunkinLua, code:String, ?varsToBring:Any = null)
	{
		var hs:HScript = try parent.hscript catch (e) null;
		if(hs == null)
		{
			trace('initializing haxe interp for: ${parent.scriptName}');
			try {
				parent.hscript = new HScript(parent, code, varsToBring);
			} catch(e:Dynamic) {
				var pos:HScriptInfos = cast {fileName: parent.scriptName, isLua: true};
				if(parent.lastCalledFunction != '') pos.funcName = parent.lastCalledFunction;
				Iris.error(Std.isOfType(e, IrisError) ? Printer.errorToString(cast e, false) : Std.string(e), pos);
				parent.hscript = null;
			}
		}
		else
		{
			try
			{
				hs.scriptCode = preprocessCode(code);
				hs.varsToBring = varsToBring;
				hs.parse(true);
				var ret:Dynamic = hs.execute();
				hs.returnValue = ret;
			}
			catch(e:Dynamic)
			{
				var pos:HScriptInfos = cast hs.interp.posInfos();
				pos.isLua = true;
				if(parent.lastCalledFunction != '') pos.funcName = parent.lastCalledFunction;
				Iris.error(Std.isOfType(e, IrisError) ? Printer.errorToString(cast e, false) : Std.string(e), pos);
				hs.returnValue = null;
			}
		}
	}
	#end

	public var origin:String;
	override public function new(?parent:Dynamic, ?file:String, ?varsToBring:Any = null, ?manualRun:Bool = false)
	{
		if (file == null)
			file = '';

		filePath = file;
		if (filePath != null && filePath.length > 0)
		{
			this.origin = filePath;
			#if MODS_ALLOWED
			var myFolder:Array<String> = filePath.split('/');
			if(myFolder[0] + '/' == Paths.mods() && (Mods.currentModDirectory == myFolder[1] || Mods.getGlobalMods().contains(myFolder[1]))) //is inside mods folder
				this.modFolder = myFolder[1];
			#end
		}
		var scriptThing:String = file;
		var scriptName:String = null;
		if(parent == null && file != null)
		{
			var f:String = file.replace('\\', '/');
			if(f.contains('/') && !f.contains('\n')) {
				scriptThing = NativeFileSystem.getContent(f);
				scriptName = f;
			}
		}
		#if LUA_ALLOWED
		if (scriptName == null && parent != null)
			scriptName = parent.scriptName;
		#end
		scriptThing = preprocessCode(scriptThing);
		super(scriptThing, new IrisConfig(scriptName, false, false));
		var customInterp:CustomInterp = new CustomInterp();
		customInterp.parentInstance = FlxG.state;
		customInterp.showPosOnLog = false;
		this.interp = customInterp;
		#if LUA_ALLOWED
		parentLua = parent;
		if (parent != null)
		{
			this.origin = parent.scriptName;
			this.modFolder = parent.modFolder;
		}
		#end
		preset();
		this.varsToBring = varsToBring;
		if (!manualRun) {
			try {
				var ret:Dynamic = execute();
				returnValue = ret;
			} catch(e:IrisError) {
				returnValue = null;
				this.destroy();
				throw e;
			}
		}
	}

	var varsToBring(default, set):Any = null;
	override function preset() {
		super.preset();

		// Some very commonly used classes
		set('Type', Type);
		set('Reflect', Reflect);
		set('Std', Std);
		set('Math', Math);
		set('Json', haxe.Json);
		#if sys
		set('File', File);
		set('FileSystem', FileSystem);
		set('NativeFileSystem', NativeFileSystem);
		#end
		set('FlxG', flixel.FlxG);
		set('FlxMath', flixel.math.FlxMath);
		set('FlxSprite', flixel.FlxSprite);
		set('FlxText', flixel.text.FlxText);
		set('FlxTextBorderStyle', flixel.text.FlxText.FlxTextBorderStyle);
		set('FlxCamera', flixel.FlxCamera);
		set('PsychCamera', backend.PsychCamera);
		set('FlxTimer', flixel.util.FlxTimer);
		set('FlxTween', flixel.tweens.FlxTween);
		set('FlxEase', flixel.tweens.FlxEase);
		set('FlxColor', CustomFlxColor);
		set('FlxAxes', {X: flixel.util.FlxAxes.X, Y: flixel.util.FlxAxes.Y, XY: flixel.util.FlxAxes.XY, NONE: flixel.util.FlxAxes.NONE});
		set('FlxBackdrop', flixel.addons.display.FlxBackdrop);
		set('FlxGroup', flixel.group.FlxGroup);
		set('FlxTypedGroup', flixel.group.FlxGroup.FlxTypedGroup);
		set('FlxSpriteGroup', flixel.group.FlxSpriteGroup);
		set('Countdown', backend.BaseStage.Countdown);
		set('PlayState', PlayState);
		set('CustomState', states.CustomState);
		set('MainMenuState', mikolka.vslice.ui.MainMenuState);
		set('StoryMenuState', mikolka.vslice.ui.StoryMenuState);
		set('TitleState', mikolka.vslice.ui.title.TitleState);
		set('FreeplayState', states.FreeplayState);
		set('OptionsState', options.OptionsState);
		set('GameplayChangersSubstate', options.GameplayChangersSubstate);
		set('GameplayChangersSubState', options.GameplayChangersSubstate);
		set('Paths', Paths);
		set('StorageUtil', StorageUtil);
		set('Conductor', Conductor);
		set('ClientPrefs', ClientPrefs);
		set('CoolUtil', CoolUtil);
		set('Highscore', Highscore);
		set('Song', backend.Song);
		#if DISCORD_ALLOWED
		set('DiscordClient', backend.Discord.DiscordClient);
		set('Discord', backend.Discord.DiscordClient);
		#else
		set('DiscordClient', {changePresence: function(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic) {}, resetClientID: function() {}});
		set('Discord', {changePresence: function(?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic) {}, resetClientID: function() {}});
		#end
		#if ACHIEVEMENTS_ALLOWED
		set('Achievements', Achievements);
		#end
		set('Character', Character);
		set('Alphabet', Alphabet);
		set('BGSprite', objects.BGSprite);
		set('HealthIcon', objects.HealthIcon);
		set('Note', objects.Note);
		set('StrumNote', objects.StrumNote);
		set('CustomSubstate', CustomSubstate);
		#if (!flash && sys)
		set('FlxRuntimeShader', flixel.addons.display.FlxRuntimeShader);
		set('ErrorHandledRuntimeShader', shaders.ErrorHandlerShader.ErrorHandledRuntimeShader);
		#end
		set('ShaderFilter', openfl.filters.ShaderFilter);
		set('StringTools', StringTools);
		#if flxanimate
		set('FlxAnimate', FlxAnimate);
		#end

// Extra Libraries (3D, Perspective, Physics, HaxeUI)
#if flixel3d
set('Flx3DScene', flixel3d.Flx3DScene);
set('Flx3DModel', flixel3d.Flx3DModel);
set('Flx3DCamera', flixel3d.Flx3DCamera);
set('Flx3DShadelessColorMaterial', flixel3d.materials.Flx3DShadelessColorMaterial);
#end
#if flixel_perspective
set('PerspectiveSprite', flixel.perspective.PerspectiveSprite);
set('PerspectiveText', flixel.perspective.PerspectiveText);
set('PerspectiveGroup', flixel.perspective.PerspectiveGroup);
set('PerspectiveState', flixel.perspective.PerspectiveState);
#end
#if nape_haxe4
set('FlxNapeSpace', flixel.addons.nape.FlxNapeSpace);
set('FlxNapeSprite', flixel.addons.nape.FlxNapeSprite);
set('Body', nape.phys.Body);
set('BodyType', nape.phys.BodyType);
set('Vec2', nape.geom.Vec2);
#end

#if haxeui_core
set('Toolkit', haxe.ui.Toolkit);
set('ComponentBuilder', haxe.ui.ComponentBuilder);
set('RuntimeComponentBuilder', haxe.ui.RuntimeComponentBuilder);
set('HaxeUIScreen', haxe.ui.core.Screen);
#end

		// Functions & Variables
		set('setVar', function(name:String, value:Dynamic) {
			MusicBeatState.getVariables().set(name, value);
			return value;
		});
		set('getVar', function(name:String) {
			var result:Dynamic = null;
			if(MusicBeatState.getVariables().exists(name)) result = MusicBeatState.getVariables().get(name);
			return result;
		});
		set('removeVar', function(name:String)
		{
			if(MusicBeatState.getVariables().exists(name))
			{
				MusicBeatState.getVariables().remove(name);
				return true;
			}
			return false;
		});
		set('debugPrint', function(text:String, ?color:FlxColor = null) {
			if(color == null) color = FlxColor.WHITE;
			PlayState.instance.addTextToDebug(text, color);
		});
		set('getModSetting', function(saveTag:String, ?modName:String = null) {
			if(modName == null)
			{
				if(this.modFolder == null)
				{
					PlayState.instance.addTextToDebug('getModSetting: Argument #2 is null and script is not inside a packed Mod folder!', FlxColor.RED);
					return null;
				}
				modName = this.modFolder;
			}
			return LuaUtils.getModSetting(saveTag, modName);
		});

		// Keyboard & Gamepads
		set('keyboardJustPressed', function(name:String) return Reflect.getProperty(FlxG.keys.justPressed, name));
		set('keyboardPressed', function(name:String) return Reflect.getProperty(FlxG.keys.pressed, name));
		set('keyboardReleased', function(name:String) return Reflect.getProperty(FlxG.keys.justReleased, name));

		set('anyGamepadJustPressed', function(name:String) return FlxG.gamepads.anyJustPressed(name));
		set('anyGamepadPressed', function(name:String) return FlxG.gamepads.anyPressed(name));
		set('anyGamepadReleased', function(name:String) return FlxG.gamepads.anyJustReleased(name));

		set('gamepadAnalogX', function(id:Int, ?leftStick:Bool = true)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return 0.0;

			return controller.getXAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
		});
		set('gamepadAnalogY', function(id:Int, ?leftStick:Bool = true)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return 0.0;

			return controller.getYAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
		});
		set('gamepadJustPressed', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.justPressed, name) == true;
		});
		set('gamepadPressed', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.pressed, name) == true;
		});
		set('gamepadReleased', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.justReleased, name) == true;
		});

		set('keyJustPressed', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT_P;
				case 'down': return Controls.instance.NOTE_DOWN_P;
				case 'up': return Controls.instance.NOTE_UP_P;
				case 'right': return Controls.instance.NOTE_RIGHT_P;
				default: return Controls.instance.justPressed(name);
			}
			return false;
		});
		set('keyPressed', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT;
				case 'down': return Controls.instance.NOTE_DOWN;
				case 'up': return Controls.instance.NOTE_UP;
				case 'right': return Controls.instance.NOTE_RIGHT;
				default: return Controls.instance.pressed(name);
			}
			return false;
		});
		set('keyReleased', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT_R;
				case 'down': return Controls.instance.NOTE_DOWN_R;
				case 'up': return Controls.instance.NOTE_UP_R;
				case 'right': return Controls.instance.NOTE_RIGHT_R;
				default: return Controls.instance.justReleased(name);
			}
			return false;
		});

		// For adding your own callbacks
		// not very tested but should work
		#if LUA_ALLOWED
		set('createGlobalCallback', function(name:String, func:Dynamic)
		{
			for (script in PlayState.instance.luaArray)
				if(script != null && script.lua != null && !script.closed)
					Lua_helper.add_callback(script.lua, name, func);

			FunkinLua.customFunctions.set(name, func);
		});

		// this one was tested
		set('createCallback', function(name:String, func:Dynamic, ?funk:FunkinLua = null)
		{
			if(funk == null) funk = parentLua;
			
			if(funk != null) funk.addLocalCallback(name, func);
			else FunkinLua.luaTrace('createCallback ($name): 3rd argument is null', false, false, FlxColor.RED);
		});
		#end

		set('addHaxeLibrary', function(libName:String, ?libPackage:String = '') {
			try {
				var str:String = '';
				if(libPackage.length > 0)
					str = libPackage + '.';

				var full:String = str + libName;
				if (CLASS_REDIRECTS.exists(full))
					full = CLASS_REDIRECTS.get(full);

				var cls:Dynamic = Type.resolveClass(full);
				if (cls == null) cls = Type.resolveEnum(full);
				set(libName, cls);
			}
			catch (e:IrisError) {
				Iris.error(Printer.errorToString(e, false), this.interp.posInfos());
			}
		});
		#if LUA_ALLOWED
		set('parentLua', parentLua);
		#else
		set('parentLua', null);
		#end
		
		#if TOUCH_CONTROLS_ALLOWED
		set("addTouchPad", (DPadMode:String, ActionMode:String) -> {
			PlayState.instance.makeLuaTouchPad(DPadMode, ActionMode);
			PlayState.instance.addLuaTouchPad();
		  });
  
		set("removeTouchPad", () -> {
			PlayState.instance.removeLuaTouchPad();
		});
  
		set("addTouchPadCamera", () -> {
			if(PlayState.instance.luaTouchPad == null){
				FunkinLua.luaTrace('addTouchPadCamera: TPAD does not exist.');
				return;
			}
			PlayState.instance.addLuaTouchPadCamera();
		});
  
		set("touchPadJustPressed", function(button:Dynamic):Bool {
			if(PlayState.instance.luaTouchPad == null){
			  FunkinLua.luaTrace('touchPadJustPressed: TPAD does not exist.');
			  return false;
			}
		  return PlayState.instance.luaTouchPadJustPressed(button);
		});
  
		set("touchPadPressed", function(button:Dynamic):Bool {
			if(PlayState.instance.luaTouchPad == null){
				FunkinLua.luaTrace('touchPadPressed: TPAD does not exist.');
				return false;
			}
			return PlayState.instance.luaTouchPadPressed(button);
		});
  
		set("touchPadJustReleased", function(button:Dynamic):Bool {
			if(PlayState.instance.luaTouchPad == null){
				FunkinLua.luaTrace('touchPadJustReleased: TPAD does not exist.');
				return false;
			}
			return PlayState.instance.luaTouchPadJustReleased(button);
		});
		#end
		set('this', this);
		set('game', FlxG.state);
		set('controls', Controls.instance);

		set('buildTarget', LuaUtils.getBuildTarget());
		set('customSubstate', CustomSubstate.instance);
		set('customSubstateName', CustomSubstate.name);

		set('Function_Stop', LuaUtils.Function_Stop);
		set('Function_Continue', LuaUtils.Function_Continue);
		set('Function_StopLua', LuaUtils.Function_StopLua); //doesnt do much cuz HScript has a lower priority than Lua
		set('Function_StopHScript', LuaUtils.Function_StopHScript);
		set('Function_StopAll', LuaUtils.Function_StopAll);

		set('add', FlxG.state.add);
		set('insert', FlxG.state.insert);
		set('remove', FlxG.state.remove);

		if(PlayState.instance == FlxG.state)
		{
			set('addBehindGF', PlayState.instance.addBehindGF);
			set('addBehindDad', PlayState.instance.addBehindDad);
			set('addBehindBF', PlayState.instance.addBehindBF);
		}
	}

	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua) {
		funk.addLocalCallback("runHaxeCode", function(codeToRun:String, ?varsToBring:Any = null, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null):Dynamic {
			initHaxeModuleCode(funk, codeToRun, varsToBring);
			if (funk.hscript != null)
			{
				final retVal:IrisCall = funk.hscript.call(funcToRun, funcArgs);
				if (retVal != null)
				{
					return (retVal.returnValue == null || LuaUtils.isOfTypes(retVal.returnValue, [Bool, Int, Float, String, Array])) ? retVal.returnValue : null;
				}
				else if (funk.hscript.returnValue != null)
				{
					return funk.hscript.returnValue;
				}
			}
			return null;
		});
		
		funk.addLocalCallback("runHaxeFunction", function(funcToRun:String, ?funcArgs:Array<Dynamic> = null) {
			if (funk.hscript != null)
			{
				final retVal:IrisCall = funk.hscript.call(funcToRun, funcArgs);
				if (retVal != null)
				{
					return (retVal.returnValue == null || LuaUtils.isOfTypes(retVal.returnValue, [Bool, Int, Float, String, Array])) ? retVal.returnValue : null;
				}
			}
			else
			{
				var pos:HScriptInfos = cast {fileName: funk.scriptName, showLine: false};
				if (funk.lastCalledFunction != '') pos.funcName = funk.lastCalledFunction;
				Iris.error("runHaxeFunction: HScript has not been initialized yet! Use \"runHaxeCode\" to initialize it", pos);
			}
			return null;
		});
		// This function is unnecessary because import already exists in HScript as a native feature
		funk.addLocalCallback("addHaxeLibrary", function(libName:String, ?libPackage:String = '') {
			var str:String = '';
			if (libPackage.length > 0)
				str = libPackage + '.';
			else if (libName == null)
				libName = '';

			var full:String = str + libName;
			if (CLASS_REDIRECTS.exists(full))
				full = CLASS_REDIRECTS.get(full);

			var c:Dynamic = Type.resolveClass(full);
			if (c == null)
				c = Type.resolveEnum(full);

			if (funk.hscript == null)
				initHaxeModule(funk);

			var pos:HScriptInfos = cast funk.hscript.interp.posInfos();
			pos.showLine = false;
			if (funk.lastCalledFunction != '')
				 pos.funcName = funk.lastCalledFunction;

			try {
				if (c != null)
					funk.hscript.set(libName, c);
			}
			catch (e:IrisError) {
				Iris.error(Printer.errorToString(e, false), pos);
			}
			FunkinLua.lastCalledScript = funk;
			if (FunkinLua.getBool('luaDebugMode') && FunkinLua.getBool('luaDeprecatedWarnings'))
				Iris.warn("addHaxeLibrary is deprecated! Import classes through \"import\" in HScript!", pos);
		});
	}
	#end

	override function call(funcToRun:String, ?args:Array<Dynamic>):IrisCall {
		if (funcToRun == null || interp == null) return null;

		try {
			var func:Dynamic = interp.variables.get(funcToRun); // single lookup instead of exists()+get()
			if (func == null) {
				Iris.error('No function named: $funcToRun', this.interp.posInfos());
				return null;
			}
			final ret = Reflect.callMethod(null, func, args ?? []);
			_callResult.funName = funcToRun;
			_callResult.signature = func;
			_callResult.returnValue = ret;
			return _callResult;
		}
		catch(e:IrisError) {
			var pos:HScriptInfos = cast this.interp.posInfos();
			pos.funcName = funcToRun;
			#if LUA_ALLOWED
			if (parentLua != null)
			{
				pos.isLua = true;
				if (parentLua.lastCalledFunction != '') pos.funcName = parentLua.lastCalledFunction;
			}
			#end
			Iris.error(Printer.errorToString(e, false), pos);
		}
		return null;
	}

	override public function destroy()
	{
		origin = null;
		#if LUA_ALLOWED parentLua = null; #end
		super.destroy();
	}

	function set_varsToBring(values:Any) {
		if (varsToBring != null)
			for (key in Reflect.fields(varsToBring))
				if (exists(key.trim()))
					interp.variables.remove(key.trim());

		if (values != null)
		{
			for (key in Reflect.fields(values))
			{
				key = key.trim();
				set(key, Reflect.field(values, key));
			}
		}

		return varsToBring = values;
	}
}

class CustomFlxColor {
	public static var TRANSPARENT(default, null):Int = FlxColor.TRANSPARENT;
	public static var BLACK(default, null):Int = FlxColor.BLACK;
	public static var WHITE(default, null):Int = FlxColor.WHITE;
	public static var GRAY(default, null):Int = FlxColor.GRAY;

	public static var GREEN(default, null):Int = FlxColor.GREEN;
	public static var LIME(default, null):Int = FlxColor.LIME;
	public static var YELLOW(default, null):Int = FlxColor.YELLOW;
	public static var ORANGE(default, null):Int = FlxColor.ORANGE;
	public static var RED(default, null):Int = FlxColor.RED;
	public static var PURPLE(default, null):Int = FlxColor.PURPLE;
	public static var BLUE(default, null):Int = FlxColor.BLUE;
	public static var BROWN(default, null):Int = FlxColor.BROWN;
	public static var PINK(default, null):Int = FlxColor.PINK;
	public static var MAGENTA(default, null):Int = FlxColor.MAGENTA;
	public static var CYAN(default, null):Int = FlxColor.CYAN;

	public static function fromInt(Value:Int):Int 
		return cast FlxColor.fromInt(Value);

	public static function fromRGB(Red:Int, Green:Int, Blue:Int, Alpha:Int = 255):Int
		return cast FlxColor.fromRGB(Red, Green, Blue, Alpha);

	public static function fromRGBFloat(Red:Float, Green:Float, Blue:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromRGBFloat(Red, Green, Blue, Alpha);

	public static inline function fromCMYK(Cyan:Float, Magenta:Float, Yellow:Float, Black:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromCMYK(Cyan, Magenta, Yellow, Black, Alpha);

	public static function fromHSB(Hue:Float, Sat:Float, Brt:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromHSB(Hue, Sat, Brt, Alpha);

	public static function fromHSL(Hue:Float, Sat:Float, Light:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromHSL(Hue, Sat, Light, Alpha);

	public static function fromString(str:String):Int
		return cast FlxColor.fromString(str);
}

class CastNoteProxy {
var raw:Dynamic;
public function new(raw:Dynamic) { this.raw = raw; }
public function get(field:String):Dynamic return psychlua.LuaUtils.getGroupStuff(raw, field);
public function set(field:String, val:Dynamic):Dynamic return psychlua.LuaUtils.setGroupStuff(raw, field, val);
}

class CastNoteArrayProxy {
public var length(get, never):Int;
function get_length():Int return states.PlayState.unspawnNotes != null ? states.PlayState.unspawnNotes.length : 0;
public function new() {}
public function get(index:Int):Dynamic {
if (states.PlayState.unspawnNotes == null || index < 0 || index >= states.PlayState.unspawnNotes.length) return null;
return new CastNoteProxy(states.PlayState.unspawnNotes[index]);
}
public function remove(item:Dynamic):Bool {
if (states.PlayState.unspawnNotes == null) return false;
var raw:Dynamic = Std.isOfType(item, CastNoteProxy) ? @:privateAccess cast(item, CastNoteProxy).raw : item;
psychlua.LuaUtils._noteOverrides.remove(raw);
return states.PlayState.unspawnNotes.remove(raw);
}
public function iterator():Iterator<Dynamic> {
var i = 0;
return {
hasNext: function() return states.PlayState.unspawnNotes != null && i < states.PlayState.unspawnNotes.length,
next: function() return new CastNoteProxy(states.PlayState.unspawnNotes[i++])
};
}
}

class CustomInterp extends crowplexus.hscript.Interp
{
	public var parentInstance(default, set):Dynamic = null;
	private var _instanceFields:Array<String> = [];
	function set_parentInstance(inst:Dynamic):Dynamic
	{
		parentInstance = inst;
		var cls = (inst != null) ? Type.getClass(inst) : null;
		_instanceFields = (cls != null) ? Type.getInstanceFields(cls) : [];
		return inst;
	}

	public function new()
	{
		super();
	}

	override function resolve(id: String): Dynamic {
		if (locals.exists(id)) {
			var l = locals.get(id);
			return l.r;
		}

		if (variables.exists(id)) {
			var v = variables.get(id);
			return v;
		}

		if (imports.exists(id)) {
			var v = imports.get(id);
			return v;
		}

		if(parentInstance != null && _instanceFields.contains(id)) {
			var v = Reflect.getProperty(parentInstance, id);
			return v;
		}

		var resolvedName:String = HScript.CLASS_REDIRECTS.exists(id) ? HScript.CLASS_REDIRECTS.get(id) : id;
		var cls:Dynamic = Type.resolveClass(resolvedName);
		if (cls != null) {
			variables.set(id, cls);
			return cls;
		}

		var enm:Dynamic = Type.resolveEnum(resolvedName);
		if (enm != null) {
			variables.set(id, enm);
			return enm;
		}

		error(EUnknownVariable(id));

		return null;
	}
}
#else
class HScript
{
	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua) {
		funk.addLocalCallback("runHaxeCode", function(codeToRun:String, ?varsToBring:Any = null, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null):Dynamic {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
		funk.addLocalCallback("runHaxeFunction", function(funcToRun:String, ?funcArgs:Array<Dynamic> = null) {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
		funk.addLocalCallback("addHaxeLibrary", function(libName:String, ?libPackage:String = '') {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
	}
	#end
}
#end
