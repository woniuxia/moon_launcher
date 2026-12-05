// Blackbox tests run against the package's public API. Use `@moon_launcher` to import.
// Prefer high-level behaviors over implementation details.
// Run `moon test` to execute and `moon test --update` to refresh snapshots.

///|
test "filter_entries matches name and command case-insensitively" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Calculator", command="calc.exe"),
    @moon_launcher.LauncherEntry::new(
      name="File Manager",
      command="explorer.exe",
    ),
  ]
  let by_name = @moon_launcher.filter_entries(entries, "FILE")
  assert_eq(by_name.length(), 1)
  assert_eq(by_name[0].name, "File Manager")
  let by_command = @moon_launcher.filter_entries(entries, "calc")
  assert_eq(by_command.length(), 1)
  assert_eq(by_command[0].command, "calc.exe")
}

///|
test "filter_entries keeps every row for an empty query" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Calculator", command="calc.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", command="wt.exe"),
  ]
  assert_eq(@moon_launcher.filter_entries(entries, "").length(), 2)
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
    @moon_launcher.LauncherEntry::new(name="Calculator", command="calc.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", command="wt.exe"),
  ]
  assert_eq(
    @moon_launcher.render_menu(entries, 1),
    "  Calculator  calc.exe\n> Terminal  wt.exe\n",
  )
}
