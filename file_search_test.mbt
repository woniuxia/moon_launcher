// Blackbox tests for the file search's pure half: the traversal, its ranks, its
// two limits, the cache, and the payload the `f ` prefix carves out.
//
// A fake tree stands in for the filesystem, so every case runs on all four
// targets; `win_programs` tests the real directory read against a temporary
// directory.

///|
fn item(name : String, is_dir : Bool) -> @moon_launcher.DirEntry {
  @moon_launcher.DirEntry::new(name~, is_dir~)
}

///|
fn file(name : String) -> @moon_launcher.DirEntry {
  item(name, false)
}

///|
fn folder(name : String) -> @moon_launcher.DirEntry {
  item(name, true)
}

///|
/// One directory tree as the traversal sees it, plus the roots and directories a
/// test wants to fail, and a count of how often it was read.
struct FakeTree {
  dirs : Map[String, Array[@moon_launcher.DirEntry]]
  broken : Map[String, String]
  mut calls : Int32
}

///|
fn fake_tree(dirs : Map[String, Array[@moon_launcher.DirEntry]]) -> FakeTree {
  { dirs, broken: Map([]), calls: 0, }
}

///|
/// The listing callback a tree offers: a known directory answers with its items,
/// a broken one with its reason, and anything else is a directory that is not
/// there.
fn listing(
  tree : FakeTree,
) -> (String) -> Result[Array[@moon_launcher.DirEntry], String] {
  fn(path) {
    tree.calls = tree.calls + 1
    match tree.broken.get(path.to_lower()) {
      Some(reason) => return Err(reason)
      None => ()
    }
    match tree.dirs.get(path.to_lower()) {
      Some(items) => Ok(items)
      None => Err("找不到目标路径")
    }
  }
}

///|
/// The tree most cases search: `Docs` holds a file, a folder and a Chinese name;
/// `Docs\Projects` holds two files; `Downloads` holds one file.
fn sample_tree() -> FakeTree {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  dirs.set("c:\\docs", [
    file("report.txt"),
    file("report-final.txt"),
    file("my-report.txt"),
    file("prereport.log"),
    file("报告.txt"),
    folder("Projects"),
  ])
  dirs.set("c:\\docs\\projects", [file("plan.md"), file("plan2.md")])
  dirs.set("c:\\downloads", [file("setup.exe"), file("Report card.txt")])
  fake_tree(dirs)
}

///|
fn hits(search : @moon_launcher.FileSearch) -> Array[String] {
  search.hits.map(fn(hit) { hit.name })
}

///|
fn search(
  tree : FakeTree,
  roots : Array[String],
  payload : String,
) -> @moon_launcher.FileSearch {
  @moon_launcher.file_search(roots, payload, list_dir=listing(tree))
}

///|
test "the prefix is f and a space, so a name starting with f still filters" {
  assert_eq(@moon_launcher.file_search_payload("f x"), Some("x"))
  assert_eq(@moon_launcher.file_search_payload("f 报告"), Some("报告"))
  assert_eq(@moon_launcher.file_search_payload("f   padded  "), Some("padded"))
  // `f` alone and every name that merely starts with `f` stay catalog queries.
  assert_eq(@moon_launcher.file_search_payload("f"), None)
  assert_eq(@moon_launcher.file_search_payload("finder"), None)
  assert_eq(@moon_launcher.file_search_payload("fx"), None)
  assert_eq(@moon_launcher.file_search_payload("F x"), None)
}

///|
test "a name prefix outranks a word start, which outranks the middle of a name" {
  let tree = sample_tree()
  let found = search(tree, ["C:\\Docs"], "report")
  // Rank first: `report.txt` and `report-final.txt` start with the payload,
  // `my-report.txt` has it at a word start, `prereport.log` only inside.
  assert_eq(hits(found), [
    "report.txt", "report-final.txt", "my-report.txt", "prereport.log",
  ])
  assert_eq(found.hits[0].path, "C:\\Docs\\report.txt")
  assert_eq(found.hits[0].directory, "C:\\Docs")
  assert_false(found.truncated)
  assert_eq(found.notes.length(), 0)
}

///|
test "matching ignores case on both sides" {
  let tree = sample_tree()
  assert_eq(
    hits(search(tree, ["C:\\Docs"], "REPORT")),
    hits(search(tree, ["C:\\Docs"], "report")),
  )
  assert_eq(hits(search(tree, ["C:\\Downloads"], "report card")), [
    "Report card.txt",
  ])
  assert_eq(hits(search(tree, ["C:\\docs"], "PLAN")), ["plan.md", "plan2.md"])
}

///|
test "a directory is a hit like a file, and the walk goes on below it" {
  let tree = sample_tree()
  let found = search(tree, ["C:\\Docs"], "projects")
  assert_eq(hits(found), ["Projects"])
  assert_eq(found.hits[0].path, "C:\\Docs\\Projects")
  assert_eq(found.hits[0].directory, "C:\\Docs")
  // The payload reached the nested directory through the walk.
  assert_eq(hits(search(tree, ["C:\\Docs"], "plan")), ["plan.md", "plan2.md"])
}

///|
test "a payload nothing matches reports no hit and no truncation" {
  let tree = sample_tree()
  let found = search(tree, ["C:\\Docs"], "zzz")
  assert_eq(found.hits.length(), 0)
  assert_false(found.truncated)
  assert_eq(found.notes.length(), 0)
}

///|
test "an empty payload walks nothing at all" {
  let tree = sample_tree()
  let found = search(tree, ["C:\\Docs", "C:\\Downloads"], "")
  assert_eq(found.hits.length(), 0)
  assert_false(found.truncated)
  assert_eq(tree.calls, 0)
  // The payload the screen shows the hint for is the empty one.
  assert_eq(found.payload, "")
}

