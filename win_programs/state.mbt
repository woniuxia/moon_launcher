// The launcher's state file on the Win32 side: where it lives, how to read it,
// how to replace it, and what time it is.
//
// The file's meaning belongs to `huahua/moon_launcher` (`parse_state` /
// `render_state`) and the backup rule to this file, which copies the file it is
// about to replace to `state.json.bak` first. This package only turns three
// Win32 calls into answers a caller can report: bytes out, bytes in, a clock.

///|
/// `%APPDATA%\MoonLauncher\state.json`, with the directory created. Empty when
/// the machine has no AppData folder.
extern "C" fn moon_launcher_state_path() -> Bytes = "moon_launcher_state_path"

///|
/// The stub's own code for the last state call: 0 fine, 1 no such file, 2
/// failure, 1633 this platform has no state file.
extern "C" fn moon_launcher_state_status() -> Int32 = "moon_launcher_state_status"

///|
/// The Win32 error behind `moon_launcher_state_status`, 0 when there is none.
extern "C" fn moon_launcher_state_win32_error() -> Int32 = "moon_launcher_state_win32_error"

///|
#borrow(path)
extern "C" fn moon_launcher_state_read(path : Bytes) -> Bytes = "moon_launcher_state_read"

///|
#borrow(path, text)
extern "C" fn moon_launcher_state_write(path : Bytes, text : Bytes) -> Int32 = "moon_launcher_state_write"

///|
/// Milliseconds since the Unix epoch, for a **usage record**.
extern "C" fn moon_launcher_now_millis() -> Int64 = "moon_launcher_now_millis"

///|
/// The suffix a save leaves behind: the file that was replaced, so a state file
/// the launcher failed to parse is still recoverable after the save.
const STATE_BACKUP_SUFFIX : String = ".bak"

///|
/// Where the launcher keeps its state on this machine.
pub fn state_path() -> String {
  let bytes = moon_launcher_state_path()
  @utf8.decode_lossy(bytes[:], ignore_bom=false)
}

///|
/// The state file's text: `Ok(None)` when there is no file yet, or why it could
/// not be read. A missing file is the first run, not a failure.
pub fn read_state() -> Result[String?, String] {
  read_state_file(state_path())
}

///|
/// Replace the state file's text, keeping what it held as `state.json.bak`.
///
/// The copy comes first and its failure stops the save: text that cannot be read
/// is text that cannot be backed up, and overwriting it would destroy the only
/// copy of whatever the user wrote there by hand.
pub fn write_state(text : String) -> Result[Unit, String] {
  write_state_file(state_path(), text)
}

///|
/// Read one file as text, with the same missing-is-not-a-failure rule as
/// `read_state`. Split out so a test can point it at a temporary directory.
pub fn read_state_file(path : String) -> Result[String?, String] {
  let bytes = moon_launcher_state_read(@utf8.encode(path, bom=false))
  match moon_launcher_state_status() {
    0 => Ok(Some(@utf8.decode_lossy(bytes[:], ignore_bom=true)))
    1 => Ok(None)
    status => Err(state_failure(status))
  }
}

///|
/// Write one file, backing up what it held as `<path>.bak`. The path is a
/// parameter for the same reason `read_state_file` takes one.
pub fn write_state_file(path : String, text : String) -> Result[Unit, String] {
  let previous = read_state_file(path)
  match previous {
    Err(reason) => Err(reason)
    Ok(Some(older)) =>
      match write_file(path + STATE_BACKUP_SUFFIX, older) {
        Err(reason) => Err(reason)
        Ok(_) => write_file(path, text)
      }
    Ok(None) => write_file(path, text)
  }
}

///|
fn write_file(path : String, text : String) -> Result[Unit, String] {
  let status = moon_launcher_state_write(
    @utf8.encode(path, bom=false),
    @utf8.encode(text, bom=false),
  )
  if status == 0 {
    Ok(())
  } else {
    Err(state_failure(status))
  }
}

///|
/// The sentence the status line shows for a failed state call, in the same
/// wording `win_platform` gives every other Win32 failure.
fn state_failure(status : Int32) -> String {
  @win_platform.PlatformError::State(status, moon_launcher_state_win32_error()).describe()
}

///|
/// The current time in milliseconds since the Unix epoch, or 0 on a platform
/// without a clock - which leaves a **usage record** ordered by `count` alone.
pub fn now_millis() -> Int64 {
  moon_launcher_now_millis()
}
