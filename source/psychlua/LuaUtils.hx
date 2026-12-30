package psychlua;
import flixel.FlxBasic;
import haxe.ds.ObjectMap;

import flixel.FlxState;
import flixel.FlxBasic;
import objects.Character;

import openfl.display.BlendMode;
import Type.ValueType;

import substates.GameOverSubstate;

typedef LuaTweenOptions = {
	type:FlxTweenType,
	startDelay:Float,
	onUpdate:Null<String>,
	onStart:Null<String>,
	onComplete:Null<String>,
	loopDelay:Float,
	ease:EaseFunction
}

class LuaUtils
{
	public static var _noteOverrides:ObjectMap<Dynamic, Map<String, Dynamic>> = new ObjectMap<Dynamic, Map<String, Dynamic>>();
	// Parsed mod settings cache: modName -> Map<saveTag, value>
	public static var _modSettingsCache:Map<String, Map<String, Dynamic>> = new Map<String, Map<String, Dynamic>>();

	public static final Function_Stop:String = "##PSYCHLUA_FUNCTIONSTOP";
	public static final Function_Continue:String = "##PSYCHLUA_FUNCTIONCONTINUE";
	public static final Function_StopLua:String = "##PSYCHLUA_FUNCTIONSTOPLUA";
	public static final Function_StopHScript:String = "##PSYCHLUA_FUNCTIONSTOPHSCRIPT";
	public static final Function_StopAll:String = "##PSYCHLUA_FUNCTIONSTOPALL";

	public static function getLuaTween(options:Dynamic)
	{
		return (options != null) ? {
			type: getTweenTypeByString(options.type),
			startDelay: options.startDelay,
			onUpdate: options.onUpdate,
			onStart: options.onStart,
			onComplete: options.onComplete,
			loopDelay: options.loopDelay,
			ease: getTweenEaseByString(options.ease)
		} : null;
	}

	public static function setVarInArray(instance:Dynamic, variable:String, value:Dynamic, allowMaps:Bool = false):Any
	{
		if(variable == null || instance == null) return value;
		// Fast path: avoid allocating an array for the common "plainName" case.
		var splitProps:Array<String> = variable.indexOf('[') == -1 ? null : variable.split('[');
		if(splitProps != null)
		{
			var target:Dynamic = null;
			if(MusicBeatState.getVariables().exists(splitProps[0]))
			{
				var retVal:Dynamic = MusicBeatState.getVariables().get(splitProps[0]);
				if(retVal != null)
					target = retVal;
			}
			else target = Reflect.getProperty(instance, splitProps[0]);

			for (i in 1...splitProps.length)
			{
				var j:Dynamic = splitProps[i].substr(0, splitProps[i].length - 1);
				if(target == null) return value;

				var isArray:Bool = Std.isOfType(target, Array);
				if(isArray)
				{
					var arr:Array<Dynamic> = cast target;
					var idx:Null<Int> = Std.parseInt(Std.string(j));
					if(idx == null || idx < 0 || idx >= arr.length) return value;
					if(i >= splitProps.length-1) //Last array
					{
						arr[idx] = value;
						return target;
					}
					target = arr[idx];
				}
				else
				{
					if(i >= splitProps.length-1) //Last array
					{
						target[j] = value;
						return target;
					}
					target = target[j];
				}
			}
			return target;
		}

		if(allowMaps && isMap(instance))
		{
			//trace(instance);
			instance.set(variable, value);
			return value;
		}

		if(MusicBeatState.getVariables().exists(variable))
		{
			MusicBeatState.getVariables().set(variable, value);
			return value;
		}
		Reflect.setProperty(instance, variable, value);
		return value;
	}
	public static function getVarInArray(instance:Dynamic, variable:String, allowMaps:Bool = false):Any
	{
		if(variable == null) return null;
		if(instance == PlayState.instance) { switch(variable) { case 'unspawnNotes': return PlayState.unspawnNotes; case 'healthBarBG': return PlayState.instance.healthBar != null ? PlayState.instance.healthBar.bg : null; case 'timeBarBG': return PlayState.instance.timeBar != null ? PlayState.instance.timeBar.bg : null; case 'camFollowPos': return PlayState.instance.camFollow; } }
		if(instance == backend.ClientPrefs && !Reflect.hasField(backend.ClientPrefs, variable) && Reflect.hasField(backend.ClientPrefs.data, variable)) return Reflect.getProperty(backend.ClientPrefs.data, variable);
		if(instance == PlayState.instance && variable == 'unspawnNotes') return PlayState.unspawnNotes;
		// Fast path: avoid allocating an array for the common "plainName" case.
		var splitProps:Array<String> = variable.indexOf('[') == -1 ? null : variable.split('[');
		if(splitProps != null)
		{
			var target:Dynamic = null;
			if(MusicBeatState.getVariables().exists(splitProps[0]))
			{
				var retVal:Dynamic = MusicBeatState.getVariables().get(splitProps[0]);
				if(retVal != null)
					target = retVal;
			}
			else
				target = Reflect.getProperty(instance, splitProps[0]);

			for (i in 1...splitProps.length)
			{
				if(target == null) return null;
				var j:Dynamic = splitProps[i].substr(0, splitProps[i].length - 1);

				if(Std.isOfType(target, Array))
				{
					var arr:Array<Dynamic> = cast target;
					var idx:Null<Int> = Std.parseInt(Std.string(j));
					if(idx == null || idx < 0 || idx >= arr.length) return null;
					target = arr[idx];
				}
				else
					target = target[j];
			}
			return target;
		}
		
		if(allowMaps && isMap(instance))
		{
			//trace(instance);
			return instance.get(variable);
		}

		if(MusicBeatState.getVariables().exists(variable))
		{
			var retVal:Dynamic = MusicBeatState.getVariables().get(variable);
			if(retVal != null)
				return retVal;
		}
		return Reflect.getProperty(instance, variable);
	}

