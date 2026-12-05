///|
test "next and previous wrap the selection" {
  let model = @app.Model::new()
  assert_eq(@app.update(model, @app.Next).selected, 1)
  assert_eq(@app.update(model, @app.Previous).selected, 3)
}

///|
test "update keeps the entry list" {
  let model = @app.Model::new()
  assert_eq(
    @app.update(model, @app.Next).entries.length(),
    model.entries.length(),
  )
}

///|
test "query filters candidates and resets the highlight" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("note"))
  assert_eq(model.matches().length(), 1)
  assert_eq(model.selected, 0)
  assert_eq(model.matches()[0].name, "Text Editor")
  let stepped = @app.update(
    @app.update(@app.Model::new(), @app.QueryChanged("t")),
    @app.Next,
  )
  assert_eq(stepped.selected, 1)
  let narrowed = @app.update(stepped, @app.QueryChanged("term"))
  assert_eq(narrowed.matches().length(), 1)
  assert_eq(narrowed.selected, 0)
}

///|
test "a query without matches leaves nothing selected" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("zzz"))
  assert_eq(model.matches().length(), 0)
  assert_eq(model.selected, -1)
  assert_eq(@app.update(model, @app.Confirm).status, "")
}

///|
test "arrow keys step through the filtered candidates" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("t"))
  assert_eq(model.matches().length(), 3)
  assert_eq(@app.update(model, @app.Next).selected, 1)
  assert_eq(@app.update(model, @app.Previous).selected, 2)
  let opened = @app.update(model, @app.Confirm)
  assert_eq(@app.update(opened, @app.Next).status, "")
}

///|
test "enter opens the highlighted candidate" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("term"))
  assert_eq(
    @app.update(model, @app.Confirm).status,
    "已选择 Terminal · wt.exe",
  )
}

///|
test "choosing a row selects and opens it" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("t"))
  let chosen = @app.update(model, @app.Choose(2))
  assert_eq(chosen.selected, 2)
  assert_eq(chosen.status, "已选择 Text Editor · notepad.exe")
  assert_eq(chosen.row_epoch, model.row_epoch + 1)
}

///|
test "clear resets the query, highlight and status" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("term"))
  let cleared = @app.update(@app.update(model, @app.Confirm), @app.Clear)
  assert_eq(cleared.query, "")
  assert_eq(cleared.selected, 0)
  assert_eq(cleared.status, "")
}

///|
test "keyed query field takes focus and Enter opens the match" {
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=720.0,
    height=480.0,
  )
  let runtime = harness.runtime()
  assert_true(harness.has_text("Moon Launcher"))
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
  assert_true(harness.has_text("已选择 Terminal · wt.exe"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Escape")),
  )
  assert_eq(runtime.focused_text_input().text, "")
  assert_false(harness.has_text("已选择 Terminal · wt.exe"))
}

///|
test "clicking a candidate opens it and returns focus to the query" {
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=720.0,
    height=480.0,
  )
  let _ = harness.has_text("Moon Launcher")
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
