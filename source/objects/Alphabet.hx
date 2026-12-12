package objects;

import haxe.Json;

enum Alignment
{
	LEFT;
	CENTERED;
	RIGHT;
}

class Alphabet extends FlxSpriteGroup
{
	public var text(default, set):String;

	public var bold:Bool = false;
	public var letters:Array<AlphaCharacter> = [];

	public var isMenuItem:Bool = false;
	public var targetY:Float = 0;
	public var changeX:Bool = true;
	public var changeY:Bool = true;

	public var alignment(default, set):Alignment = LEFT;
	public var scaleX(default, set):Float = 1;
	public var scaleY(default, set):Float = 1;
	public var rows:Int = 0;

	public var distancePerItem:FlxPoint = FlxPoint.get(20, 120);
	public var startPosition:FlxPoint = FlxPoint.get(0, 0);

	public function new(x:Float, y:Float, text:String = "", ?bold:Bool = true)
	{
		super(x, y);

		this.startPosition.x = x;
		this.startPosition.y = y;
		this.bold = bold;
		this.text = text;

		moves = false;
		immovable = true;
	}

	public function setAlignmentFromString(align:String)
	{
		switch(align.toLowerCase().trim())
		{
			case 'right':
				alignment = RIGHT;
			case 'center' | 'centered':
				alignment = CENTERED;
			default:
				alignment = LEFT;
		}
	}

	private function set_alignment(align:Alignment)
	{
		alignment = align;
		updateAlignment();
		return align;
	}

	var newOffset:Float = 0;
	private function updateAlignment()
	{
		for (letter in letters)
		{
			newOffset = 0;
			switch(alignment)
			{
				case CENTERED:
					newOffset = letter.rowWidth / 2;
				case RIGHT:
					newOffset = letter.rowWidth;
				default:
					newOffset = 0;
			}
	
			letter.offset.x -= letter.alignOffset;
			letter.alignOffset = newOffset * scale.x;
			letter.offset.x += letter.alignOffset;
		}
	}

	private function set_text(newText:String)
	{
		newText = newText.replace('\n', '\n');
		clearLetters();
		createLetters(newText);
		updateAlignment();
		this.text = newText;
		return newText;
	}

	var letter:AlphaCharacter;
	var letterLength:Int;
	public function clearLetters()
	{
		letterLength = letters.length;
		while (letterLength > 0)
		{
			letter = letters[--letterLength];
			if(letter != null)
			{
				letter.kill();
				letters.remove(letter);
				remove(letter);
			}
		}
		letters = [];
		rows = 0;
	}

	var lastX:Float;
	var lastY:Float;
	public function setScale(newX:Float, newY:Null<Float> = null)
	{
		lastX = scale.x;
		lastY = scale.y;
		if(newY == null) newY = newX;
		@:bypassAccessor
			scaleX = newX;
		@:bypassAccessor
			scaleY = newY;

		scale.x = newX;
		scale.y = newY;
		softReloadLetters(newX / lastX, newY / lastY);
	}

	var ratio:Float;
	private function set_scaleX(value:Float)
	{
		if (value == scaleX) return value;

		ratio = value / scale.x;
		scale.x = value;
		scaleX = value;
		softReloadLetters(ratio, 1);
		return value;
	}

	private function set_scaleY(value:Float)
	{
		if (value == scaleY) return value;

		ratio = value / scale.y;
		scale.y = value;
		scaleY = value;
		softReloadLetters(1, ratio);
		return value;
	}

	public function softReloadLetters(ratioX:Float = 1, ratioY:Null<Float> = null)
	{
		if(ratioY == null) ratioY = ratioX;

		for (letter in letters)
		{
			if(letter != null)
			{
				letter.setupAlphaCharacter(
					(letter.x - x) * ratioX + x,
					(letter.y - y) * ratioY + y
				);
			}
		}
	}

	var lerpVal:Float;
	override function update(elapsed:Float)
	{
		if (isMenuItem)
		{
			lerpVal = Math.exp(-elapsed * 9.6);
			if(changeX) x = FlxMath.lerp((targetY * distancePerItem.x) + startPosition.x, x, lerpVal);
			if(changeY) y = FlxMath.lerp((targetY * 1.3 * distancePerItem.y) + startPosition.y, y, lerpVal);
		}
		super.update(elapsed);
	}

