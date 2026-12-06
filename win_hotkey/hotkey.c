// Global Alt+Space hotkey for the launcher window.
//
// MoUI 0.10.7 has no global hotkey API, so this stub owns a message-only
// window on its own thread, registers Alt+Space with RegisterHotKey, and
// toggles the launcher window: hidden or not in the foreground -> show and
// focus, already in the foreground -> hide.
//
// The launcher window is located on every press by walking the top-level
// windows of this process and matching the title MoUI created it with. A
// press-time problem (no window yet, foreground refused by the shell) is
// reported through OutputDebugString: no MoonBit code runs on this thread, so
// it cannot become a return value. Install-time failures do come back to
// MoonBit and are printed by the caller.
//
// Keep the MOON_LAUNCHER_HOTKEY_* codes in sync with the Hotkey arms in
// win_platform/error.mbt.

#ifdef _WIN32

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <moonbit.h>
#include <stdlib.h>
#include <string.h>

#define MOON_LAUNCHER_HOTKEY_ID 0x4D4C
#define MOON_LAUNCHER_HOTKEY_CLASS L"MoonLauncherHotkeyWindow"
#define MOON_LAUNCHER_HOTKEY_MODIFIERS (MOD_ALT | MOD_NOREPEAT)
#define MOON_LAUNCHER_HOTKEY_KEY VK_SPACE
#define MOON_LAUNCHER_HOTKEY_INSTALL_TIMEOUT_MS 5000

enum {
  MOON_LAUNCHER_HOTKEY_OK = 0,
  MOON_LAUNCHER_HOTKEY_INVALID_TITLE = 1,
  MOON_LAUNCHER_HOTKEY_THREAD_FAILED = 2,
  MOON_LAUNCHER_HOTKEY_CLASS_FAILED = 3,
  MOON_LAUNCHER_HOTKEY_WINDOW_FAILED = 4,
  MOON_LAUNCHER_HOTKEY_REGISTER_FAILED = 5,
  MOON_LAUNCHER_HOTKEY_TIMEOUT = 6,
  MOON_LAUNCHER_HOTKEY_ALREADY_INSTALLED = 7,
  MOON_LAUNCHER_HOTKEY_UNSUPPORTED = 8
};

static wchar_t *g_launcher_title = NULL;
static HANDLE g_hotkey_thread = NULL;
static HANDLE g_install_ready = NULL;
static int32_t g_install_status = MOON_LAUNCHER_HOTKEY_TIMEOUT;
static DWORD g_install_error = 0;
static int32_t g_last_win32_error = 0;

static void moon_launcher_hotkey_debug(const char *message) {
  OutputDebugStringA("moon_launcher hotkey: ");
  OutputDebugStringA(message);
  OutputDebugStringA("\n");
}

typedef struct {
  DWORD process_id;
  const wchar_t *title;
  HWND title_match;
  HWND first_candidate;
  int candidate_count;
} moon_launcher_window_search;

static BOOL CALLBACK moon_launcher_window_search_proc(HWND window,
                                                       LPARAM context) {
  moon_launcher_window_search *search = (moon_launcher_window_search *)context;
  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (process_id != search->process_id) {
    return TRUE;
  }
  // Owned windows are dialogs and popups owned by the main window; the
  // launcher itself is unowned.
  if (GetWindow(window, GW_OWNER) != NULL) {
    return TRUE;
  }
  wchar_t title[256];
  int length = GetWindowTextW(window, title, (int)(sizeof(title) / sizeof(title[0])));
  if (length <= 0) {
    return TRUE;
  }
  search->candidate_count += 1;
  if (search->first_candidate == NULL) {
    search->first_candidate = window;
  }
  if (wcscmp(title, search->title) == 0) {
    search->title_match = window;
    return FALSE;
  }
  return TRUE;
}

static HWND moon_launcher_locate_window(void) {
  moon_launcher_window_search search;
  memset(&search, 0, sizeof(search));
  search.process_id = GetCurrentProcessId();
  search.title = g_launcher_title != NULL ? g_launcher_title : L"";
  EnumWindows(moon_launcher_window_search_proc, (LPARAM)&search);
  if (search.title_match != NULL) {
    return search.title_match;
  }
  if (search.candidate_count == 1) {
    moon_launcher_hotkey_debug(
        "title did not match; falling back to the only top-level window");
    return search.first_candidate;
  }
  return NULL;
}

