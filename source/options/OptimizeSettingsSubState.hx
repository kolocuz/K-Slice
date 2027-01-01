package options;

class OptimizeSettingsSubState extends BaseOptionsMenu
{
	var limitCount:Option;
	var cacheCount:Option;

	public static final SORT_PATTERN:Array<String> = [
		'Never',
		'After Note Spawned',
		'After Note Processed',
		'After Note Finalized',
		'Reversed',
		'Chaotic',
		'Random',
		'Shuffle',
	];

	public function new()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Optimizations Menu", null);
		#end
		
		title = 'Optimizations';
		rpcTitle = 'Optimization Settings Menu'; //for Discord Rich Presence

		//Working in Progress!
        var option:Option = new Option('Work in Progress', //Name
			"Make changes at your own risk.", //Description
			'openDoor', //Save data variable name
			STRING,
			['!']); //Variable type
		addOption(option);

        var option:Option = new Option('Show Notes',
			"If unchecked, appearTime is set to 0.\nAll notes will be processed as skipped notes.\nBotplay is forced on.",
			'showNotes',
			BOOL);
		addOption(option);

        var option:Option = new Option('Show Notes again after Skip',
			"If checked, it tries to prevent notes from showing only halfway through.",
			'showAfter',
			BOOL);
		addOption(option);

        var option:Option = new Option('Keep Notes in Screen',
		 	"If checked, notes will display from top to bottom, even if they are skippable.\nIf unchecked, it improves performance, especially if a lot of notes are displayed.",
		 	'keepNotes',
		 	BOOL);
		addOption(option);
		
        var option:Option = new Option('Note Sorting:',
			"If not set to 'Never', the notes array is sorted every frame when notes are added.\nUsing 'Never' improves performance, especially if a lot of notes are displayed.\nDefault: \"After Note Finalized\"",
			'sortNotes',
			STRING,
			SORT_PATTERN); //Variable type
		addOption(option);

        var option:Option = new Option('Faster Sort',
			"If checked, only visible notes will be sorted.",
			'fastSort',
			BOOL);
		addOption(option);

		var option:Option = new Option('Better Recycling',
			"If checked, the game will use NoteGroup's recycle system.\nIt boosts game performance massively.",
			'betterRecycle',
			BOOL);
		addOption(option);

		var option:Option = new Option('Max Notes Shown:',
			"What should be the max amount of notes rendered onscreen? To remove this limit, set the value to 0.",
			'limitNotes',
			INT);
		option.scrollSpeed = 30;
		option.minValue = 0;
		option.maxValue = 99999;
		option.changeValue = 1;
		option.decimals = 0;
		option.onChange = onChangeLimitCount;
		limitCount = option;
		addOption(option);

		var option:Option = new Option('Overlapped Threshold:',
			"Hides overlapped notes which can't be easily noticed by pixels according to the value.",
			'hideOverlapped',
			FLOAT);
		option.displayFormat = "%v pixels";
		option.scrollSpeed = 10.0;
		option.minValue = 0.0;
		option.maxValue = 10.0;
		option.changeValue = 0.1;
		option.decimals = 1;
		addOption(option);

        var option:Option = new Option('Process Notes before Spawning',
			"If checked, the game processes notes before spawning any.\nIt boosts game performance massively.\nIt is recommended to enable this option.",
			'processFirst',
			BOOL);
		addOption(option);

        var option:Option = new Option('Note Skipping',
			"If checked, the game can skip notes.\nIt boosts game performance massively, but only in specific scenarios.\nIf you don't understand, enable this.",
			'skipSpawnNote',
			BOOL);
		addOption(option);

		var option:Option = new Option('Bulk Skipping',
			"If checked, enables bulk skipping.\nIt boosts game performance a lot, especially when handling millions of NPS.\nIf you don't understand, enable this.",
			'bulkSkip',
			BOOL);
		addOption(option);

        var autoOption:Option = new Option('Auto Spawn Limit',
			"If checked, dynamically keeps the spawning time limit at a safe budget:\nstarts at 72% of the target frame (12 ms at 60 FPS) and can rise up to 90%\nwhen notes need more headroom and frame times stay stable. Backs off to 72% if frame times worsen.\nIgnored when Spawning Time Limit is 0.",
			'autoSpawnLimit',
			BOOL);
		autoOption.isLocked = function() return ClientPrefs.data.ffmpegMode;
		autoOption.lockedDescription = 'Auto Spawn Limit is disabled while Game Renderer is enabled.';
		addOption(autoOption);