	public static function getModSetting(saveTag:String, ?modName:String = null)
	{
		#if MODS_ALLOWED
		if(FlxG.save.data.modSettings == null) FlxG.save.data.modSettings = new Map<String, Dynamic>();

		// The cache holds the very same Map as FlxG.save.data.modSettings, so values
		// saved by the player still win and settings.json is read from disk at most
		// once per mod per session.
		var settings:Map<String, Dynamic> = _modSettingsCache.get(modName);
		if(settings == null)
		{
			settings = FlxG.save.data.modSettings.get(modName);
			if(settings == null) settings = new Map<String, Dynamic>();
			_modSettingsCache.set(modName, settings);
		}

		var path:String = Paths.mods('$modName/data/settings.json');
		if(NativeFileSystem.exists(path))
		{
			if(!settings.exists(saveTag))
			{
				var data:String = NativeFileSystem.getContent(path);
				try
				{
					//FunkinLua.luaTrace('getModSetting: Trying to find default value for "$saveTag" in Mod: "$modName"');
					var parsedJson:Dynamic = tjson.TJSON.parse(data);
					for (i in 0...parsedJson.length)
					{
						var sub:Dynamic = parsedJson[i];
						if(sub != null && sub.save != null && !settings.exists(sub.save))
						{
							if(sub.type != 'keybind' && sub.type != 'key')
							{
								if(sub.value != null) settings.set(sub.save, sub.value);
							}
							else
							{
								settings.set(sub.save, {keyboard: (sub.keyboard != null ? sub.keyboard : 'NONE'), gamepad: (sub.gamepad != null ? sub.gamepad : 'NONE')});
							}
						}
					}
				}
				catch(e:Dynamic)
				{
					var errorTitle = 'Mod name: ' + Mods.currentModDirectory;
					var errorMsg = 'An error occurred: $e';
					CoolUtil.showPopUp(errorMsg, errorTitle);
					trace('$errorTitle - $errorMsg');
				}
				FlxG.save.data.modSettings.set(modName, settings);
			}
		}
		else
		{
			_modSettingsCache.remove(modName);
			FlxG.save.data.modSettings.remove(modName);
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			PlayState.instance.addTextToDebug('getModSetting: $path could not be found!', FlxColor.RED);
			#else
			FlxG.log.warn('getModSetting: $path could not be found!');
			#end
			return null;
		}

		if(settings.exists(saveTag)) return settings.get(saveTag);

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		PlayState.instance.addTextToDebug('getModSetting: "$saveTag" could not be found inside $modName\'s settings!', FlxColor.RED);
		#else
		FlxG.log.warn('getModSetting: "$saveTag" could not be found inside $modName\'s settings!');
		#end
		#end
		return null;
	}
	
