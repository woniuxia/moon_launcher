// Installed-program catalog for the launcher, plus the three questions the rest
// of the launcher asks about this machine.
//
// This stub is the launcher's only view of what is on the machine: it walks the
// two Start Menu folders, adds the `App Paths` registry entries, and packs the
// result as UTF-8 `name<TAB>target` lines. The MoonBit side parses, de-duplicates
// and ranks that text, so nothing here needs to know about launcher concepts.
// MoUI 0.10.7 does expose `FileServices`, but its directory read is one answer per
// call with no attributes and no way to report a skipped item, so the launcher
// keeps its own Win32 read here, beside the catalog walk that already recursed
// with `FindFirstFileW`.
//
// The two questions a path draft asks before opening a local path are here for
// the same reason: whether a path exists (`GetFileAttributesW`) and where `~`
// points (`USERPROFILE`). Both are one call, and both answers are plain data the
// MoonBit side judges.
//
// The file search asks two more: which known folders it starts from
// (`SHGetKnownFolderPath`) and what one directory holds (`FindFirstFileW`). The
// walking itself, its ranks and its two limits live in the root package; this
// stub answers one directory at a time and never decides what is a hit.
//
// The launcher's own state file is here too: where `%APPDATA%\MoonLauncher` is
// (`SHGetKnownFolderPath`, the directory created on the way), reading a file and
// replacing one, and the wall clock a usage record is stamped with. Judging the
// file's text, and keeping the file it replaces as a backup, stays on the MoonBit
// side - this stub reads bytes and writes bytes.
//
// `ShellExecuteW` is the opener. Its HINSTANCE-style return value is a Win32
// error code whenever it is 32 or below, which the caller turns into a reason
// the status line can show. It opens a file, a directory and a URL alike, so the
// launcher does not tell them apart before handing one over.
//
// Keep the hard failures in sync with the Catalog arms in win_platform/error.mbt.

#ifdef _WIN32

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
// WIN32_LEAN_AND_MEAN drops the shell headers, and ShellExecuteW's real
// HINSTANCE return type is what tells an error code apart from a handle.
#include <shellapi.h>
#include <shlobj.h>
#include <moonbit.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#define MOON_LAUNCHER_PROGRAMS_PATH_MAX 1024
#define MOON_LAUNCHER_PROGRAMS_NAME_MAX 256

// A hard failure during the last scan: the caller only reports it when the scan
// also produced no rows at all, so one unreadable folder cannot hide a working
// catalog.
static int32_t g_last_error = 0;

typedef struct {
  char *data;
  size_t length;
  size_t capacity;
} moon_launcher_buffer;

static int moon_launcher_buffer_reserve(moon_launcher_buffer *buffer,
                                        size_t extra) {
  if (buffer->length + extra <= buffer->capacity) {
    return 1;
  }
  size_t capacity = buffer->capacity == 0 ? 4096 : buffer->capacity;
  while (capacity < buffer->length + extra) {
    capacity *= 2;
  }
  char *data = (char *)realloc(buffer->data, capacity);
  if (data == NULL) {
    return 0;
  }
  buffer->data = data;
  buffer->capacity = capacity;
  return 1;
}

static int moon_launcher_buffer_append(moon_launcher_buffer *buffer,
                                       const char *text, size_t length) {
  if (!moon_launcher_buffer_reserve(buffer, length)) {
    return 0;
  }
  memcpy(buffer->data + buffer->length, text, length);
  buffer->length += length;
  return 1;
}

static int moon_launcher_buffer_append_wide(moon_launcher_buffer *buffer,
                                            const wchar_t *text) {
  if (text == NULL || text[0] == L'\0') {
    return 1;
  }
  int wide_length = WideCharToMultiByte(CP_UTF8, 0, text, -1, NULL, 0, NULL, NULL);
  if (wide_length <= 1) {
    return 1;
  }
  // wide_length counts the terminator, which is dropped from the row.
  if (!moon_launcher_buffer_reserve(buffer, (size_t)wide_length)) {
    return 0;
  }
  int written = WideCharToMultiByte(CP_UTF8, 0, text, -1,
                                    buffer->data + buffer->length, wide_length,
                                    NULL, NULL);
  if (written <= 1) {
    return 0;
  }
  buffer->length += (size_t)(written - 1);
  return 1;
}

