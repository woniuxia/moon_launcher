// Blackbox tests for the state file as the launcher uses it: what a broken file
// costs, what a save keeps, and where a successful open shows up next time.
//
// The file itself lives behind `StateAccess`, so these tests drive a file in
// memory; `win_programs` tests the Win32 half against a real temporary file.

///|
/// One state file in memory: what it holds now, what each save did to it, and
/// how the host may fail instead of saving.
struct FakeFile {
  mut content : String?
  mut writes : Int32
  backups : Array[String]
  mut save_error : String?
}

///|
fn fake_file(content : String?) -> FakeFile {
  { content, writes: 0, backups: [], save_error: None, }
}

///|
/// The host's answers, with the clock pinned so a test knows the stamp.
fn state_access(file : FakeFile, now : Int64) -> @app.StateAccess {
  @app.StateAccess::new(
    load=fn() {
      match file.content {
        Some(text) => Ok(Some(text))
        None => Ok(None)
      }
    },
    save=fn(text) {
      match file.save_error {
        Some(reason) => Err(reason)
        None => {
          file.writes = file.writes + 1
          match file.content {
            Some(previous) => file.backups.push(previous)
            None => ()
          }
          file.content = Some(text)
          Ok(())
        }
      }
    },
    now=Some(fn() { now }),
  )
}

///|
fn state_entries() -> Array[@moon_launcher.LauncherEntry] {
  [
    @moon_launcher.LauncherEntry::new(name="Calculator", target="calc.exe"),
    @moon_launcher.LauncherEntry::new(
      name="File Manager",
      target="explorer.exe",
    ),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
    @moon_launcher.LauncherEntry::new(name="Text Editor", target="notepad.exe"),
  ]
}

///|
fn recent_names(model : @app.Model) -> Array[String] {
  match model.screen {
    @app.Candidates(rows, _) => rows.map(fn(row) { row.name })
    _ => []
  }
}

///|
/// A model over the demo catalog with `file` behind it as the state file.
fn model_with(
  file : FakeFile,
  now : Int64,
  open_target~ : (String) -> Result[Unit, String] = fn(_target) { Ok(()) },
) -> @app.Model {
  @app.Model::new(
    entries=state_entries(),
    open_target~,
    state_access=Some(state_access(file, now)),
  )
}

///|
/// The state text a file holds, or an empty state when it holds nothing.
fn parsed(file : FakeFile) -> @moon_launcher.LauncherState {
  match file.content {
    None => @moon_launcher.LauncherState::new()
    Some(text) =>
      match @moon_launcher.parse_state(text) {
        Ok(state) => state
        Err(_) => @moon_launcher.LauncherState::new()
      }
  }
}

///|
test "an alias in the state file finds its row" {
  let file = fake_file(Some("{\"aliases\":{\"np\":\"notepad.exe\"}}"))
  let model = @app.update(model_with(file, 1_000L), @app.QueryChanged("np"))
  assert_eq(recent_names(model), ["Text Editor"])
}

///|
test "a state file that does not parse degrades with the reason on screen" {
  let file = fake_file(Some("{ broken"))
  let model = model_with(file, 1_000L)
  assert_true(model.status.contains("状态文件无法解析"))
  // Nothing is remembered, so an empty query still lists the whole catalog.
  assert_eq(recent_names(model).length(), 4)
  // And the file is left exactly as it was: the launcher does not overwrite text
  // it could not read.
  assert_eq(file.content, Some("{ broken"))
  assert_eq(file.writes, 0)
}

///|
test "the first save after a failed load keeps the old text as a backup" {
  let file = fake_file(Some("{ broken"))
  let model = model_with(file, 1_000L)
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_eq(confirmed.status, "已打开 Terminal")
  assert_eq(file.writes, 1)
  assert_eq(file.backups, ["{ broken"])
  // The new text is a state file the next session can read.
  match parsed(file).usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 1L)
      assert_eq(record.last_opened, 1_000L)
    }
    None => abort("打开后没有记下使用记录")
  }
}

///|
test "a failed load is reported without stopping the launcher" {
  let access = @app.StateAccess::new(
    load=fn() { Err("找不到 AppData 目录") },
    save=fn(_text) { Ok(()) },
  )
  let model = @app.Model::new(
    entries=state_entries(),
    state_access=Some(access),
  )
  assert_true(model.status.contains("状态文件读取失败"))
  assert_true(model.status.contains("找不到 AppData 目录"))
  assert_eq(recent_names(model).length(), 4)
}

///|
test "a failed save says so beside what was opened" {
  let file = fake_file(None)
  file.save_error = Some("状态文件读写失败（Win32 错误码 19）")
  let model = model_with(file, 1_000L)
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_eq(
    confirmed.status,
    "已打开 Terminal · 状态未保存：状态文件读写失败（Win32 错误码 19）",
  )
  // The open itself is remembered for this session: an empty query already
  // offers the row that was just opened.
  assert_eq(recent_names(@app.update(confirmed, @app.Clear)), ["Terminal"])
}

///|
test "a host without a clock keeps the count and leaves the time at zero" {
  let file = fake_file(None)
  let access = @app.StateAccess::new(load=fn() { Ok(None) }, save=fn(text) {
    file.content = Some(text)
    Ok(())
  })
  let model = @app.Model::new(
    entries=state_entries(),
    open_target=fn(_target) { Ok(()) },
    state_access=Some(access),
  )
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_eq(confirmed.status, "已打开 Terminal")
  match parsed(file).usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 1L)
      assert_eq(record.last_opened, 0L)
    }
    None => abort("没有钟的宿主没有记下使用记录")
  }
}

///|
test "an opened row is the empty query's recent list, and survives a restart" {
  let file = fake_file(None)
  let opened = @app.update(
    @app.update(model_with(file, 42_000L), @app.QueryChanged("file")),
    @app.Confirm,
  )
  assert_eq(opened.status, "已打开 File Manager")
  let cleared = @app.update(opened, @app.Clear)
  assert_eq(cleared.query, "")
  assert_eq(recent_names(cleared), ["File Manager"])
  // Restarting reads the same file back: the record is in the text, not only in
  // the model that wrote it.
  let restarted = model_with(file, 42_000L)
  assert_eq(recent_names(@app.update(restarted, @app.Clear)), ["File Manager"])
}

///|
test "a path draft opens without being recorded as a catalog row" {
  let file = fake_file(None)
  let access = @app.PathAccess::new(home="C:\\Users\\me", exists=fn(_path) {
    true
  })
  let model = @app.Model::new(
    entries=state_entries(),
    open_target=fn(_target) { Ok(()) },
    path_access=Some(access),
    state_access=Some(state_access(file, 1_000L)),
  )
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("C:\\temp\\note.txt")),
    @app.Confirm,
  )
  assert_eq(confirmed.status, "已打开 C:\\temp\\note.txt")
  // No catalog row carries that target, so there is nothing to remember about
  // it: the state file is left untouched.
  assert_eq(file.writes, 0)
  assert_eq(file.content, None)
}

///|
test "no state access means no file, no alias and the plain catalog" {
  let model = @app.Model::new(entries=state_entries())
  assert_eq(model.status, "")
  assert_eq(recent_names(model).length(), 4)
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_eq(
    confirmed.status,
    "打开失败：当前平台不支持打开本机程序",
  )
}
