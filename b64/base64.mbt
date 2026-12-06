///|
/// The query prefix that starts base64 conversion. The trailing space is part
/// of the prefix, so a catalog entry named `b64tool` still filters as an entry
/// instead of being swallowed by the mode; only an entry whose name is exactly
/// `b64 <something>` becomes unreachable.
const PREFIX : String = "b64 "

///|
/// Which way a payload is converted.
#derive(Eq, Debug)
pub(all) enum Base64Direction {
  Encode
  Decode
}

///|
/// The direction a reversal converts towards.
pub fn Base64Direction::opposite(self : Base64Direction) -> Base64Direction {
  match self {
    Encode => Decode
    Decode => Encode
  }
}

///|
/// Why a forced decode produced no text. Automatic conversion never reports a
/// failure: a payload that does not decode is encoded instead. These appear only
/// after a reversal asks for a direction the payload cannot take.
#derive(Eq, Debug)
pub(all) suberror Base64Error {
  /// The payload is not base64 under either alphabet.
  Malformed
  /// The payload decodes, but the bytes are not UTF-8 text.
  InvalidUtf8
}

///|
/// What the base64 draft shows for its payload. `Converted` and `Failed` both
/// carry the direction that produced them, so a reversal knows what to flip.
#derive(Eq, Debug)
pub(all) enum Base64Outcome {
  /// The prefix is there but the payload is empty.
  Waiting
  Converted(Base64Direction, String)
  Failed(Base64Direction, Base64Error)
}

///|
/// A transient row derived from a query whose prefix selects base64 conversion.
pub(all) struct Base64Draft {
  payload : String
  outcome : Base64Outcome
}

///|
/// A draft for a payload that did not come from the query: the launcher seeds
/// one with the clipboard text. The payload is converted as given, so trimming
/// it is the caller's decision.
pub fn Base64Draft::from_payload(payload : String) -> Base64Draft {
  { payload, outcome: convert(payload), }
}

///|
/// The same payload converted the other way. `Waiting` has nothing to reverse,
/// and a forced decode the payload cannot take becomes `Failed` while keeping
/// the direction it tried, so reversing twice returns to where it started.
pub fn Base64Draft::reversed(self : Base64Draft) -> Base64Draft {
  let direction = match self.outcome {
    Waiting => return self
    Converted(direction, _) => direction
    Failed(direction, _) => direction
  }
  { ..self, outcome: force(self.payload, direction.opposite()), }
}

///|
/// `Some` when the query is in base64 conversion mode. The payload is
/// everything after `b64 ` with surrounding whitespace removed, read the same
/// way a calculation expression is; a payload made only of whitespace is
/// therefore unreachable.
pub fn base64_draft(query : String) -> Base64Draft? {
  if !query.has_prefix(PREFIX) {
    return None
  }
  let payload = query[PREFIX.length():].trim().to_owned()
  Some(Base64Draft::from_payload(payload))
}

///|
/// A payload that already reads as base64 and decodes to valid UTF-8 is
/// decoded; every other payload is encoded. The standard alphabet is tried
/// before the URL-safe one, so a pasted `-_` segment needs no extra syntax.
/// The cost is that text which is itself valid base64 of valid UTF-8 (for
/// example `aGVsbG8=`) can only be decoded, never encoded again — a reversal is
/// how a user asks for that.
fn convert(payload : String) -> Base64Outcome {
  if payload.is_empty() {
    return Waiting
  }
  let text = decode_any(payload) catch {
    _ => return Converted(Encode, encode_text(payload))
  }
  Converted(Decode, text)
}

///|
/// Convert `payload` the given way without falling back to the other direction:
/// a forced decode reports why it could not produce text instead of quietly
/// encoding the payload.
fn force(payload : String, direction : Base64Direction) -> Base64Outcome {
  match direction {
    Encode => Converted(Encode, encode_text(payload))
    Decode => {
      let text = decode_any(payload) catch {
        error => return Failed(Decode, error)
      }
      Converted(Decode, text)
    }
  }
}

///|
/// Decode under the standard alphabet, then the URL-safe one. When both fail
/// the raised error comes from whichever alphabet got furthest.
fn decode_any(payload : String) -> String raise Base64Error {
  decode_text(payload, url_safe=false) catch {
    standard_error =>
      decode_text(payload, url_safe=true) catch {
        url_safe_error => raise furthest(standard_error, url_safe_error)
      }
  }
}

///|
/// The error worth reporting when both alphabets failed: a payload that decoded
/// but is not text got further than one an alphabet rejected outright, so that
/// is the reason the user can act on.
fn furthest(first : Base64Error, second : Base64Error) -> Base64Error {
  match (first, second) {
    (InvalidUtf8, _) | (_, InvalidUtf8) => InvalidUtf8
    _ => Malformed
  }
}

///|
/// `Ok` when `payload` decodes under the given alphabet *and* the decoded bytes
/// are valid UTF-8. The two failures are kept apart because a reversal shows
/// them differently.
fn decode_text(payload : String, url_safe~ : Bool) -> String raise Base64Error {
  let bytes = @base64.decode(payload, ignore_whitespace=true, url_safe~) catch {
    _ => raise Malformed
  }
  @utf8.decode(bytes) catch {
    _ => raise InvalidUtf8
  }
}

///|
/// Standard alphabet with padding: the form every consumer of a base64 string
/// expects by default.
fn encode_text(payload : String) -> String {
  @base64.encode(@utf8.encode(payload), padding=true, url_safe=false)
}
