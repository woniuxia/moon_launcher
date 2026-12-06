///|
/// Why a calculation draft has no result. The launcher renders each case as a
/// short user-facing label; the domain layer only classifies the failure.
#derive(Eq, Debug)
pub(all) suberror CalculationError {
  IncompleteExpression
  UnexpectedToken
  DivisionByZero
  NonFiniteResult
}

///|
/// What the calculation draft currently shows for the text after `=`.
#derive(Eq, Debug)
pub(all) enum CalculationOutcome {
  /// `=` typed, expression still empty.
  Waiting
  Value(Double)
  Failed(CalculationError)
}

///|
/// A transient row derived from a query that starts with `=`.
pub(all) struct CalculationDraft {
  expression : String
  outcome : CalculationOutcome
}

///|
/// `Some` when the query is in calculation mode (its first character is `=`).
/// The expression is everything after `=` with surrounding whitespace removed.
pub fn calculation_draft(query : String) -> CalculationDraft? {
  if query.get_char(0) != Some('=') {
    return None
  }
  let expression = query[1:].trim().to_owned()
  Some({ expression, outcome: evaluate_calculation(expression), })
}

///|
/// Evaluate a whole expression. An empty expression is `Waiting`, not an error.
pub fn evaluate_calculation(expression : String) -> CalculationOutcome {
  let trimmed = expression.trim()
  if trimmed.is_empty() {
    return Waiting
  }
  let parser = Parser::new(trimmed.to_owned()) catch {
    error => return Failed(error)
  }
  let value = parser.expression() catch { error => return Failed(error) }
  if parser.index < parser.tokens.length() {
    Failed(UnexpectedToken)
  } else {
    Value(value)
  }
}

///|
/// Render a result without exponent notation, at most 10 decimal places, and
/// without trailing zeros (`3`, `0.3`, `0.0000000001`). `CalculationOutcome::Value`
/// only ever carries a value that passed `checked`, so this formats whatever it
/// is given; saying "cannot compute" is the app's job, not the domain's.
pub fn format_calculation(value : Double) -> String {
  if value == 0.0 {
    return "0"
  }
  format_plain(expand_exponent(value.to_string()))
}

///|
priv enum Token {
  Number(Double)
  Plus
  Minus
  Star
  Slash
  Percent
  Caret
  LeftParen
  RightParen
}

///|
priv struct Parser {
  tokens : Array[Token]
  mut index : Int32
}

///|
fn Parser::new(text : String) -> Parser raise CalculationError {
  { tokens: tokenize(text), index: 0, }
}

///|
fn Parser::peek(self : Parser) -> Token? {
  if self.index < self.tokens.length() {
    Some(self.tokens[self.index])
  } else {
    None
  }
}

///|
fn Parser::advance(self : Parser) -> Unit {
  self.index = self.index + 1
}

///|
fn Parser::expression(self : Parser) -> Double raise CalculationError {
  let mut value = self.term()
  while true {
    match self.peek() {
      Some(Plus) => {
        self.advance()
        value = checked(value + self.term())
      }
      Some(Minus) => {
        self.advance()
        value = checked(value - self.term())
      }
      _ => break
    }
  }
  value
}

///|
fn Parser::term(self : Parser) -> Double raise CalculationError {
  let mut value = self.unary()
  while true {
    match self.peek() {
      Some(Star) => {
        self.advance()
        value = checked(value * self.unary())
      }
      Some(Slash) => {
        self.advance()
        let divisor = self.unary()
        if divisor == 0.0 {
          raise DivisionByZero
        }
        value = checked(value / divisor)
      }
      Some(Percent) => {
        self.advance()
        let divisor = self.unary()
        if divisor == 0.0 {
          raise DivisionByZero
        }
        value = checked(value.mod(divisor))
      }
      _ => break
    }
  }
  value
}

///|
fn Parser::unary(self : Parser) -> Double raise CalculationError {
  match self.peek() {
    Some(Plus) => {
      self.advance()
      self.unary()
    }
    Some(Minus) => {
      self.advance()
      -self.unary()
    }
    _ => self.power()
  }
}

