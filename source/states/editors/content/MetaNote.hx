package states.editors.content;

import objects.Note;
import shaders.RGBPalette;
import flixel.util.FlxDestroyUtil;

class MetaNote extends Note
{
	public static var noteTypeTexts:Map<Int, FlxText> = [];
	public static var sustainSpritePool:Array<FlxSprite> = [];
	public static var eventTextPool:Array<FlxText> = [];
	public static var MAX_POOL_SIZE:Int = 64;

	public var isEvent:Bool = false;
	public var songData:Array<Dynamic>;
	public var sustainSprite:FlxSprite;
	public var chartY:Float = 0;
	public var chartNoteData:Int = 0;

	/** Visuals (atlas frames, sustain sprite, RGB shader) are only loaded while the note is in the visible editor window. */
	public var visualsLoaded:Bool = false;
	public var editorGfNote:Bool = false;
	public var editorMustPress:Bool = false;

	var tempCast:CastNote = null;
	public function new(time:Float, data:Int, songData:Array<Dynamic>)
	{
		super();

		tempCast = {
			strumTime: time,
			noteData: data,
			density: 1,
			noteType: "",
			holdLength: 0,
			doOppStuff: false
		}

		this.songData = songData;
		this.strumTime = time;
		this.chartNoteData = data;
		this.noteData = data >= 0 ? data % ChartingState.GRID_COLUMNS_PER_PLAYER : 0;
		this.mustPress = data >= 0 && data < ChartingState.GRID_COLUMNS_PER_PLAYER;
		this.editorMustPress = this.mustPress;
		this.scrollFactor.x = 0;
		this.active = false;
		this.exists = true;
	}

	/** Loads/reloads visual resources for a pooled data shell. */
	public function ensureVisuals():Void
	{
		if(visualsLoaded) return;

		this.editorMustPress = chartNoteData >= 0 && chartNoteData < ChartingState.GRID_COLUMNS_PER_PLAYER;
		tempCast.strumTime = strumTime;
		tempCast.noteData = noteData;
		recycleNote(tempCast);
		inEditor = true;
		mustPress = editorMustPress;
		gfNote = editorGfNote;
		noteType = songData[3];
		scrollFactor.x = 0;
		active = false;
		alpha = 1;
		sustainLength = songData[2] != null ? songData[2] : 0;
		holdEndTime = strumTime + sustainLength;
		_lastZoom = -1;

		updateHitbox();
		if(width > height)
			setGraphicSize(ChartingState.GRID_SIZE);
		else
			setGraphicSize(0, ChartingState.GRID_SIZE);
		updateHitbox();

		dirty = true;
		visualsLoaded = true;
	}

	/** Releases visual resources back to the shared pools; note data stays valid for off-screen use. */
	public function releaseVisuals():Void
	{
		if(!visualsLoaded) return;

		visualsLoaded = false;
		if(sustainSprite != null)
		{
			releaseSustainSprite(sustainSprite);
			sustainSprite = null;
		}
		_noteTypeText = null;
		clipRect = null;
		frames = null;
		alpha = 1;
		colorTransform.redMultiplier = colorTransform.greenMultiplier = colorTransform.blueMultiplier = 1;
		_lastZoom = -1;
		active = false;
		exists = true;
		visible = true;
	}

	static function acquireSustainSprite():FlxSprite
	{
		var s:FlxSprite = sustainSpritePool.pop();
		if(s == null)
		{
			s = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
			s.scrollFactor.x = 0;
		}
		s.exists = true;
		s.visible = true;
		s.alpha = 1;
		s.scrollFactor.x = 0;
		return s;
	}

	static function releaseSustainSprite(s:FlxSprite):Void
	{
		if(s == null) return;
		s.visible = false;
		s.alpha = 0;
		if(sustainSpritePool.length < MAX_POOL_SIZE)
			sustainSpritePool.push(s);
		else
			s.destroy();
	}

