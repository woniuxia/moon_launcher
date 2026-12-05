///|
/// A launcher row: the display name plus the command it would start.
pub(all) struct LauncherEntry {
  name : String
  command : String
}

///|
/// Build a launcher row.
pub fn LauncherEntry::new(name~ : String, command~ : String) -> LauncherEntry {
  { name, command, }
}

///|
/// Case-insensitive substring match over both name and command.
/// An empty query keeps every row.
pub fn filter_entries(
  entries : Array[LauncherEntry],
  query : String,
) -> Array[LauncherEntry] {
  if query.is_empty() {
    return entries.iter().to_array()
  }
  let needle = query.to_lower()
  entries
  .iter()
  .filter(fn(entry) {
    entry.name.to_lower().contains(needle) ||
    entry.command.to_lower().contains(needle)
  })
  .to_array()
}

///|
/// Move the selection by `delta` rows, wrapping around both ends.
/// Returns -1 when there is nothing to select.
pub fn move_selection(count : Int32, current : Int32, delta : Int32) -> Int32 {
  if count <= 0 {
    return -1
  }
  let base = if current < 0 || current >= count { 0 } else { current }
  let next = (base + delta) % count
  if next < 0 {
    next + count
  } else {
    next
  }
}

///|
/// Plain-text menu preview: one line per row, the selected row marked with `>`.
pub fn render_menu(entries : Array[LauncherEntry], selected : Int32) -> String {
  let mut out = ""
  for index, entry in entries {
    let marker = if index == selected { ">" } else { " " }
    out = out + "\{marker} \{entry.name}  \{entry.command}\n"
  }
  out
}
