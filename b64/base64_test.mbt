///|
test "base64 mode needs the trailing space, so b64tool stays a catalog entry" {
  assert_true(@b64.base64_draft("b64tool") is None)
  assert_true(@b64.base64_draft("b64") is None)
  assert_true(@b64.base64_draft(" b64 x") is None)
}

///|
test "an empty payload is waiting, not a conversion" {
  assert_eq(@b64.base64_draft("b64 ").unwrap().outcome, @b64.Waiting)
  assert_eq(@b64.base64_draft("b64    ").unwrap().outcome, @b64.Waiting)
}

///|
test "plain text is encoded" {
  let draft = @b64.base64_draft("b64 你好").unwrap()
  assert_eq(draft.payload, "你好")
  assert_eq(draft.outcome, @b64.Converted(@b64.Encode, "5L2g5aW9"))
}

///|
test "text that reads as base64 and decodes to UTF-8 is decoded" {
  assert_eq(
    @b64.base64_draft("b64 5L2g5aW9").unwrap().outcome,
    @b64.Converted(@b64.Decode, "你好"),
  )
  assert_eq(
    @b64.base64_draft("b64 aGVsbG8=").unwrap().outcome,
    @b64.Converted(@b64.Decode, "hello"),
  )
}

///|
test "a payload that decodes to non-UTF-8 bytes is encoded instead" {
  // `test` is four base64 characters, but the bytes it names are not text.
  assert_eq(
    @b64.base64_draft("b64 test").unwrap().outcome,
    @b64.Converted(@b64.Encode, "dGVzdA=="),
  )
}

///|
test "the url-safe alphabet is tried when the standard one rejects a payload" {
  assert_eq(
    @b64.base64_draft("b64 Pz8/").unwrap().outcome,
    @b64.Converted(@b64.Decode, "???"),
  )
  assert_eq(
    @b64.base64_draft("b64 Pz8_").unwrap().outcome,
    @b64.Converted(@b64.Decode, "???"),
  )
  // `???` is not base64, so it encodes back to what `Pz8/` decodes.
  assert_eq(
    @b64.base64_draft("b64 ???").unwrap().outcome,
    @b64.Converted(@b64.Encode, "Pz8/"),
  )
}

///|
test "the payload is trimmed like a calculation expression" {
  assert_eq(@b64.base64_draft("b64   hello  ").unwrap().payload, "hello")
  assert_eq(
    @b64.base64_draft("b64 aGVsbG8=  ").unwrap().outcome,
    @b64.Converted(@b64.Decode, "hello"),
  )
}

///|
test "encoding round-trips through decoding" {
  let cases : Array[String] = [
    "a", "hello world", "你好，世界", "line1\nline2", "??",
  ]
  for case in cases {
    let encoded = @b64.base64_draft("b64 \{case}").unwrap()
    let payload = match encoded.outcome {
      @b64.Converted(@b64.Encode, text) => text
      @b64.Converted(@b64.Decode, _) =>
        fail("decoded \{case} instead of encoding it")
      @b64.Waiting => fail("waiting instead of encoding \{case}")
    }
    assert_eq(
      @b64.base64_draft("b64 \{payload}").unwrap().outcome,
      @b64.Converted(@b64.Decode, case),
    )
  }
}
