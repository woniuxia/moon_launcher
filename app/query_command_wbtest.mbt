///|
/// A command that exists only in this test: it takes over the `x ` prefix and
/// counts Enter. It reuses the catalog's `Candidates` screen shape, so it
/// recognizes its own screens by the query it accepted instead of by a variant —
/// which is exactly what a real command that shares a shape with the catalog
/// would have to do.
fn counting_x_command(hits : Ref[Int32]) -> QueryCommand {
  let row = @moon_launcher.LauncherEntry::new(
    name="fake x row",
    target="fake-x.exe",
  )
  {
    accept: fn(query, _pasted) {
      if query.has_prefix("x ") {
        Some(Candidates([row], 0))
      } else {
        None
      }
    },
    confirm: fn(model) {
      if model.query.has_prefix("x ") {
        hits.val = hits.val + 1
        Some({ ..model, status: "fake 已确认 \{hits.val}", })
      } else {
        None
      }
    },
    // No click action: a click on the row falls through to the catalog path.
    choose: fn(_model, _index) { None },
  }
}

///|
/// A model whose registry is the shipped one with the fake command in front of
/// it: the one line a new command needs. `update`, `view` and `key_commands` are
/// the shipped implementations.
fn model_with_x_command(hits : Ref[Int32], opened : Ref[String]) -> Model {
  let base = Model::new(
    entries=[
      @moon_launcher.LauncherEntry::new(name="x 1 tool", target="x1.exe"),
    ],
    open_target=fn(target) {
      opened.val = target
      Ok(())
    },
  )
  let commands : Array[QueryCommand] = []
  commands.push(counting_x_command(hits))
  for command in base.commands {
    commands.push(command)
  }
  { ..base, commands, }
}

///|
/// The same assembly as `program()`, except the model is handed in so the test
/// can register a command the shipped registry does not have.
fn x_command_program(model : Model) -> @moui.Program[Model, Msg] {
  @moui.Program::new(
    init=fn() { (model, @moui.Effect::none()) },
    update=update_with_effects,
    view~,
  ).with_commands(commands=model => key_commands(model))
}

///|
test "one registry entry makes a new prefix work end to end" {
  let hits : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let window = LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=x_command_program(model_with_x_command(hits, opened)),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("x 1")),
  )
  // The shipped `view` draws the screen the command produced: its row is there
  // and the catalog match the query would otherwise produce is not.
  assert_true(harness.has_text("fake x row"))
  assert_false(harness.has_text("x 1 tool"))
  // The shipped `key_commands` steer that screen too: ArrowDown stays on the
  // single row, Enter then reaches the command's own action instead of opening
  // the row.
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="ArrowDown")),
  )
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_eq(hits.val, 1)
  assert_eq(opened.val, "")
  assert_true(harness.has_text("fake 已确认 1"))
  // A command without a click action leaves the click to the catalog path.
  harness.tap_text("fake x row")
  assert_true(harness.has_text("已选择 fake x row · fake-x.exe"))
}

///|
test "the shipped registry still owns the prefixes it had" {
  let model = Model::new(entries=[
    @moon_launcher.LauncherEntry::new(name="x 1 tool", target="x1.exe"),
  ])
  // `x ` is not a prefix the launcher knows, so it filters the catalog as
  // before.
  let names = match update(model, QueryChanged("x 1")).screen {
    Candidates(rows, selected) => {
      assert_eq(selected, 0)
      rows.map(fn(row) { row.name })
    }
    _ => []
  }
  assert_eq(names, ["x 1 tool"])
}

///|
test "a registry entry in front does not shadow the shipped commands" {
  let hits : Ref[Int32] = Ref(0)
  let opened : Ref[String] = Ref("")
  let window = LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=x_command_program(model_with_x_command(hits, opened)),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("=1+2")),
  )
  assert_true(harness.has_text("3"))
  assert_eq(hits.val, 0)
  assert_eq(opened.val, "")
}
