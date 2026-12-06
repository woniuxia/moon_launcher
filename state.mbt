///|
/// The launcher's state file: what survives a restart besides the catalog.
///
/// The file is `%APPDATA%\MoonLauncher\state.json` and it holds two maps today -
/// the **aliases** a user gave entries by hand and the **usage records** of what
/// was opened - plus whatever a later version or a hand edit put beside them.
/// Parsing and rendering are pure functions here so they are testable on every
/// target and enter the CI run; reading and writing the file is the host's job
/// (`StateAccess` in `app`), so this package stays free of IO.

///|
/// How many times one **target** was opened and when it was last opened: what a
/// **usage record** is.
pub(all) struct UsageRecord {
  /// How many times the target has been opened.
  count : Int64
  /// When it was last opened, in milliseconds since the Unix epoch. Zero when
  /// the host has no clock, which leaves the order to `count` alone.
  last_opened : Int64
}

///|
/// Everything the launcher keeps between runs.
pub(all) struct LauncherState {
  /// Alias -> target. The target is a `LauncherEntry.target`, so an alias can
  /// never invent a row the catalog does not hold.
  aliases : Map[String, String]
  /// Target -> **usage record**. Keyed by target for the same reason: two
  /// shortcuts that open one program share a count.
  usage : Map[String, UsageRecord]
  /// Members of the file this version does not interpret, kept verbatim so a
  /// field a later version owns (the file search's `search_roots`) survives a
  /// save. Rendering writes them back unchanged; a malformed file never reaches
  /// this map, because parsing stops at its first error. `search_roots` is read
  /// out of here by the accessor of the same name instead of becoming a field.
  extra : Map[String, @json.Json]
}

///|
/// The empty state: no alias, no usage record, nothing else remembered.
pub fn LauncherState::new() -> LauncherState {
  { aliases: Map([]), usage: Map([]), extra: Map([]), }
}

///|
/// The state a file's text describes, or the reason it does not describe one.
///
/// Tolerant where it can be and strict where it must be: a missing `aliases` or
/// `usage` is simply empty, and a member this version does not know is carried
/// along untouched. A member it does know has to have the right shape - a
/// scenario the launcher then reports and remembers nothing of, rather than
/// guessing at what the file meant.
///
/// Empty or blank text is a state with nothing in it, not an error: a file that
/// a previous session created empty remembers nothing either.
pub fn parse_state(text : String) -> Result[LauncherState, String] {
  if text.trim().is_empty() {
    return Ok(LauncherState::new())
  }
  let document = @json.parse(text) catch {
    error => return Err("不是合法的 JSON：\{error}")
  }
  guard document is @json.Json::Object(members) else {
    return Err("顶层不是 JSON 对象")
  }
  let aliases : Map[String, String] = Map([])
  let usage : Map[String, UsageRecord] = Map([])
  let extra : Map[String, @json.Json] = Map([])
  for key, value in members {
    if key == "aliases" {
      guard value is @json.Json::Object(records) else {
        return Err("aliases 不是 JSON 对象")
      }
      for spelling, target in records {
        guard target is @json.Json::String(text) else {
          return Err("别名 \{spelling} 的目标不是字符串")
        }
        let name = spelling.trim().to_owned()
        let opened = text.trim().to_owned()
        if name.is_empty() || opened.is_empty() {
          return Err("别名为空，或别名的目标为空")
        }
        aliases.set(name, opened)
      }
    } else if key == "usage" {
      guard value is @json.Json::Object(records) else {
        return Err("usage 不是 JSON 对象")
      }
      for target, record in records {
        guard record is @json.Json::Object(fields) else {
          return Err("目标 \{target} 的记录不是 JSON 对象")
        }
        let count = match int_field(fields, "count") {
          Ok(number) => number
          Err(reason) => return Err("目标 \{target} 的 count \{reason}")
        }
        let last_opened = match int_field(fields, "last_opened") {
          Ok(number) => number
          Err(reason) =>
            return Err("目标 \{target} 的 last_opened \{reason}")
        }
        usage.set(target, { count, last_opened, })
      }
    } else {
      extra.set(key, value)
    }
  }
  Ok({ aliases, usage, extra, })
}

