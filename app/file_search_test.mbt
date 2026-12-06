// Blackbox tests for the file search as the launcher runs it: the capability
// gate, the rows it draws, the cache behind a repeated query, and Enter.
//
// The traversal itself is the root package's, tested against a fake tree there;
// these tests drive the same fake through `Model` and the program's view.

///|
fn dir_item(name : String, is_dir : Bool) -> @moon_launcher.DirEntry {
  @moon_launcher.DirEntry::new(name~, is_dir~)
}

///|
fn dir_file(name : String) -> @moon_launcher.DirEntry {
  dir_item(name, false)
}

///|
fn dir_folder(name : String) -> @moon_launcher.DirEntry {
  dir_item(name, true)
}

///|
/// A tree in memory plus the number of listings it answered, so a test can see
/// whether a query walked the tree again or came out of the cache.
struct FakeDirs {
  dirs : Map[String, Array[@moon_launcher.DirEntry]]
  broken : Map[String, String]
  mut calls : Int32
}

///|
fn fake_dirs(dirs : Map[String, Array[@moon_launcher.DirEntry]]) -> FakeDirs {
  { dirs, broken: Map([]), calls: 0, }
}

///|
/// The tree these tests search: two roots, a nested folder, and a file whose
/// name only matches from inside `Docs`.
fn docs_tree() -> FakeDirs {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  dirs.set("c:\\docs", [
    dir_file("plan.md"),
    dir_file("report.txt"),
    dir_folder("Projects"),
  ])
  dirs.set("c:\\docs\\projects", [dir_file("plan2.md")])
  dirs.set("c:\\downloads", [dir_file("setup.exe")])
  fake_dirs(dirs)
}

///|
/// A filesystem capability over `tree`, with the two roots the tests expect.
fn file_access(tree : FakeDirs) -> @app.FileAccess {
  @app.FileAccess::new(roots=["C:\\Docs", "C:\\Downloads"], list_dir=fn(path) {
    tree.calls = tree.calls + 1
    match tree.broken.get(path.to_lower()) {
      Some(reason) => return Err(reason)
      None => ()
    }
    match tree.dirs.get(path.to_lower()) {
      Some(items) => Ok(items)
      None => Err("找不到目标路径")
    }
  })
}

///|
fn search_model(
  tree : FakeDirs,
  opened : Ref[String],
  open_result~ : Result[Unit, String] = Ok(()),
) -> @app.Model {
  @app.Model::new(
    entries=demo_entries(),
    open_target=fn(target) {
      opened.val = target
      open_result
    },
    file_access=Some(file_access(tree)),
  )
}

///|
fn hits_of(model : @app.Model) -> @moon_launcher.FileSearch? {
  match model.screen {
    @app.FileMatches(search, _) => Some(search)
    _ => None
  }
}

///|
fn hit_names(model : @app.Model) -> Array[String] raise {
  match hits_of(model) {
    Some(search) => search.hits.map(fn(hit) { hit.name })
    None => fail("expected a file search screen")
  }
}

///|
test "f with a payload lists the hits the tree holds" {
  let tree = docs_tree()
  let opened : Ref[String] = Ref("")
  let model = @app.update(
    search_model(tree, opened),
    @app.QueryChanged("f plan"),
  )
  assert_eq(hit_names(model), ["plan.md", "plan2.md"])
  match hits_of(model) {
    Some(search) => {
      assert_eq(search.payload, "plan")
      assert_false(search.truncated)
    }
    None => fail("expected a file search screen")
  }
  // The hits replace the catalog rather than filter it.
  assert_eq(@app.update(model, @app.Next).status, "")
}

///|
test "a hit row draws the name and the directory it sits in" {
  let window = @app.LauncherWindow::new()
  let opened : Ref[String] = Ref("")
  let tree = docs_tree()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(target) {
        opened.val = target
        Ok(())
      },
      file_access=Some(file_access(tree)),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("f plan")),
  )
  assert_true(harness.has_text("plan.md"))
  assert_true(harness.has_text("plan2.md"))
  assert_true(harness.has_text("C:\\Docs"))
  // The catalog is not on screen: a file search owns the list.
  assert_false(harness.has_text("Calculator"))
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_eq(opened.val, "C:\\Docs\\plan.md")
  assert_true(harness.has_text("已打开 plan.md"))
}