static int moon_launcher_buffer_append_row(moon_launcher_buffer *buffer,
                                           const wchar_t *name,
                                           const wchar_t *target) {
  return moon_launcher_buffer_append_wide(buffer, name) &&
         moon_launcher_buffer_append(buffer, "\t", 1) &&
         moon_launcher_buffer_append_wide(buffer, target) &&
         moon_launcher_buffer_append(buffer, "\n", 1);
}

static int moon_launcher_has_suffix(const wchar_t *text, const wchar_t *suffix) {
  size_t text_length = wcslen(text);
  size_t suffix_length = wcslen(suffix);
  if (text_length <= suffix_length) {
    return 0;
  }
  return _wcsicmp(text + text_length - suffix_length, suffix) == 0;
}

// Start Menu shortcuts: the display name is the file name and the target is the
// `.lnk` itself, because the shell launches what a shortcut points at when it
// opens one. That keeps this stub out of the binary .lnk format entirely.
static void moon_launcher_scan_directory(moon_launcher_buffer *buffer,
                                         const wchar_t *directory) {
  wchar_t pattern[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  int pattern_length = _snwprintf(pattern, MOON_LAUNCHER_PROGRAMS_PATH_MAX,
                                  L"%ls\\*", directory);
  if (pattern_length <= 0 ||
      pattern_length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    g_last_error = ERROR_BUFFER_OVERFLOW;
    return;
  }
  WIN32_FIND_DATAW found;
  HANDLE search = FindFirstFileW(pattern, &found);
  if (search == INVALID_HANDLE_VALUE) {
    DWORD error = GetLastError();
    if (error != ERROR_FILE_NOT_FOUND && error != ERROR_NO_MORE_FILES) {
      g_last_error = (int32_t)error;
    }
    return;
  }
  do {
    if (wcscmp(found.cFileName, L".") == 0 ||
        wcscmp(found.cFileName, L"..") == 0) {
      continue;
    }
    wchar_t path[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
    int path_length = _snwprintf(path, MOON_LAUNCHER_PROGRAMS_PATH_MAX,
                                 L"%ls\\%ls", directory, found.cFileName);
    if (path_length <= 0 || path_length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
      g_last_error = ERROR_BUFFER_OVERFLOW;
      continue;
    }
    if ((found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      moon_launcher_scan_directory(buffer, path);
      continue;
    }
    if (!moon_launcher_has_suffix(found.cFileName, L".lnk")) {
      continue;
    }
    size_t name_length = wcslen(found.cFileName) - 4;
    if (name_length == 0 || name_length >= MOON_LAUNCHER_PROGRAMS_NAME_MAX) {
      continue;
    }
    wchar_t name[MOON_LAUNCHER_PROGRAMS_NAME_MAX];
    wmemcpy(name, found.cFileName, name_length);
    name[name_length] = L'\0';
    moon_launcher_buffer_append_row(buffer, name, path);
  } while (FindNextFileW(search, &found));
  FindClose(search);
}

// `App Paths` is how `code.exe` and friends become openable by bare name, so
// each subkey contributes an `code` -> default-value row.
static void moon_launcher_scan_app_paths(moon_launcher_buffer *buffer,
                                         HKEY root,
                                         const wchar_t *subkey) {
  HKEY key = NULL;
  if (RegOpenKeyExW(root, subkey, 0, KEY_READ, &key) != ERROR_SUCCESS) {
    return;
  }
  for (DWORD index = 0;; index += 1) {
    wchar_t exe_name[MOON_LAUNCHER_PROGRAMS_NAME_MAX];
    DWORD exe_length = MOON_LAUNCHER_PROGRAMS_NAME_MAX;
    if (RegEnumKeyExW(key, index, exe_name, &exe_length, NULL, NULL, NULL,
                      NULL) != ERROR_SUCCESS) {
      break;
    }
    HKEY entry = NULL;
    if (RegOpenKeyExW(key, exe_name, 0, KEY_READ, &entry) != ERROR_SUCCESS) {
      continue;
    }
    wchar_t value[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
    DWORD value_length = (DWORD)sizeof(value);
    DWORD type = 0;
    LSTATUS status = RegQueryValueExW(entry, NULL, NULL, &type, (LPBYTE)value,
                                      &value_length);
    RegCloseKey(entry);
    if (status != ERROR_SUCCESS) {
      continue;
    }
    if (type != REG_SZ && type != REG_EXPAND_SZ) {
      continue;
    }
    if (value_length <= sizeof(wchar_t)) {
      continue;
    }
    value[MOON_LAUNCHER_PROGRAMS_PATH_MAX - 1] = L'\0';
    const wchar_t *target = value;
    wchar_t expanded[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
    if (type == REG_EXPAND_SZ) {
      DWORD expanded_length = ExpandEnvironmentStringsW(
          value, expanded, MOON_LAUNCHER_PROGRAMS_PATH_MAX);
      if (expanded_length > 0 &&
          expanded_length <= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
        target = expanded;
      }
    }
    // `code.exe` is the registry key; the launcher shows and searches `code`.
    wchar_t name[MOON_LAUNCHER_PROGRAMS_NAME_MAX];
    wmemcpy(name, exe_name, exe_length < MOON_LAUNCHER_PROGRAMS_NAME_MAX
                                ? exe_length
                                : MOON_LAUNCHER_PROGRAMS_NAME_MAX - 1);
    name[exe_length < MOON_LAUNCHER_PROGRAMS_NAME_MAX
             ? exe_length
             : MOON_LAUNCHER_PROGRAMS_NAME_MAX - 1] = L'\0';
    if (moon_launcher_has_suffix(name, L".exe")) {
      name[wcslen(name) - 4] = L'\0';
    }
    if (name[0] == L'\0') {
      continue;
    }
    moon_launcher_buffer_append_row(buffer, name, target);
  }
  RegCloseKey(key);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_programs_scan(void) {
  g_last_error = 0;
  moon_launcher_buffer buffer;
  memset(&buffer, 0, sizeof(buffer));
  int folder_found = 0;
  wchar_t *folder = NULL;
  if (SHGetKnownFolderPath(&FOLDERID_CommonPrograms, 0, NULL, &folder) == S_OK &&
      folder != NULL) {
    moon_launcher_scan_directory(&buffer, folder);
    CoTaskMemFree(folder);
    folder = NULL;
    folder_found = 1;
  } else if (g_last_error == 0) {
    g_last_error = (int32_t)GetLastError();
  }
  if (SHGetKnownFolderPath(&FOLDERID_Programs, 0, NULL, &folder) == S_OK &&
      folder != NULL) {
    moon_launcher_scan_directory(&buffer, folder);
    CoTaskMemFree(folder);
    folder = NULL;
    folder_found = 1;
  } else if (g_last_error == 0) {
    g_last_error = (int32_t)GetLastError();
  }
  moon_launcher_scan_app_paths(
      &buffer, HKEY_LOCAL_MACHINE,
      L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths");
  moon_launcher_scan_app_paths(
      &buffer, HKEY_CURRENT_USER,
      L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths");
  moon_launcher_scan_app_paths(
      &buffer, HKEY_LOCAL_MACHINE,
      L"SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\App Paths");
  if (!folder_found && g_last_error == 0) {
    g_last_error = 1;
  }
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)buffer.length, 0);
  if (bytes != NULL && buffer.length > 0) {
    memcpy(bytes, buffer.data, buffer.length);
  }
  free(buffer.data);
  return bytes;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_last_error(void) {
  return g_last_error;
}

static wchar_t *moon_launcher_programs_wide_from_bytes(moonbit_bytes_t text) {
  int32_t length = (int32_t)Moonbit_array_length(text);
  if (length <= 0) {
    return NULL;
  }
  int wide_length = MultiByteToWideChar(CP_UTF8, 0, (LPCCH)text, length, NULL, 0);
  if (wide_length <= 0) {
    return NULL;
  }
  wchar_t *wide =
      (wchar_t *)calloc((size_t)wide_length + 1, sizeof(wchar_t));
  if (wide == NULL) {
    return NULL;
  }
  MultiByteToWideChar(CP_UTF8, 0, (LPCCH)text, length, wide, wide_length);
  return wide;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_open(moonbit_bytes_t target) {
  wchar_t *wide = moon_launcher_programs_wide_from_bytes(target);
  if (wide == NULL) {
    return (int32_t)ERROR_INVALID_PARAMETER;
  }
  HINSTANCE result = ShellExecuteW(NULL, L"open", wide, NULL, NULL, SW_SHOWNORMAL);
  free(wide);
  uintptr_t code = (uintptr_t)result;
  return code > 32 ? 0 : (int32_t)code;
}

// Wide text out, as UTF-8 bytes: the reverse of
// `moon_launcher_programs_wide_from_bytes`, without the terminator.
static moonbit_bytes_t moon_launcher_bytes_from_wide(const wchar_t *text) {
  int wide_length = (int)wcslen(text);
  if (wide_length <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  int length = WideCharToMultiByte(CP_UTF8, 0, text, wide_length, NULL, 0, NULL,
                                   NULL);
  if (length <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t bytes = moonbit_make_bytes(length, 0);
  if (bytes != NULL) {
    WideCharToMultiByte(CP_UTF8, 0, text, wide_length, (char *)bytes, length,
                        NULL, NULL);
  }
  return bytes;
}

// `USERPROFILE`, without a trailing separator. An unset variable answers with an
// empty string, which the MoonBit side reads as "no home directory": `~` then
// stays unexpanded instead of guessing a directory.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_programs_home_directory(void) {
  wchar_t buffer[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  DWORD length =
      GetEnvironmentVariableW(L"USERPROFILE", buffer, MOON_LAUNCHER_PROGRAMS_PATH_MAX);
  if (length == 0 || length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    return moonbit_make_bytes(0, 0);
  }
  return moon_launcher_bytes_from_wide(buffer);
}

// Whether a path names something. Any failure - a missing name, a missing parent,
// no permission - answers 0: the draft then says the target cannot be opened and
// attempts no open, which is what a user sees anyway when the shell refuses.
MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_path_exists(moonbit_bytes_t path) {
  wchar_t *wide = moon_launcher_programs_wide_from_bytes(path);
  if (wide == NULL) {
    return 0;
  }
  DWORD attributes = GetFileAttributesW(wide);
  free(wide);
  if (attributes == INVALID_FILE_ATTRIBUTES) {
    return 0;
  }
  return 1;
}

// The file search's two questions: which known folders a search starts from and
// what one directory holds. `g_list_status` is this stub's own small code space
// (0 ok, 2 failure), `g_list_win32` the Win32 error behind it.
static int32_t g_list_status = 0;
static int32_t g_list_win32 = 0;

// One known folder per line. A folder this machine does not resolve is left out
// instead of being guessed: the MoonBit side searches the ones it was given and
// the user can add the rest through the state file's `search_roots`.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_search_roots(void) {
  moon_launcher_buffer buffer;
  memset(&buffer, 0, sizeof(buffer));
  const KNOWNFOLDERID *folders[3] = { &FOLDERID_Desktop, &FOLDERID_Downloads,
                                      &FOLDERID_Documents };
  for (size_t index = 0; index < 3; index += 1) {
    wchar_t *folder = NULL;
    if (SHGetKnownFolderPath(folders[index], 0, NULL, &folder) != S_OK ||
        folder == NULL) {
      if (folder != NULL) {
        CoTaskMemFree(folder);
      }
      continue;
    }
    moon_launcher_buffer_append_wide(&buffer, folder);
    moon_launcher_buffer_append(&buffer, "\n", 1);
    CoTaskMemFree(folder);
  }
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)buffer.length, 0);
  if (bytes != NULL && buffer.length > 0) {
    memcpy(bytes, buffer.data, buffer.length);
  }
  free(buffer.data);
  return bytes;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_list_status(void) {
  return g_list_status;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_list_win32_error(void) {
  return g_list_win32;
}

// One directory, as `D<TAB>name` for a directory and `F<TAB>name` for anything
// else, one item per line. `.` and `..` are dropped here: the traversal above
// never wants to walk back up, and a host that had to filter them would repeat
// the same rule everywhere.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_list_directory(moonbit_bytes_t path) {
  g_list_status = 0;
  g_list_win32 = 0;
  wchar_t *wide = moon_launcher_programs_wide_from_bytes(path);
  if (wide == NULL) {
    g_list_status = 2;
    g_list_win32 = ERROR_INVALID_PARAMETER;
    return moonbit_make_bytes(0, 0);
  }
  // A directory that is not there has to be told apart from one that is empty:
  // `dir\*` fails with ERROR_FILE_NOT_FOUND in both cases, so the attributes are
  // the only answer.
  DWORD attributes = GetFileAttributesW(wide);
  if (attributes == INVALID_FILE_ATTRIBUTES) {
    g_list_status = 2;
    g_list_win32 = (int32_t)GetLastError();
    free(wide);
    return moonbit_make_bytes(0, 0);
  }
  if ((attributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    g_list_status = 2;
    g_list_win32 = ERROR_DIRECTORY;
    free(wide);
    return moonbit_make_bytes(0, 0);
  }
  wchar_t pattern[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  size_t wide_length = wcslen(wide);
  int trailing = wide_length > 0 && (wide[wide_length - 1] == L'\\' ||
                                     wide[wide_length - 1] == L'/');
  int pattern_length = _snwprintf(pattern, MOON_LAUNCHER_PROGRAMS_PATH_MAX,
                                  trailing ? L"%ls*" : L"%ls\\*", wide);
  free(wide);
  if (pattern_length <= 0 ||
      pattern_length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    g_list_status = 2;
    g_list_win32 = ERROR_BUFFER_OVERFLOW;
    return moonbit_make_bytes(0, 0);
  }
  moon_launcher_buffer buffer;
  memset(&buffer, 0, sizeof(buffer));
  WIN32_FIND_DATAW found;
  HANDLE search = FindFirstFileW(pattern, &found);
  if (search == INVALID_HANDLE_VALUE) {
    DWORD error = GetLastError();
    // An empty directory answers this way; anything else is a directory the
    // search has to skip, with its reason.
    if (error != ERROR_FILE_NOT_FOUND && error != ERROR_NO_MORE_FILES) {
      g_list_status = 2;
      g_list_win32 = (int32_t)error;
      return moonbit_make_bytes(0, 0);
    }
  } else {
    do {
      if (wcscmp(found.cFileName, L".") == 0 ||
          wcscmp(found.cFileName, L"..") == 0) {
        continue;
      }
      int is_directory =
          (found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
      moon_launcher_buffer_append(&buffer, is_directory ? "D\t" : "F\t", 2);
      moon_launcher_buffer_append_wide(&buffer, found.cFileName);
      moon_launcher_buffer_append(&buffer, "\n", 1);
    } while (FindNextFileW(search, &found));
    FindClose(search);
  }
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)buffer.length, 0);
  if (bytes != NULL && buffer.length > 0) {
    memcpy(bytes, buffer.data, buffer.length);
  }
  free(buffer.data);
  return bytes;
}

// The state file's two last-error cells. `g_state_status` is the stub's own
// small code space (0 ok, 1 no such file, 2 failure, and the unsupported code on
// the other branch), `g_state_win32` whatever `GetLastError` said behind it.
static int32_t g_state_status = 0;
static int32_t g_state_win32 = 0;

// `%APPDATA%\MoonLauncher\state.json`, with the directory created. An empty
// answer means there is no AppData folder to write under, which the MoonBit side
// reports instead of guessing a directory.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_state_path(void) {
  g_state_status = 0;
  g_state_win32 = 0;
  wchar_t *appdata = NULL;
  if (SHGetKnownFolderPath(&FOLDERID_RoamingAppData, 0, NULL, &appdata) != S_OK ||
      appdata == NULL) {
    g_state_status = 1;
    g_state_win32 = (int32_t)GetLastError();
    if (appdata != NULL) {
      CoTaskMemFree(appdata);
    }
    return moonbit_make_bytes(0, 0);
  }
  wchar_t directory[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  int length = _snwprintf(directory, MOON_LAUNCHER_PROGRAMS_PATH_MAX,
                          L"%ls\\MoonLauncher", appdata);
  CoTaskMemFree(appdata);
  if (length <= 0 || length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    g_state_status = 2;
    g_state_win32 = ERROR_BUFFER_OVERFLOW;
    return moonbit_make_bytes(0, 0);
  }
  // Creating it every time is cheaper than remembering whether the last call
  // did, and the directory is the only place this stub writes.
  if (!CreateDirectoryW(directory, NULL) &&
      GetLastError() != ERROR_ALREADY_EXISTS) {
    g_state_status = 2;
    g_state_win32 = (int32_t)GetLastError();
    return moonbit_make_bytes(0, 0);
  }
  wchar_t path[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  length = _snwprintf(path, MOON_LAUNCHER_PROGRAMS_PATH_MAX,
                      L"%ls\\state.json", directory);
  if (length <= 0 || length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    g_state_status = 2;
    g_state_win32 = ERROR_BUFFER_OVERFLOW;
    return moonbit_make_bytes(0, 0);
  }
  return moon_launcher_bytes_from_wide(path);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_status(void) {
  return g_state_status;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_win32_error(void) {
  return g_state_win32;
}

// A file that is not there is `g_state_status = 1`, which the MoonBit side reads
// as "no state yet", not as a failure: the first save creates it.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_state_read(moonbit_bytes_t path) {
  g_state_status = 0;
  g_state_win32 = 0;
  wchar_t *wide = moon_launcher_programs_wide_from_bytes(path);
  if (wide == NULL) {
    g_state_status = 2;
    g_state_win32 = ERROR_INVALID_PARAMETER;
    return moonbit_make_bytes(0, 0);
  }
  HANDLE file = CreateFileW(wide, GENERIC_READ, FILE_SHARE_READ, NULL,
                            OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
  free(wide);
  if (file == INVALID_HANDLE_VALUE) {
    DWORD error = GetLastError();
    if (error == ERROR_FILE_NOT_FOUND || error == ERROR_PATH_NOT_FOUND) {
      g_state_status = 1;
    } else {
      g_state_status = 2;
      g_state_win32 = (int32_t)error;
    }
    return moonbit_make_bytes(0, 0);
  }
  moon_launcher_buffer buffer;
  memset(&buffer, 0, sizeof(buffer));
  char chunk[4096];
  for (;;) {
    DWORD read = 0;
    if (!ReadFile(file, chunk, sizeof(chunk), &read, NULL)) {
      g_state_status = 2;
      g_state_win32 = (int32_t)GetLastError();
      CloseHandle(file);
      free(buffer.data);
      return moonbit_make_bytes(0, 0);
    }
    if (read == 0) {
      break;
    }
    if (!moon_launcher_buffer_append(&buffer, chunk, (size_t)read)) {
      g_state_status = 2;
      g_state_win32 = ERROR_NOT_ENOUGH_MEMORY;
      CloseHandle(file);
      free(buffer.data);
      return moonbit_make_bytes(0, 0);
    }
  }
  CloseHandle(file);
  moonbit_bytes_t bytes = moonbit_make_bytes((int32_t)buffer.length, 0);
  if (bytes != NULL && buffer.length > 0) {
    memcpy(bytes, buffer.data, buffer.length);
  }
  free(buffer.data);
  return bytes;
}

// Replace the file, creating it when it is not there. The backup of whatever it
// held is the MoonBit side's job: it reads the file first and writes the copy, so
// this stays one write of one buffer.
MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_write(moonbit_bytes_t path, moonbit_bytes_t text) {
  g_state_status = 0;
  g_state_win32 = 0;
  wchar_t *wide = moon_launcher_programs_wide_from_bytes(path);
  if (wide == NULL) {
    g_state_status = 2;
    g_state_win32 = ERROR_INVALID_PARAMETER;
    return g_state_status;
  }
  HANDLE file = CreateFileW(wide, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS,
                            FILE_ATTRIBUTE_NORMAL, NULL);
  free(wide);
  if (file == INVALID_HANDLE_VALUE) {
    g_state_status = 2;
    g_state_win32 = (int32_t)GetLastError();
    return g_state_status;
  }
  int32_t length = (int32_t)Moonbit_array_length(text);
  const char *data = (const char *)text;
  int32_t written_total = 0;
  while (written_total < length) {
    DWORD written = 0;
    if (!WriteFile(file, data + written_total,
                   (DWORD)(length - written_total), &written, NULL) ||
        written == 0) {
      g_state_status = 2;
      g_state_win32 = (int32_t)GetLastError();
      if (g_state_win32 == 0) {
        g_state_win32 = ERROR_WRITE_FAULT;
      }
      CloseHandle(file);
      return g_state_status;
    }
    written_total += (int32_t)written;
  }
  CloseHandle(file);
  return 0;
}

// Milliseconds since the Unix epoch: the stamp a usage record carries.
MOONBIT_FFI_EXPORT
int64_t moon_launcher_now_millis(void) {
  FILETIME stamp;
  GetSystemTimeAsFileTime(&stamp);
  uint64_t ticks =
      ((uint64_t)stamp.dwHighDateTime << 32) | (uint64_t)stamp.dwLowDateTime;
  // Ticks are 100 ns since 1601-01-01; the Unix epoch is 134774 days later.
  return (int64_t)(ticks / 10000ULL) - 11644473600000LL;
}

// Where temporary files go. The state-file tests need a directory they own, so
// they never touch the launcher's real state path; no shipping code calls this.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_temp_directory(void) {
  wchar_t buffer[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  DWORD length = GetTempPathW(MOON_LAUNCHER_PROGRAMS_PATH_MAX, buffer);
  if (length == 0 || length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    return moonbit_make_bytes(0, 0);
  }
  return moon_launcher_bytes_from_wide(buffer);
}

// A directory of its own under the temporary directory, created and returned.
// The file-search tests need a tree nothing else writes to; no shipping code
// calls this, and the name is the caller's, so two runs never share one.
MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_temp_subdirectory(moonbit_bytes_t name) {
  wchar_t base[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  DWORD length = GetTempPathW(MOON_LAUNCHER_PROGRAMS_PATH_MAX, base);
  if (length == 0 || length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    return moonbit_make_bytes(0, 0);
  }
  wchar_t *wide_name = moon_launcher_programs_wide_from_bytes(name);
  if (wide_name == NULL) {
    return moonbit_make_bytes(0, 0);
  }
  wchar_t path[MOON_LAUNCHER_PROGRAMS_PATH_MAX];
  int path_length = _snwprintf(path, MOON_LAUNCHER_PROGRAMS_PATH_MAX, L"%ls%ls",
                               base, wide_name);
  free(wide_name);
  if (path_length <= 0 || path_length >= MOON_LAUNCHER_PROGRAMS_PATH_MAX) {
    return moonbit_make_bytes(0, 0);
  }
  if (!CreateDirectoryW(path, NULL) && GetLastError() != ERROR_ALREADY_EXISTS) {
    return moonbit_make_bytes(0, 0);
  }
  return moon_launcher_bytes_from_wide(path);
}

#else

#include <moonbit.h>
#include <stdint.h>

// There is no Start Menu and no shell here. Report the code that
// win_platform/error.mbt turns into "当前平台不支持本机程序", instead of an
// arbitrary Win32 number the caller cannot explain.
#define MOON_LAUNCHER_PROGRAMS_UNSUPPORTED 1633

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_programs_scan(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_last_error(void) {
  return MOON_LAUNCHER_PROGRAMS_UNSUPPORTED;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_open(moonbit_bytes_t target) {
  (void)target;
  return MOON_LAUNCHER_PROGRAMS_UNSUPPORTED;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_programs_home_directory(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_programs_path_exists(moonbit_bytes_t path) {
  (void)path;
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_search_roots(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_list_status(void) {
  return MOON_LAUNCHER_PROGRAMS_UNSUPPORTED;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_list_win32_error(void) {
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_list_directory(moonbit_bytes_t path) {
  (void)path;
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_state_path(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_status(void) {
  return MOON_LAUNCHER_PROGRAMS_UNSUPPORTED;
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_win32_error(void) {
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_state_read(moonbit_bytes_t path) {
  (void)path;
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t moon_launcher_state_write(moonbit_bytes_t path, moonbit_bytes_t text) {
  (void)path;
  (void)text;
  return MOON_LAUNCHER_PROGRAMS_UNSUPPORTED;
}

MOONBIT_FFI_EXPORT
int64_t moon_launcher_now_millis(void) {
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_temp_directory(void) {
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moon_launcher_temp_subdirectory(moonbit_bytes_t name) {
  (void)name;
  return moonbit_make_bytes(0, 0);
}

#endif
