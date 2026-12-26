package external.chartcache;

#if (cpp && desktop && CHART_CACHE_NATIVE && !mobile)
/**
 * Desktop-only native bridge for chart cache compression (LZMA SDK).
 * Only compiled when Project.xml defines CHART_CACHE_NATIVE (cpp, non-mobile).
 */
@:buildXml('<include name="../../../../source/external/chartcache/build.xml" />')
@:include("chartcache.c")
extern class ChartCacheNative
{
	@:native("chartcache_compress")
	public static function compress(src:Array<cpp.UInt8>, srcLen:Int, dst:Array<cpp.UInt8>, dstCap:Int):Int;

	@:native("chartcache_decompress")
	public static function decompress(src:Array<cpp.UInt8>, srcLen:Int, dst:Array<cpp.UInt8>, dstCap:Int):Int;
}
#else
class ChartCacheNative
{
	public static function compress(src:Dynamic, srcLen:Int, dst:Dynamic, dstCap:Int):Int return -1;
	public static function decompress(src:Dynamic, srcLen:Int, dst:Dynamic, dstCap:Int):Int return -1;
}
#end
