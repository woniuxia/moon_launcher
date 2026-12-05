///|
/// Entry point: assemble the demo launcher and print one filtered menu.
/// All launcher logic lives in the root package; this file only wires it up.
fn main {
  let entries : Array[@moon_launcher.LauncherEntry] = [
    @moon_launcher.LauncherEntry::new(name="Calculator", command="calc.exe"),
    @moon_launcher.LauncherEntry::new(
      name="File Manager",
      command="explorer.exe",
    ),
    @moon_launcher.LauncherEntry::new(name="Terminal", command="wt.exe"),
    @moon_launcher.LauncherEntry::new(name="Text Editor", command="notepad.exe"),
  ]
  let query = "fi"
  let matches = @moon_launcher.filter_entries(entries, query)
  println(
    "\{entries.length()} entries, query \"\{query}\" -> \{matches.length()} match(es)",
  )
  let selected = @moon_launcher.move_selection(matches.length(), 0, 1)
  println(@moon_launcher.render_menu(matches, selected))
}
