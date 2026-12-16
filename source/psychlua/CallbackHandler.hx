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
	static var _scriptByState:Map<State, FunkinLua> = new Map<State, FunkinLua>();
	static var _stateCacheVersion:Int = -1;
	// PlayState the cache was built from: outside gameplay (CustomState, a standalone
	// CustomSubstate, PlayState.instance == null) it is rebuilt as an empty map and
	// every lookup misses, so nothing from a destroyed PlayState is ever reused.
	static var _stateCacheGame:PlayState = null;

	static function getScriptForState(l:State):FunkinLua
	{
		var game:PlayState = PlayState.instance;
		if (_stateCacheVersion != scriptListVersion || _stateCacheGame != game)
		{
			_scriptByState.clear();
			if (game != null && game.luaArray != null)
			{
				for (script in game.luaArray)
					if (script != null && script.lua != null) _scriptByState.set(script.lua, script);
			}
			_stateCacheVersion = scriptListVersion;
			_stateCacheGame = game;
		}
		return _scriptByState.get(l);
	}

	public static inline function call(l:State, fname:String):Int
	{
		try
		{
			//trace('calling $fname');
			//Global script functions are looked up in the shared registry first (fast path)
			var cbf:Dynamic = Lua_helper.callbacks.get(fname);

			if(cbf == null)
			{
				//Local functions have the lowest priority
				//This is to prevent a "for" loop being called in every single operation,
				//so that it only loops on reserved/special functions
				var last:FunkinLua = FunkinLua.lastCalledScript;
				if(last != null && last.lua == l) cbf = last.callbacks.get(fname);
				else
				{
					var script:FunkinLua = getScriptForState(l);
					if(script != null) cbf = script.callbacks.get(fname);
					else
					{
						//Fallback linear scan: the cache may not know about this script yet
						var game:PlayState = PlayState.instance;
						if(game != null && game.luaArray != null)
						{
							for (other in game.luaArray)
								if(other != null && other.lua == l)
								{
									cbf = other.callbacks.get(fname);
									break;
								}
						}
					}
				}
			}

			if(cbf == null) return 0;

			var nparams:Int = Lua.gettop(l);
			var args:Array<Dynamic> = [];

			for (i in 0...nparams) {
				args[i] = Convert.fromLua(l, i + 1);
			}

			var ret:Dynamic = null;
			/* return the number of results */

			ret = Reflect.callMethod(null,cbf,args);

			if(ret != null){
				Convert.toLua(l, ret);
				return 1;
			}
		}
		catch(e:haxe.Exception)
		{
			if(Lua_helper.sendErrorsToLua)
			{
				LuaL.error(l, 'CALLBACK ERROR! ${e.details()}');
				return 0;
			}
			throw e;
		}
		return 0;
	}
}
#end
