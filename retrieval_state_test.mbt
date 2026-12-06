// Blackbox tests for what the state file changes about the candidate list:
// aliases as a second name, usage as the tie-break inside one rank, and the
// recent list an empty query offers.

///|
fn row(name : String, target : String) -> @moon_launcher.LauncherEntry {
  @moon_launcher.LauncherEntry::new(name~, target~)
}

///|
fn record(count : Int64, last_opened : Int64) -> @moon_launcher.UsageRecord {
  { count, last_opened, }
}

///|
fn names(entries : Array[@moon_launcher.LauncherEntry]) -> Array[String] {
  entries.map(fn(entry) { entry.name })
}

///|
/// Three rows that all match `app` at the name-prefix rank, with different
/// histories: only the history can decide their order.
fn app_rows() -> Array[@moon_launcher.LauncherEntry] {
  [
    row("App One", "one.exe"),
    row("App Two", "two.exe"),
    row("App Three", "3.exe"),
  ]
}

///|
test "one rank is ordered by how often a row was opened" {
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([
    ("one.exe", record(1L, 100L)),
    ("two.exe", record(5L, 100L)),
    ("3.exe", record(3L, 100L)),
  ])
  let found = @moon_launcher.filter_entries(app_rows(), "app", usage~)
  assert_eq(names(found), ["App Two", "App Three", "App One"])
}

///|
test "equal counts fall back to the most recent open" {
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([
    ("one.exe", record(2L, 100L)),
    ("two.exe", record(2L, 300L)),
    ("3.exe", record(2L, 200L)),
  ])
  let found = @moon_launcher.filter_entries(app_rows(), "app", usage~)
  assert_eq(names(found), ["App Two", "App Three", "App One"])
}

///|
test "frequency never moves a row across ranks" {
  // `Preeditor` merely contains the query and has been opened 99 times; `Zeta
  // Editor` offers it as a word start and was never opened.
  let entries = [row("Zeta Editor", "z.exe"), row("Preeditor", "p.exe")]
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([
    ("p.exe", record(99L, 9_000L)),
  ])
  let found = @moon_launcher.filter_entries(entries, "edit", usage~)
  assert_eq(names(found), ["Zeta Editor", "Preeditor"])
}

///|
test "an alias finds its entry without the name matching" {
  let entries = [row("记事本", "notepad.exe"), row("Terminal", "wt.exe")]
  let aliases : Map[String, String] = Map([("np", "notepad.exe")])
  let found = @moon_launcher.filter_entries(entries, "np", aliases~)
  assert_eq(names(found), ["记事本"])
  // The alias reaches the rank its own spelling deserves: a prefix hit here.
  assert_true(@moon_launcher.match_highlight(entries[0], "np") is None)
}

///|
test "a name hit outranks an alias hit at the same rank" {
  let entries = [row("Journal", "journal.exe"), row("Note", "note.exe")]
  let aliases : Map[String, String] = Map([("notes", "journal.exe")])
  // Both rows are a prefix hit: `Note` through its name, `Journal` through its
  // alias, and the name wins.
  let found = @moon_launcher.filter_entries(entries, "note", aliases~)
  assert_eq(names(found), ["Note", "Journal"])
}

///|
test "an alias is matched literally, never by pinyin" {
  let entries = [row("Terminal", "wt.exe")]
  let aliases : Map[String, String] = Map([("文件管理", "wt.exe")])
  assert_eq(
    @moon_launcher.filter_entries(entries, "wjgl", aliases~).length(),
    0,
  )
  assert_eq(
    @moon_launcher.filter_entries(entries, "文件", aliases~).length(),
    1,
  )
}

///|
test "an alias of another row does not leak onto its target twice" {
  let entries = [row("Notepad", "notepad.exe")]
  let aliases : Map[String, String] = Map([
    ("np", "notepad.exe"),
    ("notebook", "notepad.exe"),
  ])
  let found = @moon_launcher.filter_entries(entries, "no", aliases~)
  assert_eq(names(found), ["Notepad"])
}

///|
/// Twelve entries, each opened once, at a distinct time: the empty query can
/// only offer the ten most recent.
fn recently_used() -> (
  Array[@moon_launcher.LauncherEntry],
  Map[String, @moon_launcher.UsageRecord],
) {
  let entries : Array[@moon_launcher.LauncherEntry] = []
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([])
  for index in 0..<12 {
    let target = "app-\{index}.exe"
    entries.push(row("App \{index}", target))
    usage.set(target, record(1L, 1_000L * index.to_int64()))
  }
  (entries, usage)
}

///|
test "an empty query offers the ten most recently used rows" {
  let (entries, usage) = recently_used()
  let found = @moon_launcher.filter_entries(entries, "", usage~)
  assert_eq(found.length(), 10)
  assert_eq(found[0].name, "App 11")
  assert_eq(found[9].name, "App 2")
}

///|
test "an empty query offers the whole catalog when nothing was used" {
  let entries = app_rows()
  let found = @moon_launcher.filter_entries(entries, "  ")
  assert_eq(names(found), names(entries))
}

///|
test "usage no row claims leaves the whole catalog in place" {
  // A path draft records its own target; no catalog row can show it, so the
  // empty query must not turn into an empty list.
  let entries = app_rows()
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([
    ("C:\\temp\\note.txt", record(4L, 9_000L)),
  ])
  let found = @moon_launcher.filter_entries(entries, "", usage~)
  assert_eq(names(found), names(entries))
}

///|
test "the recent list is ordered by time, then by count" {
  let entries = [row("Old Favourite", "old.exe"), row("Fresh", "fresh.exe")]
  let usage : Map[String, @moon_launcher.UsageRecord] = Map([
    ("old.exe", record(50L, 1_000L)),
    ("fresh.exe", record(1L, 9_000L)),
  ])
  let found = @moon_launcher.filter_entries(entries, "", usage~)
  assert_eq(names(found), ["Fresh", "Old Favourite"])
}
