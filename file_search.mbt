///|
/// File search: the **file search** query command's half that can be tested on
/// every target.
///
/// Walking a directory tree is a pure function here (`file_search`), driven by a
/// `list_dir` callback the host supplies, so the traversal, its ranks and its two
/// limits enter the CI run without a filesystem. Reading a real directory and
/// resolving the known folders belong to the host entry (`win_programs`).

///|
/// The prefix that starts a **file search**: `f` plus a space, the same
/// convention `b64 ` uses. The trailing space is part of the prefix, so a
/// launcher entry named `f` or `finder` still filters as a candidate; only a
/// query that really starts `f ` becomes a search.
pub const FILE_SEARCH_PREFIX : String = "f "

///|
/// How many hits one search keeps. The cut is taken after the sort, so the rows
/// a user sees are the best-ranked ones rather than the first the tree offered.
pub const FILE_SEARCH_RESULT_LIMIT : Int32 = 50

///|
/// How many directory items one search may visit. The traversal runs on the
/// update path - there is no worker thread and no index - so this is the one
/// bound that keeps a query from freezing the window on a machine with a huge
/// tree. Hitting it sets `FileSearch::truncated`, which the list reports.
pub const FILE_SEARCH_NODE_LIMIT : Int32 = 20_000

///|
/// One item of a directory listing: what a host's directory read hands the
/// traversal.
pub(all) struct DirEntry {
  /// The item's own name, without any directory part.
  name : String
  /// Whether opening it lands in a directory, which is what decides if the
  /// traversal descends into it.
  is_dir : Bool
}

///|
/// Build one directory listing item.
pub fn DirEntry::new(name~ : String, is_dir~ : Bool) -> DirEntry {
  { name, is_dir, }
}

///|
/// One file or directory a search found: what a row shows and what Enter opens.
pub(all) struct FileHit {
  /// The item's own name - the row's primary text.
  name : String
  /// The item's absolute path: what Enter hands to the shell.
  path : String
  /// The directory the item sits in - the row's secondary text.
  directory : String
}

///|
/// What one **file search** produced.
pub(all) struct FileSearch {
  /// The payload the search ran for, trimmed and as the user typed it.
  payload : String
  /// The hits, best ranked first and at most `FILE_SEARCH_RESULT_LIMIT`.
  hits : Array[FileHit]
  /// `true` when a limit - the node budget or the result cap - cut the search
  /// short, which the list reports as an incomplete result. A root that could not
  /// be read is in `notes` instead: it costs that root, not the search.
  truncated : Bool
  /// One sentence per root the search skipped, with the reason the host gave.
  notes : Array[String]
}

///|
/// The payload `query` searches for, or `None` when the query is not a file
/// search at all.
///
/// Only the exact `f ` prefix takes over, so `f` alone still filters the
/// catalog for a program called `f`, and `finder` still finds `finder`.
pub fn file_search_payload(query : String) -> String? {
  if !query.has_prefix(FILE_SEARCH_PREFIX) {
    return None
  }
  Some(query[FILE_SEARCH_PREFIX.length():].trim().to_owned())
}

