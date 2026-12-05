///|
test "calculation mode starts only with a leading equals sign" {
  assert_true(@moon_launcher.calculation_draft("1+2") is None)
  assert_true(@moon_launcher.calculation_draft(" =1+2") is None)
  let draft = @moon_launcher.calculation_draft("= 1 + 2 ").unwrap()
  assert_eq(draft.expression, "1 + 2")
  assert_eq(draft.outcome, @moon_launcher.Value(3.0))
}

///|
test "an empty expression is waiting, not an error" {
  assert_eq(
    @moon_launcher.calculation_draft("=").unwrap().outcome,
    @moon_launcher.Waiting,
  )
  assert_eq(
    @moon_launcher.calculation_draft("=   ").unwrap().outcome,
    @moon_launcher.Waiting,
  )
}

///|
test "operator precedence and parentheses" {
  let cases : Array[(String, Double)] = [
    ("2+3*4", 14.0),
    ("(2+3)*4", 20.0),
    ("2^3^2", 512.0),
    ("-2^2", -4.0),
    ("2^-2", 0.25),
    ("(-2)^2", 4.0),
    ("7%4", 3.0),
    ("1.5+2.25", 3.75),
    (".5*2", 1.0),
    ("5.", 5.0),
    ("10/4", 2.5),
  ]
  for case in cases {
    let (expression, expected) = case
    assert_eq(
      @moon_launcher.evaluate_calculation(expression),
      @moon_launcher.Value(expected),
    )
  }
}

///|
test "division and modulo by zero fail" {
  assert_eq(
    @moon_launcher.evaluate_calculation("1/0"),
    @moon_launcher.Failed(@moon_launcher.DivisionByZero),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("5%0"),
    @moon_launcher.Failed(@moon_launcher.DivisionByZero),
  )
}

///|
test "incomplete expressions are distinguished from invalid tokens" {
  assert_eq(
    @moon_launcher.evaluate_calculation("1+"),
    @moon_launcher.Failed(@moon_launcher.IncompleteExpression),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("(1+2"),
    @moon_launcher.Failed(@moon_launcher.IncompleteExpression),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("1**2"),
    @moon_launcher.Failed(@moon_launcher.UnexpectedToken),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("abc"),
    @moon_launcher.Failed(@moon_launcher.UnexpectedToken),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("1 2"),
    @moon_launcher.Failed(@moon_launcher.UnexpectedToken),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("1.2.3"),
    @moon_launcher.Failed(@moon_launcher.UnexpectedToken),
  )
  assert_eq(
    @moon_launcher.evaluate_calculation("1e3"),
    @moon_launcher.Failed(@moon_launcher.UnexpectedToken),
  )
}

///|
test "non-finite results are errors" {
  assert_eq(
    @moon_launcher.evaluate_calculation("9^9999"),
    @moon_launcher.Failed(@moon_launcher.NonFiniteResult),
  )
  let huge = "1" + "0".repeat(400)
  assert_eq(
    @moon_launcher.evaluate_calculation(huge),
    @moon_launcher.Failed(@moon_launcher.NonFiniteResult),
  )
}

///|
test "results render without exponent notation or trailing zeros" {
  assert_eq(@moon_launcher.format_calculation(3.0), "3")
  assert_eq(@moon_launcher.format_calculation(-0.0), "0")
  assert_eq(@moon_launcher.format_calculation(1.5), "1.5")
  assert_eq(@moon_launcher.format_calculation(0.1 + 0.2), "0.3")
  assert_eq(@moon_launcher.format_calculation(1.0 / 3.0), "0.3333333333")
  assert_eq(@moon_launcher.format_calculation(2.0 / 3.0), "0.6666666667")
  assert_eq(
    @moon_launcher.format_calculation(999999999999999.0),
    "999999999999999",
  )
  assert_eq(@moon_launcher.format_calculation(0.000000000049), "0")
  assert_eq(@moon_launcher.format_calculation(0.00000000005), "0.0000000001")
  let large = @moon_launcher.format_calculation(@math.pow(2.0, 70.0))
  assert_false(large.contains("e"))
  assert_true(large.has_prefix("11805916207174113"))
}
