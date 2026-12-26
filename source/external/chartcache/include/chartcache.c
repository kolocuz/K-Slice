// Native chart cache compression wrapper (desktop only, see Project.xml CHART_CACHE_NATIVE).
// Uses the public-domain LZMA SDK (7-Zip C sources) bundled in include/lzma/.
// Single-threaded build: avoids LzFindMt/Threads dependencies and keeps the
// encoder deterministic; compression runs on the background save/load path.
#define Z7_ST 1
#include "lzma/7zTypes.h"
#include "lzma/Alloc.c"
#include "lzma/CpuArch.c"
#include "lzma/LzFind.c"
#include "lzma/LzFindOpt.c"
#include "lzma/LzmaDec.c"
#include "lzma/LzmaEnc.c"
#include "lzma/LzmaLib.c"

#define CHARTCACHE_PROPS_SIZE 5

// Output format: [5 bytes LZMA properties][LZMA stream].
// Returns total bytes written to dst, or negative on error.
int chartcache_compress(::Array<unsigned char> src, int srcLen, ::Array<unsigned char> dst, int dstCap)
{
	if (srcLen <= 0 || dstCap <= CHARTCACHE_PROPS_SIZE + 16) return -1;
	const unsigned char *srcPtr = (const unsigned char *)src->GetBase();
	unsigned char *dstPtr = (unsigned char *)dst->GetBase();
	if (srcPtr == 0 || dstPtr == 0) return -1;

	size_t destLen = (size_t)(dstCap - CHARTCACHE_PROPS_SIZE);
	size_t propsSize = CHARTCACHE_PROPS_SIZE;
	int res = LzmaCompress(dstPtr + CHARTCACHE_PROPS_SIZE, &destLen,
		srcPtr, (size_t)srcLen,
		dstPtr, &propsSize,
		1,        // level (fast)
		1u << 20, // dictSize 1 MiB
		3, 0, 2,  // lc, lp, pb
		32,       // fb
		1);       // numThreads
	if (res != SZ_OK || propsSize != CHARTCACHE_PROPS_SIZE) return -2;
	return (int)(destLen + CHARTCACHE_PROPS_SIZE);
}

// Input format: [5 bytes LZMA properties][LZMA stream].
// Returns decompressed size, or negative on error.
int chartcache_decompress(::Array<unsigned char> src, int srcLen, ::Array<unsigned char> dst, int dstCap)
{
	if (srcLen <= CHARTCACHE_PROPS_SIZE || dstCap <= 0) return -1;
	const unsigned char *srcPtr = (const unsigned char *)src->GetBase();
	unsigned char *dstPtr = (unsigned char *)dst->GetBase();
	if (srcPtr == 0 || dstPtr == 0) return -1;

	size_t destLen = (size_t)dstCap;
	SizeT inLen = (SizeT)(srcLen - CHARTCACHE_PROPS_SIZE);
	int res = LzmaUncompress(dstPtr, &destLen,
		srcPtr + CHARTCACHE_PROPS_SIZE, &inLen,
		srcPtr, CHARTCACHE_PROPS_SIZE);
	if (res != SZ_OK) return -2;
	return (int)destLen;
}
