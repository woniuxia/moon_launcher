# A clipboard read is a program effect that seeds a payload field

Enter on a **base64 conversion** whose **payload** is still empty asks the host
for one clipboard read. The answer lands in `Model.pasted`, and the **screen**
re-resolves from the query plus that one field. The read itself is an `Effect`
built in `update_with_effects` and dispatched as `Msg::ClipboardRead` when it
comes back; `pub fn update` keeps its `(Model, Msg) -> Model` signature, so tests
and the state machine still run without an effect runner.

## This revisits ADR-0001

ADR-0001 rejected `Program::new` with a clipboard `Effect` for copying a
**result**, naming two reasons: effect plumbing complicates every message and the
app's tests, and a Web `execCommand` copy has to run inside the key press.
Neither reason transfers to a read:

- Only one message attaches an effect. `update` is unchanged, and the effect
  request lives in a single `match` arm, so nothing else pays for it.
- A read has no user-gesture constraint to satisfy and nothing to keep
  synchronous. The browser host answers later by design.

## Considered Options

- Reading the clipboard inside the query command's `accept`: rejected. The
  **screen** would stop being a function of the query and one readable field, and
  every test that builds a **screen** would need a clipboard.
- Injecting a synchronous `() -> String?`, mirroring the `clipboard_write`
  writer: rejected. The browser host answers asynchronously through a completion
  callback (`web_complete_async_clipboard_read`), so a synchronous read would
  always report an empty clipboard there — an empty result that looks like a
  platform limitation rather than a design choice.
- Reading on every keystroke while the payload is empty: rejected. That is an
  unbounded number of host calls and the payload would fight the user's typing.
- Reading at startup and keeping a live mirror: rejected. It buys nothing for a
  one-shot conversion and would make the payload depend on clipboard history
  rather than on one deliberate request.

## Consequences

- `Model` carries a second function value. State persistence cannot serialize
  the model while this design stands, the same consequence ADR-0001 already
  recorded for the writer.
- Enter on an empty payload never copies on the first press: it seeds the
  payload, shows the conversion, and the next Enter copies. That is deliberate —
  a single press would overwrite the clipboard with something the user has not
  seen yet.
- A read still in flight is dropped once the payload is no longer empty, so a
  typed payload always wins over the clipboard answer.
- The clipboard text is trimmed before it becomes a **payload**, the same rule a
  typed **payload** follows, so copying `hello\n` out of a file does not encode
  the newline the file happened to end with.
