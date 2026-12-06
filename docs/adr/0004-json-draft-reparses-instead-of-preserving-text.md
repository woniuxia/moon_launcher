# A JSON draft re-parses and re-emits the payload instead of preserving its text

A **JSON draft** converts its **payload** by parsing it into `@json.Json` and
writing it back out: two spaces of indentation per level for **formatting**,
none for **compaction**. Object keys keep their order, numbers keep the source
text they were written with, and everything else — the whitespace the payload
carried, its string escapes, its member spelling — comes from the parser's own
canonical form. A payload the parser rejects leaves itself on screen under a
caption that names the line and column where parsing stopped.

The alternative was a token-level reformatter that never builds a value: scan
strings, numbers and punctuation, then re-emit the original bytes with new
whitespace. That keeps every payload byte-for-byte intact and has no depth
limit, but it needs its own scanner and its own structural checks, it cannot say
*where* a payload is broken without becoming a parser, and it duplicates work
the dependency already does. Parsing costs fidelity the draft does not need to
keep — nobody reads the escape spelling of a document they asked to re-indent —
and buys exact positions for free.

## Formatting is the default direction, unlike a base64 conversion

ADR-0002 decided a **base64 draft** reads its **conversion direction** from the
payload, because a payload that already reads as base64 obviously wants
decoding. That reasoning does not transfer: a multi-line JSON payload is equally
likely to be already formatted (from an editor that used four spaces) as it is
to be wanted compact. Deriving the direction from the payload would make
formatting unreachable for exactly the documents that need to be normalized.
So a **JSON draft** always starts formatted, and **reversal** asks for the
compact form.

## Considered Options

- A token-level reformatter that preserves every literal: rejected as the
  default. It is more code than the whole `jsonfmt` package, needs its own
  parse-error reasoning to stay honest, and would disagree with the parser on
  the cases that matter (unpaired surrogate escapes, numbers outside `Double`).
- Two prefixes (`json ` and `json.min `): rejected. Alt+Enter already reaches
  the second direction, and a compressed variant is a rare target compared to
  "make this readable".
- Rejecting documents with a repeated key (`reject_duplicate_keys=true`):
  rejected. Browsers and most tools read such a document, so refusing it would
  turn a working file into an error in a tool the user reaches for to look at
  it. The parser's default — first position, last value — keeps the draft
  useful and is documented in the caption's wording instead.
- Letting the parser's `max_nesting_depth` bound the payload: rejected, because
  this toolchain ignores that label (a 200-level document still parses), and
  because the failure mode is not an error at all: indented output grows with
  the square of the depth, so a kilobyte of `[` characters becomes hundreds of
  megabytes on screen. `jsonfmt` counts the depth itself, outside strings, and
  fails above 256 levels before parsing.

## Consequences

- `jsonfmt/moon.pkg` silences the `alert_visibility` category. `JsonError` is
  built from `@json.ParseError`'s variants so the caption can say "第 3 行第 5
  列"; that type is marked `#visibility(change_to="abstract")`, so the match
  raises the alert. When the variants become abstract the package stops
  compiling, which is the intended cue to switch to whatever accessor the
  parser ships — the alternative is an English parser sentence in a Chinese
  caption.
- The draft's output is the parser's spelling, not the user's. A payload whose
  strings used `\u00e9` comes back with `é`, and `\/` comes back as `/`. Values
  are unchanged; only the text is.
- **Reversal** cannot turn a broken payload into a working one: both directions
  parse first, so a payload that fails fails in both, and the draft stays on the
  direction it tried so a second reversal returns where it started.
- The depth cap is a rule of this draft, not of JSON: a 300-level machine
  document is refused even though it is valid JSON.
