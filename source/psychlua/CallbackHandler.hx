#if LUA_ALLOWED
package psychlua;

class CallbackHandler
{
	// Version of the script list: bumped whenever a script is added to or removed
	// from PlayState.luaArray. The cache below is validated against it, so it can
	// never go stale.
	public static var scriptListVersion:Int = 0;

	// Cache "Lua state -> the script owning it". Replaces the linear luaArray scan
	// for local callbacks (was O(N) on every call).
	static var _scriptByState:Map<String, FunkinLua> = new Map<String, FunkinLua>();
	static var _stateCacheVersion:Int = -1;
	// PlayState the cache was built from: outside gameplay (CustomState, a standalone
	// CustomSubstate, PlayState.instance == null) it is rebuilt as an empty map and
	// every lookup misses, so nothing from a destroyed PlayState is ever reused.
	static var _stateCacheGame:PlayState = null;

	static function getScriptForState(l:State):FunkinLua
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
		{
			_scriptByState.clear();
			_stateCacheVersion = scriptListVersion;
			_stateCacheGame = null;
			return null;
		}
		if (_stateCacheVersion != scriptListVersion || _stateCacheGame != game)
		{
			_scriptByState.clear();
			if (game.luaArray != null)
			{
				for (script in game.luaArray)
					if (script != null && script.lua != null) _scriptByState.set(Lua_helper.getStateKey(script.lua), script);
			}
			_stateCacheVersion = scriptListVersion;
			_stateCacheGame = game;
		}
		return _scriptByState.get(Lua_helper.getStateKey(l));
	}

	public static inline function call(l:State, fname:String):Int
	{
		if(l == null || fname == null) return 0;

		var script:FunkinLua = FunkinLua.lastCalledScript;
		if(script == null || script.lua != l) script = getScriptForState(l);
		if(script == null)
		{
			//Fallback linear scan: the cache may not know about this script yet
			var game:PlayState = PlayState.instance;
			if(game != null && game.luaArray != null)
			{
				for (other in game.luaArray)
					if(other != null && other.lua == l)
					{
						script = other;
						break;
					}
			}
		}
		if(script != null && (script.closed || script.lua == null)) return 0;

		var luaTop:Int = -1;
		try
		{
			luaTop = Lua.gettop(l);

			//Global script functions are looked up in the shared registry first (fast path)
			var stateCallbacks = Lua_helper.callbacks.get(Lua_helper.getStateKey(l));
			var cbf:Dynamic = stateCallbacks != null ? stateCallbacks.get(fname) : null;
			if(cbf == null && script != null) cbf = script.callbacks.get(fname);
			if(cbf == null) { Lua.settop(l, luaTop); return 0; }

			var nparams:Int = Lua.gettop(l);
			var args:Array<Dynamic> = [];

			for (i in 0...nparams) {
				args[i] = Convert.fromLua(l, i + 1);
			}

			var ret:Dynamic = null;
			/* return the number of results */

			ret = Reflect.callMethod(null,cbf,args);

			// The callback could have closed or stopped its script while running.
			if(script != null && (script.closed || script.lua == null))
			{
				if(l != null && luaTop >= 0) Lua.settop(l, luaTop);
				return 0;
			}
			if(l == null) return 0;

			if(ret != null){
				if(Convert.toLua(l, ret)) return 1;
				Lua.settop(l, luaTop);
				return 0;
			}
			if(luaTop >= 0) Lua.settop(l, luaTop);
		}
		catch(e:Dynamic)
		{
			var msg:String = Std.string(e);
			var errClass:String = '';
			try {
				var eType = Type.getClass(e);
				if(eType != null) errClass = Type.getClassName(eType);
			} catch(_:Dynamic) {}
			var fatal:Bool = msg.indexOf('hxSehException') >= 0 || msg.indexOf('SehException') >= 0
				|| errClass.indexOf('SehException') >= 0;
			if(fatal) return 0;

			if(luaTop >= 0 && l != null) Lua.settop(l, luaTop);
			trace('CALLBACK ERROR ($fname): $msg');
			if(Lua_helper.sendErrorsToLua && l != null)
			{
				LuaL.error(l, 'CALLBACK ERROR! $msg');
				return 0;
			}
		}
		return 0;
	}
}
#end
