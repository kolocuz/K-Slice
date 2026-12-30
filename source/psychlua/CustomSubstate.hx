package psychlua;

import flixel.FlxObject;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
#end

class CustomSubstate extends MusicBeatSubstate
{
	public static var name:String = 'unnamed';
	public static var instance:CustomSubstate;

	/** Optional HScript file, used when a mod overrides an engine substate. */
	public var scriptPath:String = null;
	#if HSCRIPT_ALLOWED
	public var script:Iris = null;
	var started:Bool = false;
	#end

	// Reused between frames for onCustomSubstateUpdate / ...Post (instance field:
	// a substate may be opened from inside another substate's callback)
	var _updateArgs:Array<Dynamic> = [];

	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;
		Lua_helper.add_callback(lua, "openCustomSubstate", openCustomSubstate);
		Lua_helper.add_callback(lua, "closeCustomSubstate", closeCustomSubstate);
		Lua_helper.add_callback(lua, "insertToCustomSubstate", insertToCustomSubstate);
	}
	#end
	
	public static var pausedGame:Bool = false;
	private var savedFollowLerp:Float = 0.1;
	private var didPauseGame:Bool = false;

	public static function openCustomSubstate(name:String, ?pauseGame:Bool = false)
	{
		if(PlayState.instance == null)
		{
			trace('CustomSubstate: no PlayState to open "$name" in');
			return;
		}

		if(instance != null)
		{
			closeCustomSubstate();
			if(PlayState.instance != null && PlayState.instance.subState != null)
				PlayState.instance.resetSubState();
		}

		var startedPause:Bool = false;
		var previousFollowLerp:Float = 0.1;
		if(pauseGame && !pausedGame)
		{
			startedPause = true;
			pausedGame = true;
			if (FlxG.camera != null)
			{
				previousFollowLerp = FlxG.camera.followLerp;
				FlxG.camera.followLerp = 0;
			}
			PlayState.instance.persistentUpdate = false;
			PlayState.instance.persistentDraw = true;
			PlayState.instance.paused = true;
			if(FlxG.sound.music != null)
				FlxG.sound.music.pause();
			if(PlayState.instance.vocals != null)
				PlayState.instance.vocals.pause();
		}
		instance = new CustomSubstate(name);
		instance.didPauseGame = startedPause;
		instance.savedFollowLerp = previousFollowLerp;
		PlayState.instance.openSubState(instance);
	}

	public static function closeCustomSubstate()
	{
		if(instance != null && PlayState.instance != null)
		{
			PlayState.instance.closeSubState();
			instance = null;
			return true;
		}
		return false;
	}

	public static function insertToCustomSubstate(tag:String, ?pos:Int = -1)
	{
		if(instance != null && PlayState.instance != null)
		{
			var tagObject:FlxObject = cast (MusicBeatState.getVariables().get(tag), FlxObject);

			if(tagObject != null)
			{
				if(pos < 0) instance.add(tagObject);
				else instance.insert(pos, tagObject);
				return true;
			}
		}
		return false;
	}
	
	#if TOUCH_CONTROLS_ALLOWED
	public static function insertLuaTpad(?pos:Int = -1)
	{
		if(instance != null && PlayState.instance != null)
		{
			var tagObject:FlxObject = PlayState.instance.luaTouchPad;

			if(tagObject != null)
			{
				if(pos < 0) instance.add(tagObject);
				else instance.insert(pos, tagObject);
				return true;
			}
		}
		return false;
	}	
	#end

	override function create()
	{
		instance = this;
		if(PlayState.instance != null)
		{
			PlayState.instance.setOnHScript('customSubstate', instance);
			PlayState.instance.callOnScripts('onCustomSubstateCreate', [name]);
		}

		super.create();
		#if HSCRIPT_ALLOWED
		runScript();
		#end

		if(PlayState.instance != null)
			PlayState.instance.callOnScripts('onCustomSubstateCreatePost', [name]);
	}
	
	public function new(name:String, ?scriptPath:String = null)
	{
		CustomSubstate.name = name;
		this.scriptPath = scriptPath;
		if(PlayState.instance != null)
			PlayState.instance.setOnHScript('customSubstateName', name);
		super();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
	}

	#if HSCRIPT_ALLOWED
	function runScript():Void
	{
		if(scriptPath == null || scriptPath.length == 0)
			return;

		try
		{
			var vars:Map<String, Dynamic> = [
				'customSubstate' => this,
				'customSubstateName' => name
			];
			script = states.CustomState.createScript(scriptPath, this, vars);
			started = true;
			callScript('onCreate');
			callScript('onCreatePost');
		}
		catch(e:Dynamic)
		{
			trace('CustomSubstate: failed to run "$scriptPath": $e');
			script = null;
			started = false;
		}
	}

	function hasFunction(func:String):Bool
	{
		return script != null && started && script.exists(func) && Reflect.isFunction(script.get(func));
	}

	function callScript(func:String, ?args:Array<Dynamic>):Dynamic
	{
		if(!hasFunction(func))
			return null;

		try
		{
			var res:Dynamic = script.call(func, args);
			return res == null ? null : res.returnValue;
		}
		catch(e:Dynamic)
		{
			trace('CustomSubstate ($scriptPath) error in $func: $e');
			return null;
		}
	}
	#end

	override function update(elapsed:Float)
	{
		#if HSCRIPT_ALLOWED
		callScript('onUpdate', [elapsed]);
		#end

		if(PlayState.instance != null)
		{
			// Reused array: avoids allocating a new one every frame for each callback
			_updateArgs.resize(0);
			_updateArgs.push(name);
			_updateArgs.push(elapsed);
			PlayState.instance.callOnScripts('onCustomSubstateUpdate', _updateArgs);
		}

		super.update(elapsed);

		if(PlayState.instance != null)
			PlayState.instance.callOnScripts('onCustomSubstateUpdatePost', _updateArgs);

		#if HSCRIPT_ALLOWED
		callScript('onUpdatePost', [elapsed]);
		#end
	}

	override function destroy()
	{
		#if HSCRIPT_ALLOWED
		if(script != null)
		{
			try
			{
				callScript('onDestroy');
				script.destroy();
			}
			catch(e:Dynamic) {}

			script = null;
		}
		started = false;
		#end

		if(PlayState.instance != null)
		{
			PlayState.instance.callOnScripts('onCustomSubstateDestroy', [name]);
			PlayState.instance.setOnHScript('customSubstate', null);
			PlayState.instance.setOnHScript('customSubstateName', 'unnamed');
			if(didPauseGame)
			{
				didPauseGame = false;
				pausedGame = false;
				if (FlxG.camera != null) FlxG.camera.followLerp = savedFollowLerp;
				PlayState.instance.persistentUpdate = true;
				PlayState.instance.persistentDraw = true;
				PlayState.instance.paused = false;
				if(FlxG.sound.music != null)
					FlxG.sound.music.resume();
				if(PlayState.instance.vocals != null)
					PlayState.instance.vocals.resume();
				if(PlayState.instance.opponentVocals != null)
					PlayState.instance.opponentVocals.resume();
			}
		}

		instance = null;
		name = 'unnamed';
		super.destroy();
	}
}
