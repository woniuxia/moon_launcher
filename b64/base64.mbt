///|
/// The query prefix that starts base64 conversion. The trailing space is part
/// of the prefix, so a catalog entry named `b64tool` still filters as an entry
/// instead of being swallowed by the mode; only an entry whose name is exactly
/// `b64 <something>` becomes unreachable.
const PREFIX : String = "b64 "

///|
/// Which way the payload was converted.
#derive(Eq, Debug)
pub(all) enum Base64Direction {
  Encode
  Decode
}

///|
/// What the base64 draft shows for the payload after the prefix. There is no
/// failure case: a payload that does not decode is encoded instead, so every
/// non-empty payload has a result.
#derive(Eq, Debug)
pub(all) enum Base64Outcome {
  /// `b64 ` typed, payload still empty.
  Waiting
  Converted(Base64Direction, String)
}

///|
/// A transient row derived from a query whose prefix selects base64 conversion.
pub(all) struct Base64Draft {
  payload : String
  outcome : Base64Outcome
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
  Some({ payload, outcome: convert(payload), })
}

///|
/// A payload that already reads as base64 and decodes to valid UTF-8 is
/// decoded; every other payload is encoded. The standard alphabet is tried
/// before the URL-safe one, so a pasted `-_` segment needs no extra syntax.
/// The cost is that text which is itself valid base64 of valid UTF-8 (for
/// example `aGVsbG8=`) can only be decoded, never encoded again.
fn convert(payload : String) -> Base64Outcome {
  if payload.is_empty() {
    return Waiting
  }
  match decode_text(payload, url_safe=false) {
    Some(text) => Converted(Decode, text)
    None =>
      match decode_text(payload, url_safe=true) {
        Some(text) => Converted(Decode, text)
        None => Converted(Encode, encode_text(payload))
      }
  }
}

///|
/// `Some` when `payload` decodes under the given alphabet *and* the decoded
/// bytes are valid UTF-8. Bytes that are not text do not name a decoding, so
/// they fall through to encoding.
fn decode_text(payload : String, url_safe~ : Bool) -> String? {
  let bytes = @base64.decode(payload, ignore_whitespace=true, url_safe~) catch {
    _ => return None
  }
  let text = @utf8.decode(bytes) catch { _ => return None }
  Some(text)
}

///|
/// Standard alphabet with padding: the form every consumer of a base64 string
/// expects by default.
fn encode_text(payload : String) -> String {
  @base64.encode(@utf8.encode(payload), padding=true, url_safe=false)
}
