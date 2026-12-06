///|
test "a leading equals sign shows only the calculation draft" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("=1+2"))
  assert_eq(candidate_names(model).length(), 0)
  assert_eq(highlighted(model), 0)
  assert_eq(draft_of(model).unwrap().outcome, @moon_launcher.Value(3.0))
  assert_eq(highlighted(@app.update(model, @app.Next)), 0)
  assert_eq(highlighted(@app.update(model, @app.Previous)), 0)
}

///|
test "enter copies a valid calculation result" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("=1+2"))
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "3")
  assert_eq(confirmed.status, "已复制 3")
  assert_eq(draft_of(confirmed).unwrap().outcome, @moon_launcher.Value(3.0))
}

///|
test "a scientific notation expression copies its plain result" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("=1.5e3"))
  assert_eq(draft_of(model).unwrap().outcome, @moon_launcher.Value(1500.0))
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "1500")
  assert_eq(confirmed.status, "已复制 1500")
}

///|
test "a rejected clipboard write still shows the result" {
  let model = @app.Model::new(clipboard_write=fn(_text) { false })
  let model = @app.update(model, @app.QueryChanged("=6*7"))
  assert_eq(
    @app.update(model, @app.Confirm).status,
    "复制失败 · 结果 42",
  )
}

///|
test "enter ignores an unfinished expression" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("=1+"))
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "")
  assert_eq(confirmed.status, "")
  assert_eq(
    draft_of(confirmed).unwrap().outcome,
    @moon_launcher.Failed(@moon_launcher.IncompleteExpression),
  )
}

///|
test "clicking the draft row copies and returns focus" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("=8/2"))
  let chosen = @app.update(model, @app.Choose(0))
  assert_eq(copied.val, "4")
  assert_eq(chosen.status, "已复制 4")
  assert_eq(chosen.row_epoch, model.row_epoch + 1)
}

///|
test "clear leaves calculation mode" {
  let model = @app.update(
    @app.Model::new(entries=demo_entries()),
    @app.QueryChanged("=1+2"),
  )
  let cleared = @app.update(model, @app.Clear)
  assert_eq(cleared.query, "")
  assert_true(draft_of(cleared) is None)
  assert_eq(candidate_names(cleared).length(), 4)
}

///|
test "the draft row explains waiting and invalid expressions" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("=")),
  )
  assert_true(harness.has_text("输入算式"))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("1/0")),
  )
  assert_true(harness.has_text("除数不能为 0"))
}

///|
test "typing a calculation renders the result row and enter copies it" {
  let copied : Ref[String] = Ref("")
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(clipboard_write=fn(text) {
      copied.val = text
      true
    }),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("=1+2")),
  )
  assert_true(harness.has_text("3"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_eq(copied.val, "3")
  assert_true(harness.has_text("已复制 3"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Escape")),
  )
  assert_eq(runtime.focused_text_input().text, "")
  assert_false(harness.has_text("已复制 3"))
}
