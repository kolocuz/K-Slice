#!/bin/bash
# cache v3: haxelib path fixes (grig.audio + nape-haxe4 dev path)
set -e

cd "$(dirname "$0")/.."

echo Making the haxelib and setuping folder in same time...
#haxelib newrepo
echo Installing dependencies...
#Universal
haxelib git flixel https://github.com/kolocuz/p-slice-1.0-flixel.git dev --quiet --skip-dependencies
haxelib git grig.audio https://github.com/kolocuz/grig.audio.git kslice --quiet --skip-dependencies
haxelib git tink_core https://github.com/kolocuz/tink_core.git kslice-fixes --quiet --skip-dependencies
haxelib git flxanimate https://github.com/kolocuz/FlxAnimate.git pslice-dev --quiet --skip-dependencies
haxelib git funkin.vis https://github.com/kolocuz/funkVis.git kslice-fixes --quiet --skip-dependencies
haxelib git hxcpp https://github.com/kolocuz/hxcpp.git funkin --quiet --skip-dependencies
haxelib git flixel-addons https://github.com/kolocuz/flixel-addons.git dev --quiet --skip-dependencies
haxelib install flixel-tools 1.5.1 --quiet --skip-dependencies
haxelib git hscript-iris https://github.com/kolocuz/hscript-iris.git kslice-fixes --quiet --skip-dependencies
haxelib git tjson https://github.com/kolocuz/TJSON.git kslice-fixes --quiet --skip-dependencies
#Specific
haxelib git lime https://github.com/kolocuz/lime.git main --quiet --skip-dependencies
haxelib install openfl 9.4.1 --quiet --skip-dependencies
haxelib git hxdiscord_rpc https://github.com/kolocuz/hxdiscord_rpc.git main --quiet --skip-dependencies
haxelib git hxvlc https://github.com/kolocuz/hxvlc.git main --quiet --skip-dependencies
haxelib install extension-haptics 1.0.4 --quiet --skip-dependencies
haxelib git extension-androidtools https://github.com/kolocuz/extension-androidtools.git main --quiet --skip-dependencies
haxelib git linc_luajit https://github.com/kolocuz/linc_luajit.git master --quiet --skip-dependencies
#Extra Libraries
haxelib git flixel-perspective https://github.com/kolocuz/flixel-perspective.git main --quiet --skip-dependencies
haxelib git flixel3d https://github.com/kolocuz/flixel3d.git main --quiet --skip-dependencies
haxelib git nape-haxe4 https://github.com/kolocuz/nape-haxe4.git master --quiet --skip-dependencies
haxelib dev nape-haxe4 .haxelib/nape-haxe4/git/haxelib
haxelib git haxeui-core https://github.com/kolocuz/haxeui-core.git master --quiet --skip-dependencies
haxelib git haxeui-flixel https://github.com/kolocuz/haxeui-flixel.git master --quiet --skip-dependencies
haxelib git hxmath https://github.com/kolocuz/hxmath.git master --quiet --skip-dependencies
haxelib git hxnoise https://github.com/kolocuz/hxNoise.git master --quiet --skip-dependencies
echo Finished!