	public static function isMap(variable:Dynamic)
	{
		/*switch(Type.typeof(variable)){
			case ValueType.TClass(haxe.ds.StringMap) | ValueType.TClass(haxe.ds.ObjectMap) | ValueType.TClass(haxe.ds.IntMap) | ValueType.TClass(haxe.ds.EnumValueMap):
				return true;
			default:
				return false;
		}*/

		if(variable == null) return false;
		//trace(variable);//! FlxState implements iterator for Playstate, but we can't use them like MAPs
		try {
			if(variable.exists != null && variable.keyValueIterator != null && !Std.isOfType(variable,FlxState)) return true;
		} catch(e:Dynamic) {}
		return false;
	}

	public static function setGroupStuff(leArray:Dynamic, variable:String, value:Dynamic, ?allowMaps:Bool = false) {
if(leArray == null || variable == null) return value;
var split:Array<String> = variable.split('.');
if(split.length > 1) {
var obj:Dynamic = Reflect.getProperty(leArray, split[0]);
for (i in 1...split.length-1) {
if(obj == null) return value;
obj = Reflect.getProperty(obj, split[i]);
}

leArray = obj;
variable = split[split.length-1];
}
if(leArray == null) return value;

if(leArray != null && !Std.isOfType(leArray, FlxBasic) && Reflect.hasField(leArray, 'strumTime')) {
var nd:Int = Reflect.field(leArray, 'noteData');
switch(variable) {
case 'mustPress':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 8)) : (nd & ~(1 << 8)));
return value;
case 'isSustainNote':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 9)) : (nd & ~(1 << 9)));
return value;
case 'isSustainEnds':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 10)) : (nd & ~(1 << 10)));
return value;
case 'gfNote':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 11)) : (nd & ~(1 << 11)));
return value;
case 'altAnim':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 12)) : (nd & ~(1 << 12)));
return value;
case 'noAnimation' | 'noMissAnimation':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 13)) : (nd & ~(1 << 13)));
return value;
case 'blockHit':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 14)) : (nd & ~(1 << 14)));
return value;
case 'ignoreNote' | 'hitCausesMiss':
Reflect.setField(leArray, 'noteData', value == true ? (nd | (1 << 15)) : (nd & ~(1 << 15)));
return value;
case 'noteData':
Reflect.setField(leArray, 'noteData', (nd & ~3) | (Std.int(value) & 3));
return value;
case 'sustainLength':
Reflect.setField(leArray, 'holdLength', value);
return value;
case 'animSuffix':
if(value == '-alt') Reflect.setField(leArray, 'noteData', nd | (1 << 12));
return value;
}
}

if(allowMaps && isMap(leArray)) leArray.set(variable, value);
else Reflect.setProperty(leArray, variable, value);
return value;
}