	public static function acquireEventText():FlxText
	{
		var t:FlxText = eventTextPool.pop();
		if(t == null)
		{
			t = new FlxText(0, 0, 400, '', 12);
			t.setFormat(ChartingState.getEditorFontPath(), 12, FlxColor.WHITE, RIGHT);
			t.scrollFactor.x = 0;
		}
		t.font = ChartingState.getEditorFontPath();
		t.size = 12;
		t.color = FlxColor.WHITE;
		t.alignment = RIGHT;
		t.text = '';
		t.antialiasing = ClientPrefs.data.antialiasing;
		t.exists = true;
		t.visible = true;
		t.alpha = 1;
		return t;
	}

	public static function releaseEventText(t:FlxText):Void
	{
		if(t == null) return;
		t.visible = false;
		t.alpha = 0;
		t.text = '';
		if(eventTextPool.length < MAX_POOL_SIZE)
			eventTextPool.push(t);
		else
			t.destroy();
	}

	public function changeNoteData(v:Int)
	{
		this.chartNoteData = v; //despite being so arbitrary its sadly needed to fix a bug on moving notes
		this.songData[1] = v;
		this.noteData = v % ChartingState.GRID_COLUMNS_PER_PLAYER;
		this.mustPress = (v < ChartingState.GRID_COLUMNS_PER_PLAYER);
		this.editorMustPress = this.mustPress;

		if(!visualsLoaded) return;

		if(!PlayState.isPixelStage)
			loadNoteAnims();
		else
			loadPixelNoteAnims();

		if(Note.globalRgbShaders.contains(rgbShader.parent)) //Is using a default shader
			rgbShader = new RGBShaderReference(this, Note.initializeGlobalRGBShader(noteData));

		animation.play(Note.colArray[this.noteData % Note.colArray.length] + 'Scroll');
		updateHitbox();
		if(width > height)
			setGraphicSize(ChartingState.GRID_SIZE);
		else
			setGraphicSize(0, ChartingState.GRID_SIZE);

		updateHitbox();
	}

	public function setStrumTime(v:Float)
	{
		this.songData[0] = v;
		this.strumTime = v;
	}

	var _lastZoom:Float = -1;
	public function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1)
	{
		_lastZoom = zoom;
		v = Math.round(v / (stepCrochet / 2)) * (stepCrochet / 2);
		songData[2] = sustainLength = Math.max(Math.min(v, stepCrochet * 128), 0);

		if(!visualsLoaded) return;

		if(sustainLength <= 0)
		{
			if(sustainSprite != null)
			{
				releaseSustainSprite(sustainSprite);
				sustainSprite = null;
			}
			return;
		}

		if(sustainSprite == null)
			sustainSprite = acquireSustainSprite();

		sustainSprite.setGraphicSize(8, Math.max(ChartingState.GRID_SIZE/4, (Math.round((v * ChartingState.GRID_SIZE + ChartingState.GRID_SIZE) / stepCrochet) * zoom) - ChartingState.GRID_SIZE/2));
		sustainSprite.updateHitbox();
	}

	public var hasSustain(get, never):Bool;
	function get_hasSustain() return (!isEvent && sustainLength > 0);

	public function updateSustainToZoom(stepCrochet:Float, zoom:Float = 1)
	{
		if(_lastZoom == zoom) return;
		setSustainLength(sustainLength, stepCrochet, zoom);
	}

	public function updateSustainToStepCrochet(stepCrochet:Float)
	{
		if(_lastZoom < 0) return;
		setSustainLength(sustainLength, stepCrochet, _lastZoom);
	}
	
	var _noteTypeText:FlxText;
	public function findNoteTypeText(num:Int)
	{
		var txt:FlxText = null;
		if(num != 0)
		{
			if(!noteTypeTexts.exists(num))
			{
				txt = new FlxText(0, 0, ChartingState.GRID_SIZE, (num > 0) ? Std.string(num) : '?', 16);
				txt.autoSize = false;
				txt.alignment = CENTER;
				txt.borderStyle = SHADOW;
				txt.shadowOffset.set(2, 2);
				txt.borderColor = FlxColor.BLACK;
				txt.scrollFactor.x = 0;
				txt.font = ChartingState.getEditorFontPath();
				noteTypeTexts.set(num, txt);
			}
			else txt = noteTypeTexts.get(num);
		}
		return (_noteTypeText = txt);
	}

	override function draw()
	{
		if(!visualsLoaded) return;

		if(sustainSprite != null && sustainSprite.exists && sustainSprite.visible && sustainLength > 0)
		{
			sustainSprite.x = this.x + this.width/2 - sustainSprite.width/2;
			sustainSprite.y = this.y + this.height/2;
			sustainSprite.alpha = this.alpha;
			sustainSprite.draw();
		}
		super.draw();

		if(_noteTypeText != null && _noteTypeText.exists && _noteTypeText.visible)
		{
			_noteTypeText.x = this.x + this.width/2 - _noteTypeText.width/2;
			_noteTypeText.y = this.y + this.height/2 - _noteTypeText.height/2;
			_noteTypeText.alpha = this.alpha;
			_noteTypeText.draw();
		}
	}

	override function destroy()
	{
		if(sustainSprite != null)
		{
			releaseSustainSprite(sustainSprite);
			sustainSprite = null;
		}
		super.destroy();
	}
}

