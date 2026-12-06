///|
/// The JSON draft, when the screen is one.
fn json_draft_of(model : @app.Model) -> @jsonfmt.JsonDraft? {
  match model.screen {
    @app.JsonDraft(draft) => Some(draft)
    _ => None
  }
}

///|
test "json mode hides the candidates and Enter copies the formatted text" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(entries=demo_entries(), clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("json {\"a\":1}"))
  assert_eq(candidate_names(model), [])
  assert_eq(
    json_draft_of(model).unwrap().outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": 1\n}"),
  )
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "{\n  \"a\": 1\n}")
  assert_eq(confirmed.status, "已复制 12 字符")
}

///|
test "an invalid payload copies nothing and keeps itself on screen" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("json {\"a\" 1}"))
  assert_true(
    json_draft_of(model).unwrap().outcome is @jsonfmt.Failed(@jsonfmt.Format, _),
  )
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(confirmed.status, "")
  assert_eq(copied.val, "")
}

///|
test "alt+enter compacts, and Enter then copies the compact text" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let formatted = @app.update(
    model,
    @app.QueryChanged("json {\"a\":1,\"b\":[1,2]}"),
  )
  let compact = @app.update(formatted, @app.Reverse)
  assert_eq(
    json_draft_of(compact).unwrap().outcome,
    @jsonfmt.Converted(@jsonfmt.Compact, "{\"a\":1,\"b\":[1,2]}"),
  )
  // Reversing leaves the payload alone, so the next reversal comes back.
  assert_eq(
    json_draft_of(@app.update(compact, @app.Reverse)).unwrap().outcome,
    json_draft_of(formatted).unwrap().outcome,
  )
  assert_eq(@app.update(compact, @app.Confirm).status, "已复制 17 字符")
  assert_eq(copied.val, "{\"a\":1,\"b\":[1,2]}")
}

///|
test "an empty json payload copies nothing" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("json "))
  assert_eq(json_draft_of(model).unwrap().outcome, @jsonfmt.Waiting)
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(confirmed.status, "")
  assert_eq(copied.val, "")
}

///|
test "a rejected clipboard write still names the size" {
  let model = @app.Model::new(clipboard_write=fn(_text) { false })
  let model = @app.update(model, @app.QueryChanged("json {\"a\":1}"))
  assert_eq(
    @app.update(model, @app.Confirm).status,
    "复制失败 · 12 字符",
  )
}

///|
test "a query that only starts with json still filters the catalog" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="jsonlint", target="jsonlint.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
  let model = @app.update(
    @app.Model::new(entries~),
    @app.QueryChanged("jsonlint"),
  )
  assert_eq(candidate_names(model), ["jsonlint"])
  assert_true(json_draft_of(model) is None)
}

///|
test "clicking has no row to land on in json mode" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("json {\"a\":1}"))
  let chosen = @app.update(model, @app.Choose(0))
  assert_eq(copied.val, "")
  assert_eq(chosen.status, "")
}

///|
test "clear leaves json mode" {
  let model = @app.update(
    @app.Model::new(entries=demo_entries()),
    @app.QueryChanged("json {\"a\":1}"),
  )
  let cleared = @app.update(model, @app.Clear)
  assert_eq(cleared.query, "")
  assert_true(json_draft_of(cleared) is None)
  assert_eq(candidate_names(cleared).length(), 4)
}

///|
test "typing a json query renders the direction caption and the indented body" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(
      @core.TextInputEvent::InsertText("json {\"a\":1}"),
    ),
  )
  assert_true(harness.has_text("已格式化 · 12 字符 · Alt+Enter 压缩"))
  assert_true(harness.has_text("{\n  \"a\": 1\n}") is false)
  // The body is one text view holding the whole formatted document, so its
  // lines are drawn as hard breaks instead of one escaped string.
  assert_true(harness.has_text("  \"a\": 1"))
}

///|
test "alt+enter reverses without also submitting the text field" {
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
    @core.AppEvent::TextInput(
      @core.TextInputEvent::InsertText("json {\"a\":1}"),
    ),
  )
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(
      @core.KeyboardEvent::new(
        key="Enter",
        modifiers=@core.KeyModifiers::new(alt=true),
      ),
    ),
  )
  assert_true(harness.has_text("已压缩 · 7 字符 · Alt+Enter 格式化"))
  // The query field must not have treated Alt+Enter as a plain submit either:
  // that would have copied the formatting the user just asked to undo.
  assert_eq(copied.val, "")
}

///|
test "enter on an empty payload reads the clipboard and formats it" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(clipboard_read=fn(deliver) {
      deliver(Some("{\"a\":1}"))
    }),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("json ")),
  )
  assert_true(harness.has_text("输入要格式化或压缩的 JSON"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_true(harness.has_text("已格式化 · 12 字符 · Alt+Enter 压缩"))
  assert_true(harness.has_text("已从剪贴板读取 7 字符"))
}

///|
test "an empty clipboard is reported instead of converting nothing" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("json "))
  let answered = @app.update(model, @app.ClipboardRead(None))
  assert_eq(answered.status, "剪贴板里没有文本")
  assert_eq(json_draft_of(answered).unwrap().outcome, @jsonfmt.Waiting)
}

///|
test "a clipboard answer that arrives after typing is dropped" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("json "))
  let typed = @app.update(model, @app.QueryChanged("json [1]"))
  let late = @app.update(typed, @app.ClipboardRead(Some("{\"a\":1}")))
  assert_eq(
    json_draft_of(late).unwrap().outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "[\n  1\n]"),
  )
  assert_eq(late.status, "")
}

///|
test "a clipboard payload is trimmed like a typed one" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("json "))
  let seeded = @app.update(model, @app.ClipboardRead(Some("  {\"a\":1}\r\n")))
  assert_eq(seeded.pasted, Some("{\"a\":1}"))
  assert_eq(
    json_draft_of(seeded).unwrap().outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": 1\n}"),
  )
}
