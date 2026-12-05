# Calculation draft copies through an injected clipboard writer

The launcher shares one `app` program between the native Windows and Web
entries, but MoUI 0.10.7 exposes no clipboard write to app code: `Effect` only
carries dispatch/task closures, and `ClipboardServices` lives behind the
platform entry. Copying a **result** therefore passes a `(String) -> Bool`
writer into `app.program`; each entry adapts its own `app_environment` clipboard
service, and `Model` carries the writer so `update` can copy synchronously and
turn the outcome into footer status.

## Considered Options

- `Program::new` with a clipboard `Effect`: keeps `update` pure, but effect
  plumbing complicates every message and the app's tests, and Web's
  `execCommand` copy must run inside the key press.
- Calling platform clipboard APIs from `app`: breaks the single shared app
  between native and wasm targets.

## Consequences

- `Model` holds a function value, so it cannot be serialized for program state
  persistence while this design stands.
- Clipboard failures are visible in the footer but do not clear the draft row.