///|
/// Search `roots` for `payload`: every file and directory whose name contains
/// the payload, case-insensitively, best rank first.
///
/// Rank is the name's own literal tiers - the whole name, its prefix, a word
/// start, then anywhere inside it - because these are file names a user types
/// literally; the pinyin tier a program name has does not apply here. Directories
/// are hits like files: a user looking for `Projects` wants the folder.
///
/// The walk is breadth-first over an explicit queue, in name order inside each
/// directory, so the same tree always yields the same rows. It stops at
/// `FILE_SEARCH_NODE_LIMIT` items or when the queue is empty. A root that cannot
/// be read is skipped with the reason in `notes`; it never stops the other roots.
pub fn file_search(
  roots : Array[String],
  payload : String,
  list_dir~ : (String) -> Result[Array[DirEntry], String],
) -> FileSearch {
  let needle = payload.trim().to_lower()
  let notes : Array[String] = []
  let ranked : Array[(Int32, FileHit)] = []
  let queue : Array[String] = []
  // Keyed case-insensitively on purpose: two spellings of one directory are one
  // directory, and a junction that loops back is then visited once instead of
  // forever.
  let queued : Map[String, Bool] = Map([])
  for root in roots {
    enqueue_directory(queue, queued, root)
  }
  let mut truncated = false
  if !needle.is_empty() {
    let mut cursor = 0
    let mut visited = 0
    while cursor < queue.length() && !truncated {
      let directory = queue[cursor]
      cursor = cursor + 1
      match list_dir(directory) {
        Err(reason) => notes.push("跳过 \{directory}：\{reason}")
        Ok(items) => {
          // The host's listing order is its own; sorting here is what makes a
          // search over the same tree reproducible.
          let ordered = items.copy()
          ordered.sort_by(compare_dir_entries)
          for item in ordered {
            if visited >= FILE_SEARCH_NODE_LIMIT {
              truncated = true
              break
            }
            visited = visited + 1
            let path = join_path(directory, item.name)
            match file_rank(item.name, needle) {
              Some(rank) =>
                ranked.push(
                  (rank, FileHit::{ name: item.name, path, directory, }),
                )
              None => ()
            }
            if item.is_dir {
              enqueue_directory(queue, queued, path)
            }
          }
        }
      }
    }
  }
  ranked.sort_by(compare_ranked_hit)
  let hits : Array[FileHit] = []
  for pair in ranked {
    if hits.length() >= FILE_SEARCH_RESULT_LIMIT {
      break
    }
    hits.push(pair.1)
  }
  if ranked.length() > FILE_SEARCH_RESULT_LIMIT {
    truncated = true
  }
  { payload: payload.trim().to_owned(), hits, truncated, notes, }
}

///|
/// The last search this process ran, so typing on top of a query does not walk
/// the same tree again: one entry, keyed by the roots and the payload it was for.
///
/// Nothing here outlives the process on purpose - the ticket's non-goals rule out
/// an index or a background job - so a restart searches afresh and a changed
/// root set (the state file's `search_roots`) or a changed payload simply misses
/// the key and walks again.
pub(all) struct FileSearchCache {
  mut key : String
  mut last : FileSearch?
}

///|
/// An empty cache: nothing searched yet.
pub fn FileSearchCache::new() -> FileSearchCache {
  { key: "", last: None, }
}

///|
/// `file_search`, served from `cache` when this exact roots-and-payload pair was
/// searched before. The cache is a one-entry memo, not a correctness
/// requirement: a miss only costs the walk.
pub fn file_search_cached(
  cache : FileSearchCache,
  roots : Array[String],
  payload : String,
  list_dir~ : (String) -> Result[Array[DirEntry], String],
) -> FileSearch {
  let key = file_search_key(roots, payload)
  match cache.last {
    Some(cached) => if cache.key == key { return cached }
    None => ()
  }
  let searched = file_search(roots, payload, list_dir~)
  cache.key = key
  cache.last = Some(searched)
  searched
}

///|
/// What a cached search is keyed by: the trimmed, lowercased roots in order,
/// then the payload. Case and surrounding whitespace are not part of the answer,
/// so they are not part of the key either.
fn file_search_key(roots : Array[String], payload : String) -> String {
  let key = StringBuilder::StringBuilder()
  for root in roots {
    key.write_string(trim_trailing_separators(root.trim()).to_lower())
    key.write_char('\u{1}')
  }
  key.write_char('\u{2}')
  key.write_string(payload.trim().to_lower().to_owned())
  key.to_string()
}

///|
/// Add `directory` to the queue unless the same directory is already there,
/// judged case-insensitively and with its trailing separators ignored.
fn enqueue_directory(
  queue : Array[String],
  queued : Map[String, Bool],
  directory : StringView,
) -> Unit {
  let path = trim_trailing_separators(directory)
  if path.is_empty() {
    return
  }
  let key = path.to_lower()
  match queued.get(key) {
    Some(_) => ()
    None => {
      queued.set(key, true)
      queue.push(path)
    }
  }
}