///|
test "a root that cannot be read is skipped with its reason, not fatal" {
  let tree = sample_tree()
  tree.broken.set("c:\\locked", "没有权限打开")
  let found = search(tree, ["C:\\Locked", "C:\\Downloads"], "setup")
  assert_eq(hits(found), ["setup.exe"])
  assert_eq(found.notes.length(), 1)
  assert_true(found.notes[0].contains("C:\\Locked"))
  assert_true(found.notes[0].contains("没有权限打开"))
}

///|
test "only a root that was given is searched" {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  dirs.set("c:\\docs", [file("notes.txt")])
  dirs.set("d:\\elsewhere", [file("secret notes.txt")])
  let tree = fake_tree(dirs)
  // The other directory exists and is readable, but it is not a search root.
  assert_eq(hits(search(tree, ["C:\\Docs"], "notes")), ["notes.txt"])
  assert_eq(tree.calls, 1)
  assert_eq(hits(search(tree, ["C:\\Docs"], "secret")).length(), 0)
}

///|
test "the node limit stops the walk and says the result is incomplete" {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  let items : Array[@moon_launcher.DirEntry] = []
  let mut index = 0
  while index <= @moon_launcher.FILE_SEARCH_NODE_LIMIT {
    items.push(file("item\{index}.txt"))
    index = index + 1
  }
  dirs.set("c:\\big", items)
  let tree = fake_tree(dirs)
  let found = search(tree, ["C:\\Big"], "item")
  assert_true(found.truncated)
  assert_eq(found.hits.length(), @moon_launcher.FILE_SEARCH_RESULT_LIMIT)
}

///|
test "the result cap keeps the best 50 rows and says it cut the list" {
  let dirs : Map[String, Array[@moon_launcher.DirEntry]] = Map([])
  let items : Array[@moon_launcher.DirEntry] = []
  let mut index = 0
  while index < 60 {
    items.push(file("note\{index}.txt"))
    index = index + 1
  }
  dirs.set("c:\\notes", items)
  let tree = fake_tree(dirs)
  let found = search(tree, ["C:\\Notes"], "note")
  assert_eq(found.hits.length(), @moon_launcher.FILE_SEARCH_RESULT_LIMIT)
  assert_true(found.truncated)
  // Every kept row is a real hit, in the order the ranks and the name tail
  // decide: `note0.txt`, `note1.txt`, ... `note9.txt` come first by length.
  assert_eq(found.hits[0].name, "note0.txt")
  assert_eq(found.hits[9].name, "note9.txt")
}

///|
test "the same roots and payload are walked once, a change walks again" {
  let tree = sample_tree()
  let cache = @moon_launcher.FileSearchCache::new()
  let roots = ["C:\\Docs"]
  let first = @moon_launcher.file_search_cached(
    cache,
    roots,
    "report",
    list_dir=listing(tree),
  )
  assert_eq(tree.calls, 2)
  let second = @moon_launcher.file_search_cached(
    cache,
    roots,
    "report",
    list_dir=listing(tree),
  )
  // Served from the cache: no directory read at all.
  assert_eq(tree.calls, 2)
  assert_eq(hits(second), hits(first))
  // Case and padding are not part of the key either.
  let _ = @moon_launcher.file_search_cached(
    cache,
    roots,
    "  REPORT ",
    list_dir=listing(tree),
  )
  assert_eq(tree.calls, 2)
  // A new payload misses.
  let _ = @moon_launcher.file_search_cached(
    cache,
    roots,
    "plan",
    list_dir=listing(tree),
  )
  assert_eq(tree.calls, 4)
  // A new root set misses too.
  let _ = @moon_launcher.file_search_cached(
    cache,
    ["C:\\Docs", "C:\\Downloads"],
    "plan",
    list_dir=listing(tree),
  )
  assert_true(tree.calls > 4)
}

///|
fn ranges_of(found : Array[@moon_launcher.CharRange]) -> Array[(Int32, Int32)] {
  found.map(fn(range) { (range.start, range.end) })
}

///|
fn hit_ranges_of(name : String, payload : String) -> Array[(Int32, Int32)] {
  ranges_of(@moon_launcher.file_hit_ranges(name, payload))
}

///|
test "a hit's marks follow the fragment that matched" {
  assert_eq(hit_ranges_of("report.txt", "report"), [(0, 6)])
  assert_eq(hit_ranges_of("my-report.txt", "report"), [(3, 9)])
  assert_eq(hit_ranges_of("my report.txt", "report"), [(3, 9)])
  // Nothing matched: no mark, so a row never bands text the search did not use.
  assert_eq(hit_ranges_of("report.txt", "zzz"), [])
  // A word-initial hit marks one character per word, the same as a candidate.
  assert_eq(hit_ranges_of("Report Card", "rc"), [(0, 1), (7, 8)])
}

///|
test "the state file's search_roots are read as a list of directories" {
  let state = @moon_launcher.LauncherState::new()
  assert_eq(state.search_roots().length(), 0)
  guard @moon_launcher.parse_state(
      "{\"search_roots\":[\" D:\\\\Notes \",\"\",\"E:\\\\Archive\",7]}",
    )
    is Ok(parsed) else {
    abort("带 search_roots 的状态没有解析")
  }
  // Blank entries and entries that are not strings are skipped, not guessed at.
  assert_eq(parsed.search_roots(), ["D:\\Notes", "E:\\Archive"])
  // A member of the wrong shape yields no roots and does not fail the file.
  guard @moon_launcher.parse_state("{\"search_roots\":\"D:\\\\Notes\"}")
    is Ok(wrong_shape) else {
    abort("search_roots 是字符串时整个文件被拒了")
  }
  assert_eq(wrong_shape.search_roots().length(), 0)
}