///|
fn Parser::power(self : Parser) -> Double raise CalculationError {
  let base = self.primary()
  match self.peek() {
    Some(Caret) => {
      self.advance()
      // Recurse through `unary` so `^` is right-associative and `2^-3` works.
      checked(@math.pow(base, self.unary()))
    }
    _ => base
  }
}

///|
fn Parser::primary(self : Parser) -> Double raise CalculationError {
  match self.peek() {
    Some(Number(value)) => {
      self.advance()
      checked(value)
    }
    Some(LeftParen) => {
      self.advance()
      let value = self.expression()
      match self.peek() {
        Some(RightParen) => {
          self.advance()
          value
        }
        None => raise IncompleteExpression
        _ => raise UnexpectedToken
      }
    }
    None => raise IncompleteExpression
    _ => raise UnexpectedToken
  }
}

///|
fn checked(value : Double) -> Double raise CalculationError {
  if value.is_finite() {
    value
  } else {
    raise NonFiniteResult
  }
}

///|
fn tokenize(text : String) -> Array[Token] raise CalculationError {
  let tokens : Array[Token] = []
  let mut index = 0
  while index < text.length() {
    let ch = match text.get_char(index) {
      Some(ch) => ch
      None => raise UnexpectedToken
    }
    if ch.is_whitespace() {
      index = index + 1
    } else if ch.is_ascii_digit() || ch == '.' {
      let (value, next) = read_number(text, index)
      tokens.push(Number(value))
      index = next
    } else {
      tokens.push(token_for(ch))
      index = index + 1
    }
  }
  tokens
}

///|
fn token_for(ch : Char) -> Token raise CalculationError {
  match ch {
    '+' => Plus
    '-' => Minus
    '*' => Star
    '/' => Slash
    '%' => Percent
    '^' => Caret
    '(' => LeftParen
    ')' => RightParen
    _ => raise UnexpectedToken
  }
}

///|
fn read_number(
  text : String,
  start : Int32,
) -> (Double, Int32) raise CalculationError {
  let mut index = start
  let mut integer = 0.0
  let mut saw_digit = false
  while index < text.length() {
    let ch = text.get_char(index).unwrap()
    if !ch.is_ascii_digit() {
      break
    }
    integer = integer * 10.0 + (ch.to_int() - '0'.to_int()).to_double()
    saw_digit = true
    index = index + 1
  }
  let mut fraction = 0.0
  let mut fraction_digits = 0
  if index < text.length() && text.get_char(index) == Some('.') {
    index = index + 1
    while index < text.length() {
      let ch = text.get_char(index).unwrap()
      if !ch.is_ascii_digit() {
        break
      }
      fraction = fraction * 10.0 + (ch.to_int() - '0'.to_int()).to_double()
      fraction_digits = fraction_digits + 1
      index = index + 1
    }
  }
  if !saw_digit && fraction_digits == 0 {
    raise UnexpectedToken
  }
  let mut scale = 1.0
  for _ in 0..<fraction_digits {
    scale = scale * 10.0
  }
  let mut value = integer + fraction / scale
  // Optional scientific-notation exponent: `1e3`, `1.5E-3`, `2e+4`.
  if index < text.length() &&
    (text.get_char(index) == Some('e') || text.get_char(index) == Some('E')) {
    index = index + 1
    let mut exponent_sign = 1.0
    match text.get_char(index) {
      Some('+') => index = index + 1
      Some('-') => {
        exponent_sign = -1.0
        index = index + 1
      }
      _ => ()
    }
    let mut exponent = 0.0
    let mut saw_exponent_digit = false
    while index < text.length() {
      let ch = text.get_char(index).unwrap()
      if !ch.is_ascii_digit() {
        break
      }
      exponent = exponent * 10.0 + (ch.to_int() - '0'.to_int()).to_double()
      saw_exponent_digit = true
      index = index + 1
    }
    if !saw_exponent_digit {
      raise UnexpectedToken
    }
    // `0e400` stays zero even though `10^400` overflows; every other mantissa
    // keeps the overflow so `checked` reports `NonFiniteResult`.
    if value != 0.0 {
      value = value * @math.pow(10.0, exponent_sign * exponent)
    }
  }
  (value, index)
}

