package backend;

import lime.app.Application;
import lime.system.Display;
import lime.system.System;

import flixel.util.FlxColor;

#if (cpp && windows)
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows"/>
	<lib name="gdi32.lib" if="windows"/>
	<lib name="user32.lib" if="windows"/>
	<lib name="comdlg32.lib" if="windows"/>
	<lib name="ole32.lib" if="windows"/>
	<lib name="uuid.lib" if="windows"/>
	<lib name="dbghelp.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>
#include <winuser.h>
#include <wingdi.h>

#define attributeDarkMode 20
#define attributeDarkModeFallback 19

#define attributeCaptionColor 34
#define attributeTextColor 35
#define attributeBorderColor 36

struct HandleData {
	DWORD pid = 0;
	HWND handle = 0;
};

BOOL CALLBACK findByPID(HWND handle, LPARAM lParam) {
	DWORD targetPID = ((HandleData*)lParam)->pid;
	DWORD curPID = 0;

	GetWindowThreadProcessId(handle, &curPID);
	if (targetPID != curPID || GetWindow(handle, GW_OWNER) != (HWND)0 || !IsWindowVisible(handle)) {
		return TRUE;
	}

	((HandleData*)lParam)->handle = handle;
	return FALSE;
}

HWND curHandle = 0;
void getHandle() {
	if (curHandle == (HWND)0) {
		HandleData data;
		data.pid = GetCurrentProcessId();
		EnumWindows(findByPID, (LPARAM)&data);
		curHandle = data.handle;
	}
}

#include <commdlg.h>
#include <shobjidl.h>
#include <objbase.h>
#include <dbghelp.h>
#include <stdio.h>
#include <string.h>
#include <string>
#include <vector>

static std::wstring kslice_utf8ToWide(const char* s) {
	if (s == NULL || *s == 0) return std::wstring();
	int len = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
	if (len <= 0) return std::wstring();
	std::vector<wchar_t> buf((size_t)len);
	if (MultiByteToWideChar(CP_UTF8, 0, s, -1, &buf[0], len) <= 0) return std::wstring();
	return std::wstring(&buf[0], (size_t)(len - 1));
}

static std::string kslice_wideToUtf8(const wchar_t* w) {
	if (w == NULL || *w == 0) return std::string();
	int len = WideCharToMultiByte(CP_UTF8, 0, w, -1, NULL, 0, NULL, NULL);
	if (len <= 0) return std::string();
	std::vector<char> buf((size_t)len);
	if (WideCharToMultiByte(CP_UTF8, 0, w, -1, &buf[0], len, NULL, NULL) <= 0) return std::string();
	return std::string(&buf[0], (size_t)(len - 1));
}

static HWND kslice_getHwnd() {
	getHandle();
	return curHandle;
}

static void kslice_buildFilter(const std::string& filter, std::vector<wchar_t>& out) {
	std::string f = filter;
	if (f.empty()) f = "All files|*.*";
	if (f.find("|") == std::string::npos) f = "Files|" + f + "|All files|*.*";
	std::wstring w = kslice_utf8ToWide(f.c_str());
	for (size_t i = 0; i < w.size(); ++i) {
		if (w[i] == 124) w[i] = 0;
	}
	out.clear();
	for (size_t i = 0; i < w.size(); ++i) out.push_back(w[i]);
	out.push_back(0);
	out.push_back(0);
}