public static function getGroupStuff(leArray:Dynamic, variable:String, ?allowMaps:Bool = false):Dynamic {
if(leArray == null || variable == null) return null;
var split:Array<String> = variable.split('.');
if(split.length > 1) {
var obj:Dynamic = Reflect.getProperty(leArray, split[0]);
for (i in 1...split.length-1) {
if(obj == null) return null;
obj = Reflect.getProperty(obj, split[i]);
}

leArray = obj;
variable = split[split.length-1];
}
if(leArray == null) return null;

if(leArray != null && !Std.isOfType(leArray, FlxBasic) && Reflect.hasField(leArray, 'strumTime')) {
var nd:Int = Reflect.field(leArray, 'noteData');
switch(variable) {
case 'mustPress': return (nd & (1 << 8)) != 0;
case 'isSustainNote': return (nd & (1 << 9)) != 0;
case 'isSustainEnds': return (nd & (1 << 10)) != 0;
case 'gfNote': return (nd & (1 << 11)) != 0;
case 'altAnim': return (nd & (1 << 12)) != 0;
case 'noAnimation' | 'noMissAnimation': return (nd & (1 << 13)) != 0;
case 'blockHit': return (nd & (1 << 14)) != 0;
case 'ignoreNote' | 'hitCausesMiss': return (nd & (1 << 15)) != 0 || Reflect.field(leArray, 'noteType') == 'Hurt Note';
case 'noteData': return nd & 3;
case 'sustainLength':
var hl:Dynamic = Reflect.field(leArray, 'holdLength');
return hl != null ? hl : 0;
case 'animSuffix': return ((nd & (1 << 12)) != 0) ? '-alt' : '';
}
}

if(allowMaps && isMap(leArray)) return leArray.get(variable);
return Reflect.getProperty(leArray, variable);
}

	public static function getPropertyLoop(split:Array<String>, ?getProperty:Bool=true, ?allowMaps:Bool = false):Dynamic
	{
		var obj:Dynamic = getObjectDirectly(split[0]);
		var end = split.length;
		if(getProperty) end = split.length-1;

		for (i in 1...end) obj = getVarInArray(obj, split[i], allowMaps);
		return obj;
	}

	public static function getObjectDirectly(objectName:String, ?allowMaps:Bool = false):Dynamic
	{
		switch(objectName)
		{
			case 'this' | 'instance' | 'game':
				return PlayState.instance;
			
			case 'healthBarBG': return PlayState.instance != null && PlayState.instance.healthBar != null ? PlayState.instance.healthBar.bg : null;
			case 'timeBarBG': return PlayState.instance != null && PlayState.instance.timeBar != null ? PlayState.instance.timeBar.bg : null;
			case 'camFollowPos': return PlayState.instance != null ? PlayState.instance.camFollow : null;
			
			
			default:
				var obj:Dynamic = MusicBeatState.getVariables().get(objectName);
				if(obj == null) obj = getVarInArray(MusicBeatState.getState(), objectName, allowMaps);
				return obj;
		}
	}
	
	public static function isOfTypes(value:Any, types:Array<Dynamic>)
	{
		for (type in types)
		{
			if(Std.isOfType(value, type)) return true;
		}
		return false;
	}
	
	public static function getTargetInstance()
	{
		if(PlayState.instance != null) return PlayState.instance.isDead ? GameOverSubstate.instance : PlayState.instance;
		return MusicBeatState.getState();
	}

	public static inline function getLowestCharacterGroup():FlxSpriteGroup
	{
		var group:FlxSpriteGroup = PlayState.instance.gfGroup;
		var pos:Int = PlayState.instance.members.indexOf(group);

		var newPos:Int = PlayState.instance.members.indexOf(PlayState.instance.boyfriendGroup);
		if(newPos < pos)
		{
			group = PlayState.instance.boyfriendGroup;
			pos = newPos;
		}
		
		newPos = PlayState.instance.members.indexOf(PlayState.instance.dadGroup);
		if(newPos < pos)
		{
			group = PlayState.instance.dadGroup;
			pos = newPos;
		}
		return group;
	}
	
	public static function addAnimByIndices(obj:String, name:String, prefix:String, indices:Any = null, framerate:Float = 24, loop:Bool = false)
	{
		var obj:FlxSprite = cast LuaUtils.getObjectDirectly(obj);
		if(obj != null && obj.animation != null)
		{
			if(indices == null)
				indices = [0];
			else if(Std.isOfType(indices, String))
			{
				var strIndices:Array<String> = cast (indices, String).trim().split(',');
				var myIndices:Array<Int> = [];
				for (i in 0...strIndices.length) {
					myIndices.push(Std.parseInt(strIndices[i]));
				}
				indices = myIndices;
			}

			if(prefix != null) obj.animation.addByIndices(name, prefix, indices, '', framerate, loop);
			else obj.animation.add(name, indices, framerate, loop);

			if(obj.animation.curAnim == null)
			{
				var dyn:Dynamic = cast obj;
				if(dyn.playAnim != null) dyn.playAnim(name, true);
				else dyn.animation.play(name, true);
			}
			return true;
		}
		return false;
	}
	
	public static function loadFrames(spr:FlxSprite, image:String, spriteType:String)
	{
		switch(spriteType.toLowerCase().replace(' ', ''))
		{
			//case "texture" | "textureatlas" | "tex":
				//spr.frames = AtlasFrameMaker.construct(image);

			//case "texture_noaa" | "textureatlas_noaa" | "tex_noaa":
				//spr.frames = AtlasFrameMaker.construct(image, null, true);

			case 'aseprite', 'ase', 'json', 'jsoni8':
				spr.frames = Paths.getAsepriteAtlas(image);

			case "packer", 'packeratlas', 'pac':
				spr.frames = Paths.getPackerAtlas(image);

			case 'sparrow', 'sparrowatlas', 'sparrowv2':
				spr.frames = Paths.getSparrowAtlas(image);

			default:
				spr.frames = Paths.getAtlas(image);
		}
	}

	public static function destroyObject(tag:String) {
		var variables = MusicBeatState.getVariables();
		var obj:FlxSprite = variables.get(tag);
		if(obj == null || obj.destroy == null)
			return;

		LuaUtils.getTargetInstance().remove(obj, true);
		obj.destroy();
		variables.remove(tag);
	}

	public static function cancelTween(tag:String) {
		if(!tag.startsWith('tween_')) tag = 'tween_' + LuaUtils.formatVariable(tag);
		var variables = MusicBeatState.getVariables();
		var twn:FlxTween = variables.get(tag);
		if(twn != null)
		{
			twn.cancel();
			twn.destroy();
			variables.remove(tag);
		}
	}

	public static function cancelTimer(tag:String) {
		if(!tag.startsWith('timer_')) tag = 'timer_' + LuaUtils.formatVariable(tag);
		var variables = MusicBeatState.getVariables();
		var tmr:FlxTimer = variables.get(tag);
		if(tmr != null)
		{
			tmr.cancel();
			tmr.destroy();
			variables.remove(tag);
		}
	}

	public static function formatVariable(tag:String)
		return tag.trim().replace(' ', '_').replace('.', '');

	public static function tweenPrepare(tag:String, vars:String) {
		if(tag != null) cancelTween(tag);
		var variables:Array<String> = vars.split('.');
		var sexyProp:Dynamic = LuaUtils.getObjectDirectly(variables[0]);
		if(variables.length > 1) sexyProp = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(variables), variables[variables.length-1]);
		return sexyProp;
	}

	public static function getBuildTarget():String
	{
		#if windows
		#if x86_BUILD
		return 'windows_x86';
		#else
		return 'windows';
		#end
		#elseif linux
		return 'linux';
		#elseif mac
		return 'mac';
		#elseif hl
		return 'hashlink';
		#elseif (html5 || emscripten || nodejs || winjs || electron)
		return 'browser';
		#elseif android
		return 'android';
		#elseif webos
		return 'webos';
		#elseif tvos
		return 'tvos';
		#elseif watchos
		return 'watchos';
		#elseif air
		return 'air';
		#elseif flash
		return 'flash';
		#elseif (ios || iphonesim)
		return 'ios';
		#elseif neko
		return 'neko';
		#elseif switch
		return 'switch';
		#else
		return 'unknown';
		#end
	}

	//buncho string stuffs
	public static function getTweenTypeByString(?type:String = '') {
		switch(type.toLowerCase().trim())
		{
			case 'backward': return FlxTweenType.BACKWARD;
			case 'looping'|'loop': return FlxTweenType.LOOPING;
			case 'persist': return FlxTweenType.PERSIST;
			case 'pingpong': return FlxTweenType.PINGPONG;
		}
		return FlxTweenType.ONESHOT;
	}

	public static function getTweenEaseByString(?ease:String = '') {
		switch(ease.toLowerCase().trim()) {
			case 'backin': return FlxEase.backIn;
			case 'backinout': return FlxEase.backInOut;
			case 'backout': return FlxEase.backOut;
			case 'bouncein': return FlxEase.bounceIn;
			case 'bounceinout': return FlxEase.bounceInOut;
			case 'bounceout': return FlxEase.bounceOut;
			case 'circin': return FlxEase.circIn;
			case 'circinout': return FlxEase.circInOut;
			case 'circout': return FlxEase.circOut;
			case 'cubein': return FlxEase.cubeIn;
			case 'cubeinout': return FlxEase.cubeInOut;
			case 'cubeout': return FlxEase.cubeOut;
			case 'elasticin': return FlxEase.elasticIn;
			case 'elasticinout': return FlxEase.elasticInOut;
			case 'elasticout': return FlxEase.elasticOut;
			case 'expoin': return FlxEase.expoIn;
			case 'expoinout': return FlxEase.expoInOut;
			case 'expoout': return FlxEase.expoOut;
			case 'quadin': return FlxEase.quadIn;
			case 'quadinout': return FlxEase.quadInOut;
			case 'quadout': return FlxEase.quadOut;
			case 'quartin': return FlxEase.quartIn;
			case 'quartinout': return FlxEase.quartInOut;
			case 'quartout': return FlxEase.quartOut;
			case 'quintin': return FlxEase.quintIn;
			case 'quintinout': return FlxEase.quintInOut;
			case 'quintout': return FlxEase.quintOut;
			case 'sinein': return FlxEase.sineIn;
			case 'sineinout': return FlxEase.sineInOut;
			case 'sineout': return FlxEase.sineOut;
			case 'smoothstepin': return FlxEase.smoothStepIn;
			case 'smoothstepinout': return FlxEase.smoothStepInOut;
			case 'smoothstepout': return FlxEase.smoothStepOut;
			case 'smootherstepin': return FlxEase.smootherStepIn;
			case 'smootherstepinout': return FlxEase.smootherStepInOut;
			case 'smootherstepout': return FlxEase.smootherStepOut;
		}
		return FlxEase.linear;
	}

	public static function blendModeFromString(blend:String):BlendMode {
		switch(blend.toLowerCase().trim()) {
			case 'add': return ADD;
			case 'alpha': return ALPHA;
			case 'darken': return DARKEN;
			case 'difference': return DIFFERENCE;
			case 'erase': return ERASE;
			case 'hardlight': return HARDLIGHT;
			case 'invert': return INVERT;
			case 'layer': return LAYER;
			case 'lighten': return LIGHTEN;
			case 'multiply': return MULTIPLY;
			case 'overlay': return OVERLAY;
			case 'screen': return SCREEN;
			case 'shader': return SHADER;
			case 'subtract': return SUBTRACT;
		}
		return NORMAL;
	}
	
	public static function typeToString(type:Int):String {
		#if LUA_ALLOWED
		switch(type) {
			case Lua.LUA_TBOOLEAN: return "boolean";
			case Lua.LUA_TNUMBER: return "number";
			case Lua.LUA_TSTRING: return "string";
			case Lua.LUA_TTABLE: return "table";
			case Lua.LUA_TFUNCTION: return "function";
		}
		if (type <= Lua.LUA_TNIL) return "nil";
		#end
		return "unknown";
	}

	public static function cameraFromString(cam:String):FlxCamera {
		switch(cam.toLowerCase()) {
			case 'camhud' | 'hud': return PlayState.instance.camHUD;
			case 'camother' | 'other': return PlayState.instance.camOther;
		}
		return PlayState.instance.camGame;
	}
}