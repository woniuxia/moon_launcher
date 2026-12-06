// Whitebox tests for the Win32 half of the state file: reading one, replacing
// one, and what a replacement keeps.
//
// These run against real files in the system temporary directory, so the Win32
// read/write path is exercised end to end instead of only through a fake. Nothing
// here touches the launcher's own state path.

///|
extern "C" fn moon_launcher_temp_directory() -> Bytes = "moon_launcher_temp_directory"

///|
/// A file name in the temporary directory that no other run uses: the clock makes
/// it unique, so a leftover from an earlier run cannot decide this run's result.
fn temp_path(name : String) -> String {
  let directory = @utf8.decode_lossy(
    moon_launcher_temp_directory()[:],
    ignore_bom=false,
  )
  "\{directory}moon_launcher_state_test_\{name}_\{now_millis()}.json"
}

///|
test "a missing file is a first run, not a failure" {
  let path = temp_path("missing")
  assert_eq(read_state_file(path), Ok(None))
}

///|
test "a written file reads back, and the next write keeps the old text" {
  let path = temp_path("roundtrip")
  let first = "{\"aliases\":{\"np\":\"notepad.exe\"}}\n"
  assert_true(write_state_file(path, first) is Ok(_))
  assert_eq(read_state_file(path), Ok(Some(first)))
  let second = "{\"aliases\":{\"np\":\"wt.exe\"}}\n"
  assert_true(write_state_file(path, second) is Ok(_))
  assert_eq(read_state_file(path), Ok(Some(second)))
  // What the file held before the save is beside it, not gone.
  assert_eq(read_state_file(path + ".bak"), Ok(Some(first)))
}

///|
test "text a session could not read is backed up before it is replaced" {
  let path = temp_path("broken")
  let broken = "{ this is not json"
  // The raw write stands in for the file an earlier version - or a hand edit -
  // left behind. No backup is made here: this is the file being overwritten.
  assert_true(write_file(path, broken) is Ok(_))
  let fresh = "{\"usage\":{\"wt.exe\":{\"count\":1,\"last_opened\":5}}}\n"
  assert_true(write_state_file(path, fresh) is Ok(_))
  assert_eq(read_state_file(path), Ok(Some(fresh)))
  assert_eq(read_state_file(path + ".bak"), Ok(Some(broken)))
}

///|
test "a file that cannot be written says why instead of pretending" {
  // The parent directory does not exist, so the write fails the way an unwritable
  // state file does - and the reason has to name itself for the status line.
  let path = temp_path("no_such_directory") + "\\state.json"
  match write_state_file(path, "{}\n") {
    Ok(_) => abort("往不存在的目录里写成功了")
    Err(reason) => {
      assert_true(reason.contains("状态文件读写失败"))
      assert_true(reason.contains("Win32 错误码"))
    }
  }
}

///|
test "the launcher's own state path is the AppData one" {
  let path = state_path()
  assert_true(path.contains("\\MoonLauncher\\state.json"))
  // Resolving it creates the directory, so the first save has somewhere to go.
  match read_state_file(path) {
    Ok(_) => ()
    Err(reason) => abort("读不到自己的状态路径：\{reason}")
  }
}
