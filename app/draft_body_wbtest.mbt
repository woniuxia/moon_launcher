///|
fn repeated(text : String, times : Int32) -> String {
  let builder = StringBuilder::StringBuilder()
  let mut written = 0
  while written < times {
    builder.write_string(text)
    written = written + 1
  }
  builder.to_string()
}

///|
test "a short converted payload is drawn whole" {
  let converted = "5L2g5aW9"
  assert_eq(draft_body(converted), converted)
  assert_eq(
    draft_body(repeated("a", DRAFT_BODY_LIMIT)),
    repeated("a", DRAFT_BODY_LIMIT),
  )
}

///|
test "a long converted payload keeps its head and names its total length" {
  let converted = repeated("abcdefghij", 500)
  assert_eq(converted.char_length(), 5000)
  let body = draft_body(converted)
  assert_true(body.has_prefix(converted[0:DRAFT_BODY_LIMIT]))
  assert_true(body.contains("共 5000 字符，Enter 复制全部"))
  assert_true(body.char_length() > DRAFT_BODY_LIMIT)
}

///|
test "the head is cut on character boundaries, not code units" {
  // Each emoji is a surrogate pair in UTF-16, so a code-unit cut at the limit
  // would render half of one.
  let converted = repeated("😀", DRAFT_BODY_LIMIT + 10)
  let body = draft_body(converted)
  assert_true(body.has_prefix(repeated("😀", DRAFT_BODY_LIMIT)))
  assert_true(body.contains("共 2010 字符"))
}