::String kslice_openFileDialog(::String title, ::String filter, int multiple) {
	std::vector<wchar_t> buffer(32768, 0);
	std::wstring titleW = kslice_utf8ToWide(title.c_str());
	std::string filterStr(filter.c_str(), filter.length);
	std::vector<wchar_t> filterW;
	kslice_buildFilter(filterStr, filterW);

	OPENFILENAMEW ofn;
	ZeroMemory(&ofn, sizeof(ofn));
	ofn.lStructSize = sizeof(ofn);
	ofn.hwndOwner = kslice_getHwnd();
	ofn.lpstrFilter = &filterW[0];
	ofn.lpstrFile = &buffer[0];
	ofn.nMaxFile = (DWORD)buffer.size();
	ofn.lpstrTitle = titleW.empty() ? NULL : titleW.c_str();
	ofn.Flags = OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
	if (multiple) ofn.Flags |= OFN_ALLOWMULTISELECT;

	std::string result;
	if (GetOpenFileNameW(&ofn) != FALSE) {
		size_t firstLen = (size_t)lstrlenW(&buffer[0]);
		if (!multiple || buffer[firstLen + 1] == 0) {
			result = kslice_wideToUtf8(&buffer[0]);
		} else {
			std::wstring dir(&buffer[0], firstLen);
			const wchar_t* p = &buffer[0] + firstLen + 1;
			while (*p != 0) {
				std::wstring full = dir;
				if (!full.empty() && full[full.size() - 1] != 92 && full[full.size() - 1] != 47) full += L"/";
				full += p;
				if (!result.empty()) result += "\\n";
				result += kslice_wideToUtf8(full.c_str());
				p += lstrlenW(p) + 1;
			}
		}
	}
	return ::String(result.c_str());
}

::String kslice_saveFileDialog(::String title, ::String defaultName, ::String filter) {
	std::vector<wchar_t> buffer(4096, 0);
	std::wstring titleW = kslice_utf8ToWide(title.c_str());
	std::wstring defaultW = kslice_utf8ToWide(defaultName.c_str());
	if (!defaultW.empty()) lstrcpynW(&buffer[0], defaultW.c_str(), (int)buffer.size());
	std::string filterStr(filter.c_str(), filter.length);
	std::vector<wchar_t> filterW;
	kslice_buildFilter(filterStr, filterW);

	OPENFILENAMEW ofn;
	ZeroMemory(&ofn, sizeof(ofn));
	ofn.lStructSize = sizeof(ofn);
	ofn.hwndOwner = kslice_getHwnd();
	ofn.lpstrFilter = &filterW[0];
	ofn.lpstrFile = &buffer[0];
	ofn.nMaxFile = (DWORD)buffer.size();
	ofn.lpstrTitle = titleW.empty() ? NULL : titleW.c_str();
	ofn.Flags = OFN_EXPLORER | OFN_OVERWRITEPROMPT | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;

	if (GetSaveFileNameW(&ofn) != FALSE) {
		return ::String(kslice_wideToUtf8(&buffer[0]).c_str());
	}
	return ::String("");
}

static COLORREF kslice_colorRef(int c) {
	return RGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
}

static int kslice_setDarkTitleBar(int enabled, int captionColor, int textColor, int borderColor) {
	HWND hwnd = kslice_getHwnd();
	if (hwnd == NULL) return 0;
	BOOL dark = enabled ? TRUE : FALSE;
	HRESULT hr = DwmSetWindowAttribute(hwnd, attributeDarkMode, &dark, sizeof(dark));
	if (FAILED(hr)) DwmSetWindowAttribute(hwnd, attributeDarkModeFallback, &dark, sizeof(dark));
	if (captionColor >= 0) {
		COLORREF color = kslice_colorRef(captionColor);
		DwmSetWindowAttribute(hwnd, attributeCaptionColor, &color, sizeof(color));
	}
	if (textColor >= 0) {
		COLORREF color = kslice_colorRef(textColor);
		DwmSetWindowAttribute(hwnd, attributeTextColor, &color, sizeof(color));
	}
	if (borderColor >= 0) {
		COLORREF color = kslice_colorRef(borderColor);
		DwmSetWindowAttribute(hwnd, attributeBorderColor, &color, sizeof(color));
	}
	return 1;
}

static int kslice_flashWindow(int count) {
	HWND hwnd = kslice_getHwnd();
	if (hwnd == NULL) return 0;
	FLASHWINFO fw;
	ZeroMemory(&fw, sizeof(fw));
	fw.cbSize = sizeof(fw);
	fw.hwnd = hwnd;
	fw.dwFlags = FLASHW_ALL | FLASHW_TIMERNOFG;
	fw.uCount = (count > 0) ? (UINT)count : 3;
	fw.dwTimeout = 0;
	return FlashWindowEx(&fw) != FALSE ? 1 : 0;
}

static void kslice_stopWindowFlash() {
	HWND hwnd = kslice_getHwnd();
	if (hwnd == NULL) return;
	FLASHWINFO fw;
	ZeroMemory(&fw, sizeof(fw));
	fw.cbSize = sizeof(fw);
	fw.hwnd = hwnd;
	fw.dwFlags = FLASHW_STOP;
	FlashWindowEx(&fw);
}

