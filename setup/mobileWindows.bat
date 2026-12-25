@echo off
cd ..
echo Making the haxelib and setuping folder in same time...
haxelib newrepo
echo Installing dependencies...

: Universal
haxelib git flixel https://github.com/kolocuz/p-slice-1.0-flixel.git kslice --quiet --skip-dependencies
haxelib git grig.audio https://github.com/kolocuz/grig.audio.git kslice --quiet --skip-dependencies
haxelib install tink_core 1.26.0
haxelib git flxanimate https://github.com/kolocuz/FlxAnimate.git --quiet --skip-dependencies
haxelib git funkin.vis https://github.com/FunkinCrew/funkVis 22b1ce089dd924f15cdc4632397ef3504d464e90 --quiet --skip-dependencies
haxelib git hxcpp https://github.com/Psych-Slice/hxcpp.git a6d5f5572dd4f6d8f636c62f5d1fb62045082fa1 --quiet --skip-dependencies

haxelib git flixel-addons https://github.com/kolocuz/flixel-addons.git pslice-dev --quiet --skip-dependencies
haxelib install flixel-tools 1.5.1 --quiet --skip-dependencies
haxelib install hscript-iris 1.1.3 --quiet 
haxelib install tjson 1.4.0 --quiet 

: Specific
haxelib git lime https://github.com/Psych-Slice/lime-mobile.git --quiet
haxelib git openfl https://github.com/FunkinCrew/openfl.git a0df7c3afe360c9af59a76e45007dbf4e53b5131 --quiet --skip-dependencies
haxelib git hxdiscord_rpc https://github.com/MAJigsaw77/hxdiscord_rpc f9353b9edce10f4605d125dd1bda24ac36898bfb --quiet --skip-dependencies
haxelib git hxvlc https://github.com/kolocuz/hxvlc.git pslice-dev --quiet --skip-dependencies
haxelib install extension-haptics 1.0.4 --quiet --skip-dependencies
haxelib git linc_luajit https://github.com/Psych-Slice/linc_luajit-mobile.git --quiet
echo Finished!
