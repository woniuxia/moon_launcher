///|
test "next and previous wrap the selection" {
  let model = Model::new()
  assert_eq(update(model, Next).selected, 1)
  assert_eq(update(model, Previous).selected, 3)
}

///|
test "update keeps the entry list" {
  let model = Model::new()
  assert_eq(update(model, Next).entries.length(), model.entries.length())
}