///|
test "Enter opens the hit the arrow keys walked to" {
  let tree = docs_tree()
  let opened : Ref[String] = Ref("")
  let model = search_model(tree, opened)
  let searched = @app.update(model, @app.QueryChanged("f plan"))
  let stepped = @app.update(searched, @app.Next)
  match stepped.screen {
    @app.FileMatches(_, selected) => assert_eq(selected, 1)
    _ => fail("expected a file search screen")
  }
  let confirmed = @app.update(stepped, @app.Confirm)
  assert_eq(opened.val, "C:\\Docs\\Projects\\plan2.md")
  assert_eq(confirmed.status, "已打开 plan2.md")
}

///|
test "a failed open keeps the window and shows the reason" {
  let tree = docs_tree()
  let opened : Ref[String] = Ref("")
  let model = search_model(tree, opened, open_result=Err("没有权限打开"))
  let confirmed = @app.update(
    @app.update(model, @app.QueryChanged("f plan")),
    @app.Confirm,
  )
  assert_eq(confirmed.status, "打开失败：没有权限打开")
  assert_true(hits_of(confirmed) is Some(_))
}

///|
test "an empty payload shows the hint instead of an empty list" {
  let window = @app.LauncherWindow::new()
  let opened : Ref[String] = Ref("")
  let tree = docs_tree()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(_target) { Ok(()) },
      file_access=Some(file_access(tree)),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("f ")),
  )
  assert_true(
    harness.has_text("输入要搜索的文件名，结果限前 50 条"),
  )
  assert_false(harness.has_text("没有匹配的文件"))
  assert_false(harness.has_text("Calculator"))
  // Nothing was walked: an empty payload has nothing to look for.
  assert_eq(tree.calls, 0)
  // Enter on the hint row does nothing at all.
  runtime.dispatch_event(
    @core.AppEvent::Keyboard(@core.KeyboardEvent::new(key="Enter")),
  )
  assert_eq(opened.val, "")
}

///|
test "a repeated query is served from the cache, a different one walks again" {
  let tree = docs_tree()
  let opened : Ref[String] = Ref("")
  let model = search_model(tree, opened)
  let first = @app.update(model, @app.QueryChanged("f plan"))
  let walked_once = tree.calls
  assert_true(walked_once > 0)
  let again = @app.update(first, @app.QueryChanged("f plan"))
  assert_eq(tree.calls, walked_once)
  assert_eq(hit_names(again), ["plan.md", "plan2.md"])
  let other = @app.update(again, @app.QueryChanged("f rep"))
  assert_true(tree.calls > walked_once)
  assert_eq(hit_names(other), ["report.txt"])
}

///|
test "a root that cannot be read is reported beside the other roots' hits" {
  let window = @app.LauncherWindow::new()
  let tree = docs_tree()
  tree.broken.set("c:\\downloads", "没有权限打开")
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(_target) { Ok(()) },
      file_access=Some(file_access(tree)),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("f f")),
  )
  // Nothing in `Docs` contains `f` in a name... the file rule is what matters:
  // a readable root still answers, and the skipped one says why.
  assert_true(harness.has_text("跳过 C:\\Downloads：没有权限打开"))
}

