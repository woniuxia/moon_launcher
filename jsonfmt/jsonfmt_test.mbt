///|
test "json mode needs the trailing space, so jsonlint stays a catalog entry" {
  assert_true(@jsonfmt.json_draft("jsonlint --help") is None)
  assert_true(@jsonfmt.json_draft("json") is None)
  assert_true(@jsonfmt.json_draft(" json {}") is None)
}

///|
test "an empty payload is waiting, not a conversion" {
  assert_eq(@jsonfmt.json_draft("json ").unwrap().outcome, @jsonfmt.Waiting)
  assert_eq(@jsonfmt.json_draft("json   ").unwrap().outcome, @jsonfmt.Waiting)
}

///|
test "the payload is trimmed like a calculation expression" {
  let draft = @jsonfmt.json_draft("json   {\"a\":1}\r\n").unwrap()
  assert_eq(draft.payload, "{\"a\":1}")
  assert_eq(
    draft.outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": 1\n}"),
  )
}

///|
test "formatting is the direction a payload gets by default" {
  let draft = @jsonfmt.JsonDraft::from_payload("{\"a\":1,\"b\":[1,2]}")
  assert_eq(
    draft.outcome,
    @jsonfmt.Converted(
      @jsonfmt.Format,
      (
        #|{
        #|  "a": 1,
        #|  "b": [
        #|    1,
        #|    2
        #|  ]
        #|}
      ),
    ),
  )
}

///|
test "empty containers stay on one line" {
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"a\":{},\"b\":[]}").outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": {},\n  \"b\": []\n}"),
  )
}

///|
test "numbers keep the text they were written with" {
  // `1.000` would come back as `1`, and this integer is past the exact-integer
  // range of a `Double`, so both depend on the parser preserving the literal.
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"n\":1.000,\"big\":9007199254740993}").outcome,
    @jsonfmt.Converted(
      @jsonfmt.Format,
      "{\n  \"n\": 1.000,\n  \"big\": 9007199254740993\n}",
    ),
  )
}

///|
test "key order is the order the payload wrote them in" {
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"b\":1,\"a\":2,\"c\":3}").outcome,
    @jsonfmt.Converted(
      @jsonfmt.Format,
      "{\n  \"b\": 1,\n  \"a\": 2,\n  \"c\": 3\n}",
    ),
  )
}

///|
test "a repeated key keeps its first position and its last value" {
  // The parser's default, chosen over rejecting the payload: every browser and
  // most tools read a document with a repeated key, so formatting it is more
  // useful than refusing it.
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"a\":1,\"b\":2,\"a\":3}").outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": 3,\n  \"b\": 2\n}"),
  )
}

///|
test "non-ASCII text stays readable instead of turning into escapes" {
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"名称\":\"中文 值\"}").outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"名称\": \"中文 值\"\n}"),
  )
}

///|
test "compacting drops the whitespace between tokens only" {
  let pretty =
    #|{
    #|  "a": 1,
    #|  "b": [ 1, 2 ],
    #|  "c": "two  spaces"
    #|}
  assert_eq(
    @jsonfmt.JsonDraft::from_payload(pretty).reversed().outcome,
    @jsonfmt.Converted(
      @jsonfmt.Compact,
      "{\"a\":1,\"b\":[1,2],\"c\":\"two  spaces\"}",
    ),
  )
}

///|
test "a reversal goes both ways without touching the payload" {
  let draft = @jsonfmt.JsonDraft::from_payload("{\"a\":1}")
  let compact = draft.reversed()
  let formatted = compact.reversed()
  assert_eq(compact.payload, "{\"a\":1}")
  assert_eq(compact.outcome, @jsonfmt.Converted(@jsonfmt.Compact, "{\"a\":1}"))
  assert_eq(
    formatted.outcome,
    @jsonfmt.Converted(@jsonfmt.Format, "{\n  \"a\": 1\n}"),
  )
}

///|
test "a payload that does not parse reports where it stopped" {
  // `1` where the `:` of the member belongs.
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"a\" 1}").outcome,
    @jsonfmt.Failed(@jsonfmt.Format, @jsonfmt.Malformed(1, 6)),
  )
  // Same failure two lines down, to prove the position is not just the offset.
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\n  \"a\": 1,\n  \"b\" 2\n}").outcome,
    @jsonfmt.Failed(@jsonfmt.Format, @jsonfmt.Malformed(3, 7)),
  )
}

///|
test "a payload that stops in the middle of a value is incomplete" {
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"a\":").outcome,
    @jsonfmt.Failed(@jsonfmt.Format, @jsonfmt.Incomplete),
  )
  assert_eq(@jsonfmt.JsonDraft::from_payload("").outcome, @jsonfmt.Waiting)
}

///|
test "text after the document is rejected, not ignored" {
  assert_eq(
    @jsonfmt.JsonDraft::from_payload("{\"a\":1} x").outcome,
    @jsonfmt.Failed(@jsonfmt.Format, @jsonfmt.Malformed(1, 9)),
  )
}

///|
test "a document nested past the draft limit is refused, not rendered" {
  // 256 levels is the cap: the indented output grows with the square of the
  // depth, so a payload like this would otherwise fill the screen and the
  // memory behind it.
  let allowed = "[".repeat(256) + "]".repeat(256)
  assert_true(
    @jsonfmt.JsonDraft::from_payload(allowed).outcome
    is @jsonfmt.Converted(@jsonfmt.Format, _),
  )
  let too_deep = "[".repeat(257) + "]".repeat(257)
  assert_eq(
    @jsonfmt.JsonDraft::from_payload(too_deep).outcome,
    @jsonfmt.Failed(@jsonfmt.Format, @jsonfmt.TooDeep),
  )
}

///|
test "brackets inside a string are content, not nesting" {
  let payload = "{\"s\":\"" + "[".repeat(300) + "\"}"
  assert_true(
    @jsonfmt.JsonDraft::from_payload(payload).outcome
    is @jsonfmt.Converted(@jsonfmt.Format, _),
  )
}

///|
test "a failed reversal keeps the direction it tried, so it can be undone" {
  let failed = @jsonfmt.JsonDraft::from_payload("{\"a\" 1}")
  assert_true(failed.reversed().outcome is @jsonfmt.Failed(@jsonfmt.Compact, _))
  assert_true(
    failed.reversed().reversed().outcome is @jsonfmt.Failed(@jsonfmt.Format, _),
  )
}

///|
test "a waiting draft has nothing to reverse" {
  let waiting = @jsonfmt.JsonDraft::from_payload("")
  assert_eq(waiting.reversed().outcome, @jsonfmt.Waiting)
}
