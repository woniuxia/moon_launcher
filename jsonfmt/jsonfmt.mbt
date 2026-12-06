///|
/// The query prefix that starts JSON conversion. The trailing space is part of
/// the prefix, so a catalog entry named `jsonlint` still filters as an entry;
/// only an entry whose name is exactly `json <something>` becomes unreachable.
const PREFIX : String = "json "

///|
/// The deepest nesting a draft converts. Real documents sit far below this; the
/// cap exists because the indented output grows with the square of the depth, so
/// a kilobyte of `[` characters would otherwise become hundreds of megabytes on
/// screen, and because the parser descends once per level.
const MAX_DEPTH : Int32 = 256

///|
/// Which way a payload is converted.
#derive(Eq, Debug)
pub(all) enum JsonDirection {
  /// Re-emit the payload as a document indented two spaces per level.
  Format
  /// Re-emit the payload with no whitespace outside strings.
  Compact
}

///|
/// The direction a reversal converts towards.
pub fn JsonDirection::opposite(self : JsonDirection) -> JsonDirection {
  match self {
    Format => Compact
    Compact => Format
  }
}

///|
/// Why a payload produced no output. Every payload that parses is re-emitted in
/// either direction, so these appear only for text the parser rejects.
#derive(Eq, Debug)
pub(all) enum JsonError {
  /// The document ends in the middle of a value, so there is no position to
  /// point at.
  Incomplete
  /// A token is not JSON. `line` and `column` are 1-based, as a reader counts
  /// them.
  Malformed(Int32, Int32)
  /// The document nests deeper than a draft converts (see `MAX_DEPTH`).
  TooDeep
}

///|
/// What a JSON draft shows for its payload. `Converted` and `Failed` both carry
/// the direction that produced them, so a reversal knows what to flip.
#derive(Eq, Debug)
pub(all) enum JsonOutcome {
  /// The prefix is there but the payload is empty.
  Waiting
  Converted(JsonDirection, String)
  Failed(JsonDirection, JsonError)
}

///|
/// A transient conversion derived from a query whose prefix selects JSON
/// conversion.
pub(all) struct JsonDraft {
  payload : String
  outcome : JsonOutcome
}

///|
/// A draft for a payload that did not come from the query: the launcher seeds
/// one with the clipboard text. The payload is converted as given, so trimming
/// it is the caller's decision.
pub fn JsonDraft::from_payload(payload : String) -> JsonDraft {
  { payload, outcome: convert(payload), }
}

///|
/// The same payload converted the other way. `Waiting` has nothing to reverse,
/// and a payload the parser rejected fails in both directions: the reversal
/// keeps the direction it tried, so reversing twice returns to where it started.
pub fn JsonDraft::reversed(self : JsonDraft) -> JsonDraft {
  let direction = match self.outcome {
    Waiting => return self
    Converted(direction, _) => direction
    Failed(direction, _) => direction
  }
  { ..self, outcome: emit(self.payload, direction.opposite()), }
}

///|
/// `Some` when the query is in JSON conversion mode. The payload is everything
/// after `json ` with surrounding whitespace removed, read the same way a
/// **base64 payload** is; a payload made only of whitespace is therefore
/// unreachable.
pub fn json_draft(query : String) -> JsonDraft? {
  if !query.has_prefix(PREFIX) {
    return None
  }
  let payload = query[PREFIX.length():].trim().to_owned()
  Some(JsonDraft::from_payload(payload))
}

///|
/// A payload parses and is re-emitted indented two spaces per level.
/// **Formatting** is the direction a payload needs by default: it is what
/// copying a response body, a log line or a config file leaves out, while the
/// compact direction is one reversal away.
fn convert(payload : String) -> JsonOutcome {
  if payload.is_empty() {
    return Waiting
  }
  emit(payload, JsonDirection::Format)
}

///|
/// Parse `payload` and re-emit it the given way. Both directions go through the
/// parsed value, so the output is the parser's canonical spelling: object keys
/// keep their order, numbers keep their source text, empty containers stay on
/// one line, and string escapes are normalized (`\u00e9` becomes `é`).
fn emit(payload : String, direction : JsonDirection) -> JsonOutcome {
  if depth_of(payload) > MAX_DEPTH {
    return Failed(direction, TooDeep)
  }
  let parsed = @json.parse(payload, preserve_number_repr=true) catch {
    error => return Failed(direction, classify(error))
  }
  let indent : Int32 = match direction {
    Format => 2
    Compact => 0
  }
  Converted(direction, parsed.stringify(indent~))
}

///|
/// The deepest container the payload opens. Braces and brackets inside strings do
/// not count, so a payload holding a JSON document *as a string* is measured by
/// its own shape rather than by its contents. A malformed payload can leave the
/// count meaningless, which is why only the maximum is used and the parser still
/// decides whether the payload is JSON at all.
fn depth_of(payload : String) -> Int32 {
  let mut depth = 0
  let mut deepest = 0
  let mut in_string = false
  let mut escaped = false
  for char in payload.clamped_view() {
    if in_string {
      if escaped {
        escaped = false
      } else if char == '\\' {
        escaped = true
      } else if char == '"' {
        in_string = false
      }
    } else {
      match char {
        '"' => in_string = true
        '{' | '[' => {
          depth = depth + 1
          if depth > deepest {
            deepest = depth
          }
        }
        '}' | ']' => depth = depth - 1
        _ => ()
      }
    }
  }
  deepest
}

///|
/// The parser's error, reduced to what a draft can say about it. `@json.parse`
/// reports a 1-based line with a 0-based column; the draft speaks in the 1-based
/// pair a reader counts in.
///
/// `DuplicateKey` is matched for completeness only: the launcher parses with the
/// parser's default, where a repeated key keeps its first position and its last
/// value instead of failing (see `docs/adr/0004`).
fn classify(error : @json.ParseError) -> JsonError {
  match error {
    @json.ParseError::InvalidChar(position, _) =>
      Malformed(position.line, position.column + 1)
    @json.ParseError::InvalidNumber(position, _) =>
      Malformed(position.line, position.column + 1)
    @json.ParseError::InvalidIdentEscape(position) =>
      Malformed(position.line, position.column + 1)
    @json.ParseError::DuplicateKey(position, _) =>
      Malformed(position.line, position.column + 1)
    @json.ParseError::InvalidEof => Incomplete
    @json.ParseError::DepthLimitExceeded => TooDeep
  }
}
