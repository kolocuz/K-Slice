package options;

import objects.CheckboxThingie;
import backend.FFMpeg;
import sys.thread.Thread;

class GameRendererSettingsSubState extends BaseOptionsMenu
{
	var fpsOption:Option;
	var bitOption:Option;
	var qualityOption:Option;
	var codecOption:Option;
	var gcRateOption:Option;
	var testOption:Option;

	var messageTextBG:FlxSprite;
	var messageText:FlxText;

	var offTimer:FlxTimer = new FlxTimer();

	var _probeRunning:Bool = false;
	var _probeDone:Bool = false;
	var _probeWorking:Array<String> = null;

	public static var codecList:Array<String> = [
		'H.264',
		'H.264 QSV',
		'H.264 NVENC',
		'H.264 AMF',
		'H.264 VAAPI',
		'H.265',
		'H.265 QSV',
		'H.265 NVENC',
		'H.265 AMF',
		'H.265 VAAPI',
		'VP8',
		'VP8 VAAPI',
		'VP9',
		'VP9 VAAPI',
		'AV1',
		'AV1 NVENC',
		'Raw Mode'
	];

	public static final codecMap:Map<String, String> = [
		'H.264' => 'libx264',
		'H.264 QSV' => 'h264_qsv',
		'H.264 NVENC' => 'h264_nvenc',
		'H.264 AMF' => 'h264_amf',
		'H.264 VAAPI' => 'h264_vaapi',
		'H.265' => 'libx265',
		'H.265 QSV' => 'hevc_qsv',
		'H.265 NVENC' => 'hevc_nvenc',
		'H.265 AMF' => 'hevc_amf',
		'H.265 VAAPI' => 'hevc_vaapi',
		'VP8' => 'libvpx',
		'VP8 VAAPI' => 'vp8_vaapi',
		'VP9' => 'libvpx-vp9',
		'VP9 VAAPI' => 'vp9_vaapi',
		'AV1' => 'libsvtav1',
		'AV1 NVENC' => 'av1_nvenc'
	];

	public function new()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Game Renderer", null);
		#end

		title = 'Game Renderer';
		rpcTitle = 'Game Renderer Settings Menu';

		var option:Option = new Option('Use Game Renderer',
			"If checked, the game will render videos.\nThis forces turn on Botplay and disables the debug menu keys.",
			'ffmpegMode',
			BOOL);
		option.onChange = onChangeRendererMode;
		addOption(option);

		var option:Option = new Option('Garbage Collection Rate',
			"Have GC run automatically based on this option.\nThis is specified by frame count and it forces on GC.\n0 means disabled. Beware of memory leaks!",
			'gcRate',
			INT);
		addOption(option);

		option.minValue = 0;
		option.maxValue = 10000;
		option.scrollSpeed = 60;
		option.decimals = 0;
		option.onChange = onChangeGCRate;
		gcRateOption = option;

		var option:Option = new Option('Run Major Garbage Collection',
			"Increase the GC range and reduce memory usage.\nIt's for the previous option.",
			'gcMain',
			BOOL);
		addOption(option);

		var option:Option = new Option('Video Framerate',
			"What framerate should your videos render at?",
			'targetFPS',
			INT);
		final refreshRate:Int = FlxG.stage.application.window.displayMode.refreshRate;
		option.minValue = 1;
		option.maxValue = 1000;
		option.scrollSpeed = 30;
		option.decimals = 0;
		option.defaultValue = Std.int(FlxMath.bound(refreshRate, option.minValue, option.maxValue));
		option.displayFormat = '%v FPS';
		option.onChange = onChangeFramerate;
		fpsOption = option;
		addOption(option);

		var codecChoices:Array<String> = FFMpeg.getAvailableCodecs();
		if (codecChoices.indexOf(ClientPrefs.data.codec) < 0)
			ClientPrefs.data.codec = FFMpeg.selectBestWorking(codecChoices);

		var option:Option = new Option('Video Codec',
			"Change the video codec here. They all have differences like speed, quality, etc.\nIf you don't know what to choose, leave this on 'H.264'.\nRaw Mode works without ffmpeg and can be encoded later with encode.bat / encode.sh.",
			'codec',
			STRING,
			codecChoices);
		codecOption = option;
		addOption(option);

		var option:Option = new Option('Encode Mode',
			"It's advanced Option.\nSelect the encoding mode you want.\nIgnored in Raw Mode.",
			'encodeMode',
			STRING,
			['CRF/CQP', 'VBR', 'CBR']);
		option.onChange = resetTimeScale;
		addOption(option);

		var option:Option = new Option('Video Bitrate',
			"Set your video bitrate in here.\nIgnored in Raw Mode.",
			'bitrate',
			FLOAT);
		option.minValue = 0.01;
		option.maxValue = 100;
		option.changeValue = 0.01;
		option.scrollSpeed = 3;
		option.decimals = 2;
		option.displayFormat = '%v Mbps';
		bitOption = option;
		option.onChange = onChangeBitrate;
		addOption(option);

		var option:Option = new Option('Video Quality',
			"The quality set here is a constant.\nIgnored in Raw Mode.",
			'constantQuality',
			FLOAT);
		addOption(option);