        var limitOption:Option = new Option('Spawning Time Limit:',
			"Max time per frame spent spawning notes (in ms).\nSet to 0 to disable the limit.\nAlso acts as a hard maximum when Auto Spawn Limit is checked.",
			'breakTimeLimit',
			FLOAT);
		limitOption.displayFormat = "%v ms";
		limitOption.scrollSpeed = 10.0;
		limitOption.minValue = 0.0;
		limitOption.maxValue = 50.0;
		limitOption.changeValue = 0.5;
		limitOption.decimals = 1;
		limitOption.isLocked = function() return ClientPrefs.data.autoSpawnLimit || ClientPrefs.data.ffmpegMode;
		limitOption.lockedDescription = 'Spawning Time Limit is managed while Auto Spawn Limit or Game Renderer is enabled.';
		addOption(limitOption);

		var adaptiveOption:Option = new Option('Adaptive Spawn Time',
			"If checked, lowers the spawning budget during sustained frame lag\n(never below 0.2 ms) and recovers when frame times are stable.\nCan use up to 90% of frame time when there is spare headroom.\nIgnores isolated frame spikes. Ignored when Spawning Time Limit is 0.",
			'adaptiveSpawnTime',
			BOOL);
		adaptiveOption.isLocked = function() return ClientPrefs.data.ffmpegMode;
		adaptiveOption.lockedDescription = 'Adaptive Spawn Time is disabled while Game Renderer is enabled.';
		addOption(adaptiveOption);

        var option:Option = new Option('Insta-Check Spawned Notes',
			"If checked, it judges whether or not to do hit logic\nimmediately after a note is spawned. It boosts game performance massively,\nbut only in specific scenarios. If you don't understand, enable this.",
			'optimizeSpawnNote',
			BOOL);
		addOption(option);

        var option:Option = new Option('noteHitPreEvents',
			"If unchecked, the game will not send any noteHitPreEvent on Lua/HScript.",
			'noteHitPreEvent',
			BOOL);
		addOption(option);

        var option:Option = new Option('noteHitEvents',
			"If unchecked, the game will not send any noteHitEvent on Lua/HScript.\nNot recommended to disable this option.",
			'noteHitEvent',
			BOOL);
		addOption(option);

		var option:Option = new Option('spawnNoteEvents',
			"If unchecked, the game will not send spawn event\non Lua/HScript for spawned notes. Improves performance.",
			'spawnNoteEvent',
			BOOL);
		addOption(option);

        var option:Option = new Option('noteHitEvents for stages',
			"If unchecked, the game will not send any noteHitEvent on stage.\nNot recommended to disable this option for vanilla stages.",
			'noteHitStage',
			BOOL);
		addOption(option);

		var option:Option = new Option('noteHitEvents for Skipped Notes',
			"If unchecked, the game will not send any hit event\non Lua/HScript for skipped notes. Improves performance.",
			'skipNoteEvent',
			BOOL);
		addOption(option);

        var option:Option = new Option('Disable Garbage Collector',
			"If checked, the GC stays off for the whole game\nand runs manually only on transitions.",
			'disableGC',
			BOOL);
		option.onChange = function() {
			#if cpp
			if (ClientPrefs.data.disableGC) {
				mikolka.funkin.utils.MemoryUtil.collect(false);
				mikolka.funkin.utils.MemoryUtil.disable();
			} else {
				mikolka.funkin.utils.MemoryUtil.enable();
				mikolka.funkin.utils.MemoryUtil.collect(false);
			}
			#end
		};
		addOption(option);

        var option:Option = new Option('Smooth Song Position',
			'If enabled, it reduces stuttering in gameplay,\nin exchange for possibly causing problems with scripts.',
			'vsliceSongPosition',
			BOOL);
		addOption(option);

        var option:Option = new Option('Preview Whole Song in New Freeplay',
			'If enabled, it will load the ENTIRE instrumental of every song in the new Freeplay State.\nVery CPU Intensive.',
			'vsliceLoadInstAll',
			BOOL);
		addOption(option);

        var option:Option = new Option('Cache Charts',
			'If enabled (default), chart files are cached in RAM after the first load\nfor instant re-entry. Disable to keep RAM usage flat on huge spam charts.',
			'cacheAllowed',
			BOOL);
		addOption(option);

        super();
    }

	function onChangeLimitCount(){
		limitCount.scrollSpeed = interpolate(30, 50000, (holdTime - 0.5) / 10, 3);
	}
}