	public function snapToPosition()
	{
		if (isMenuItem)
		{
			if(changeX)
				x = (targetY * distancePerItem.x) + startPosition.x;
			if(changeY)
				y = (targetY * 1.3 * distancePerItem.y) + startPosition.y;
		}
	}

	private static var Y_PER_ROW:Float = 85;

	private function createLetters(rawText:String)
	{
		if (AlphaCharacter.loadedAtlases.length == 0)
			AlphaCharacter.loadAlphabetData();

		var consecutiveSpaces:Int = 0;
		var character:String;
		var lowerChar:String;
		var xPos:Float = 0;
		var rowData:Array<Float> = [];

		var spaceChar:Bool;
		var isAlphabet:Bool;
		var off:Float;

		rows = 0;
		for (code in new haxe.iterators.StringIteratorUnicode(rawText))
		{
			character = String.fromCharCode(code);
			if(character != '
')
			{
				spaceChar = (character == " " || (bold && character == "_"));
				if (spaceChar) consecutiveSpaces++;

				lowerChar = AlphaCharacter.toLowerRus(character);
				isAlphabet = AlphaCharacter.isTypeAlphabet(character);
				if (!AlphaCharacter.allLetters.exists(lowerChar) && !spaceChar)
					trace('DBG alphabet skip char="$character" lower="$lowerChar" bold=$bold atlases=' + AlphaCharacter.loadedAtlases.join(','));
				if (AlphaCharacter.allLetters.exists(lowerChar) && (!bold || !spaceChar))
				{
					if (consecutiveSpaces > 0)
					{
						xPos += 28 * consecutiveSpaces * scaleX;
						rowData[rows] = xPos;
						if(!bold && xPos >= FlxG.width * 0.65)
						{
							xPos = 0;
							rows++;
						}
					}
					consecutiveSpaces = 0;

					letter = cast recycle(AlphaCharacter, true);
					letter.scale.x = scaleX;
					letter.scale.y = scaleY;
					letter.rowWidth = 0;

					letter.setupAlphaCharacter(xPos, rows * Y_PER_ROW * scale.y, character, bold);
					@:privateAccess letter.parent = this;

					letter.row = rows;
					off = 0;
					if(!bold) off = 2;
					xPos += letter.width + (letter.letterOffset[0] + off) * scale.x;
					rowData[rows] = xPos;

					add(letter);
					letters.push(letter);
				}
			}
			else
			{
				xPos = 0;
				rows++;
			}
		}

		for (letter in letters)
		{
			letter.rowWidth = rowData[letter.row] / scale.x;
		}

		if(letters.length > 0) rows++;
	}

	override function destroy(){
		distancePerItem.put();
		startPosition.put();
		letters = FlxDestroyUtil.destroyArray(letters);
		active = false;
		super.destroy();
	}
}

typedef Letter = {
	?anim:Null<String>,
	?offsets:Array<Float>,
	?offsetsBold:Array<Float>
}

class AlphaCharacter extends FlxSprite
{
	public var image(default, set):String;

	public static var currentLanguageAtlas:String = 'alphabet';
	public static var loadedAtlases:Array<String> = [];
	public static var modAtlases:Array<String> = [];

	public static var atlasLetterData:Map<String, Map<String, Null<Letter>>> = new Map();
	public static var resolvedAtlas:Map<String, String> = new Map();
	public static var allLetters:Map<String, Null<Letter>> = new Map();

	// Optional per-language case mapping loaded from the "caseMap" field of alphabet jsons.
	// Keys are the source character, values the mapped character.
	public static var caseToLower:Map<String, String> = new Map();
	public static var caseToUpper:Map<String, String> = new Map();

	public static function loadAlphabetData(request:String = 'alphabet')
	{
		loadedAtlases = [];
		modAtlases = [];
		atlasLetterData.clear();
		resolvedAtlas.clear();
		allLetters.clear();
		caseToLower.clear();
		caseToUpper.clear();

		parseAlphabetJson(request, false);

		if (request != 'alphabet')
			parseAlphabetJson('alphabet', false);

		var dirsToScan:Array<String> = [Paths.getPath('images'), Paths.getSharedPath('images')];
		var modDirs:Array<String> = [];

		#if MODS_ALLOWED
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
			modDirs.push(Paths.mods(Mods.currentModDirectory + '/images'));
		for (mod in Mods.getGlobalMods())
			modDirs.push(Paths.mods(mod + '/images'));
		#end

		for (dir in dirsToScan)
			scanDirectoryForAlphabets(dir, false);
		for (dir in modDirs)
			scanDirectoryForAlphabets(dir, true);

		rebuildSearchOrder();
	}