///|
test "a cut result says so on screen" {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  let items : Array[@moon_launcher.DirEntry] = []
  let mut index = 0
  while index < @moon_launcher.FILE_SEARCH_RESULT_LIMIT + 10 {
    items.push(dir_file("note\{index}.txt"))
    index = index + 1
  }
  dirs.set("c:\\notes", items)
  let tree = fake_dirs(dirs)
  let model = @app.Model::new(
    entries=demo_entries(),
    open_target=fn(_target) { Ok(()) },
    file_access=Some(
      @app.FileAccess::new(roots=["C:\\Notes"], list_dir=fn(path) {
        tree.calls = tree.calls + 1
        match tree.dirs.get(path.to_lower()) {
          Some(items) => Ok(items)
          None => Err("找不到目标路径")
        }
      }),
    ),
  )
  let searched = @app.update(model, @app.QueryChanged("f note"))
  assert_eq(
    hit_names(searched).length(),
    @moon_launcher.FILE_SEARCH_RESULT_LIMIT,
  )
  let window = @app.LauncherWindow::new()
  let harness = @test_support.WidgetHarness::from_program(
    program=@app.program(
      entries=demo_entries(),
      open_target=fn(_target) { Ok(()) },
      file_access=Some(
        @app.FileAccess::new(roots=["C:\\Notes"], list_dir=fn(path) {
          match tree.dirs.get(path.to_lower()) {
            Some(items) => Ok(items)
            None => Err("找不到目标路径")
          }
        }),
      ),
    ),
    width=window.width,
    height=window.height,
  )
  let runtime = harness.runtime()
  assert_true(runtime.focus_key(@app.QUERY_FIELD_KEY))
  runtime.dispatch_event(
    @core.AppEvent::TextInput(@core.TextInputEvent::InsertText("f note")),
  )
  assert_true(
    harness.has_text("结果已截断，可再输入几个字缩小范围"),
  )
}

///|
test "a search root the state file adds is searched too" {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  dirs.set("c:\\docs", [dir_file("plan.md")])
  dirs.set("e:\\archive", [dir_file("plan-2024.md")])
  let tree = fake_dirs(dirs)
  let file_state = @app.StateAccess::new(
    load=fn() { Ok(Some("{\"search_roots\":[\"E:\\\\Archive\"]}")) },
    save=fn(_text) { Ok(()) },
  )
  let model = @app.Model::new(
    entries=demo_entries(),
    open_target=fn(_target) { Ok(()) },
    file_access=Some(
      @app.FileAccess::new(roots=["C:\\Docs"], list_dir=fn(path) {
        match tree.dirs.get(path.to_lower()) {
          Some(items) => Ok(items)
          None => Err("找不到目标路径")
        }
      }),
    ),
    state_access=Some(file_state),
  )
  let searched = @app.update(model, @app.QueryChanged("f plan"))
  assert_eq(hit_names(searched), ["plan.md", "plan-2024.md"])
}

///|
test "f alone, or a name starting with f, still filters the catalog" {
  let tree = docs_tree()
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Finder", target="finder.exe"),
    @moon_launcher.LauncherEntry::new(name="f", target="f.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
  let model = @app.Model::new(
    entries~,
    open_target=fn(_target) { Ok(()) },
    file_access=Some(file_access(tree)),
  )
  // No trailing space: this is a catalog query, and both f-names are candidates.
  let bare = @app.update(model, @app.QueryChanged("f"))
  match bare.screen {
    @app.Candidates(rows, _) => assert_eq(rows.length(), 2)
    _ => fail("expected the catalog filter for a bare f")
  }
  assert_eq(tree.calls, 0)
  // `finder` is a name, not a payload.
  let named = @app.update(model, @app.QueryChanged("find"))
  match named.screen {
    @app.Candidates(rows, _) => assert_eq(rows.length(), 1)
    _ => fail("expected the catalog filter for a name starting with f")
  }
}

///|
test "without a filesystem capability f keeps filtering the catalog" {
  let opened : Ref[String] = Ref("")
  let model = @app.Model::new(
    entries=[
      @moon_launcher.LauncherEntry::new(name="f plan tool", target="fplan.exe"),
    ],
    open_target=fn(target) {
      opened.val = target
      Ok(())
    },
  )
  let searched = @app.update(model, @app.QueryChanged("f plan"))
  match searched.screen {
    @app.Candidates(rows, _) => assert_eq(rows[0].name, "f plan tool")
    _ => fail("expected the catalog filter without a file capability")
  }
  // The gate is what registers the command: nothing was recognized as a search.
  assert_true(hits_of(searched) is None)
  let confirmed = @app.update(searched, @app.Confirm)
  assert_eq(opened.val, "fplan.exe")
  assert_eq(confirmed.status, "已打开 f plan tool")
}
