// Blackbox tests for the path draft: the shape table, `~` expansion, and the
// cases the launcher must keep out of it.

///|
/// The home directory every expansion case uses.
const HOME : String = "C:\\Users\\me"

///|
/// Assert that `query` is recognised, with `target` and the local/remote split
/// `path_draft` reports for it.
fn assert_path(query : String, target : String, on_disk : Bool) -> Unit raise {
  match @moon_launcher.path_draft(query, home=HOME) {
    None => fail("expected a path draft for \{query}")
    Some(draft) => {
      assert_eq(draft.text, query.trim().to_owned())
      assert_eq(draft.target, target)
      assert_true(draft.local_path == on_disk)
    }
  }
}

///|
/// Assert that `query` is not a path or URL shape at all.
fn assert_not_path(query : String, home~ : String = HOME) -> Unit raise {
  let draft = @moon_launcher.path_draft(query, home~)
  if draft is Some(found) {
    fail("unexpected path draft for \{query}: \{found.target}")
  }
}

///|
test "every recognised shape lands on its target" {
  // Drive paths, both separators and either letter case.
  assert_path("C:\\Windows\\notepad.exe", "C:\\Windows\\notepad.exe", true)
  assert_path("c:/Windows/notepad.exe", "c:/Windows/notepad.exe", true)
  assert_path("C:\\", "C:\\", true)
  // UNC.
  assert_path(
    "\\\\server\\share\\notes.txt", "\\\\server\\share\\notes.txt", true,
  )
  // Home.
  assert_path("~", HOME, true)
  assert_path("~/Documents", "C:\\Users\\me\\Documents", true)
  assert_path("~\\Documents", "C:\\Users\\me\\Documents", true)
  assert_path("~/", HOME, true)
  // URLs: handed to the shell exactly as typed, never checked locally.
  assert_path("https://example.com/a?b=c", "https://example.com/a?b=c", false)
  assert_path("http://example.com", "http://example.com", false)
  assert_path("HTTP://Example.com", "HTTP://Example.com", false)
  assert_path("ftp://files.example.com/x", "ftp://files.example.com/x", false)
  // A bare `www.` host needs a scheme before the shell can open it.
  assert_path("www.example.com", "http://www.example.com", false)
  assert_path("WWW.example.com", "http://WWW.example.com", false)
  // Protocol URIs, with a scheme too long to be a drive letter.
  assert_path("ms-settings:", "ms-settings:", false)
  assert_path("MS-Settings:display", "MS-Settings:display", false)
  assert_path("shell:AppsFolder", "shell:AppsFolder", false)
}

///|
test "queries that only look path-like are left to the catalog filter" {
  // A single letter, and a drive letter without its separator: no path.
  assert_not_path("C")
  assert_not_path("C:")
  assert_not_path("c:")
  // Existing prefixes and ordinary program names.
  assert_not_path("b64tool")
  assert_not_path("1+2")
  assert_not_path("=x")
  assert_not_path("b64 ")
  assert_not_path("f ")
  assert_not_path("notepad.exe")
  assert_not_path("Term")
  // Relative paths on purpose: the launcher has no working directory it could
  // promise, so opening one would land somewhere unpredictable.
  assert_not_path(".\\setup.exe")
  assert_not_path("..\\setup.exe")
  assert_not_path("./setup.exe")
  // A `~` word that is not the home directory.
  assert_not_path("~foo")
  // Nothing typed at all.
  assert_not_path("")
  assert_not_path("   ")
}

///|
test "surrounding whitespace is not part of what opens" {
  assert_path("  C:\\Windows\\notepad.exe  ", "C:\\Windows\\notepad.exe", true)
  assert_path(" https://example.com ", "https://example.com", false)
}

///|
test "a home path without a home directory keeps its tilde" {
  match @moon_launcher.path_draft("~/Documents", home="") {
    None => fail("expected a path draft")
    Some(draft) => {
      assert_eq(draft.target, "~/Documents")
      assert_true(draft.local_path)
    }
  }
}

///|
test "a home directory that ends with a separator does not double it" {
  match @moon_launcher.path_draft("~/x", home="C:\\Users\\me\\") {
    None => fail("expected a path draft")
    Some(draft) => assert_eq(draft.target, "C:\\Users\\me\\x")
  }
  match @moon_launcher.path_draft("~", home="C:\\Users\\me\\") {
    None => fail("expected a path draft")
    Some(draft) => assert_eq(draft.target, "C:\\Users\\me")
  }
}