static ITaskbarList3* kslice_taskbar = NULL;
static bool kslice_comInitialized = false;

static ITaskbarList3* kslice_getTaskbar() {
	if (!kslice_comInitialized) {
		kslice_comInitialized = true;
		CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
	}
	if (kslice_taskbar == NULL) {
		HRESULT hr = CoCreateInstance(CLSID_TaskbarList, NULL, CLSCTX_INPROC_SERVER, IID_ITaskbarList3, (void**)&kslice_taskbar);
		if (SUCCEEDED(hr) && kslice_taskbar != NULL) {
			if (FAILED(kslice_taskbar->HrInit())) {
				kslice_taskbar->Release();
				kslice_taskbar = NULL;
			}
		}
	}
	return kslice_taskbar;
}

static int kslice_setTaskbarProgress(int state, double progress) {
	ITaskbarList3* tb = kslice_getTaskbar();
	HWND hwnd = kslice_getHwnd();
	if (tb == NULL || hwnd == NULL) return 0;
	if (state < 0) state = 0;
	if (state > 4) state = 4;
	if (progress < 0.0) progress = 0.0;
	if (progress > 1.0) progress = 1.0;
	ULONGLONG value = (ULONGLONG)(progress * 1000.0 + 0.5);
	tb->SetProgressState(hwnd, (TBPFLAG)state);
	if (state >= 1 && state <= 3) tb->SetProgressValue(hwnd, value, 1000);
	return 1;
}

static int kslice_clipboardSetData(UINT fmt, const void* data, int len) {
	if (fmt == 0 || data == NULL || len <= 0) return 0;
	HGLOBAL hMem = GlobalAlloc(GMEM_MOVEABLE, (SIZE_T)len);
	if (hMem == NULL) return 0;
	void* dst = GlobalLock(hMem);
	if (dst == NULL) {
		GlobalFree(hMem);
		return 0;
	}
	memcpy(dst, data, (size_t)len);
	GlobalUnlock(hMem);
	if (SetClipboardData(fmt, hMem) == NULL) {
		GlobalFree(hMem);
		return 0;
	}
	return 1;
}

static int kslice_setClipboardPng(const unsigned char* data, int len, const unsigned char* dibData, int dibLen) {
	if (data == NULL || len <= 0) return 0;
	HWND hwnd = kslice_getHwnd();
	if (!OpenClipboard(hwnd)) return 0;
	if (!EmptyClipboard()) {
		CloseClipboard();
		return 0;
	}
	int any = 0;
	UINT pngFmt = RegisterClipboardFormatW(L"PNG");
	if (pngFmt != 0 && kslice_clipboardSetData(pngFmt, data, len)) any = 1;
	if (dibData != NULL && dibLen > 0 && kslice_clipboardSetData(CF_DIB, dibData, dibLen)) any = 1;
	CloseClipboard();
	return any;
}

static bool kslice_crashHandlerInstalled = false;

