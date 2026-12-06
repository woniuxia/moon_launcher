// Blackbox tests run against the package's public API. Use `@moon_launcher` to import.
// Prefer high-level behaviors over implementation details.
// Run `moon test` to execute and `moon test --update` to refresh snapshots.

///|
fn fixture_entries() -> Array[@moon_launcher.LauncherEntry] {
  [
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
    @moon_launcher.LauncherEntry::new(
      name="File Manager",
      target="explorer.exe",
    ),
    @moon_launcher.LauncherEntry::new(name="Task Manager", target="taskmgr.exe"),
    @moon_launcher.LauncherEntry::new(name="记事本", target="notepad.exe"),
  ]
}

///|
test "parse_catalog reads packed rows and drops the ones without a name or target" {
  let text = "Terminal\twt.exe\n没有制表符的行\n\t没有名字\n没有目标\t\n文件管理器\tC:\\Start Menu\\文件管理器.lnk\n"
  let entries = @moon_launcher.parse_catalog(text)
  assert_eq(entries.length(), 2)
  assert_eq(entries[0].name, "Terminal")
  assert_eq(entries[0].target, "wt.exe")
  assert_eq(entries[1].name, "文件管理器")
  assert_eq(entries[1].target, "C:\\Start Menu\\文件管理器.lnk")
}

///|
test "parse_catalog sorts the catalog by name so an idle list is stable" {
  let text = "Terminal\twt.exe\nnotepad\tnotepad.exe\ncalc\tcalc.exe\n"
  let entries = @moon_launcher.parse_catalog(text)
  assert_eq(entries[0].name, "calc")
  assert_eq(entries[1].name, "notepad")
  assert_eq(entries[2].name, "Terminal")
}

///|
test "parse_catalog keeps one row per target, preferring the shortest name" {
  let text = "Google Chrome\tC:\\Start Menu\\chrome.lnk\nChrome\tC:\\Start Menu\\CHROME.LNK\n"
  let entries = @moon_launcher.parse_catalog(text)
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].name, "Chrome")
  assert_eq(entries[0].target, "C:\\Start Menu\\CHROME.LNK")
}

///|
test "parse_catalog turns empty text into an empty catalog" {
  assert_eq(@moon_launcher.parse_catalog("").length(), 0)
}

///|
test "filter_entries ranks name prefix over word start over target" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "t")
  assert_eq(matches.length(), 3)
  assert_eq(matches[0].name, "Terminal")
  assert_eq(matches[1].name, "Task Manager")
  assert_eq(matches[2].name, "记事本")
}

///|
test "filter_entries finds a word inside a multi-word name" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "manager")
  assert_eq(matches.length(), 2)
  assert_eq(matches[0].name, "File Manager")
  assert_eq(matches[1].name, "Task Manager")
}

///|
test "filter_entries matches the initials of a multi-word name" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "fm")
  assert_eq(matches.length(), 1)
  assert_eq(matches[0].name, "File Manager")
}

///|
test "filter_entries matches inside a word and ignores case" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "MANAG")
  assert_eq(matches.length(), 2)
  let inner = @moon_launcher.filter_entries(fixture_entries(), "nager")
  assert_eq(inner[0].name, "File Manager")
}

///|
test "filter_entries falls back to the target" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "notepad")
  assert_eq(matches.length(), 1)
  assert_eq(matches[0].name, "记事本")
}

///|
test "filter_entries prefers an exact name match" {
  let matches = @moon_launcher.filter_entries(fixture_entries(), "terminal")
  assert_eq(matches.length(), 1)
  assert_eq(matches[0].name, "Terminal")
}

///|
test "filter_entries keeps every row for a blank query" {
  let entries = fixture_entries()
  let matches = @moon_launcher.filter_entries(entries, "   ")
  assert_eq(matches.length(), entries.length())
  assert_eq(matches[0].name, entries[0].name)
}

///|
test "filter_entries returns nothing when no row matches" {
  assert_eq(@moon_launcher.filter_entries(fixture_entries(), "zzz").length(), 0)
}

///|
test "move_selection wraps around and handles an empty list" {
  assert_eq(@moon_launcher.move_selection(3, 0, 1), 1)
  assert_eq(@moon_launcher.move_selection(3, 2, 1), 0)
  assert_eq(@moon_launcher.move_selection(3, 0, -1), 2)
  assert_eq(@moon_launcher.move_selection(0, 0, 1), -1)
}

///|
test "render_menu marks only the selected row" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Calculator", target="calc.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
  assert_eq(
    @moon_launcher.render_menu(entries, 1),
    "  Calculator  calc.exe\n> Terminal  wt.exe\n",
  )
}
