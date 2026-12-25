package mikolka.vslice.components;

import mikolka.compatibility.VsliceOptions;
import flixel.system.FlxAssets;
import flixel.system.ui.FlxSoundTray;
import openfl.display.Bitmap;
import openfl.utils.Assets;
import mikolka.compatibility.funkin.FunkinPath as Paths;

/**
 *  Extends the default flixel soundtray, but with some art
 *  and lil polish!
 *
 *  Gets added to the game in Main.hx, right after FlxGame is new'd
 *  since it's a Sprite rather than Flixel related object
 */
class FunkinSoundTray extends FlxSoundTray
{
  var graphicScale:Float = 0.30;
  var lerpYPos:Float = 0;
  var alphaTarget:Float = 0;

  var volumeMaxSound:String;

  public function new()
  {
    // calls super, then removes all children to add our own
    // graphics
    super();
    removeChildren();

    var bg:Bitmap = new Bitmap(Assets.getBitmapData(Paths.getPath("images/soundtray/volumebox.png", true)));
    bg.scaleX = graphicScale;
    bg.scaleY = graphicScale;
    bg.smoothing = VsliceOptions.ANTIALIASING;
    addChild(bg);

    y = -height;
    visible = false;

    // makes an alpha'd version of all the bars (bar_10.png)
    var backingBar:Bitmap = new Bitmap(Assets.getBitmapData(Paths.getPath("images/soundtray/bars_10.png", true)));
    backingBar.x = 9;
    backingBar.y = 5;
    backingBar.scaleX = graphicScale;
    backingBar.scaleY = graphicScale;
    backingBar.smoothing = VsliceOptions.ANTIALIASING;
    addChild(backingBar);
    backingBar.alpha = 0.4;

    // clear the bars array entirely, it was initialized
    // in the super class
    _bars = [];

    // 1...11 due to how block named the assets,
    // we are trying to get assets bars_1-10
    for (i in 1...11)
    {
      var bar:Bitmap = new Bitmap(Assets.getBitmapData(Paths.getPath("images/soundtray/bars_" + i+".png", true)));
      bar.x = 9;
      bar.y = 5;
      bar.scaleX = graphicScale;
      bar.scaleY = graphicScale;
      bar.smoothing = VsliceOptions.ANTIALIASING;
      addChild(bar);
      _bars.push(bar);
    }

    y = -height;
    screenCenter();

    volumeUpSound = Paths.getPath("sounds/soundtray/Volup.ogg", true);
    volumeDownSound = Paths.getPath("sounds/soundtray/Voldown.ogg", true);
    volumeMaxSound = Paths.getPath("sounds/soundtray/VolMAX.ogg", true);

    trace("Custom tray added!");
  }

  override public function update(MS:Float):Void
  {
    y = MathUtil.coolLerp(y, lerpYPos, 0.1);
    alpha = MathUtil.coolLerp(alpha, alphaTarget, 0.25);

    // Animate sound tray thing
    if (_timer > 0)
    {
      _timer -= (MS / 1000);
      alphaTarget = 1;
    }
    else if (y >= -height)
    {
      lerpYPos = -height - 10;
      alphaTarget = 0;
    }

    if (y <= -height)
    {
      visible = false;
      active = false;

      #if FLX_SAVE
      // Save sound preferences
      if (FlxG.save.isBound)
      {
        FlxG.save.data.mute = FlxG.sound.muted;
        FlxG.save.data.volume = FlxG.sound.volume;
        FlxG.save.flush();
      }
      #end
    }
  }

  /**
   * Makes the little volume tray slide out.
   *
   * @param	up Whether the volume is increasing.
   */
  override public function show(up:Bool = false):Void
  {
    var volume:Float = FlxG.sound.muted ? 0 : FlxG.sound.volume;
    var sound = up ? volumeUpSound : volumeDownSound;
    showAnim(volume, sound);
  }

  /**
   * Flixel's SoundFrontEnd now calls showIncrement/showDecrement (which call
   * showAnim) instead of the deprecated show(). The base showAnim repositions
   * _bars to the default tray layout and calls screenCenter()/updateSize(),
   * which breaks this custom tray, so keep our own presentation here.
   */
  override public function showAnim(volume:Float, ?sound:FlxSoundAsset, duration:Float = 1.0, label:String = "VOLUME"):Void
  {
    _timer = duration;
    lerpYPos = 10;
    visible = true;
    active = true;

    var globalVolume:Int = Math.round(volume * 10);
    if (FlxG.sound.muted)
      globalVolume = 0;

    if (!silent && sound != null)
    {
      if (globalVolume == 10) sound = volumeMaxSound;
      FlxG.sound.load(sound).play();
    }

    for (i in 0..._bars.length)
    {
      _bars[i].visible = i < globalVolume;
    }
  }
}