///|
/// A whole-number field of a **usage record**: a missing field is 0, a number is
/// floored and clamped to the range a JSON `Double` holds exactly, and anything
/// else is the reason the record cannot be read.
fn int_field(
  fields : Map[String, @json.Json],
  name : String,
) -> Result[Int64, String] {
  match fields.get(name) {
    None => Ok(0L)
    Some(value) =>
      match value {
        @json.Json::Number(number, ..) =>
          if !number.is_finite() {
            Err("不是有限的数字")
          } else {
            Ok(number.clamp(min=0.0, max=9_007_199_254_740_992.0).to_int64())
          }
        _ => Err("不是数字")
      }
  }
}

///|
/// The extra roots a user configured for the **file search**: the
/// `search_roots` member of the file, a JSON array of absolute directory paths.
///
/// The member is read through this accessor instead of becoming a known field on
/// `LauncherState`, because that is what keeps the property `extra` exists for:
/// a member this version does not interpret survives a save untouched. Parsing
/// `search_roots` into a field would take it out of `extra`, so a file written by
/// a later version - or edited by hand - would lose every part of the member this
/// version cannot express (`state_test.mbt` pins that round trip).
///
/// A member that is not an array of strings yields no roots at all rather than a
/// reason, the same way every other uninterpreted member is read: the file already
/// loaded, and a bad hint costs a search root, not the state.
pub fn LauncherState::search_roots(self : LauncherState) -> Array[String] {
  let roots : Array[String] = []
  match self.extra.get("search_roots") {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match item {
          @json.Json::String(text) => {
            let root = text.trim()
            if !root.is_empty() {
              roots.push(root.to_owned())
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  roots
}

///|
/// The text a state file should hold for `state`: `aliases` first, then `usage`,
/// then the members this version does not interpret, each map in dictionary
/// order so the same state always renders the same bytes and a hand edit stays
/// diffable.
///
/// Number fields are written as JSON numbers (milliseconds since the epoch fit
/// a `Double` exactly), and unknown members are written back as they were read,
/// so saving a usage record never drops a field a later version owns.
pub fn render_state(state : LauncherState) -> String {
  let aliases : Map[String, @json.Json] = Map([])
  for spelling in sorted_keys(state.aliases.keys()) {
    let target = match state.aliases.get(spelling) {
      Some(text) => text
      None => ""
    }
    aliases.set(spelling, @json.Json::string(target))
  }
  let usage : Map[String, @json.Json] = Map([])
  for target in sorted_keys(state.usage.keys()) {
    let record = match state.usage.get(target) {
      Some(record) => record
      None => UsageRecord::{ count: 0L, last_opened: 0L, }
    }
    let fields : Map[String, @json.Json] = Map([])
    fields.set("count", @json.Json::number(record.count.to_double()))
    fields.set(
      "last_opened",
      @json.Json::number(record.last_opened.to_double()),
    )
    usage.set(target, @json.Json::object(fields))
  }
  let members : Map[String, @json.Json] = Map([])
  members.set("aliases", @json.Json::object(aliases))
  members.set("usage", @json.Json::object(usage))
  for key in sorted_keys(state.extra.keys()) {
    match state.extra.get(key) {
      Some(value) => members.set(key, value)
      None => ()
    }
  }
  @json.Json::object(members).stringify(indent=2) + "\n"
}

///|
/// `keys` in the same dictionary order the catalog uses, so rendering is stable.
fn sorted_keys(keys : Iter[String]) -> Array[String] {
  let list = keys.to_array()
  list.sort_by(compare_text)
  list
}

///|
/// One open of `target` stamped into a **usage record**: the count grows by one
/// and the time moves to `now`, which is 0 on a host without a clock.
pub fn LauncherState::record_open(
  self : LauncherState,
  target : String,
  now : Int64,
) -> LauncherState {
  if target.is_empty() {
    return self
  }
  let previous = match self.usage.get(target) {
    Some(record) => record
    None => UsageRecord::{ count: 0L, last_opened: 0L, }
  }
  let usage = self.usage.copy()
  usage.set(target, UsageRecord::{
    count: previous.count + 1L,
    last_opened: now,
  })
  { ..self, usage, }
}
