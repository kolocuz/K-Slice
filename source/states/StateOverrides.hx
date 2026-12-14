package states;

import flixel.FlxState;
import flixel.FlxSubState;
import backend.Mods;
import mikolka.funkin.custom.NativeFileSystem;

/**
 * Mod-defined overrides for engine states and substates.
 *
 * A mod can replace any engine state with an HScript file without touching engine code.
 * The lookup order is:
 *   1. mods/<current mod>/states/<StateName>.hx
 *   2. mods/<global mod>/states/<StateName>.hx  (for every enabled global mod)
 *   3. mods/states/<StateName>.hx               (engine-wide fallback)
 */
class StateOverrides
{
	/** Short class name of a state instance, e.g. "FreeplayState". */
	public static function className(state:FlxState):String
	{
		if (state == null) return null;

		var cls:Class<Dynamic> = Type.getClass(state);
		if (cls == null) return null;

		var fullName:String = Type.getClassName(cls);
		if (fullName == null) return null;

		var dot:Int = fullName.lastIndexOf('.');
		return dot > -1 ? fullName.substr(dot + 1) : fullName;
	}

	/** Replaces an engine substate with its mod HScript override when one exists. */
	public static function resolveSubstate(subState:FlxSubState):FlxSubState
	{
		#if (HSCRIPT_ALLOWED && MODS_ALLOWED)
		if (subState != null && !Std.isOfType(subState, psychlua.CustomSubstate))
		{
			var subName:String = className(subState);
			var overridePath:String = findSubstate(subName);
			if (overridePath != null)
				return new psychlua.CustomSubstate(subName, overridePath);
		}
		#end
		return subState;
	}

	#if (HSCRIPT_ALLOWED && MODS_ALLOWED)
	static var _cache:Map<String, String> = [];

	/** Returns the script path overriding `stateName`, or null when there is none. */
	public static function find(stateName:String):String
	{
		if (stateName == null || stateName.length < 1)
			return null;

		var mod:String = Mods.currentModDirectory != null ? Mods.currentModDirectory : '';
		var key:String = mod + '|' + stateName;
		if (_cache.exists(key))
			return _cache.get(key);

		var candidates:Array<String> = [];
		if (mod.length > 0)
			candidates.push('mods/' + mod + '/states/' + stateName + '.hx');

		for (globalMod in Mods.getGlobalMods())
		{
			var path:String = 'mods/' + globalMod + '/states/' + stateName + '.hx';
			if (!candidates.contains(path))
				candidates.push(path);
		}

		// Engine-wide override that doesn't belong to a specific mod.
		candidates.push('mods/states/' + stateName + '.hx');

		var found:String = null;
		for (path in candidates)
		{
			if (NativeFileSystem.exists(path))
			{
				found = path;
				break;
			}
		}

		_cache.set(key, found);
		return found;
	}

	/** Returns the script path overriding `substateName` in `mods/<mod>/substates/`, or null. */
	public static function findSubstate(substateName:String):String
	{
		if (substateName == null || substateName.length < 1)
			return null;

		var mod:String = Mods.currentModDirectory != null ? Mods.currentModDirectory : '';
		var key:String = 'sub|' + mod + '|' + substateName;
		if (_cache.exists(key))
			return _cache.get(key);

		var candidates:Array<String> = [];
		if (mod.length > 0)
			candidates.push('mods/' + mod + '/substates/' + substateName + '.hx');

		for (globalMod in Mods.getGlobalMods())
		{
			var path:String = 'mods/' + globalMod + '/substates/' + substateName + '.hx';
			if (!candidates.contains(path))
				candidates.push(path);
		}

		// Engine-wide override that doesn't belong to a specific mod.
		candidates.push('mods/substates/' + substateName + '.hx');

		var found:String = null;
		for (path in candidates)
		{
			if (NativeFileSystem.exists(path))
			{
				found = path;
				break;
			}
		}

		_cache.set(key, found);
		return found;
	}

	/** Drops cached paths (call after switching mods or editing mod folders). */
	public static function clearCache():Void
	{
		_cache.clear();
	}
	#end
}