	private static function scanDirectoryForAlphabets(dir:String, isMod:Bool)
	{
		if (!NativeFileSystem.exists(dir) || !NativeFileSystem.isDirectory(dir)) return;

		for (file in NativeFileSystem.readDirectory(dir))
		{
			var name:String = file;
			var slash:Int = name.lastIndexOf('/');
			var bslash:Int = name.lastIndexOf('\\');
			if (slash != -1) name = name.substr(slash + 1);
			if (bslash != -1) name = name.substr(bslash + 1);

			if (name.startsWith('alphabet_') && name.endsWith('.json'))
			{
				var atlasName:String = name.substr(0, name.length - 5);
				parseAlphabetJson(atlasName, isMod);
			}
		}
	}

	private static function parseAlphabetJson(atlasName:String, isMod:Bool)
	{
		if (loadedAtlases.contains(atlasName)) return;

		var path:String = Paths.getPath('images/$atlasName.json');
		if (!NativeFileSystem.exists(path))
		{
			path = Paths.getSharedPath('images/$atlasName.json');
		}
		if (!NativeFileSystem.exists(path))
		{
			if (atlasName != 'alphabet') return;
			path = Paths.getPath('images/alphabet.json');
		}

		try
		{
			var data:Dynamic = Json.parse(NativeFileSystem.getContent(path));
			var localMap:Map<String, Null<Letter>> = new Map();

			// Optional case mapping, e.g. "caseMap": { "А": "а", ... } (upper -> lower).
			if (data.caseMap != null)
			{
				for (src in Reflect.fields(data.caseMap))
				{
					var dst:String = Std.string(Reflect.field(data.caseMap, src));
					if (dst == null || dst.length == 0) continue;
					caseToLower.set(src, dst);
					if (!caseToUpper.exists(dst)) caseToUpper.set(dst, src);
				}
			}

			if (data.allowed != null && data.allowed.length > 0)
			{
				for (code in new haxe.iterators.StringIteratorUnicode(data.allowed))
				{
					var char:String = toLowerRus(String.fromCharCode(code));
					if (char != ' ') localMap.set(char, null);
				}
			}

			if (data.characters != null)
			{
				for (char in Reflect.fields(data.characters))
				{
					var letterData = Reflect.field(data.characters, char);
					var firstCode:Int = new haxe.iterators.StringIteratorUnicode(char).next();
					var character:String = toLowerRus(String.fromCharCode(firstCode));
					localMap.set(character, {
						anim: letterData.animation,
						offsets: letterData.normal,
						offsetsBold: letterData.bold
					});
				}
			}

			loadedAtlases.push(atlasName);
			if (isMod) modAtlases.push(atlasName);
			atlasLetterData.set(atlasName, localMap);

			Paths.getSparrowAtlas(atlasName);
		}
		catch(e:Dynamic)
		{
			FlxG.log.error('Error on loading alphabet data ($atlasName): $e');
		}
	}

	public static function rebuildSearchOrder()
	{
		resolvedAtlas.clear();
		allLetters.clear();

		var priorityOrder:Array<String> = [];

		if (currentLanguageAtlas != null && loadedAtlases.contains(currentLanguageAtlas))
			priorityOrder.push(currentLanguageAtlas);

		if (loadedAtlases.contains('alphabet') && !priorityOrder.contains('alphabet'))
			priorityOrder.push('alphabet');

		var sortedMods = modAtlases.copy();
		sortedMods.sort(Reflect.compare);
		for (atlas in sortedMods)
			if (!priorityOrder.contains(atlas)) priorityOrder.push(atlas);

		var sortedRest = loadedAtlases.copy();
		sortedRest.sort(Reflect.compare);
		for (atlas in sortedRest)
			if (!priorityOrder.contains(atlas)) priorityOrder.push(atlas);

		for (atlas in priorityOrder)
		{
			var localMap = atlasLetterData.get(atlas);
			if (localMap == null) continue;

			for (char => letterData in localMap)
			{
				if (!resolvedAtlas.exists(char))
				{
					resolvedAtlas.set(char, atlas);
					allLetters.set(char, letterData);
				}
			}
		}

		if (!allLetters.exists('?'))
			allLetters.set('?', {anim: 'question'});
	}

