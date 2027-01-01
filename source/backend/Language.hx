package backend;

class Language
{
	public static var defaultLangName:String = 'English (US)'; //en-US
	#if TRANSLATIONS_ALLOWED
	private static var phrases:Map<String, String> = [];
	// Set as soon as a language file actually provides translations. Lets
	// getFileTranslation() skip the trim/lowercase allocations while the phrase
	// table is empty (the default English startup case), which is a hot path
	// because every Paths.image() call goes through it.
	public static var hasPhrases:Bool = false;
	#end

	public static function reloadPhrases()
	{
		#if TRANSLATIONS_ALLOWED
		var langFile:String = ClientPrefs.data.language;
		var loadedText:Array<String> = Mods.mergeAllTextsNamed('data/$langFile.lang');
		//trace(loadedText);

		phrases.clear();
		hasPhrases = false;
		for (num => phrase in loadedText)
		{
			phrase = phrase.trim();
			if(num < 1 && !phrase.contains(':'))
			{
				//First line ignores formatting and shit if the line doesn't have ":" because its language_name
				phrases.set('language_name', phrase.trim());
				continue;
			}

			if(phrase.length < 4 || phrase.startsWith('//')) continue; 

			var n:Int = phrase.indexOf(':');
			if(n < 0) continue;

			var key:String = phrase.substr(0, n).trim().toLowerCase();

			var value:String = phrase.substr(n);
			n = value.indexOf('"');
			if(n < 0) continue;

			//trace("Mapped to " + key);
			phrases.set(key, value.substring(n+1, value.lastIndexOf('"')).replace('\\n', '\n'));
			hasPhrases = true;
		}

		if(!hasPhrases) ClientPrefs.data.language = ClientPrefs.defaultData.language;

		var alphaPath:String = getFileTranslation('images/alphabet');
		if(alphaPath.startsWith('images/')) alphaPath = alphaPath.substr('images/'.length);
		var pngPos:Int = alphaPath.indexOf('.png');
		if(pngPos > -1) alphaPath = alphaPath.substring(0, pngPos);
		AlphaCharacter.loadAlphabetData(alphaPath);
		AlphaCharacter.currentLanguageAtlas = alphaPath;
		AlphaCharacter.rebuildSearchOrder();
		#else
		AlphaCharacter.loadAlphabetData();
		AlphaCharacter.rebuildSearchOrder();
		#end
	}

	static var phraseStr:String;
	inline public static function getPhrase(key:String, ?defaultPhrase:String, values:Array<Dynamic> = null):String
	{
		if(key == null) key = '';
		#if TRANSLATIONS_ALLOWED
		phraseStr = phrases.get(formatKey(key));
		if(phraseStr == null) phraseStr = defaultPhrase;
		#else
		phraseStr = defaultPhrase;
		#end

		if(phraseStr == null) phraseStr = key;
		
		if(values != null)
			for (num => value in values)
				phraseStr = phraseStr.replace('{${num+1}}', value == null ? '' : Std.string(value));

		return phraseStr;
	}

	// More optimized for file loading
	inline public static function getFileTranslation(key:String)
	{
		if(key == null) return '';
		#if TRANSLATIONS_ALLOWED
		// Nothing to look up until a language file provided phrases: avoid the
		// trim()/toLowerCase() string allocations for the common case.
		if(!hasPhrases) return key;
		var str:String = phrases.get(key.trim().toLowerCase());
		if(str != null) key = str;
		#end
		return key;
	}
	
	#if TRANSLATIONS_ALLOWED
	// Compiled once: a regex literal inside the inlined hot path created a new EReg
	// (and its native pcre2 match_data heap frames) on every getPhrase call.
	static final hideChars:EReg = ~/[~&\\\/;:<>#.,'"%?!]/g;
	inline static private function formatKey(key:String)
	{
		return hideChars.replace(key.replace(' ', '_'), '').toLowerCase().trim();
	}
	#end

	#if LUA_ALLOWED
	public static function addLuaCallbacks(lua:State) {
		Lua_helper.add_callback(lua, "getTranslationPhrase", function(key:String, ?defaultPhrase:String, ?values:Array<Dynamic> = null) {
			return getPhrase(key, defaultPhrase, values);
		});

		Lua_helper.add_callback(lua, "getFileTranslation", function(key:String) {
			return getFileTranslation(key);
		});
	}
	#end
}