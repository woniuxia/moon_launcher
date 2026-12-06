// Blackbox tests for the state file's pure half: the text a file holds and the
// state it describes. Reading and writing the file belongs to the host and is
// tested where the host lives (`app`, `win_programs`).

///|
fn usage(count : Int64, last_opened : Int64) -> @moon_launcher.UsageRecord {
  { count, last_opened, }
}

///|
fn sample_state() -> @moon_launcher.LauncherState {
  let state = @moon_launcher.LauncherState::new()
  state.aliases.set("np", "notepad.exe")
  state.aliases.set("文件管理", "explorer.exe")
  state.usage.set("wt.exe", usage(3L, 1_700_000_000_000L))
  state.usage.set("explorer.exe", usage(1L, 1_600_000_000_000L))
  state
}

///|
test "a state renders and parses back to itself" {
  let state = sample_state()
  let text = @moon_launcher.render_state(state)
  let parsed = @moon_launcher.parse_state(text)
  assert_true(parsed is Ok(_))
  guard parsed is Ok(roundtrip) else { abort("状态没有解析回来") }
  assert_eq(roundtrip.aliases.get("np"), Some("notepad.exe"))
  assert_eq(roundtrip.aliases.get("文件管理"), Some("explorer.exe"))
  assert_eq(roundtrip.aliases.length(), 2)
  match roundtrip.usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 3L)
      assert_eq(record.last_opened, 1_700_000_000_000L)
    }
    None => abort("wt.exe 的使用记录丢了")
  }
  assert_eq(roundtrip.usage.length(), 2)
}

///|
test "an empty state renders a file both maps empty" {
  let text = @moon_launcher.render_state(@moon_launcher.LauncherState::new())
  guard @moon_launcher.parse_state(text) is Ok(state) else {
    abort("空状态没有解析回来")
  }
  assert_eq(state.aliases.length(), 0)
  assert_eq(state.usage.length(), 0)
}

///|
test "a missing field is simply empty" {
  // Nothing in the file: the parser reads it as no alias and no record, not as an
  // error that would send the launcher to its degraded path.
  guard @moon_launcher.parse_state("{}") is Ok(state) else {
    abort("空对象没有解析成空状态")
  }
  assert_eq(state.aliases.length(), 0)
  assert_eq(state.usage.length(), 0)
  guard @moon_launcher.parse_state("{\"aliases\":{}}") is Ok(only_aliases) else {
    abort("只有 aliases 的文件没有解析")
  }
  assert_eq(only_aliases.usage.length(), 0)
  // A record without either number is a record of zero: a hand edit that only
  // wrote `{}` keeps the target listed.
  guard @moon_launcher.parse_state("{\"usage\":{\"wt.exe\":{}}}") is Ok(zeros) else {
    abort("空的 usage 记录没有解析")
  }
  match zeros.usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 0L)
      assert_eq(record.last_opened, 0L)
    }
    None => abort("空的 usage 记录丢了")
  }
}

///|
test "a field this version does not know is kept for the next one" {
  let text = "{\"search_roots\":[\"C:/Downloads\"],\"aliases\":{\"np\":\"notepad.exe\"}}"
  guard @moon_launcher.parse_state(text) is Ok(state) else {
    abort("带未知字段的文件没有解析")
  }
  assert_eq(state.aliases.get("np"), Some("notepad.exe"))
  assert_eq(state.extra.length(), 1)
  // A save must not drop what a later version (or a hand edit) put there.
  let rendered = @moon_launcher.render_state(state)
  assert_true(rendered.contains("search_roots"))
  assert_true(rendered.contains("C:/Downloads"))
}

///|
test "blank text is a state with nothing in it" {
  for text in ["", "  \n\t "] {
    guard @moon_launcher.parse_state(text) is Ok(state) else {
      abort("空白状态文件被当成错误")
    }
    assert_eq(state.aliases.length(), 0)
    assert_eq(state.usage.length(), 0)
  }
}

///|
test "broken text is an error, not a crash and not a guess" {
  for
    text in [
      "{not json", "{\"aliases\":", "[]", "42", "null", "{\"aliases\":[]}", "{\"aliases\":{\"np\":7}}",
      "{\"usage\":[]}", "{\"usage\":{\"wt.exe\":\"many\"}}", "{\"usage\":{\"wt.exe\":{\"count\":\"many\"}}}",
      "{\"usage\":{\"wt.exe\":{\"last_opened\":true}}}",
    ] {
    assert_true(@moon_launcher.parse_state(text) is Err(_))
  }
}

///|
test "a save orders its keys so the same state renders the same bytes" {
  let forwards = @moon_launcher.LauncherState::new()
  forwards.aliases.set("b", "b.exe")
  forwards.aliases.set("a", "a.exe")
  let backwards = @moon_launcher.LauncherState::new()
  backwards.aliases.set("a", "a.exe")
  backwards.aliases.set("b", "b.exe")
  assert_eq(
    @moon_launcher.render_state(forwards),
    @moon_launcher.render_state(backwards),
  )
}

///|
test "recording an open counts it and stamps the time" {
  let state = @moon_launcher.LauncherState::new()
  let once = state.record_open("wt.exe", 1_000L)
  match once.usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 1L)
      assert_eq(record.last_opened, 1_000L)
    }
    None => abort("第一次打开没有记下来")
  }
  let twice = once.record_open("wt.exe", 5_000L)
  match twice.usage.get("wt.exe") {
    Some(record) => {
      assert_eq(record.count, 2L)
      assert_eq(record.last_opened, 5_000L)
    }
    None => abort("第二次打开没有记下来")
  }
  // The state a record comes from is left alone: it is a value, not a buffer.
  assert_eq(state.usage.length(), 0)
}