	var parent:Alphabet;
	public var alignOffset:Float = 0;
	public var letterOffset:Array<Float> = [0, 0];

	public var row:Int = 0;
	public var rowWidth:Float = 0;
	public var character:String = '?';
	public function new()
	{
		super(x, y);
		image = 'alphabet';
		antialiasing = ClientPrefs.data.antialiasing;

		moves = false;
		immovable = true;
	}

	public var curLetter:Letter = null;
	public var isBoldFallback:Bool = false;
	public function setupAlphaCharacter(x:Float, y:Float, ?character:String = null, ?bold:Null<Bool> = null)
	{
		this.x = x;
		this.y = y;

		if(parent != null)
		{
			if(bold == null)
				bold = parent.bold;
			this.scale.x = parent.scaleX;
			this.scale.y = parent.scaleY;
		}

		if(character != null)
		{
			this.character = character;
			this.isBoldFallback = false;
			var lowercase:String = toLowerUnicode(this.character);

			var targetAtlas:String = resolvedAtlas.exists(lowercase) ? resolvedAtlas.get(lowercase) : 'alphabet';
			curLetter = allLetters.exists(lowercase) ? allLetters.get(lowercase) : allLetters.get('?');

			if (this.image != targetAtlas)
				this.image = targetAtlas;

			var postfix:String = '';
			if(!bold)
			{
				if(isTypeAlphabet(this.character))
					postfix = (lowercase != this.character) ? ' uppercase' : ' lowercase';
				else
					postfix = ' normal';
			}
			else postfix = ' bold';

			var alphaAnim:String = (curLetter != null && curLetter.anim != null) ? curLetter.anim : lowercase;
			var anim:String = alphaAnim + postfix;
			addLetterAnim(anim);

			// Cyrillic in custom atlases often exists in bold only. If the regular
			// animation is missing (or the letter borrowed a Latin glyph), use the
			// bold one and keep its baseline aligned like regular text.
			if(isCyrillic(this.character) && postfix != ' bold')
			{
				var latinBorrowed:Bool = alphaAnim.length > 0 && new haxe.iterators.StringIteratorUnicode(alphaAnim).next() < 0x80;
				if(!animation.exists(anim) || latinBorrowed)
				{
					// Always take the UPPERCASE bold glyph: lowercase Cyrillic is
					// often borrowed from Latin (а→a, н→h, т→t), so "a bold" or
					// "h bold" would draw the wrong letter.
					var boldAnim:String = toUpperUnicode(alphaAnim) + ' bold';
					addLetterAnim(boldAnim);
					if(animation.exists(boldAnim))
					{
						anim = boldAnim;
						isBoldFallback = !bold;
					}
				}
			}

			// Fallback to the uppercase glyph in custom atlases (e.g. "Б bold")
			if(!animation.exists(anim) && isTypeAlphabet(this.character))
			{
				var upperAnim:String = toUpperUnicode(alphaAnim) + postfix;
				addLetterAnim(upperAnim);
				if (animation.exists(upperAnim))
					anim = upperAnim;
			}

			if(!animation.exists(anim) && this.image != 'alphabet')
			{
				this.image = 'alphabet';
				var baseMap = atlasLetterData.get('alphabet');
				var lookupKey:String = (curLetter != null && curLetter.anim != null) ? curLetter.anim : lowercase;
				if (baseMap != null && baseMap.exists(lookupKey))
				{
					curLetter = baseMap.get(lookupKey);
					alphaAnim = (curLetter != null && curLetter.anim != null) ? curLetter.anim : lookupKey;
					anim = alphaAnim + postfix;
				}
				addLetterAnim(anim);
			}

			// Fallback to a scaled-down bold glyph when the atlas has no regular one
			if(!animation.exists(anim) && !bold && isTypeAlphabet(this.character))
			{
				if (this.image != targetAtlas) this.image = targetAtlas;
				anim = toUpperUnicode(alphaAnim) + ' bold';
				addLetterAnim(anim);
				if(animation.exists(anim))
				{
					isBoldFallback = true;
					var fallbackScale:Float = (lowercase != this.character) ? 0.72 : 0.58;
					this.scale.x *= fallbackScale;
					this.scale.y *= fallbackScale;
				}
			}

			if(!animation.exists(anim))
			{
				if (this.image != 'alphabet') this.image = 'alphabet';
				if(postfix != ' bold') postfix = ' normal';
				anim = 'question' + postfix;
				addLetterAnim(anim);
				if(!animation.exists(anim) && animation.exists('question')) anim = 'question';
			}

			if(animation.exists(anim)) animation.play(anim, true);
		}
		updateHitbox();
	}