///|
/// `format_calculation` caps the fraction at this many digits and rounds the
/// next one, so `2/3` reads `0.6666666667`.
const MAX_FRACTION_DIGITS : Int32 = 10

///|
/// Turn Ryu's shortest representation (which may use `e`) into plain decimal.
fn expand_exponent(text : String) -> String {
  let negative = text.get_char(0) == Some('-')
  let body = if negative { text[1:].to_owned() } else { text }
  let exponent_at = match body.find("e") {
    Some(at) => Some(at)
    None => body.find("E")
  }
  let expanded = match exponent_at {
    None => body
    Some(at) => {
      let mantissa = body[:at].to_owned()
      let exponent = parse_exponent(body[at + 1:].to_owned())
      let dot = match mantissa.find(".") {
        Some(dot) => dot
        None => mantissa.length()
      }
      let digits = mantissa.replace_all(old=".", new="")
      let point = dot + exponent
      if point <= 0 {
        "0." + "0".repeat(-point) + digits
      } else if point >= digits.length() {
        digits + "0".repeat(point - digits.length())
      } else {
        digits[:point].to_owned() + "." + digits[point:].to_owned()
      }
    }
  }
  if negative {
    "-" + expanded
  } else {
    expanded
  }
}

///|
fn parse_exponent(text : String) -> Int32 {
  let mut index = 0
  let mut sign = 1
  match text.get_char(0) {
    Some('+') => index = 1
    Some('-') => {
      sign = -1
      index = 1
    }
    _ => ()
  }
  let mut value = 0
  while index < text.length() {
    let ch = text.get_char(index).unwrap()
    if !ch.is_ascii_digit() {
      return sign * value
    }
    value = value * 10 + (ch.to_int() - '0'.to_int())
    index = index + 1
  }
  sign * value
}

///|
fn format_plain(plain : String) -> String {
  let negative = plain.get_char(0) == Some('-')
  let body = if negative { plain[1:].to_owned() } else { plain }
  let dot = match body.find(".") {
    Some(dot) => dot
    None => -1
  }
  let integer = if dot >= 0 { body[:dot].to_owned() } else { body }
  let fraction = if dot >= 0 { body[dot + 1:].to_owned() } else { "" }
  let kept_length = if fraction.length() > MAX_FRACTION_DIGITS {
    MAX_FRACTION_DIGITS
  } else {
    fraction.length()
  }
  let kept = fraction[:kept_length].to_owned()
  let round_up = fraction.length() > MAX_FRACTION_DIGITS &&
    fraction.get_char(MAX_FRACTION_DIGITS).unwrap() >= '5'
  let combined = if round_up {
    increment_digits(integer + kept)
  } else {
    integer + kept
  }
  let point = combined.length() - kept_length
  let whole = combined[:point].to_owned()
  let decimals = trim_trailing_zeros(combined[point:].to_owned())
  let normalized_whole = if whole.is_empty() { "0" } else { whole }
  let result = if decimals.is_empty() {
    normalized_whole
  } else {
    normalized_whole + "." + decimals
  }
  if negative && result != "0" {
    "-" + result
  } else {
    result
  }
}

///|
fn increment_digits(digits : String) -> String {
  let chars = digits.to_array()
  let mut index = chars.length() - 1
  let mut carry = true
  while index >= 0 && carry {
    if chars[index] == '9' {
      chars[index] = '0'
      index = index - 1
    } else {
      chars[index] = (chars[index].to_int() + 1).unsafe_to_char()
      carry = false
    }
  }
  if carry {
    "1" + String::from_array(chars)
  } else {
    String::from_array(chars)
  }
}

///|
fn trim_trailing_zeros(digits : String) -> String {
  let mut end = digits.length()
  while end > 0 && digits.get_char(end - 1) == Some('0') {
    end = end - 1
  }
  digits[:end].to_owned()
}