		option.minValue = 0;
		option.maxValue = 51;
		option.scrollSpeed = 20;
		option.decimals = 1;
		option.displayFormat = '%v';
		qualityOption = option;

		var option:Option = new Option('Unlock Framerate',
			"If checked, the framerate will be uncapped while rendering a song.\nThis does not affect the video framerate!",
			'unlockFPS',
			BOOL);
		addOption(option);

		var option:Option = new Option('Pre Rendering',
			"If checked, frames will render at the start of the update method.\nIf unchecked, It does after processing everything.",
			'preshot',
			BOOL);
		addOption(option);

		var option:Option = new Option('Preview Mode',
			"If checked, the game will skip rendering.\nUse Raw Mode if ffmpeg is not installed.\nIt's for a function for debug too.",
			'previewRender',
			BOOL);
		addOption(option);

		var option:Option = new Option('Test Rendering Each Encoders',
			"Test every encoder to see which ones your GPU is compatible with!\nResults are also used for automatic codec selection.",
			'dummy',
			BOOL);
		option.onChange = testRender;
		option.setValue(false);
		testOption = option;
		addOption(option);

		super();

		messageTextBG = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		messageTextBG.alpha = 0.6;
		messageTextBG.visible = false;
		add(messageTextBG);

		messageText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		messageText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		messageText.scrollFactor.set();
		messageText.visible = false;
		messageText.antialiasing = ClientPrefs.data.antialiasing;
		add(messageText);
	}

	function onChangeGCRate()
	{
		gcRateOption.scrollSpeed = interpolate(30, 1000, (holdTime - 0.5) / 5, 3);
	}

	function onChangeFramerate()
	{
		fpsOption.scrollSpeed = interpolate(30, 1000, (holdTime - 0.5) / 5, 3);
	}

	function onChangeBitrate()
	{
		bitOption.scrollSpeed = interpolate(1, 100, (holdTime - 0.5) / 5, 3);
	}

	function onChangeRendererMode()
	{
		resetTimeScale();
		ClientPrefs.applyRendererSpawnSettings();
	}

	function resetTimeScale()
	{
		FlxG.timeScale = 1;
	}

	function refreshCodecOption()
	{
		var choices:Array<String> = FFMpeg.getAvailableCodecs();
		if (choices.indexOf(ClientPrefs.data.codec) < 0)
			ClientPrefs.data.codec = FFMpeg.selectBestWorking(choices);
		if (codecOption != null)
		{
			codecOption.options = choices;
			var idx:Int = choices.indexOf(ClientPrefs.data.codec);
			codecOption.curOption = idx < 0 ? 0 : idx;
			if (codecOption.child != null) codecOption.child.text = ClientPrefs.data.codec;
		}
	}

	function testRender()
	{
		if (_probeRunning) return;
		_probeRunning = true;
		_probeDone = false;
		_probeWorking = null;

		messageText.visible = true;
		messageTextBG.visible = true;
		messageText.text = "Scanning FFmpeg encoders and GPU...\nPlease wait.";
		messageText.screenCenter(Y);

		Thread.create(function()
		{
			try
			{
				_probeWorking = FFMpeg.probeAll();
			}
			catch (e:Dynamic)
			{
				_probeWorking = ['Raw Mode'];
			}
			_probeDone = true;
		});
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (_probeRunning && _probeDone)
		{
			_probeRunning = false;
			var working:Array<String> = _probeWorking != null ? _probeWorking : ['Raw Mode'];
			var ffmpeg:String = FFMpeg.findFFmpeg();
			ClientPrefs.data.workingCodecs = working;
			ClientPrefs.data.cachedHWHash = FFMpeg.buildHardwareHash(ffmpeg);
			ClientPrefs.data.lastProbeVersion = 2;
			if (working.indexOf(ClientPrefs.data.codec) < 0)
				ClientPrefs.data.codec = FFMpeg.selectBestWorking(working);
			refreshCodecOption();

			var output:String = 'FPS: ${ClientPrefs.data.targetFPS}, Mode: ${ClientPrefs.data.encodeMode}, '
				+ (ClientPrefs.data.encodeMode == "CRF/CQP" ? 'Quality: ${ClientPrefs.data.constantQuality}' : 'Bitrate: ${ClientPrefs.data.bitrate} Mbps') + '\n'
				+ (ffmpeg == null ? 'ffmpeg: not found\n' : 'ffmpeg: $ffmpeg\n')
				+ 'Passed: ${working.length}/${codecList.length}\n'
				+ working.join('\n');
			messageText.text = output;
			messageText.screenCenter(Y);

			try ClientPrefs.saveSettings() catch (e:Dynamic) {}
			FlxG.sound.play(Paths.sound('soundtray/VolMAX'), ClientPrefs.data.sfxVolume);

			if (testOption != null)
			{
				testOption.setValue(false);
				reloadCheckboxes();
			}
		}
	}

	override function changeSelection(delta:Float, usePrecision:Bool = false) {
		super.changeSelection(delta, usePrecision);

		if (messageText != null) {
			if (messageText.visible || messageTextBG.visible) {
				messageText.visible = false;
				messageTextBG.visible = false;
			}
		}
	}
}
