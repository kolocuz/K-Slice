package backend;

import haxe.ds.Vector;

/**
 * Minimal growable flat Int buffer used by the streaming chart parser.
 * Backed by haxe.ds.Vector with doubling growth; no boxing, no Array<Dynamic>.
 */
class IBuf
{
	public var data:Vector<Int>;
	public var len:Int = 0;

	public function new(cap:Int = 16)
		data = new Vector(cap < 16 ? 16 : cap);

	public inline function push(v:Int):Void
	{
		if (len == data.length) grow();
		data[len++] = v;
	}

	public inline function get(i:Int):Int
		return data[i];

	function grow():Void
	{
		var n = new Vector(data.length * 2);
		Vector.blit(data, 0, n, 0, len);
		data = n;
	}
}
