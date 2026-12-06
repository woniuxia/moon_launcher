// Center the launcher window while Win32 is still creating it.
//
// MoUI 0.10.7 builds its primary window from `WindowAttributes::default()` plus
// a title and a size; there is no position and no window-placement API, so the
// window gets CW_USEDEFAULT and lands near the top-left corner. Its style
// already carries WS_VISIBLE, so it is on screen before CreateWindowExW
// returns: moving it afterwards shows a jump from the corner to the center.
// A thread-local CBT hook runs inside that CreateWindowExW call with the
// CREATESTRUCT rectangle still writable, which is the only flash-free seam
// short of patching MoUI.
//
// The hook is one-shot: it rewrites the first top-level window created on the
// hooking thread with the expected size, then removes itself. Everything that
// is not Win32 -- which monitor, the work area, the arithmetic, the wording of
// a failure -- lives in placement.mbt so it stays testable.
//
// Keep the MOON_LAUNCHER_PLACEMENT_* codes in sync with the Placement arms in
// win_platform/error.mbt.

#ifdef _WIN32

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

enum {
  MOON_LAUNCHER_PLACEMENT_OK = 0,
  MOON_LAUNCHER_PLACEMENT_UNSUPPORTED = 1,
  MOON_LAUNCHER_PLACEMENT_ALREADY_INSTALLED = 2,
  MOON_LAUNCHER_PLACEMENT_HOOK_FAILED = 3,
  MOON_LAUNCHER_PLACEMENT_INVALID_SIZE = 4
};

static HHOOK g_placement_hook = NULL;
static int32_t g_placement_x = 0;
static int32_t g_placement_y = 0;
static int32_t g_placement_width = 0;
static int32_t g_placement_height = 0;
static int32_t g_placement_last_error = 0;

static void moon_launcher_placement_debug(const char *message) {
  OutputDebugStringA("moon_launcher placement: ");
  OutputDebugStringA(message);
  OutputDebugStringA("\n");
}

static void moon_launcher_placement_unhook(void) {
  if (g_placement_hook != NULL) {
    HHOOK hook = g_placement_hook;
    g_placement_hook = NULL;
    UnhookWindowsHookEx(hook);
  }
}

static LRESULT CALLBACK moon_launcher_placement_proc(int code, WPARAM wparam,
                                                     LPARAM lparam) {
  (void)wparam;
  if (code == HCBT_CREATEWND) {
    CBT_CREATEWNDW *create = (CBT_CREATEWNDW *)lparam;
    // HCBT_CREATEWND is the documented point where the CREATESTRUCT can still
    // be changed, even though the field is declared const.
    CREATESTRUCTW *details =
        (CREATESTRUCTW *)(create != NULL ? create->lpcs : NULL);
    if (details != NULL && details->hwndParent == NULL &&
        (details->style & WS_CHILD) == 0 &&
        details->cx == g_placement_width &&
        details->cy == g_placement_height) {
      details->x = g_placement_x;
      details->y = g_placement_y;
      moon_launcher_placement_debug("launcher window created at centered rect");
      // One window per process is centered; later windows keep their default.
      moon_launcher_placement_unhook();
    }
  }
  return CallNextHookEx(NULL, code, wparam, lparam);
}

// Work area of the monitor under the mouse, packed as one
// `left<TAB>top<TAB>width<TAB>height` line. Empty means the query failed and
// `moon_launcher_placement_last_win32_error` carries the reason.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_placement_cursor_work_area(void) {
  g_placement_last_error = 0;
  POINT cursor;
  if (!GetCursorPos(&cursor)) {
    g_placement_last_error = (int32_t)GetLastError();
    return moonbit_make_bytes(0, 0);
  }
  HMONITOR monitor = MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST);
  if (monitor == NULL) {
    g_placement_last_error = (int32_t)ERROR_INVALID_DATA;
    return moonbit_make_bytes(0, 0);
  }
  MONITORINFO info;
  memset(&info, 0, sizeof(info));
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(monitor, &info)) {
    g_placement_last_error = (int32_t)GetLastError();
    return moonbit_make_bytes(0, 0);
  }
  char text[96];
  int length = snprintf(text, sizeof(text), "%d\t%d\t%d\t%d",
                        (int)info.rcWork.left, (int)info.rcWork.top,
                        (int)(info.rcWork.right - info.rcWork.left),
                        (int)(info.rcWork.bottom - info.rcWork.top));
  if (length <= 0 || length >= (int)sizeof(text)) {
    g_placement_last_error = (int32_t)ERROR_INVALID_DATA;
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)length, 0);
  memcpy(bytes, text, (size_t)length);
  return bytes;
}

// Install the one-shot hook that places the next window created on this thread
// at (x, y). `width`/`height` are the window size MoUI is about to ask for and
// only serve to recognize that window.
MOONBIT_FFI_EXPORT
int32_t moon_launcher_placement_center_on_create(int32_t x, int32_t y,
                                                 int32_t width,
                                                 int32_t height) {
  g_placement_last_error = 0;
  if (g_placement_hook != NULL) {
    return MOON_LAUNCHER_PLACEMENT_ALREADY_INSTALLED;
  }
  if (width <= 0 || height <= 0) {
    return MOON_LAUNCHER_PLACEMENT_INVALID_SIZE;
  }
  g_placement_x = x;
  g_placement_y = y;
  g_placement_width = width;
  g_placement_height = height;
  // hMod is NULL because the hook targets a thread of this process: the window
  // is created by the same thread that runs main.
  HHOOK hook = SetWindowsHookExW(WH_CBT, moon_launcher_placement_proc, NULL,
                                 GetCurrentThreadId());
  if (hook == NULL) {
    g_placement_last_error = (int32_t)GetLastError();
    return MOON_LAUNCHER_PLACEMENT_HOOK_FAILED;
  }
  g_placement_hook = hook;
  return MOON_LAUNCHER_PLACEMENT_OK;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_placement_last_win32_error(void) {
  return g_placement_last_error;
}

#else

#include <moonbit.h>
#include <stdint.h>

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_placement_cursor_work_area(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_placement_center_on_create(int32_t x, int32_t y,
                                                 int32_t width,
                                                 int32_t height) {
  (void)x;
  (void)y;
  (void)width;
  (void)height;
  return 1; /* MOON_LAUNCHER_PLACEMENT_UNSUPPORTED */
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_placement_last_win32_error(void) {
  return 0;
}

#endif
