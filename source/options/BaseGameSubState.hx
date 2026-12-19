package options;
#if sys
import mikolka.vslice.components.crash.Logger;
#end
import options.Option;

class BaseGameSubState extends BaseOptionsMenu {
	var logOption:Option;
	var cursorOption:Option;

    public function new() {
        title = Language.getPhrase("vslice_menu","P-Slice settings");
        rpcTitle = "P-Slice settings menu";

        var option:Option = new Option('Use New Freeplay State',
			"If disabled, it uses the legacy Freeplay State instead of K-Slice's new one.",
			'vsliceFreeplay',
			BOOL);
		addOption(option);

        var option:Option = new Option('Freeplay Dynamic Coloring',
			'Enables dynamic freeplay background colors. Disable this if you prefer the original V-Slice freeplay menu colors.',
			'vsliceFreeplayColors',
			BOOL);
		addOption(option);
		#if sys
		var option:Option = new Option('Logging Type',
			"Controls verbosity of the game's logs.",
			'loggingType',
			STRING,
			["None", "Console", "File", "Console & File"]);
		option.onChange = updateLogType;
		addOption(option);
		logOption = option;
		#end
		var option:Option = new Option('Naughtyness',
			'If disabled, some "raunchy content" (such as swearing, etc.) will be disabled.',
			'vsliceNaughtyness',
			BOOL);
		addOption(option);
		var option:Option = new Option('Use Results Screen',
			'If disabled, the game will skip showing the result screen.',
			'vsliceResults',
			BOOL);
		addOption(option);

		var option:Option = new Option('Use P-Slice cursor',
			'If enabled, the game will use the designated cursor for P-Slice instead of the one for V-Slice.',
			'vsliceSystemCursor',
			BOOL);
		option.onChange = changeCursor;
		cursorOption = option;
		addOption(option);

		var option:Option = new Option('Special Freeplay Cards',
			"If disabled, it will force every character to use BF's card. (including pico)",
			'vsliceSpecialCards',
			BOOL);
		addOption(option);

		var option:Option = new Option('Force "New" tag',
			"If enabled, it will force every uncompleted song to show a 'new' tag even if it's disabled",
			'vsliceForceNewTag',
			BOOL);
		addOption(option);
        super();
    }

	function changeCursor() {
		FlxG.mouse.useSystemCursor = !cursorOption.getValue();
	}

	#if sys
	function updateLogType() {
		ClientPrefs.data.loggingType = logOption.getValue();
		Logger.updateLogType();
	}
	#end
}
