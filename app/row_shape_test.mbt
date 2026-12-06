///|
/// Every drawn text run, in paint order.
fn drawn_texts(harness : @test_support.WidgetHarness) -> Array[String] {
  let texts : Array[String] = []
  for command in harness.commands() {
    match command {
      @core.DrawCommand::DrawText(run) => texts.push(run.text)
      _ => ()
    }
  }
  texts
}

///|
/// The match bands drawn inside `frame`: the rounded rects that share the
/// label's line box and start within its column.
fn bands_over(
  harness : @test_support.WidgetHarness,
  frame : @core.Rect,
) -> Array[@core.Rect] {
  let bands : Array[@core.Rect] = []
  for command in harness.commands() {
    match command {
      @core.DrawCommand::FillRoundedRect(rounded, _color) => {
        let band = rounded.rect
        if band.origin.y == frame.origin.y &&
          band.size.height == frame.size.height &&
          band.origin.x >= frame.origin.x &&
          band.origin.x < frame.origin.x + frame.size.width {
          bands.push(band)
        }
      }
      _ => ()
    }
  }
  bands
}

///|
/// One launcher of `entries` at the shipped window size.
fn row_harness(
  entries : Array[@moon_launcher.LauncherEntry],
) -> @test_support.WidgetHarness {
  let window = @app.LauncherWindow::new()
  @test_support.WidgetHarness::from_program(
    program=@app.program(entries~),
    width=window.width,
    height=window.height,
  )
}

///|
/// Type `query` into an unfocused launcher.
fn type_query(
  harness : @test_support.WidgetHarness,
  query : String,
) -> Unit raise {
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText(query)),
  )
}

///|
test "a row shows the target beside the name so equal names stay apart" {
  let window = @app.LauncherWindow::new()
  let harness = row_harness([
    @moon_launcher.LauncherEntry::new(
      name="Notes",
      target="C:\\Tools\\notes.exe",
    ),
    @moon_launcher.LauncherEntry::new(
      name="Notes",
      target="D:\\Vault\\notes.exe",
    ),
  ])
  // The name is still drawn in one run, and each row carries its own target.
  assert_true(harness.has_text("Notes"))
  assert_true(harness.has_text("C:\\Tools\\notes.exe"))
  assert_true(harness.has_text("D:\\Vault\\notes.exe"))
  guard harness.text_frame("C:\\Tools\\notes.exe") is Some(tools) else {
    fail("expected a drawn frame for the first target")
  }
  guard harness.text_frame("D:\\Vault\\notes.exe") is Some(vault) else {
    fail("expected a drawn frame for the second target")
  }
  // Two rows, one line each: the same name is told apart by the target on its
  // own line.
  assert_false(tools.origin.y == vault.origin.y)
  // Both targets sit in one trailing column, on the row's right-hand side.
  assert_eq(tools.origin.x, vault.origin.x)
  assert_eq(tools.size.width, vault.size.width)
  assert_true(tools.origin.x + tools.size.width > window.content_width() * 0.9)
}

///|
test "the band marks the characters the query matched" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
  let prefix = row_harness(entries)
  type_query(prefix, "ter")
  guard prefix.text_frame("Terminal") is Some(name) else {
    fail("expected a drawn frame for the name")
  }
  let prefix_bands = bands_over(prefix, name)
  assert_eq(prefix_bands.length(), 1)
  // A name-prefix hit starts at the first character...
  assert_eq(prefix_bands[0].origin.x, name.origin.x)
  // ...and covers only the matched run, not the whole name.
  assert_true(prefix_bands[0].size.width < name.size.width)
  let inner = row_harness(entries)
  type_query(inner, "minal")
  guard inner.text_frame("Terminal") is Some(inner_name) else {
    fail("expected a drawn frame for the name")
  }
  let inner_bands = bands_over(inner, inner_name)
  assert_eq(inner_bands.length(), 1)
  // A name-contains hit starts after the three characters before it: the band
  // sits exactly where the `ter` band ends. Two measurements of the same three
  // characters, so the offset agrees to within rounding.
  let offset = inner_bands[0].origin.x - inner_name.origin.x
  assert_true(offset > prefix_bands[0].size.width - 0.5)
  assert_true(offset < prefix_bands[0].size.width + 0.5)
  assert_true(inner_bands[0].size.width > prefix_bands[0].size.width)
}

///|
test "a target-only match marks the target instead of the name" {
  let harness = row_harness([
    @moon_launcher.LauncherEntry::new(name="记事本", target="notepad.exe"),
  ])
  type_query(harness, "notepad")
  guard harness.text_frame("记事本") is Some(name) else {
    fail("expected a drawn frame for the name")
  }
  guard harness.text_frame("notepad.exe") is Some(target) else {
    fail("expected a drawn frame for the target")
  }
  // The name was not hit, so it carries no mark: the band is under the target.
  assert_eq(bands_over(harness, name).length(), 0)
  let target_bands = bands_over(harness, target)
  assert_eq(target_bands.length(), 1)
  assert_true(target_bands[0].size.width < target.size.width)
}

///|
test "a long target is shortened instead of squeezing the name" {
  let long = "C:\\Program Files\\Vendor\\Deep\\Folder\\Program\\program.exe"
  let window = @app.LauncherWindow::new()
  let harness = row_harness([
    @moon_launcher.LauncherEntry::new(name="Terminal", target=long),
  ])
  // The name keeps its own column and is drawn whole...
  assert_true(harness.has_text("Terminal"))
  // ...while the path that does not fit is cut with an ellipsis.
  assert_false(harness.has_text(long))
  assert_true(drawn_texts(harness).any(text => text.has_suffix("…")))
  guard harness.text_frame("Terminal") is Some(name) else {
    fail("expected a drawn frame for the name")
  }
  assert_true(name.size.width > window.content_width() * 0.5)
}
