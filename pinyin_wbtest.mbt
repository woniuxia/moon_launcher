// Whitebox tests for the pinyin table itself: the generated data, its shape and
// the one parser that reads it into the map every query looks up.

///|
test "build_pinyin_table reads a character and its spelling per line" {
  let table = build_pinyin_table("文wen\n件jian\n")
  assert_eq(table.length(), 2)
  assert_eq(table.get('文'), Some("wen"))
  assert_eq(table.get('件'), Some("jian"))
  // A line without a spelling carries no letters, so it is not stored.
  assert_eq(build_pinyin_table("文\n").length(), 0)
}

///|
test "the pinyin table holds every GB2312 hanzi exactly once" {
  let mut lines = 0
  for line in PINYIN_SOURCE.split("\n") {
    if !line.is_empty() {
      lines = lines + 1
    }
  }
  // The map merges duplicate characters without a word, so the two counts
  // agreeing is what says the source lists no character twice.
  assert_eq(lines, 6763)
  assert_eq(pinyin_by_char.length(), 6763)
}

///|
test "the pinyin table reads the documented pronunciations" {
  let expected = [
    ('文', "wen"),
    ('件', "jian"),
    ('管', "guan"),
    ('理', "li"),
    ('计', "ji"),
    ('算', "suan"),
    ('中', "zhong"),
    ('啊', "a"),
  ]
  for pair in expected {
    assert_eq(pinyin_by_char.get(pair.0), Some(pair.1))
  }
}

///|
test "every spelling is lowercase ASCII letters" {
  // Both the layout (a character, then its spelling, no separator) and
  // `is_pinyin_query` rely on this.
  let mut checked = 0
  for _character, spelling in pinyin_by_char {
    for char in spelling {
      let code = char.to_int()
      assert_true(code >= 97 && code <= 122)
    }
    checked = checked + 1
  }
  assert_eq(checked, 6763)
}
