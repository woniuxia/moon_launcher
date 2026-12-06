# A base64 draft reads its conversion direction from the payload

A **base64 draft** decides its own **conversion direction** instead of asking the
user: a **payload** that already decodes to valid UTF-8 is decoded, every other
payload is encoded. The standard alphabet is tried first and the URL-safe one
second, so a pasted `-_` segment needs no extra syntax. Alt+Enter then performs a
**reversal** on that same payload, which is how a user asks for the direction the
payload did not look like it wanted.

The launcher has one query field and no second control to spend on a direction,
and the two directions are not symmetric in practice: someone pastes a base64
blob to read it, or types text to encode it. Making the common case free is worth
one escape hatch.

## Considered Options

- Two explicit prefixes (`b64 ` and `b64d `): rejected as the default. Doubles
  the syntax to learn, doubles the prefix-collision surface against **launcher
  entry** names, and one of the two prefixes is used far less than the other.
  A reversal reaches the same place with no new syntax.
- Automatic direction with no reversal: rejected. Text that is itself valid
  base64 of valid UTF-8 — `aGVsbG8=` — is a legitimate thing to encode, and
  without a reversal that intent would be unreachable.
- A direction keyword inside the payload (`b64 decode …`): rejected. It collides
  with payload text and makes the common case longer than the prefix alone.
- Deciding on structure alone (only base64 characters, length a multiple of
  four) without requiring valid UTF-8: rejected. `test` satisfies both and
  decodes into bytes that are not text, so encoding an ordinary word would show
  a failure instead of an encoding.
- A checkbox-style toggle on the draft: rejected. MoUI 0.10.7 has no clickable
  container for a multi-line body, so the draft has no row for a click to land
  on; a keyboard-only reversal is the only affordance the layout can carry.

## Consequences

- `Base64Error` (`Malformed`, `InvalidUtf8`) exists only because a **reversal**
  can force a decode that cannot succeed. Automatic conversion never reports a
  failure: it encodes instead.
- A reversal is not sticky. The next query change re-derives the direction from
  the **payload**, so the mode never accumulates hidden state.
- The draft's caption has to name the direction, the size and the reversal key,
  because neither the prefix nor the payload carries them visibly.
- Which error a forced decode reports depends on how far each alphabet got: a
  payload the URL-safe alphabet decoded into non-UTF-8 bytes reports `InvalidUtf8`
  rather than "not base64", because that is the reason the user can act on.
