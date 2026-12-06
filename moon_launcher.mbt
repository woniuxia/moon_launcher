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
/// starts with it, the name's pinyin (initials or plain spelling) starts with
/// it, the name contains it, and finally only the target does.
///
/// A pinyin hit ranks below every literal hit on the name's own start - the
/// whole name, its prefix, a word start or word initials - and above a name that
/// merely contains the query: spelling a name outranks finding the letters
/// somewhere inside it, and both outrank a hit on the target alone.
const RANK_EXACT_NAME : Int32 = 0

///|
const RANK_NAME_PREFIX : Int32 = 1

///|
const RANK_WORD_PREFIX : Int32 = 2

///|
const RANK_PINYIN : Int32 = 3

///|
const RANK_NAME_CONTAINS : Int32 = 4

///|
const RANK_TARGET_CONTAINS : Int32 = 5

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
  if pinyin_ranges(name.to_array(), needle) is Some(_) {
    return Some(RANK_PINYIN)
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
/// One highlighted slice of a row's text, as character (Unicode code point)
/// offsets: `start` is inclusive, `end` exclusive.
pub(all) struct CharRange {
  start : Int32
  end : Int32
}

///|
/// Where a query matches a candidate: what the row drawing it should mark.
pub(all) struct MatchHighlight {
  /// `true` when the query matched the name; `false` when only the target did,
  /// so the name carries no mark and the target carries it instead.
  in_name : Bool
  /// Character ranges to mark, ascending and non-overlapping.
  ranges : Array[CharRange]
}

///|
/// Where `query` matches `entry`, for the row that draws it, or `None` when it
/// matches nothing.
///
/// The rank read here is the one `filter_entries` sorts by, so a mark never
/// appears on a row the filter drops and finding the fragment never changes an
/// order: this is a pure reading of a decision the filter already made. A rank
/// whose fragment cannot be located (which no real name reaches) yields `None`
/// rather than a mark in the wrong place.
///
/// Text the filter compares lowercased is located lowercased too, so a range
/// indexes the row's own text as long as lowercasing keeps the character
/// count - true for the ASCII and CJK names a launcher catalog holds.
pub fn match_highlight(
  entry : LauncherEntry,
  query : String,
) -> MatchHighlight? {
  let needle = query.trim().to_lower()
  if needle.is_empty() {
    return None
  }
  guard match_rank(entry, needle) is Some(rank) else { return None }
  let needle_chars = needle.to_array()
  let (in_name, ranges) = if rank == RANK_TARGET_CONTAINS {
    (false, locate_ranges(entry.target.to_lower().to_array(), needle_chars))
  } else {
    let name = entry.name.to_lower().to_array()
    let ranges = if rank == RANK_WORD_PREFIX {
      word_prefix_ranges(name, needle_chars)
    } else if rank == RANK_PINYIN {
      // The same spelling the filter matched: the marks land on the hanzi whose
      // pinyin the query spelling covers.
      match pinyin_ranges(name, needle) {
        Some(ranges) => ranges
        None => []
      }
    } else if rank == RANK_NAME_CONTAINS {
      locate_ranges(name, needle_chars)
    } else {
      // An exact or a name-prefix match always starts at the first character.
      [CharRange::{ start: 0, end: needle_chars.length(), }]
    }
    (true, ranges)
  }
  if ranges.is_empty() {
    None
  } else {
    Some({ in_name, ranges, })
  }
}

///|
/// The ranges `needle` covers where it occurs in `text` as one contiguous run.
fn locate_ranges(text : Array[Char], needle : Array[Char]) -> Array[CharRange] {
  match find_chars(text, needle) {
    Some(start) => [CharRange::{ start, end: start + needle.length(), }]
    None => []
  }
}

///|
/// The first character index where `needle` occurs in `text`, or `None`.
fn find_chars(text : Array[Char], needle : Array[Char]) -> Int32? {
  let width = needle.length()
  if width == 0 || width > text.length() {
    return None
  }
  let mut start = 0
  while start + width <= text.length() {
    if matches_chars_at(text, needle, start) {
      return Some(start)
    }
    start = start + 1
  }
  None
}

///|
/// The ranges a word-start match covers, or the initials it matched.
///
/// A word start that begins the needle is one contiguous run from that word's
/// first character. Initials match one character per word, so each matched
/// initial is a range of its own; `FM` marks the `F` of `File` and the `M` of
/// `Manager` instead of the text between them.
fn word_prefix_ranges(
  name : Array[Char],
  needle : Array[Char],
) -> Array[CharRange] {
  let count = name.length()
  let width = needle.length()
  if width == 0 || width > count {
    return []
  }
  let mut index = 0
  while index < count {
    if is_word_start(name, index) && matches_chars_at(name, needle, index) {
      return [CharRange::{ start: index, end: index + width, }]
    }
    index = index + 1
  }
  // Nothing starts with the needle, so it can only be the initials of
  // consecutive words - the same walk `word_prefix_matches` takes.
  let ranges : Array[CharRange] = []
  let mut matched = 0
  let mut alive = true
  index = 0
  while index < count {
    if is_word_start(name, index) && alive {
      if matched < width && name[index] == needle[matched] {
        ranges.push(CharRange::{ start: index, end: index + 1, })
        matched = matched + 1
      } else {
        alive = false
      }
    }
    index = index + 1
  }
  if matched == width {
    ranges
  } else {
    []
  }
}

///|
fn matches_chars_at(
  text : Array[Char],
  needle : Array[Char],
  start : Int32,
) -> Bool {
  let mut offset = 0
  while offset < needle.length() {
    if text[start + offset] != needle[offset] {
      return false
    }
    offset = offset + 1
  }
  true
}

///|
fn is_word_start(text : Array[Char], index : Int32) -> Bool {
  index == 0 || is_word_separator_char(text[index - 1])
}

///|
/// The same separator set `is_word_separator_code` holds, read from a character
/// so the range finder and the matcher can never drift apart.
fn is_word_separator_char(char : Char) -> Bool {
  is_word_separator_code(char.to_int().to_uint16())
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
