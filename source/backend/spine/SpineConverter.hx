package backend.spine;

#if cpp
/**
 * In-memory binding for spine-converter 1.1.1 C ABI (see tools/spine-converter/).
 * Converts Spine 3.8 / 4.1 / 4.2 / 4.3 skeleton data to runtime 4.2.9 entirely
 * in memory, without writing any files.
 *
 * Struct layouts below are the 64-bit ABI from include/spine_converter.h:
 *   spc_options       40 bytes: uint32 size, 4 pad, char* version,
 *                               int32 format, uint32 flags, uint8* atlas, size_t atlas_len
 *   spc_detect_result 42 bytes: int32 format, char version[32], uint16 major/minor/patch
 */
@:cppFileCode('
#include <stddef.h>
static void *spc_h = NULL;
#ifdef _WIN32
#include <windows.h>
#include <wchar.h>
static void *spc_load(void) {
	void *h = NULL;
	wchar_t buf[4096];
	DWORD n = GetModuleFileNameW(NULL, buf, 4095);
	if (n > 0 && n < 4095) {
		buf[n] = 0;
		wchar_t *s = wcsrchr(buf, 92);
		if (s) {
			*s = 0; wcscat(buf, L"/plugins/spine/spine_converter.dll");
			h = (void *)LoadLibraryW(buf);
			if (h) return h;
			*s = 0; wcscat(buf, L"/plugins/spine_converter.dll");
			h = (void *)LoadLibraryW(buf);
			if (h) return h;
		}
	}
	if (!h) h = (void *)LoadLibraryW(L"plugins/spine/spine_converter.dll");
	if (!h) h = (void *)LoadLibraryW(L"spine_converter.dll");
	if (!h) h = (void *)LoadLibraryW(L"plugins/spine_converter.dll");
	if (!h) h = (void *)LoadLibraryW(L"spc/spine_converter.dll");
	if (!h) h = (void *)LoadLibraryW(L"assets/spc/spine_converter.dll");
	return h;
}
static void *spc_sym(void *h, const char *n) { return h ? (void *)GetProcAddress((HMODULE)h, n) : NULL; }
#else
#include <dlfcn.h>
#include <unistd.h>
#include <string.h>
static void *spc_load(void) {
	void *h = NULL;
	char buf[4096];
	ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
	if (n > 0) {
		buf[n] = 0;
		char *s = strrchr(buf, \'/\');
		if (s) {
			*s = 0; strcat(buf, "/plugins/spine/libspine_converter.so");
			h = dlopen(buf, RTLD_NOW | RTLD_GLOBAL);
			if (h) return h;
			*s = 0; strcat(buf, "/libspine_converter.so");
			h = dlopen(buf, RTLD_NOW | RTLD_GLOBAL);
			if (h) return h;
			*s = 0; strcat(buf, "/plugins/libspine_converter.so");
			h = dlopen(buf, RTLD_NOW | RTLD_GLOBAL);
			if (h) return h;
		}
	}
	if (!h) h = dlopen("./plugins/spine/libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	if (!h) h = dlopen("libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	if (!h) h = dlopen("./libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	if (!h) h = dlopen("./plugins/libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	if (!h) h = dlopen("./spc/libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	if (!h) h = dlopen("./assets/spc/libspine_converter.so", RTLD_NOW | RTLD_GLOBAL);
	return h;
}
static void *spc_sym(void *h, const char *n) { return h ? dlsym(h, n) : NULL; }
#endif
#define SPC_GET(T, N) ((T)spc_sym(spc_h ? spc_h : (spc_h = spc_load()), N))
extern "C" unsigned int spc_wrap_abi(void) {
	typedef unsigned int (*F)(void);
	F f = SPC_GET(F, "spc_abi_version");
	return f ? f() : 0;
}
extern "C" const char *spc_wrap_status_string(int s) {
	typedef const char *(*F)(int);
	F f = SPC_GET(F, "spc_status_string");
	return f ? f(s) : "library not loaded";
}
extern "C" int spc_wrap_detect(const unsigned char *d, size_t n, unsigned char *o) {
	typedef int (*F)(const unsigned char *, size_t, void *);
	F f = SPC_GET(F, "spc_detect");
	return f ? f(d, n, o) : 2;
}
extern "C" int spc_wrap_convert(const unsigned char *d, size_t n, const unsigned char *o, const unsigned char *a, unsigned char *r) {
	typedef int (*F)(const unsigned char *, size_t, const void *, const void *, void **);
	F f = SPC_GET(F, "spc_convert");
	return f ? f(d, n, o, a, (void **)r) : 1;
}
extern "C" const unsigned char *spc_wrap_result_data(void *r, size_t *n) {
	typedef const unsigned char *(*F)(const void *, size_t *);
	F f = SPC_GET(F, "spc_result_data");
	return f ? f(r, n) : NULL;
}
extern "C" const char *spc_wrap_result_report(void *r, size_t *n) {
	typedef const char *(*F)(const void *, size_t *);
	F f = SPC_GET(F, "spc_result_report");
	return f ? f(r, n) : NULL;
}
extern "C" size_t spc_wrap_loss_count(void *r) {
	typedef size_t (*F)(const void *);
	F f = SPC_GET(F, "spc_result_loss_count");
	return f ? f(r) : 0;
}
extern "C" const char *spc_wrap_result_error(void *r) {
	typedef const char *(*F)(const void *);
	F f = SPC_GET(F, "spc_result_error");
	return f ? f(r) : "library not loaded";
}
extern "C" void spc_wrap_result_free(void *r) {
	typedef void (*F)(void *);
	F f = SPC_GET(F, "spc_result_free");
	if (f) f(r);
}
')
class SpineConverter
{
	// The C++ bridge resolves symbols at runtime (LoadLibraryW / dlopen),
	// so no .lib, linker flag, or header include path is needed on any platform.
	@:native("spc_wrap_abi") private static extern function apiAbiVersion():cpp.UInt32;
	@:native("spc_wrap_status_string") private static extern function apiStatusString(status:Int):cpp.ConstCharStar;
	@:native("spc_wrap_detect") private static extern function apiDetect(data:cpp.Pointer<cpp.UInt8>, length:cpp.SizeT, out:cpp.Pointer<cpp.UInt8>):Int;
	@:native("spc_wrap_convert") private static extern function apiConvert(data:cpp.Pointer<cpp.UInt8>, length:cpp.SizeT, options:cpp.Pointer<cpp.UInt8>, allocator:cpp.Pointer<cpp.UInt8>, out:cpp.Pointer<cpp.UInt8>):Int;
	@:native("spc_wrap_result_data") private static extern function apiResultData(result:cpp.Pointer<cpp.UInt8>, length:cpp.Pointer<cpp.SizeT>):cpp.Pointer<cpp.UInt8>;
	@:native("spc_wrap_result_report") private static extern function apiResultReport(result:cpp.Pointer<cpp.UInt8>, length:cpp.Pointer<cpp.SizeT>):cpp.ConstCharStar;
	@:native("spc_wrap_loss_count") private static extern function apiResultLossCount(result:cpp.Pointer<cpp.UInt8>):cpp.SizeT;
	@:native("spc_wrap_result_error") private static extern function apiResultError(result:cpp.Pointer<cpp.UInt8>):cpp.ConstCharStar;
	@:native("spc_wrap_result_free") private static extern function apiResultFree(result:cpp.Pointer<cpp.UInt8>):Void;


	// SPC_OK
	static inline var OK:Int = 0;
	// SPC_FORMAT_BINARY
	static inline var FORMAT_BINARY:Int = 2;
	// SPC_FORMAT_ATLAS
	static inline var FORMAT_ATLAS:Int = 3;

	static var checked:Bool = false;
	static var available:Bool = false;

	public static function isAvailable():Bool
	{
		if (!checked)
		{
			checked = true;
			try
			{
				available = apiAbiVersion() == 1;
			}
			catch (e:Dynamic)
			{
				trace('SpineConverter unavailable: ' + Std.string(e));
				available = false;
			}
		}
		return available;
	}

	public static function detect(data:haxe.io.Bytes):Null<DetectResult>
	{
		if (!isAvailable() || data == null || data.length < 8)
			return null;
		var inPtr:cpp.Pointer<cpp.UInt8> = ptrOf(data);
		var detBuf:haxe.io.Bytes = haxe.io.Bytes.alloc(48);
		var detPtr:cpp.Pointer<cpp.UInt8> = ptrOf(detBuf);
		try
		{
			var status:Int = apiDetect(inPtr, cast data.length, detPtr);
			if (status != OK)
				return null;
			var ver:String = readFixedString(detPtr.add(4), 32);
			var fmtPtr:cpp.Pointer<cpp.Int32> = detPtr.reinterpret();
			var u16:cpp.Pointer<cpp.UInt16> = detPtr.add(36).reinterpret();
			return {
				format: fmtPtr[0],
				version: ver,
				major: u16[0],
				minor: u16[1],
				patch: u16[2]
			};
		}
		catch (e:Dynamic)
		{
			trace('SpineConverter.detect error: ' + Std.string(e));
			return null;
		}
	}

	/**
	 * Convert skeleton bytes to a target version in memory. Returns null on
	 * failure; lossCount > 0 means the report contains dropped/approximated
	 * entries (the converted bytes are still returned so the user can preview).
	 */
	public static function convert(data:haxe.io.Bytes, targetVersion:String = "4.2.9", ?atlas:haxe.io.Bytes):Null<ConvertResult>
	{
		if (!isAvailable() || data == null || data.length == 0)
			return null;

		var inPtr:cpp.Pointer<cpp.UInt8> = ptrOf(data);
		var optBuf:haxe.io.Bytes = haxe.io.Bytes.alloc(48);
		for (i in 0...optBuf.length) optBuf.set(i, 0);
		var op:cpp.Pointer<cpp.UInt8> = ptrOf(optBuf);
		// spc_options.struct_size
		var sizeField:cpp.Pointer<cpp.UInt32> = op.reinterpret();
		sizeField[0] = 40;
		// spc_options.target_version
		var verField:cpp.Pointer<cpp.ConstCharStar> = op.add(8).reinterpret();
		verField[0] = cpp.ConstCharStar.fromString(targetVersion);
		// spc_options.target_format = SPC_FORMAT_UNKNOWN (0, keep source)
		// spc_options.flags = 0 (allow lossy conversion with report)
		var atlasPtr:cpp.Pointer<cpp.UInt8> = null;
		if (atlas != null && atlas.length > 0)
		{
			atlasPtr = ptrOf(atlas);
			var atlasField:cpp.Pointer<cpp.Pointer<cpp.UInt8>> = op.add(24).reinterpret();
			atlasField[0] = atlasPtr;
			var atlasLenField:cpp.Pointer<cpp.SizeT> = op.add(32).reinterpret();
			atlasLenField[0] = cast atlas.length;
		}

		var resBuf:haxe.io.Bytes = haxe.io.Bytes.alloc(8);
		var resSlot:cpp.Pointer<cpp.UInt8> = ptrOf(resBuf);
		var resField:cpp.Pointer<cpp.Pointer<cpp.UInt8>> = resSlot.reinterpret();
		var result:cpp.Pointer<cpp.UInt8> = null;
		var out:Null<ConvertResult> = null;
		try
		{
			var status:Int = apiConvert(inPtr, cast data.length, op, null, resSlot);
			result = resField[0];
			if (status != OK)
			{
				var err:String = (result != null) ? readCString(apiResultError(result)) : Std.string(apiStatusString(status));
				trace('SpineConverter.convert failed: ' + err);
			}
			else if (result != null)
			{
				var lenBuf:haxe.io.Bytes = haxe.io.Bytes.alloc(8);
				var lenPtr:cpp.Pointer<cpp.UInt8> = ptrOf(lenBuf);
				var lenField:cpp.Pointer<cpp.SizeT> = lenPtr.reinterpret();
				var outPtr:cpp.Pointer<cpp.UInt8> = apiResultData(result, lenField);
				var outLen:Int = cast lenField[0];
				if (outPtr == null || outLen <= 0)
					trace('SpineConverter.convert returned empty data');
				else
				{
					var outBytes:haxe.io.Bytes = haxe.io.Bytes.alloc(outLen);
					var dst:cpp.Pointer<cpp.UInt8> = ptrOf(outBytes);
					for (i in 0...outLen)
						dst[i] = outPtr[i];

					var loss:Int = cast apiResultLossCount(result);
					var rlenBuf:haxe.io.Bytes = haxe.io.Bytes.alloc(8);
					var rlenField:cpp.Pointer<cpp.SizeT> = ptrOf(rlenBuf).reinterpret();
					var repPtr:cpp.ConstCharStar = apiResultReport(result, rlenField);
					var report:String = (repPtr != null) ? repPtr.toString() : '';
					var det:Null<DetectResult> = detect(data);
					out = {
						bytes: outBytes,
						fromVersion: (det != null ? det.version : '?'),
						lossCount: loss,
						report: report
					};
				}
			}
		}
		catch (e:Dynamic)
		{
			trace('SpineConverter.convert error: ' + Std.string(e));
		}
		if (result != null)
			apiResultFree(result);
		return out;
	}

	/** 3.x / 4.x atlas text conversion (used only when skeleton is 3.x) */
	public static function convertAtlas(text:String, targetVersion:String = "4.2.9"):Null<String>
	{
		if (!isAvailable() || text == null || text.length == 0)
			return null;
		var src:haxe.io.Bytes = haxe.io.Bytes.ofString(text);
		var out:Null<ConvertResult> = convertWithExpectedFormat(src, targetVersion, FORMAT_ATLAS);
		return (out != null) ? out.bytes.toString() : null;
	}

	static function convertWithExpectedFormat(data:haxe.io.Bytes, targetVersion:String, _expectedFormat:Int):Null<ConvertResult>
	{
		// spc_convert auto-detects atlas text when input is an atlas; no target_format needed.
		return convert(data, targetVersion);
	}

	static inline function ptrOf(b:haxe.io.Bytes):cpp.Pointer<cpp.UInt8>
	{
		return cpp.Pointer.arrayElem(b.getData(), 0);
	}

	static function readFixedString(p:cpp.Pointer<cpp.UInt8>, maxLen:Int):String
	{
		var sb:StringBuf = new StringBuf();
		for (i in 0...maxLen)
		{
			var c:Int = p[i];
			if (c == 0) break;
			sb.addChar(c);
		}
		return sb.toString();
	}

	static function readCString(p:cpp.ConstCharStar):String
	{
		return (p != null) ? p.toString() : '';
	}
}

typedef DetectResult = {
	var format:Int;
	var version:String;
	var major:Int;
	var minor:Int;
	var patch:Int;
}

typedef ConvertResult = {
	var bytes:haxe.io.Bytes;
	var fromVersion:String;
	var lossCount:Int;
	var report:String;
}
#else
class SpineConverter
{
	public static function isAvailable():Bool return false;
	public static function detect(data:haxe.io.Bytes):Null<Dynamic> return null;
	public static function convert(data:haxe.io.Bytes, targetVersion:String = "4.2.9", ?atlas:haxe.io.Bytes):Null<Dynamic> return null;
	public static function convertAtlas(text:String, targetVersion:String = "4.2.9"):Null<String> return null;
}
#end