static LONG WINAPI kslice_exceptionFilter(EXCEPTION_POINTERS* info) {
	CreateDirectoryA("logs", NULL);
	SYSTEMTIME st;
	GetLocalTime(&st);
	char base[512];
	snprintf(base, sizeof(base) - 1, "logs/crash_%04u%02u%02u_%02u%02u%02u_%lu",
		(unsigned int)st.wYear, (unsigned int)st.wMonth, (unsigned int)st.wDay,
		(unsigned int)st.wHour, (unsigned int)st.wMinute, (unsigned int)st.wSecond,
		(unsigned long)GetCurrentProcessId());
	base[sizeof(base) - 1] = 0;

	char dumpPath[560];
	snprintf(dumpPath, sizeof(dumpPath) - 1, "%s.dmp", base);
	dumpPath[sizeof(dumpPath) - 1] = 0;
	char logPath[560];
	snprintf(logPath, sizeof(logPath) - 1, "%s.txt", base);
	logPath[sizeof(logPath) - 1] = 0;

	HANDLE hFile = CreateFileA(dumpPath, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
	if (hFile != INVALID_HANDLE_VALUE) {
		MINIDUMP_EXCEPTION_INFORMATION ei;
		MINIDUMP_EXCEPTION_INFORMATION* pei = NULL;
		if (info != NULL) {
			ei.ThreadId = GetCurrentThreadId();
			ei.ExceptionPointers = info;
			ei.ClientPointers = FALSE;
			pei = &ei;
		}
		MINIDUMP_TYPE dumpType = (MINIDUMP_TYPE)(MiniDumpNormal | MiniDumpWithDataSegs | MiniDumpWithHandleData | MiniDumpWithThreadInfo);
		MiniDumpWriteDump(GetCurrentProcess(), GetCurrentProcessId(), hFile, dumpType, pei, NULL, NULL);
		CloseHandle(hFile);
	}

	char exePath[512];
	exePath[0] = 0;
	GetModuleFileNameA(NULL, exePath, 512);
	exePath[511] = 0;

	DWORD code = 0;
	void* addr = NULL;
	if (info != NULL && info->ExceptionRecord != NULL) {
		code = (DWORD)info->ExceptionRecord->ExceptionCode;
		addr = (void*)info->ExceptionRecord->ExceptionAddress;
	}

	char line[1024];
	int len = snprintf(line, sizeof(line) - 1, "K-Slice crash | time=%04u-%02u-%02u %02u:%02u:%02u | code=0x%08lX | address=%p | module=%s | dump=%s",
		(unsigned int)st.wYear, (unsigned int)st.wMonth, (unsigned int)st.wDay,
		(unsigned int)st.wHour, (unsigned int)st.wMinute, (unsigned int)st.wSecond,
		(unsigned long)code, addr, exePath, dumpPath);
	if (len > 0) {
		if (len > (int)sizeof(line) - 1) len = (int)sizeof(line) - 1;
		HANDLE hLog = CreateFileA(logPath, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
		if (hLog != INVALID_HANDLE_VALUE) {
			DWORD written = 0;
			WriteFile(hLog, line, (DWORD)len, &written, NULL);
			char nl[2] = {13, 10};
			WriteFile(hLog, nl, 2, &written, NULL);
			CloseHandle(hLog);
		}
	}
	return EXCEPTION_EXECUTE_HANDLER;
}

static void kslice_installCrashHandler() {
	if (!kslice_crashHandlerInstalled) {
		kslice_crashHandlerInstalled = true;
		SetUnhandledExceptionFilter(kslice_exceptionFilter);
	}
}
')
#end
class Native
{
	public static function __init__():Void
	{
		registerDPIAware();
	}

	public static function buildSystemInfo():String
	{
		var fullContents = 'System timestamp: ${DateUtil.generateTimestamp()}\n';
		var driverInfo = FlxG?.stage?.context3D?.driverInfo ?? 'N/A';
		fullContents += 'Driver info: ${driverInfo}\n';
		#if sys
		fullContents += 'Platform: ${Sys.systemName()}\n';
		#end

		fullContents += '\n';

		fullContents += '=====================\n';

		fullContents += '\n';

		#if cpp
		fullContents += 'HXCPP-Immix:';
		fullContents += '\n- Memory Used: ${cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE)} bytes';
		fullContents += '\n- Memory Reserved: ${cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED)} bytes';
		fullContents += '\n- Memory Current Pool: ${cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT)} bytes';
		fullContents += '\n- Memory Large Pool: ${cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_LARGE)} bytes';
		fullContents += '\n- HXCPP Debugger: ${#if HXCPP_DEBUGGER 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Exp Generational Mode: ${#if HXCPP_GC_GENERATIONAL 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Exp Moving GC: ${#if HXCPP_GC_MOVING 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Exp Moving GC Dynamic Size: ${#if HXCPP_GC_DYNAMIC_SIZE 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Exp Moving GC Big Blocks: ${#if HXCPP_GC_BIG_BLOCKS 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Debug Link: ${#if HXCPP_DEBUG_LINK 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Stack Trace: ${#if HXCPP_STACK_TRACE 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Stack Trace Line Numbers: ${#if HXCPP_STACK_LINE 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Pointer Validation: ${#if HXCPP_CHECK_POINTER 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Profiler: ${#if HXCPP_PROFILER 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP Local Telemetry: ${#if HXCPP_TELEMETRY 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- HXCPP C++11: ${#if HXCPP_CPP11 'Enabled' #else 'Disabled' #end}';
		fullContents += '\n- Source Annotation: ${#if annotate_source 'Enabled' #else 'Disabled' #end}';
		#else
		var result:String = 'Unknown GC';
		#end
		return fullContents;
	}

	public static function registerDPIAware():Void
	{
		#if (cpp && windows)
		// DPI Scaling fix for windows 
		// this shouldn't be needed for other systems
		// Credit to YoshiCrafter29 for finding this function
		untyped __cpp__('
			SetProcessDPIAware();	
			#ifdef DPI_AWARENESS_CONTEXT
			SetProcessDpiAwarenessContext(
				#ifdef DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				#else
				DPI_AWARENESS_CONTEXT_SYSTEM_AWARE
				#endif
			);
			#endif
		');
		#end
	} 

	private static var fixedScaling:Bool = false;
	public static function fixScaling():Void
	{
		if (fixedScaling) return;
		fixedScaling = true;

		#if (cpp && windows)
		trace("running haxe code for scale fix");
		final display:Null<Display> = System.getDisplay(0);
		if (display != null)
		{
			final dpiScale:Float = display.dpi / 96;
			@:privateAccess Application.current.window.width = Std.int(Main.game.width * dpiScale);
			@:privateAccess Application.current.window.height = Std.int(Main.game.height * dpiScale);

			Application.current.window.x = Std.int((Application.current.window.display.bounds.width - Application.current.window.width) / 2);
			Application.current.window.y = Std.int((Application.current.window.display.bounds.height - Application.current.window.height) / 2);
		}
		trace("running cpp code for scale fix");
		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) {
				HDC curHDC = GetDC(curHandle);
				RECT curRect;
				GetClientRect(curHandle, &curRect);
				FillRect(curHDC, &curRect, (HBRUSH)GetStockObject(BLACK_BRUSH));
				ReleaseDC(curHandle, curHDC);
			}
		');
		#end
		trace("done fixing scale issue");
	}

	public static inline var TASKBAR_NOPROGRESS:Int = 0;
	public static inline var TASKBAR_NORMAL:Int = 1;
	public static inline var TASKBAR_ERROR:Int = 2;
	public static inline var TASKBAR_PAUSED:Int = 3;
	public static inline var TASKBAR_INDETERMINATE:Int = 4;

	public static function installCrashHandler():Bool
	{
		#if (cpp && windows)
		untyped __cpp__('kslice_installCrashHandler()');
		return true;
		#else
		return false;
		#end
	}

	public static function setDarkTitleBar(enabled:Bool, ?captionColor:Int, ?textColor:Int, ?borderColor:Int):Bool
	{
		#if (cpp && windows)
		var cap:Int = captionColor == null ? -1 : captionColor;
		var txt:Int = textColor == null ? -1 : textColor;
		var border:Int = borderColor == null ? -1 : borderColor;
		var ok:Int = untyped __cpp__('kslice_setDarkTitleBar({0} ? 1 : 0, {1}, {2}, {3})', enabled, cap, txt, border);
		return ok != 0;
		#else
		return false;
		#end
	}

	public static function flashWindow(count:Int = 3):Bool
	{
		#if (cpp && windows)
		var ok:Int = untyped __cpp__('kslice_flashWindow({0})', count);
		return ok != 0;
		#else
		return false;
		#end
	}

	public static function stopWindowFlash():Void
	{
		#if (cpp && windows)
		untyped __cpp__('kslice_stopWindowFlash()');
		#end
	}

	public static function setTaskbarProgress(state:Int, progress:Float = 0):Bool
	{
		#if (cpp && windows)
		var ok:Int = untyped __cpp__('kslice_setTaskbarProgress({0}, {1})', state, progress);
		return ok != 0;
		#else
		return false;
		#end
	}

	public static function openFileDialog(?title:String, ?filter:String, multiple:Bool = false):Array<String>
	{
		#if (cpp && windows)
		try
		{
			var titleValue:String = title == null ? "" : title;
			var filterValue:String = filter == null ? "" : filter;
			var result:String = untyped __cpp__('kslice_openFileDialog({0}.c_str(), {1}.c_str(), {2})', titleValue, filterValue, multiple ? 1 : 0);
			if (result == null || result.length == 0) return [];
			return result.split("\n");
		}
		catch (e:Dynamic)
		{
			return [];
		}
		#else
		return [];
		#end
	}

	public static function saveFileDialog(?title:String, ?defaultName:String, ?filter:String):Null<String>
	{
		#if (cpp && windows)
		try
		{
			var titleValue:String = title == null ? "" : title;
			var defaultValue:String = defaultName == null ? "" : defaultName;
			var filterValue:String = filter == null ? "" : filter;
			var result:String = untyped __cpp__('kslice_saveFileDialog({0}.c_str(), {1}.c_str(), {2}.c_str())', titleValue, defaultValue, filterValue);
			if (result == null || result.length == 0) return null;
			return result;
		}
		catch (e:Dynamic)
		{
			return null;
		}
		#else
		return null;
		#end
	}

	public static function setClipboardPngBytes(bytes:haxe.io.Bytes):Bool
	{
		#if (cpp && windows)
		if (bytes == null || bytes.length <= 0) return false;
		try
		{
			var dib:haxe.io.Bytes = null;
			try
			{
				var img = lime.graphics.Image.fromBytes(bytes);
				if (img != null && img.width > 0 && img.height > 0)
				{
					var w:Int = img.width;
					var h:Int = img.height;
					var pixels:haxe.io.Bytes = img.getPixels(new lime.math.Rectangle(0, 0, w, h), lime.graphics.PixelFormat.BGRA32);
					if (pixels != null && pixels.length >= w * h * 4)
					{
						var rowStride:Int = (w * 3 + 3) & ~3;
						var dibSize:Int = 40 + rowStride * h;
						var d = haxe.io.Bytes.alloc(dibSize);
						d.set(0, 40); d.set(1, 0); d.set(2, 0); d.set(3, 0);
						d.set(4, w & 0xFF); d.set(5, (w >> 8) & 0xFF); d.set(6, (w >> 16) & 0xFF); d.set(7, (w >> 24) & 0xFF);
						d.set(8, h & 0xFF); d.set(9, (h >> 8) & 0xFF); d.set(10, (h >> 16) & 0xFF); d.set(11, (h >> 24) & 0xFF);
						d.set(12, 1); d.set(13, 0);
						d.set(14, 24); d.set(15, 0);
						d.set(16, 0); d.set(17, 0); d.set(18, 0); d.set(19, 0);
						var imgSize:Int = rowStride * h;
						d.set(20, imgSize & 0xFF); d.set(21, (imgSize >> 8) & 0xFF); d.set(22, (imgSize >> 16) & 0xFF); d.set(23, (imgSize >> 24) & 0xFF);
						for (py in 0...h)
						{
							var srcRow:Int = (h - 1 - py) * w * 4;
							var dstRow:Int = 40 + py * rowStride;
							for (px in 0...w)
							{
								var si:Int = srcRow + px * 4;
								var di:Int = dstRow + px * 3;
								d.set(di, pixels.get(si));
								d.set(di + 1, pixels.get(si + 1));
								d.set(di + 2, pixels.get(si + 2));
							}
						}
						dib = d;
					}
				}
			}
			catch (e:Dynamic)
			{
				dib = null;
			}

			var ok:Int = 0;
			if (dib != null)
				ok = untyped __cpp__('kslice_setClipboardPng((const unsigned char*)({0})->b->Pointer(), {1}, (const unsigned char*)({2})->b->Pointer(), {3})', bytes, bytes.length, dib, dib.length);
			else
				ok = untyped __cpp__('kslice_setClipboardPng((const unsigned char*)({0})->b->Pointer(), {1}, NULL, 0)', bytes, bytes.length);
			return ok != 0;
		}
		catch (e:Dynamic)
		{
			return false;
		}
		#else
		return false;
		#end
	}

	public static function setClipboardPngFromFile(path:String):Bool
	{
		#if (cpp && windows && sys)
		if (path == null || path.length == 0) return false;
		try
		{
			return setClipboardPngBytes(sys.io.File.getBytes(path));
		}
		catch (e:Dynamic)
		{
			return false;
		}
		#else
		return false;
		#end
	}
}