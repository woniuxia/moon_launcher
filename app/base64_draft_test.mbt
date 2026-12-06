///|
/// The base64 draft, when the screen is one.
fn base64_draft_of(model : @app.Model) -> @b64.Base64Draft? {
  match model.screen {
    @app.Base64Draft(draft) => Some(draft)
    _ => None
  }
}

///|
test "base64 mode hides the candidates and Enter copies the converted text" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(entries=demo_entries(), clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("b64 你好"))
  assert_eq(candidate_names(model), [])
  assert_eq(
    base64_draft_of(model).unwrap().outcome,
    @b64.Converted(@b64.Encode, "5L2g5aW9"),
  )
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "5L2g5aW9")
  assert_eq(confirmed.status, "已复制 8 字符")
}

///|
test "a payload that reads as base64 is decoded on Enter" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("b64 aGVsbG8="))
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(copied.val, "hello")
  assert_eq(confirmed.status, "已复制 5 字符")
}

///|
test "an empty base64 payload copies nothing" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("b64 "))
  assert_eq(base64_draft_of(model).unwrap().outcome, @b64.Waiting)
  let confirmed = @app.update(model, @app.Confirm)
  assert_eq(confirmed.status, "")
  assert_eq(copied.val, "")
}

///|
test "a rejected clipboard write still names the size" {
  let model = @app.Model::new(clipboard_write=fn(_text) { false })
  let model = @app.update(model, @app.QueryChanged("b64 aGVsbG8="))
  assert_eq(@app.update(model, @app.Confirm).status, "复制失败 · 5 字符")
}

///|
test "a query that only starts with b64 still filters the catalog" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="b64tool", target="b64tool.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
  let model = @app.update(
    @app.Model::new(entries~),
    @app.QueryChanged("b64tool"),
  )
  assert_eq(candidate_names(model), ["b64tool"])
  assert_true(base64_draft_of(model) is None)
}

///|
test "clicking has no row to land on in base64 mode" {
  let copied : Ref[String] = Ref("")
  let model = @app.Model::new(clipboard_write=fn(text) {
    copied.val = text
    true
  })
  let model = @app.update(model, @app.QueryChanged("b64 aGVsbG8="))
  let chosen = @app.update(model, @app.Choose(0))
  assert_eq(copied.val, "")
  assert_eq(chosen.status, "")
}

///|
test "clear leaves base64 mode" {
  let model = @app.update(
    @app.Model::new(entries=demo_entries()),
    @app.QueryChanged("b64 aGVsbG8="),
  )
  let cleared = @app.update(model, @app.Clear)
  assert_eq(cleared.query, "")
  assert_true(base64_draft_of(cleared) is None)
  assert_eq(candidate_names(cleared).length(), 4)
}

///|
test "typing a base64 query renders the direction caption" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("b64 你好")),
  )
  assert_true(harness.has_text("已编码 · 8 字符 · Alt+Enter 解码"))
  assert_true(harness.has_text("5L2g5aW9"))
}

///|
test "alt+enter reverses the direction of the draft" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("b64 aGVsbG8="))
  let reversed = @app.update(model, @app.Reverse)
  assert_eq(
    base64_draft_of(reversed).unwrap().outcome,
    @b64.Converted(@b64.Encode, "YUdWc2JHOD0="),
  )
  // Reversing leaves the payload alone, so the next reversal comes back.
  assert_eq(
    base64_draft_of(@app.update(reversed, @app.Reverse)).unwrap().outcome,
    @b64.Converted(@b64.Decode, "hello"),
  )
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
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("b64 hello")),
  )
  assert_true(harness.has_text("已编码 · 8 字符 · Alt+Enter 解码"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(
      @core.KeyboardEvent::new(
        key="Enter",
        modifiers=@core.KeyModifiers::new(alt=true),
      ),
    ),
  )
  assert_true(
    harness.has_text("不是合法的 base64 · 5 字符 · Alt+Enter 编码"),
  )
  assert_true(harness.has_text("hello"))
  // The query field must not have treated Alt+Enter as a plain submit either:
  // that would have copied the encoding the user just asked to undo.
  assert_eq(copied.val, "")
}

///|
test "enter on an empty payload reads the clipboard and converts it" {
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(clipboard_read=fn(deliver) {
      deliver(Some("aGVsbG8="))
    }),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("b64 ")),
  )
  assert_true(harness.has_text("输入要编码或解码的文本"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_true(harness.has_text("已解码 · 5 字符 · Alt+Enter 编码"))
  assert_true(harness.has_text("hello"))
  assert_true(harness.has_text("已从剪贴板读取 8 字符"))
}

///|
test "an empty clipboard is reported instead of converting nothing" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("b64 "))
  let answered = @app.update(model, @app.ClipboardRead(None))
  assert_eq(answered.status, "剪贴板里没有文本")
  assert_eq(base64_draft_of(answered).unwrap().outcome, @b64.Waiting)
}

///|
test "a clipboard answer that arrives after typing is dropped" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("b64 "))
  let typed = @app.update(model, @app.QueryChanged("b64 aGVsbG8="))
  let late = @app.update(typed, @app.ClipboardRead(Some("5L2g5aW9")))
  assert_eq(
    base64_draft_of(late).unwrap().outcome,
    @b64.Converted(@b64.Decode, "hello"),
  )
  assert_eq(late.status, "")
}

///|
test "changing the query forgets the clipboard payload" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("b64 "))
  let seeded = @app.update(model, @app.ClipboardRead(Some("aGVsbG8=")))
  assert_eq(seeded.pasted, Some("aGVsbG8="))
  let retyped = @app.update(seeded, @app.QueryChanged("b64 "))
  assert_eq(retyped.pasted, None)
  assert_eq(base64_draft_of(retyped).unwrap().outcome, @b64.Waiting)
}

///|
test "a clipboard payload is trimmed like a typed one" {
  let model = @app.update(@app.Model::new(), @app.QueryChanged("b64 "))
  let seeded = @app.update(model, @app.ClipboardRead(Some("  aGVsbG8=\r\n")))
  assert_eq(seeded.pasted, Some("aGVsbG8="))
  assert_eq(
    base64_draft_of(seeded).unwrap().outcome,
    @b64.Converted(@b64.Decode, "hello"),
  )
}
