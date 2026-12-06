// Pinyin matching: a query spelled the way the name sounds finds the row.
// Blackbox tests: everything here goes through `filter_entries` and
// `match_highlight`, the two functions the app draws its rows from.

///|
fn chinese_entries() -> Array[@moon_launcher.LauncherEntry] {
  [
    @moon_launcher.LauncherEntry::new(
      name="文件管理",
      target="explorer.exe",
    ),
    @moon_launcher.LauncherEntry::new(name="计算器", target="calc.exe"),
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
  ]
}

///|
test "filter_entries finds a Chinese name by pinyin initials and spelling" {
  for query in ["wjgl", "wenjianguanli", "WJGL", "wj"] {
    let matches = @moon_launcher.filter_entries(chinese_entries(), query)
    assert_eq(matches.length(), 1)
    assert_eq(matches[0].name, "文件管理")
  }
}

///|
test "filter_entries does not let a longer pinyin query borrow characters" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="文件", target="explorer.exe"),
  ]
  // 文件 spells `wj` / `wenjian`: a longer query has nothing left to match.
  assert_eq(@moon_launcher.filter_entries(entries, "wjgl").length(), 0)
  assert_eq(@moon_launcher.filter_entries(entries, "wjgl_").length(), 0)
  assert_eq(@moon_launcher.filter_entries(entries, "wenjianguanli").length(), 0)
  assert_eq(@moon_launcher.filter_entries(entries, "wj").length(), 1)
  assert_eq(@moon_launcher.filter_entries(entries, "wenjian").length(), 1)
}

///|
test "pinyin matching leaves Latin names alone" {
  let entries = [
    @moon_launcher.LauncherEntry::new(name="Terminal", target="wt.exe"),
    @moon_launcher.LauncherEntry::new(
      name="File Manager",
      target="explorer.exe",
    ),
  ]
  // A name without a table character spells nothing, so no pinyin query finds
  // it, and its literal ranks still work exactly as before.
  assert_eq(@moon_launcher.filter_entries(entries, "wjgl").length(), 0)
  assert_eq(@moon_launcher.filter_entries(entries, "wenjianguanli").length(), 0)
  let literal = @moon_launcher.filter_entries(entries, "fm")
  assert_eq(literal.length(), 1)
  assert_eq(literal[0].name, "File Manager")
}

///|
test "pinyin skips the characters of a name that are not hanzi" {
  let entries = [
    @moon_launcher.LauncherEntry::new(
      name="文件 2 Manager",
      target="explorer.exe",
    ),
  ]
  for query in ["wj", "wenjian"] {
    let matches = @moon_launcher.filter_entries(entries, query)
    assert_eq(matches.length(), 1)
    assert_eq(matches[0].name, "文件 2 Manager")
  }
  // The Latin half of the same name keeps matching literally.
  assert_eq(@moon_launcher.filter_entries(entries, "manager").length(), 1)
}

///|
test "match_highlight marks every hanzi a pinyin hit covers" {
  let entry = @moon_launcher.LauncherEntry::new(
    name="文件管理",
    target="explorer.exe",
  )
  let initials = @moon_launcher.match_highlight(entry, "wjgl")
  assert_true(
    initials is Some({ in_name: true, ranges: [{ start: 0, end: 4, }], }),
  )
  let spelling = @moon_launcher.match_highlight(entry, "wenjianguanli")
  assert_true(
    spelling is Some({ in_name: true, ranges: [{ start: 0, end: 4, }], }),
  )
  let prefix = @moon_launcher.match_highlight(entry, "wj")
  assert_true(
    prefix is Some({ in_name: true, ranges: [{ start: 0, end: 2, }], }),
  )
}

///|
test "match_highlight stops a spelling prefix inside the character it reaches" {
  let entry = @moon_launcher.LauncherEntry::new(
    name="文件管理",
    target="explorer.exe",
  )
  // 文 is `wen`, 件 is `jian`: `wen` has only started the first one, `wenj` has
  // committed to the second.
  let first = @moon_launcher.match_highlight(entry, "wen")
  assert_true(
    first is Some({ in_name: true, ranges: [{ start: 0, end: 1, }], }),
  )
  let second = @moon_launcher.match_highlight(entry, "wenj")
  assert_true(
    second is Some({ in_name: true, ranges: [{ start: 0, end: 2, }], }),
  )
}

///|
test "match_highlight splits a pinyin band where the name skips a character" {
  let entry = @moon_launcher.LauncherEntry::new(
    name="文件 管理",
    target="explorer.exe",
  )
  // The space is index 2: the four matched hanzi are two runs, not one.
  let hit = @moon_launcher.match_highlight(entry, "wjgl")
  assert_true(
    hit
    is Some(
      { in_name: true, ranges: [{ start: 0, end: 2, }, { start: 3, end: 5, }], },
    ),
  )
}

///|
test "match_highlight marks exactly the rows filter_entries keeps for pinyin" {
  for query in ["wjgl", "wenjianguanli", "wj", "wenj", "jsq", "wjglx"] {
    let candidates = @moon_launcher.filter_entries(chinese_entries(), query)
    for entry in chinese_entries() {
      let kept = candidates.any(candidate => candidate.target == entry.target)
      let marked = @moon_launcher.match_highlight(entry, query) is Some(_)
      assert_eq(marked, kept)
    }
  }
}

///|
test "filter_entries ranks a pinyin hit below a word start and above a substring" {
  let entries = [
    @moon_launcher.LauncherEntry::new(
      name="使用wjgl示例",
      target="substring.exe",
    ),
    @moon_launcher.LauncherEntry::new(name="文件管理", target="pinyin.exe"),
    @moon_launcher.LauncherEntry::new(name="工具 wjgl", target="word.exe"),
    @moon_launcher.LauncherEntry::new(name="WJGL 示例", target="prefix.exe"),
  ]
  let matches = @moon_launcher.filter_entries(entries, "wjgl")
  assert_eq(matches.length(), 4)
  assert_eq(matches[0].target, "prefix.exe")
  assert_eq(matches[1].target, "word.exe")
  assert_eq(matches[2].target, "pinyin.exe")
  assert_eq(matches[3].target, "substring.exe")
}