	inline function addLetterAnim(anim:String)
	{
		if (anim == null || anim.length == 0 || animation.exists(anim)) return;
		animation.addByPrefix(anim, anim + " instance ", 24);
		if (!animation.exists(anim))
			animation.addByPrefix(anim, anim, 24);
	}

	public static function toLowerUnicode(c:String):String
	{
		if (c == null || c.length == 0) return c;
		if (caseToLower.exists(c)) return caseToLower.get(c);
		var code:Int = new haxe.iterators.StringIteratorUnicode(c).next();
		if (code >= 1040 && code <= 1071) return String.fromCharCode(code + 32);
		if (code == 1025) return String.fromCharCode(1105);
		return c.toLowerCase();
	}

	public static function toUpperUnicode(c:String):String
	{
		if (c == null || c.length == 0) return c;
		if (caseToUpper.exists(c)) return caseToUpper.get(c);
		var code:Int = new haxe.iterators.StringIteratorUnicode(c).next();
		if (code >= 1072 && code <= 1103) return String.fromCharCode(code - 32);
		if (code == 1105) return String.fromCharCode(1025);
		return c.toUpperCase();
	}

	inline public static function toLowerRus(c:String):String return toLowerUnicode(c);
	inline public static function toUpperRus(c:String):String return toUpperUnicode(c);

	public static function isCyrillic(c:String):Bool
	{
		if (c == null || c.length == 0) return false;
		var code:Int = new haxe.iterators.StringIteratorUnicode(c).next();
		return (code >= 1040 && code <= 1103) || code == 1025 || code == 1105;
	}

	public static function isTypeAlphabet(c:String):Bool
	{
		if (c == null || c.length == 0) return false;
		var code:Int = new haxe.iterators.StringIteratorUnicode(c).next();
		if ((code >= 1040 && code <= 1103) || code == 1025 || code == 1105) return true;
		return c.toLowerCase() != c.toUpperCase();
	}

	private function set_image(name:String)
	{
		if(image == name && frames != null) return name;

		var lastAnim:String = (animation != null) ? animation.name : null;
		image = name;
		frames = Paths.getSparrowAtlas(name);

		if (parent != null)
		{
			this.scale.x = parent.scaleX;
			this.scale.y = parent.scaleY;
		}
		alignOffset = 0;

		if (lastAnim != null)
		{
			animation.addByPrefix(lastAnim, lastAnim, 24);
			animation.play(lastAnim, true);
			updateHitbox();
		}
		return name;
	}

	public function updateLetterOffset()
	{
		if (animation.curAnim == null) return;

		var add:Float = 110;
		if(animation.curAnim.name.endsWith('bold') && !isBoldFallback)
		{
			if(curLetter != null && curLetter.offsetsBold != null)
			{
				letterOffset[0] = curLetter.offsetsBold[0];
				letterOffset[1] = curLetter.offsetsBold[1];
			}
			add = 70;
		}
		else
		{
			if(curLetter != null && curLetter.offsets != null)
			{
				letterOffset[0] = curLetter.offsets[0];
				letterOffset[1] = curLetter.offsets[1];
			}
		}
		add *= scale.y;
		offset.x += letterOffset[0] * scale.x;
		offset.y += letterOffset[1] * scale.y - (add - height);
	}

	override public function updateHitbox()
	{
		super.updateHitbox();
		updateLetterOffset();
	}

	override function destroy()
	{
		active = false;
		super.destroy();
	}
}