///|
/// `path` without its trailing separators, keeping the one a drive root needs:
/// `C:\` stays `C:\`, because `C:` alone is a drive selector rather than a
/// directory.
fn trim_trailing_separators(path : StringView) -> String {
  let mut end = path.length()
  while end > 1 {
    match path.get_char(end - 1) {
      Some(char) =>
        if !is_separator(char) {
          break
        } else if is_drive_root(path, end) {
          break
        } else {
          end = end - 1
        }
      None => break
    }
  }
  path[0:end].to_owned()
}

///|
/// Whether `path` cut to `end` characters is exactly a drive root: `C:\`, which a
/// trailing-separator trim must leave alone.
fn is_drive_root(path : StringView, end : Int32) -> Bool {
  if end != 3 {
    return false
  }
  match path.get_char(0) {
    Some(letter) => if !is_ascii_letter(letter) { return false }
    None => return false
  }
  path.get_char(1) == Some(':')
}

///|
/// `directory` with `name` appended, using the separator the directory already
/// uses so a root written with `/` yields a path that still reads as one.
fn join_path(directory : String, name : String) -> String {
  if directory.is_empty() {
    return name
  }
  let last = directory.get_char(directory.length() - 1)
  match last {
    Some(char) => if is_separator(char) { return directory + name }
    None => return name
  }
  let separator = if directory.contains("/") && !directory.contains("\\") {
    "/"
  } else {
    "\\"
  }
  directory + separator + name
}

///|
/// The rank a hit's own name reaches for `needle`, or `None` when the name does
/// not contain it. Reuses the catalog's literal tiers so a file search and a
/// catalog filter order their rows the same way.
fn file_rank(name : String, needle : StringView) -> Int32? {
  let lower = name.to_lower()
  if lower.length() == needle.length() && lower.has_prefix(needle) {
    return Some(RANK_EXACT_NAME)
  }
  if lower.has_prefix(needle) {
    return Some(RANK_NAME_PREFIX)
  }
  if word_prefix_matches(lower, needle) {
    return Some(RANK_WORD_PREFIX)
  }
  if lower.contains(needle) {
    return Some(RANK_NAME_CONTAINS)
  }
  None
}

///|
/// Inside one rank the shorter name comes first and then the alphabetical one,
/// the same tail a candidate list uses, so a search's order never depends on the
/// order the tree was walked in.
fn compare_ranked_hit(
  left : (Int32, FileHit),
  right : (Int32, FileHit),
) -> Int32 {
  let by_rank = compare_rank(left.0, right.0)
  if by_rank != 0 {
    return by_rank
  }
  compare_by_use(hit_entry(left.1), hit_entry(right.1))
}

///|
/// A hit read as a catalog row, so the ordering helpers the candidates use can
/// order it too.
fn hit_entry(hit : FileHit) -> LauncherEntry {
  { name: hit.name, target: hit.path, }
}

///|
fn compare_dir_entries(left : DirEntry, right : DirEntry) -> Int32 {
  let by_lower = compare_text(left.name.to_lower(), right.name.to_lower())
  if by_lower != 0 {
    by_lower
  } else {
    compare_text(left.name, right.name)
  }
}

///|
/// Where a **file search** marks a hit's name: the same fragment `file_rank`
/// matched, as character ranges the row can band.
///
/// The marks are read from the rank, never from a second search, so a band can
/// only land on a row the search already kept. No target column is marked here:
/// a hit's secondary text is its directory, which is not what was matched.
pub fn file_hit_ranges(name : String, payload : String) -> Array[CharRange] {
  let needle = payload.trim().to_lower()
  if needle.is_empty() {
    return []
  }
  guard file_rank(name, needle) is Some(rank) else { return [] }
  let lower = name.to_lower().to_array()
  let needle_chars = needle.to_array()
  if rank == RANK_WORD_PREFIX {
    word_prefix_ranges(lower, needle_chars)
  } else if rank == RANK_NAME_CONTAINS {
    locate_ranges(lower, needle_chars)
  } else {
    // An exact or a name-prefix hit always starts at the first character.
    [CharRange::{ start: 0, end: needle_chars.length(), }]
  }
}
