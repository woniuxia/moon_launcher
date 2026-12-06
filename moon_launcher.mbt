///|
/// A launcher row: the display name plus the target the system shell opens.
pub(all) struct LauncherEntry {
  name : String
  target : String
}

///|
/// Build a launcher row.
pub fn LauncherEntry::new(name~ : String, target~ : String) -> LauncherEntry {
  { name, target, }
}

///|
/// Rank tiers for a candidate, best first: the whole name matches, the name
/// starts with the query, a word (or the initials of the words) of the name
/// starts with it, the name contains it, and finally only the target does.
const RANK_EXACT_NAME : Int32 = 0

///|
const RANK_NAME_PREFIX : Int32 = 1

///|
const RANK_WORD_PREFIX : Int32 = 2

///|
const RANK_NAME_CONTAINS : Int32 = 3

///|
const RANK_TARGET_CONTAINS : Int32 = 4

///|
/// Characters that end a word in a display name: `File Manager`,
/// `File-Manager` and `File.Manager` all offer `Manager` as a word start.

///|
/// Read the platform's packed catalog: one `name<TAB>target` line per row.
///
/// Malformed lines are skipped. Rows that open the same target collapse into
/// the one with the shortest name, because two shortcuts to the same program
/// open the same thing. The result is sorted by name so an idle launcher shows
/// a stable list instead of filesystem order.
pub fn parse_catalog(text : String) -> Array[LauncherEntry] {
  let entries : Array[LauncherEntry] = []
  let seen : Map[String, Int32] = Map([])
  for line in text.split("\n") {
    match parse_catalog_line(line) {
      None => ()
      Some(entry) => {
        let key = entry.target.to_lower()
        match seen.get(key) {
          Some(index) =>
            if entry.name.length() < entries[index].name.length() {
              entries[index] = entry
            }
          None => {
            seen.set(key, entries.length())
            entries.push(entry)
          }
        }
      }
    }
  }
  entries.sort_by(compare_by_name)
  entries
}

///|
/// Split one packed catalog line, or `None` when it carries no row.
fn parse_catalog_line(line : StringView) -> LauncherEntry? {
  match line.split_once("\t") {
    None => None
    Some(fields) => {
      let name = fields.0.trim()
      let target = fields.1.trim()
      if name.is_empty() || target.is_empty() {
        None
      } else {
        Some(LauncherEntry::new(name=name.to_owned(), target=target.to_owned()))
      }
    }
  }
}

///|
/// Alphabetical order, case-insensitive first so `calc` and `Calculator` sit
/// together, with the original spelling breaking ties.
fn compare_by_name(left : LauncherEntry, right : LauncherEntry) -> Int32 {
  let by_lower = compare_text(left.name.to_lower(), right.name.to_lower())
  if by_lower != 0 {
    by_lower
  } else {
    compare_text(left.name, right.name)
  }
}

///|
/// Lexicographic order by code unit, with a shorter prefix first.
///
/// MoonBit's `Compare for String` compares lengths before contents, which would
/// put `Terminal` after `记事本`; a visible catalog needs dictionary order.
fn compare_text(left : String, right : String) -> Int32 {
  let left_length = left.length()
  let right_length = right.length()
  let common = if left_length < right_length {
    left_length
  } else {
    right_length
  }
  let mut index = 0
  while index < common {
    let left_code = left.get(index).unwrap_or(0)
    let right_code = right.get(index).unwrap_or(0)
    if left_code != right_code {
      return if left_code < right_code { -1 } else { 1 }
    }
    index = index + 1
  }
  compare_rank(left_length, right_length)
}

///|
fn compare_rank(left : Int32, right : Int32) -> Int32 {
  if left < right {
    -1
  } else if left > right {
    1
  } else {
    0
  }
}

///|
/// Candidates for `query`, ordered by how well they match and then by name.
///
/// An empty query keeps every row in catalog order. Matching is a
/// case-insensitive substring search over the name and the target; typing
/// `Ter` and `term` both find `Terminal`.
pub fn filter_entries(
  entries : Array[LauncherEntry],
  query : String,
) -> Array[LauncherEntry] {
  let needle = query.trim().to_lower()
  if needle.is_empty() {
    return entries.iter().to_array()
  }
  let ranked : Array[(Int32, LauncherEntry)] = []
  for entry in entries {
    match match_rank(entry, needle) {
      Some(rank) => ranked.push((rank, entry))
      None => ()
    }
  }
  ranked.sort_by(fn(left, right) {
    let by_rank = compare_rank(left.0, right.0)
    if by_rank != 0 {
      by_rank
    } else {
      let by_length = compare_rank(left.1.name.length(), right.1.name.length())
      if by_length != 0 {
        by_length
      } else {
        compare_by_name(left.1, right.1)
      }
    }
  })
  ranked.map(fn(pair) { pair.1 })
}

///|
/// How well `entry` matches `needle`, or `None` when it does not match at all.
fn match_rank(entry : LauncherEntry, needle : StringView) -> Int32? {
  let name = entry.name.to_lower()
  if name.length() == needle.length() && name.has_prefix(needle) {
    return Some(RANK_EXACT_NAME)
  }
  if name.has_prefix(needle) {
    return Some(RANK_NAME_PREFIX)
  }
  if word_prefix_matches(name, needle) {
    return Some(RANK_WORD_PREFIX)
  }
  if name.contains(needle) {
    return Some(RANK_NAME_CONTAINS)
  }
  if entry.target.to_lower().contains(needle) {
    return Some(RANK_TARGET_CONTAINS)
  }
  None
}

///|
/// Whether `name` offers `needle` as the start of a word, or as the initials of
/// consecutive words: `Manager`, `man` and `FM` all find `File Manager`.
///
/// One pass over the code units: a word starts at index 0 and after any
/// separator, so a Chinese name without separators is a single word.
fn word_prefix_matches(name : StringView, needle : StringView) -> Bool {
  let name_length = name.length()
  let needle_length = needle.length()
  if needle_length == 0 || needle_length > name_length {
    return false
  }
  let mut initials_matched = 0
  let mut initials_alive = true
  let mut index = 0
  while index < name_length {
    if index == 0 || is_word_separator(name, index - 1) {
      match name.get_view(start=index, end=name_length) {
        Some(rest) => if rest.has_prefix(needle) { return true }
        None => ()
      }
      if initials_alive {
        match (name.get(index), needle.get(initials_matched)) {
          (Some(actual), Some(wanted)) =>
            if actual == wanted {
              initials_matched = initials_matched + 1
            } else {
              initials_alive = false
            }
          (_, _) => initials_alive = false
        }
      }
    }
    index = index + 1
  }
  initials_alive && initials_matched == needle_length
}

///|
fn is_word_separator(text : StringView, index : Int32) -> Bool {
  match text.get(index) {
    Some(code) => is_word_separator_code(code)
    None => true
  }
}

///|
/// ASCII separators only: any other code unit continues the current word.
fn is_word_separator_code(code : UInt16) -> Bool {
  if code == 32 || code == 39 || code == 40 || code == 41 || code == 44 {
    return true
  }
  if code == 45 || code == 46 || code == 47 || code == 58 || code == 92 {
    return true
  }
  code == 95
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
    out = out + "\{marker} \{entry.name}  \{entry.target}\n"
  }
  out
}
