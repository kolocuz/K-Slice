package states.editors.content;

#if sys
import sys.io.File;
import sys.FileSystem;
import sys.thread.Thread;

/**
 * Background chart saver for desktop/sys targets.
 * The JSON string snapshot is taken on the main thread; a worker thread writes
 * path + ".tmp" and swaps it in via sys.FileSystem.rename (old file backed up
 * then removed). Main thread polls poll() and handles UI/fallbacks.
 */
class ChartSaver
{
	public var saving(default, null):Bool = false;
	public var lastError(default, null):String = '';
	public var lastPath(default, null):String = '';

	var done:Bool = false;
	var success:Bool = false;
	var errorText:String = '';

	public function new() {}

	public function save(path:String, data:String):Bool
	{
		if(saving) return false;
		saving = true;
		done = false;
		success = false;
		errorText = '';
		lastError = '';
		lastPath = path;

		Thread.create(function()
		{
			var tmp:String = path + '.tmp';
			var bak:String = path + '.bak';
			var ok:Bool = false;
			var err:String = '';
			try
			{
				File.saveContent(tmp, data);
				if(FileSystem.exists(path))
				{
					if(FileSystem.exists(bak)) FileSystem.deleteFile(bak);
					FileSystem.rename(path, bak);
					try
					{
						FileSystem.rename(tmp, path);
					}
					catch(eInner:Dynamic)
					{
						// Try to restore the original file before reporting the failure.
						try { if(FileSystem.exists(bak) && !FileSystem.exists(path)) FileSystem.rename(bak, path); } catch(eRestore:Dynamic) {}
						throw eInner;
					}
					try { if(FileSystem.exists(bak)) FileSystem.deleteFile(bak); } catch(eBak:Dynamic) {}
				}
				else
				{
					FileSystem.rename(tmp, path);
				}
				ok = true;
			}
			catch(e:Dynamic)
			{
				err = Std.string(e);
				ok = false;
				try { if(FileSystem.exists(tmp)) FileSystem.deleteFile(tmp); } catch(e2:Dynamic) {}
			}
			errorText = err;
			success = ok;
			done = true;
		});
		return true;
	}

	/** Main-thread poll. Returns null while idle/in progress, otherwise the result once. */
	public function poll():Null<Bool>
	{
		if(!saving || !done) return null;
		saving = false;
		done = false;
		if(!success) lastError = errorText;
		return success;
	}
}
#end
