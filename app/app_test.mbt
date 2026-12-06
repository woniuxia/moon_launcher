///|
/// A catalog shaped like a real one: an executable entry and a shortcut entry.
fn demo_entries() -> Array[@moon_launcher.LauncherEntry] {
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
fn demo_model() -> @app.Model {
  @app.Model::new(entries=demo_entries())
}

///|
/// Candidate names on screen, or none for a draft or an empty list.
fn candidate_names(model : @app.Model) -> Array[String] {
  match model.screen {
    @app.Candidates(rows, _) => rows.map(fn(row) { row.name })
    _ => []
  }
}

///|
/// The highlighted row index, or -1 when nothing is highlighted.
fn highlighted(model : @app.Model) -> Int32 {
  match model.screen {
    @app.Candidates(_, selected) => selected
    @app.CalculationDraft(_) => 0
    _ => -1
  }
}

///|
/// The calculation draft row, when the screen is one.
fn draft_of(model : @app.Model) -> @calc.CalculationDraft? {
  match model.screen {
    @app.CalculationDraft(draft) => Some(draft)
    _ => None
  }
}

///|
test "next and previous wrap the selection" {
  let model = demo_model()
  assert_eq(highlighted(@app.update(model, @app.Next)), 1)
  assert_eq(highlighted(@app.update(model, @app.Previous)), 3)
}

///|
test "update keeps the entry list" {
  let model = demo_model()
  assert_eq(
    @app.update(model, @app.Next).entries.length(),
    model.entries.length(),
  )
}

///|
test "query filters candidates and resets the highlight" {
  let model = @app.update(demo_model(), @app.QueryChanged("note"))
  assert_eq(candidate_names(model).length(), 1)
  assert_eq(highlighted(model), 0)
  assert_eq(candidate_names(model)[0], "Text Editor")
  let stepped = @app.update(
    @app.update(demo_model(), @app.QueryChanged("t")),
    @app.Next,
  )
  assert_eq(highlighted(stepped), 1)
  let narrowed = @app.update(stepped, @app.QueryChanged("term"))
  assert_eq(candidate_names(narrowed).length(), 1)
  assert_eq(highlighted(narrowed), 0)
}

///|
test "a query without matches leaves nothing selected" {
  let model = @app.update(demo_model(), @app.QueryChanged("zzz"))
  assert_eq(candidate_names(model).length(), 0)
  assert_eq(highlighted(model), -1)
  assert_eq(@app.update(model, @app.Confirm).status, "")
}

///|
test "arrow keys step through the filtered candidates" {
  let model = @app.update(demo_model(), @app.QueryChanged("t"))
  assert_eq(candidate_names(model).length(), 3)
  assert_eq(highlighted(@app.update(model, @app.Next)), 1)
  assert_eq(highlighted(@app.update(model, @app.Previous)), 2)
}

///|
test "enter opens the highlighted candidate and hides the window" {
  let opened : Ref[String] = Ref("")
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.Model::new(
    entries=demo_entries(),
    open_target=fn(target) {
      opened.val = target
      Ok(())
    },
    dismiss=fn() { dismissed.val = true },
  )
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_eq(opened.val, "wt.exe")
  assert_true(dismissed.val)
  assert_eq(confirmed.status, "已打开 Terminal")
}

///|
test "a failed open keeps the window and shows the reason" {
  let dismissed : Ref[Bool] = Ref(false)
  let model = @app.Model::new(
    entries=demo_entries(),
    open_target=fn(_target) { Err("没有权限打开") },
    dismiss=fn() { dismissed.val = true },
  )
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("term")),
    @app.Confirm,
  )
  assert_false(dismissed.val)
  assert_eq(confirmed.status, "打开失败：没有权限打开")
}

///|
test "choosing a row selects it without opening it" {
  let opened : Ref[String] = Ref("")
  let model = @app.Model::new(entries=demo_entries(), open_target=fn(target) {
    opened.val = target
    Ok(())
  })
  let query = @app.update(model, @app.QueryChanged("t"))
  let chosen = @app.update(query, @app.Choose(2))
  assert_eq(highlighted(chosen), 2)
  assert_eq(chosen.status, "已选择 Calculator · calc.exe")
  assert_eq(chosen.row_epoch, query.row_epoch + 1)
  assert_eq(opened.val, "")
}

///|
test "clear resets the query, highlight and status" {
  let model = @app.update(demo_model(), @app.QueryChanged("term"))
  let cleared = @app.update(@app.update(model, @app.Confirm), @app.Clear)
  assert_eq(cleared.query, "")
  assert_eq(highlighted(cleared), 0)
  assert_eq(cleared.status, "")
}

///|
test "narrowing after stepping keeps the highlight on a real row" {
  let stepped = @app.update(
    @app.update(demo_model(), @app.QueryChanged("t")),
    @app.Next,
  )
  assert_eq(highlighted(stepped), 1)
  let narrowed = @app.update(stepped, @app.QueryChanged("e"))
  assert_eq(candidate_names(narrowed).length(), 4)
  assert_eq(highlighted(narrowed), 0)
}

///|
test "an empty catalog shows its own message instead of a filter miss" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=window.width,
    height=window.height,
  )
  assert_true(harness.has_text("没有读到本机的程序或系统项"))
}

///|
test "the candidate list fits the window with and without a status line" {
  let window = @app.LauncherWindow::new()
  assert_eq(window.content_width(), 680.0)
  assert_eq(window.list_height(status=false), 384.0)
  assert_eq(window.list_height(status=true), 356.0)
}

///|
test "keyed query field takes focus and Enter opens the match" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(entries=demo_entries(), open_target=fn(_target) {
      Ok(())
    }),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  assert_true(runtime.focused_text_input().focused)
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("t")),
  )
  assert_eq(runtime.focused_text_input().text, "t")
  assert_true(harness.has_text("Terminal"))
  assert_false(harness.has_text("File Manager"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="ArrowDown")),
  )
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_true(harness.has_text("已打开 Text Editor"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Escape")),
  )
  assert_eq(runtime.focused_text_input().text, "")
  assert_false(harness.has_text("已打开 Text Editor"))
}

///|
test "clicking a candidate selects it and returns focus to the query" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(entries=demo_entries()),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("t")),
  )
  harness.tap_text("Terminal")
  assert_true(harness.has_text("已选择 Terminal · wt.exe"))
  assert_true(runtime.focused_text_input().focused)
  assert_eq(runtime.focused_text_input().text, "t")
}
