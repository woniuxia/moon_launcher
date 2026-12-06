///|
/// A **path draft**: what a query's shape says the system shell would open.
/// Recognised from the shape alone, so the launcher needs no prefix for it and
/// no network access: a URL is handed to the shell as it was typed, never
/// checked, resolved or fetched.
///
/// `.\` and `..\` are deliberately not recognised. The launcher has no working
/// directory it could promise - the process is started from wherever the shell
/// put it - so a relative path would open something the user cannot predict.
pub(all) struct PathDraft {
  /// The query with surrounding whitespace removed: what the user typed.
  text : String
  /// What Enter hands to the shell: `text` with `~` expanded to the home
  /// directory and `www.` completed to `http://`.
  target : String
  /// `true` when `target` is a local path the launcher checks before opening
  /// it, `false` for a URL or a `protocol:` URI that goes to the shell untouched.
  local_path : Bool
}

///|
/// The path draft `query` asks for, or `None` when its shape is not one of the
/// recognised ones (case-insensitively): a drive path (`C:\` / `C:/`), a UNC
/// path (`\\server\share`), a home path (`~`, `~/`, `~\`), a URL (`http://`,
/// `https://`, `ftp://`, `www.`) or a `protocol:` URI such as `ms-settings:`.
///
/// `home` is where `~` expands to; the empty string leaves `~` unexpanded, which
/// is what a host without a home directory reports.
pub fn path_draft(query : String, home~ : String = "") -> PathDraft? {
  let text = query.trim().to_owned()
  if text.is_empty() {
    return None
  }
  let lowered = text.to_lower()
  if is_web_url(lowered) {
    let target = if lowered.has_prefix("www.") {
      "http://\{text}"
    } else {
      text
    }
    Some({ text, target, local_path: false, })
  } else if is_unc_path(text) || is_drive_path(text) {
    Some({ text, target: text, local_path: true, })
  } else if is_home_path(text) {
    Some({ text, target: expand_home(text, home), local_path: true, })
  } else if is_protocol_uri(lowered) {
    Some({ text, target: text, local_path: false, })
  } else {
    None
  }
}

///|
/// `http://`, `https://`, `ftp://` or a bare `www.` host, which the shell cannot
/// open without a scheme.
fn is_web_url(lowered : StringView) -> Bool {
  lowered.has_prefix("http://") ||
  lowered.has_prefix("https://") ||
  lowered.has_prefix("ftp://") ||
  lowered.has_prefix("www.")
}

///|
/// `\\server\share`: the second character is what tells a UNC path from an
/// escaped space, so nothing short of two backslashes counts.
fn is_unc_path(text : StringView) -> Bool {
  text.has_prefix("\\\\")
}

///|
/// `X:\` or `X:/`: a drive letter **with** its separator. The bare `C:` drive
/// selector is not a path this launcher can open, so it keeps falling through to
/// the catalog filter.
fn is_drive_path(text : StringView) -> Bool {
  match text.get_char(0) {
    Some(letter) => if !is_ascii_letter(letter) { return false }
    None => return false
  }
  if text.get_char(1) != Some(':') {
    return false
  }
  match text.get_char(2) {
    Some(separator) => is_separator(separator)
    None => false
  }
}

///|
/// `~`, `~/…` or `~\…`: the home directory. A longer `~`-word is not a path -
/// `~foo` is a name, and a Windows 8.3 name like `PROGRA~1` only ever appears
/// after a directory, where the drive rule already claimed it.
fn is_home_path(text : StringView) -> Bool {
  if text.get_char(0) != Some('~') {
    return false
  }
  match text.get_char(1) {
    Some(separator) => is_separator(separator)
    None => true
  }
}

///|
/// A `scheme:` URI, with a scheme of at least two characters so a drive letter
/// (`C:`) is never mistaken for one. A one-letter scheme is not a protocol any
/// Windows handler registers.
fn is_protocol_uri(lowered : StringView) -> Bool {
  let length = lowered.length()
  if length < 3 {
    return false
  }
  let mut index = 0
  while index < length {
    match lowered.get_char(index) {
      Some(char) =>
        if char == ':' {
          return index >= 2
        } else if is_scheme_char(char, index == 0) {
          index = index + 1
        } else {
          return false
        }
      None => return false
    }
  }
  false
}

///|
/// Whether `char` is an ASCII letter: what a drive letter and a URI scheme have
/// to start with.
fn is_ascii_letter(char : Char) -> Bool {
  let code = char.to_int()
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122)
}

///|
/// Whether `char` may continue a URI scheme (RFC 3986: ALPHA / DIGIT / `+` / `-`
/// / `.`). `first` is the leading character, which has to be a letter.
fn is_scheme_char(char : Char, first : Bool) -> Bool {
  if is_ascii_letter(char) {
    return true
  }
  if first {
    return false
  }
  let code = char.to_int()
  (code >= 48 && code <= 57) || code == 43 || code == 45 || code == 46
}

///|
fn is_separator(char : Char) -> Bool {
  char == '\\' || char == '/'
}

///|
/// `text` with its leading `~` replaced by `home`, the way a home-relative query
/// reaches the shell: `~/Documents` under `C:\Users\me` opens
/// `C:\Users\me\Documents`.
///
/// The separator after the home directory is the one that home itself uses, so
/// both `~/x` and `~\x` produce a path that reads as one. A home that ends with
/// a separator does not double it, and an empty home leaves `~` in place - the
/// draft then reports that the target does not exist instead of guessing a
/// directory.
fn expand_home(text : StringView, home : String) -> String {
  if home.is_empty() {
    return text.to_owned()
  }
  let base = home_without_trailing_separator(home)
  let rest = text[1:]
  let tail = match rest.get_char(0) {
    Some(first) => if is_separator(first) { rest[1:] } else { rest }
    None => rest
  }
  if tail.is_empty() {
    return base
  }
  let separator = if base.contains("\\") { "\\" } else { "/" }
  base + separator + tail.to_owned()
}

///|
/// `home` with one trailing separator removed, so joining a tail adds exactly
/// one.
fn home_without_trailing_separator(home : String) -> String {
  let last = home.get_char(home.length() - 1)
  match last {
    Some(char) =>
      if is_separator(char) {
        home[0:home.length() - 1].to_owned()
      } else {
        home
      }
    None => home
  }
}
