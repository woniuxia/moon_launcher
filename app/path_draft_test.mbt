// Blackbox tests for the path draft: what the capability gate registers, what
// the draft row says, and what Enter does to the shell.

///|
/// The home directory these tests expand `~` to.
const TEST_HOME : String = "C:\\Users\\me"

///|
/// A path capability that answers `exists` from the host and counts every
/// question asked, so a test can see that a URL never reaches the filesystem.
fn counting_access(calls : Ref[Int32], found~ : Bool) -> @app.PathAccess {
  @app.PathAccess::new(home=TEST_HOME, exists=fn(_path) {
    calls.val = calls.val + 1
    found
  })
}

///|
fn access_that_finds(calls : Ref[Int32]) -> @app.PathAccess {
  counting_access(calls, found=true)
}

///|
fn access_that_misses(calls : Ref[Int32]) -> @app.PathAccess {
  counting_access(calls, found=false)
}

///|
/// The draft on screen, or `None` when the screen is not a path draft.
fn path_draft_of(model : @app.Model) -> (@moon_launcher.PathDraft, String?)? {
  match model.screen {
    @app.PathDraft(draft, blocked) => Some((draft, blocked))
    _ => None
  }
}

///|
/// The reason the draft cannot be opened, failing when the screen is not a path
/// draft at all.
fn blocked_of(model : @app.Model) -> String? raise {
  match path_draft_of(model) {
    Some((_draft, blocked)) => blocked
    None => fail("expected a path draft")
  }
}

///|
/// A launcher with one path capability and one recorder for what the shell was
/// asked to open.
fn path_model(
  access : @app.PathAccess,
  opened : Ref[String],
  dismissed : Ref[Bool],
) -> @app.Model {
  @app.Model::new(
    entries=demo_entries(),
    open_target=fn(target) {
      opened.val = target
      Ok(())
    },
    dismiss=fn() { dismissed.val = true },
    path_access=Some(access),
  )
}

///|
test "a path query takes over and hides the candidates" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("C:\\Windows\\notepad.exe"),
  )
  // The catalog is still there, but no candidate survives a path query.
  assert_eq(model.entries.length(), 4)
  assert_eq(candidate_names(model), [])
  assert_eq(blocked_of(model), None)
  match path_draft_of(model) {
    Some((draft, _)) => {
      assert_eq(draft.target, "C:\\Windows\\notepad.exe")
      assert_true(draft.local_path)
    }
    None => fail("expected a path draft")
  }
  assert_eq(calls.val, 1)
  assert_eq(opened.val, "")
}

///|
test "enter on an existing path opens it and hides the window" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("C:\\Windows\\notepad.exe"),
  )
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(opened.val, "C:\\Windows\\notepad.exe")
  assert_true(dismissed.val)
  assert_eq(confirmed.status, "已打开 C:\\Windows\\notepad.exe")
}

///|
test "a home path is opened expanded, not as typed" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("~/Documents"),
  )
  let _ = @app.update(model, @app.Confirm)
  assert_eq(opened.val, "C:\\Users\\me\\Documents")
}

///|
test "a missing local path keeps the window up and opens nothing" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_misses(calls), opened, dismissed),
    @app.QueryChanged("C:\\nowhere\\notes.txt"),
  )
  assert_eq(blocked_of(model), Some("找不到目标路径"))
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(opened.val, "")
  assert_false(dismissed.val)
  assert_eq(confirmed.status, "")
  // The draft is still on screen, so the reason stays readable.
  assert_true(path_draft_of(confirmed) is Some(_))
}

///|
test "a URL is opened as typed and never checked on this machine" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("https://example.com/a?b=c"),
  )
  assert_eq(blocked_of(model), None)
  assert_eq(calls.val, 0)
  let _ = @app.update(model, @app.Confirm)
  assert_eq(opened.val, "https://example.com/a?b=c")
  assert_true(dismissed.val)
  assert_eq(calls.val, 0)
}

///|
test "a bare www host reaches the shell with a scheme" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("www.example.com"),
  )
  let _ = @app.update(model, @app.Confirm)
  assert_eq(opened.val, "http://www.example.com")
  assert_eq(calls.val, 0)
}

///|
test "a failed open keeps the window and shows the shell's reason" {
  let calls : Ref[Int32] = Ref(0)
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.Model::new(
    entries=demo_entries(),
    open_target=fn(_target) { Err("没有权限打开") },
    dismiss=fn() { dismissed.val = true },
    path_access=Some(access_that_finds(calls)),
  )
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("C:\\Windows\\notepad.exe")),
    @app.Confirm,
  )
  assert_false(dismissed.val)
  assert_eq(confirmed.status, "打开失败：没有权限打开")
}

///|
test "clicking the draft row opens it like Enter" {
  let calls : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.update(
    path_model(access_that_finds(calls), opened, dismissed),
    @app.QueryChanged("C:\\Windows\\notepad.exe"),
  )
  let chosen = @app.update(model, @app.Choose(0))
  assert_eq(opened.val, "C:\\Windows\\notepad.exe")
  assert_true(dismissed.val)
  // The click also bumps the epoch, so the focus trap hands focus back to the
  // query field.
  assert_eq(chosen.row_epoch, model.row_epoch + 1)
}

///|
test "without the capability a path query keeps filtering the catalog" {
  // The same query on the same catalog, one model with the capability and one
  // without: this is what the gate buys, and what a host that cannot open local
  // paths (the browser entry) keeps doing.
  let opened : Ref[String] = Ref("")
  let gated = @app.update(
    @app.Model::new(entries=demo_entries(), open_target=fn(target) {
      opened.val = target
      Ok(())
    }),
    @app.QueryChanged("C:\\Windows"),
  )
  assert_true(path_draft_of(gated) is None)
  assert_eq(candidate_names(gated), [])
  match gated.screen {
    @app.NoMatches => ()
    _ => fail("expected the catalog filter to decide the screen")
  }
  assert_eq(@app.update(gated, @app.Confirm).status, "")
  assert_eq(opened.val, "")
  // And a name that merely looks path-like is still a candidate without the
  // capability, exactly as it was before this command existed.
  let named = @app.update(
    @app.Model::new(entries=[
      @moon_launcher.LauncherEntry::new(
        name="C:\\Tools\\edit.exe",
        target="C:\\Tools\\edit.exe",
      ),
    ]),
    @app.QueryChanged("edit"),
  )
  assert_eq(candidate_names(named), ["C:\\Tools\\edit.exe"])
}

///|
test "the draft row draws the target and the reason" {
  let window = @app.LauncherWindow::new()
  let calls : Ref[Int32] = Ref(0)
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(_target) { Ok(()) },
      path_access=Some(access_that_misses(calls)),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(
      @core.TextInputEvent::InsertText("C:\\nowhere\\x.txt"),
    ),
  )
  assert_true(harness.has_text("C:\\nowhere\\x.txt"))
  assert_true(harness.has_text("找不到目标路径"))
  assert_false(harness.has_text("Calculator"))
  // Enter on it draws no status line and opens nothing.
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_true(harness.has_text("找不到目标路径"))
}

///|
test "an openable path draws only the target" {
  let window = @app.LauncherWindow::new()
  let calls : Ref[Int32] = Ref(0)
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(_target) { Ok(()) },
      path_access=Some(access_that_finds(calls)),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("ms-settings:")),
  )
  assert_true(harness.has_text("ms-settings:"))
  assert_false(harness.has_text("找不到目标路径"))
}