class EventMetaNote extends MetaNote
{
	public var eventText:FlxText;
	public function new(time:Float, eventData:Dynamic)
	{
		super(time, -1, eventData);
		this.isEvent = true;
		events = eventData[1];
	}

	override public function ensureVisuals():Void
	{
		if(visualsLoaded) return;

		events = songData[1];
		if(eventText == null) eventText = MetaNote.acquireEventText();
		updateEventText();
		scrollFactor.x = 0;
		active = false;
		exists = true;
		alpha = 1;
		visualsLoaded = true;
	}

	override public function releaseVisuals():Void
	{
		if(!visualsLoaded) return;

		visualsLoaded = false;
		frames = null;
		if(eventText != null)
		{
			MetaNote.releaseEventText(eventText);
			eventText = null;
		}
		active = false;
		exists = true;
		visible = true;
	}

	function loadIcon(){
		if(events.length>1){
			loadGraphic(Paths.image('editors/eventIcon-many'));
		}
		else if(Paths.fileExists('images/editors/events/${events[0][0]}.png',IMAGE)){
			loadGraphic(Paths.image('editors/events/${events[0][0]}'));
		}
		else loadGraphic(Paths.image('editors/eventIcon'));
		setGraphicSize(ChartingState.GRID_SIZE);
		updateHitbox();
	}
	override function draw()
	{
		if(!visualsLoaded) return;

		if(eventText != null && eventText.exists && eventText.visible)
		{
			eventText.y = this.y + this.height/2 - eventText.height/2;
			eventText.alpha = this.alpha;
			eventText.draw();
		}
		super.draw();
	}

	override function setSustainLength(v:Float, stepCrochet:Float, zoom:Float = 1) {}

	public var events:Array<Array<String>>;
	public function updateEventText()
	{
		loadIcon();
		var myTime:Float = Math.floor(this.strumTime);
		if(events.length == 1)
		{
			var event = events[0];
			eventText.text = Language.getPhrase('event_label', 'Event:') + ' ${event[0]} ' + Language.getPhrase('event_time', '($myTime ms)') + '\nValue 1: ${event[1]}\nValue 2: ${event[2]}';
		}
		else if(events.length > 1)
		{
			var eventNames:Array<String> = [for (event in events) event[0]];
			eventText.text = '${events.length} ' + Language.getPhrase('events_label', 'Events') + ' ' + Language.getPhrase('event_time', '($myTime ms)') + ':\n${eventNames.join(', ')}';
		}
		else eventText.text = Language.getPhrase('error_failsafe', 'ERROR FAILSAFE');
	}

	override function destroy()
	{
		if(eventText != null)
		{
			MetaNote.releaseEventText(eventText);
			eventText = null;
		}
		super.destroy();
	}
}