// SetForegroundWindow is refused while another process owns the foreground
// unless the caller shares its input queue, which is what a WM_HOTKEY handler
// can do: attach to the foreground thread, then detach again.
static void moon_launcher_focus_window(HWND window) {
  if (SetForegroundWindow(window) != 0) {
    return;
  }
  HWND foreground = GetForegroundWindow();
  DWORD foreground_thread =
      foreground != NULL ? GetWindowThreadProcessId(foreground, NULL) : 0;
  DWORD hotkey_thread = GetCurrentThreadId();
  BOOL attached = FALSE;
  if (foreground_thread != 0 && foreground_thread != hotkey_thread) {
    attached = AttachThreadInput(foreground_thread, hotkey_thread, TRUE);
  }
  SetForegroundWindow(window);
  BringWindowToTop(window);
  if (attached != 0) {
    AttachThreadInput(foreground_thread, hotkey_thread, FALSE);
  }
  if (GetForegroundWindow() != window) {
    moon_launcher_hotkey_debug("SetForegroundWindow was refused");
  }
}

static void moon_launcher_toggle_window(void) {
  HWND window = moon_launcher_locate_window();
  if (window == NULL) {
    moon_launcher_hotkey_debug("launcher window not found");
    return;
  }
  BOOL iconified = IsIconic(window);
  if (iconified == 0 && IsWindowVisible(window) != 0 &&
      GetForegroundWindow() == window) {
    ShowWindow(window, SW_HIDE);
    return;
  }
  if (iconified != 0) {
    ShowWindow(window, SW_RESTORE);
  } else {
    ShowWindow(window, SW_SHOW);
  }
  SetWindowPos(window, HWND_TOP, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
  moon_launcher_focus_window(window);
}

static LRESULT CALLBACK moon_launcher_hotkey_proc(HWND window, UINT message,
                                                  WPARAM wparam,
                                                  LPARAM lparam) {
  if (message == WM_HOTKEY && wparam == MOON_LAUNCHER_HOTKEY_ID) {
    moon_launcher_toggle_window();
    return 0;
  }
  return DefWindowProcW(window, message, wparam, lparam);
}

// Install runs on the MoonBit thread; the hotkey thread reports the
// registration result through these process globals and then signals.
static void moon_launcher_hotkey_report(int32_t status, DWORD error) {
  g_install_status = status;
  g_install_error = error;
  if (g_install_ready != NULL) {
    SetEvent(g_install_ready);
  }
}

static DWORD WINAPI moon_launcher_hotkey_thread(LPVOID parameter) {
  (void)parameter;
  WNDCLASSEXW window_class;
  memset(&window_class, 0, sizeof(window_class));
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = moon_launcher_hotkey_proc;
  window_class.hInstance = GetModuleHandleW(NULL);
  window_class.lpszClassName = MOON_LAUNCHER_HOTKEY_CLASS;
  if (RegisterClassExW(&window_class) == 0) {
    moon_launcher_hotkey_report(MOON_LAUNCHER_HOTKEY_CLASS_FAILED,
                                GetLastError());
    return 0;
  }
  HWND window = CreateWindowExW(0, MOON_LAUNCHER_HOTKEY_CLASS, L"", 0, 0, 0, 0,
                                0, HWND_MESSAGE, NULL, window_class.hInstance,
                                NULL);
  if (window == NULL) {
    moon_launcher_hotkey_report(MOON_LAUNCHER_HOTKEY_WINDOW_FAILED,
                                GetLastError());
    return 0;
  }
  if (RegisterHotKey(window, MOON_LAUNCHER_HOTKEY_ID,
                     MOON_LAUNCHER_HOTKEY_MODIFIERS,
                     MOON_LAUNCHER_HOTKEY_KEY) == 0) {
    moon_launcher_hotkey_report(MOON_LAUNCHER_HOTKEY_REGISTER_FAILED,
                                GetLastError());
    return 0;
  }
  moon_launcher_hotkey_report(MOON_LAUNCHER_HOTKEY_OK, 0);
  MSG message;
  while (GetMessageW(&message, NULL, 0, 0) > 0) {
    TranslateMessage(&message);
    DispatchMessageW(&message);
  }
  UnregisterHotKey(window, MOON_LAUNCHER_HOTKEY_ID);
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_install(moonbit_bytes_t title) {
  if (g_hotkey_thread != NULL) {
    g_last_win32_error = 0;
    return MOON_LAUNCHER_HOTKEY_ALREADY_INSTALLED;
  }
  int32_t title_length = (int32_t)Moonbit_array_length(title);
  if (title_length <= 0) {
    g_last_win32_error = 0;
    return MOON_LAUNCHER_HOTKEY_INVALID_TITLE;
  }
  int wide_length =
      MultiByteToWideChar(CP_UTF8, 0, (LPCCH)title, title_length, NULL, 0);
  if (wide_length <= 0) {
    g_last_win32_error = (int32_t)GetLastError();
    return MOON_LAUNCHER_HOTKEY_INVALID_TITLE;
  }
  wchar_t *wide_title = (wchar_t *)calloc((size_t)wide_length + 1, sizeof(wchar_t));
  if (wide_title == NULL) {
    g_last_win32_error = (int32_t)ERROR_NOT_ENOUGH_MEMORY;
    return MOON_LAUNCHER_HOTKEY_INVALID_TITLE;
  }
  MultiByteToWideChar(CP_UTF8, 0, (LPCCH)title, title_length, wide_title,
                      wide_length);
  g_launcher_title = wide_title;

  g_install_ready = CreateEventW(NULL, TRUE, FALSE, NULL);
  if (g_install_ready == NULL) {
    g_last_win32_error = (int32_t)GetLastError();
    free(wide_title);
    g_launcher_title = NULL;
    return MOON_LAUNCHER_HOTKEY_THREAD_FAILED;
  }
  DWORD thread_id = 0;
  g_hotkey_thread =
      CreateThread(NULL, 0, moon_launcher_hotkey_thread, NULL, 0, &thread_id);
  if (g_hotkey_thread == NULL) {
    DWORD error = GetLastError();
    CloseHandle(g_install_ready);
    g_install_ready = NULL;
    free(wide_title);
    g_launcher_title = NULL;
    g_last_win32_error = (int32_t)error;
    return MOON_LAUNCHER_HOTKEY_THREAD_FAILED;
  }
  DWORD wait =
      WaitForSingleObject(g_install_ready, MOON_LAUNCHER_HOTKEY_INSTALL_TIMEOUT_MS);
  if (wait != WAIT_OBJECT_0) {
    // The thread may still be running and still own these globals; nothing is
    // freed on this path.
    g_last_win32_error = (int32_t)ERROR_TIMEOUT;
    return MOON_LAUNCHER_HOTKEY_TIMEOUT;
  }
  CloseHandle(g_install_ready);
  g_install_ready = NULL;
  g_last_win32_error = (int32_t)g_install_error;
  if (g_install_status != MOON_LAUNCHER_HOTKEY_OK) {
    CloseHandle(g_hotkey_thread);
    g_hotkey_thread = NULL;
  }
  return g_install_status;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_last_win32_error(void) {
  return g_last_win32_error;
}

// Hides the launcher after a candidate was opened. Uses the same title lookup as
// the hotkey toggle, so a window that has not been created yet reports 0 and the
// caller keeps it on screen.
MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_hide_window(void) {
  HWND window = moon_launcher_locate_window();
  if (window == NULL) {
    return 0;
  }
  ShowWindow(window, SW_HIDE);
  return 1;
}

#else

#include <moonbit.h>
#include <stdint.h>

MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_install(moonbit_bytes_t title) {
  (void)title;
  return 8; /* MOON_LAUNCHER_HOTKEY_UNSUPPORTED */
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_last_win32_error(void) {
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_hotkey_hide_window(void) {
  return 0;
}

#endif
