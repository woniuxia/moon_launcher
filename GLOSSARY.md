# Moon Launcher

A desktop launcher demo built with MoonBit and MoUI: one query field over a
live candidate list.

## Language

**Launcher entry**:
A catalog row pairing a display name with the **target** the system shell would
open.
_Avoid_: App, item, result

**Target**:
The opaque string a **launcher entry** hands to the system shell when opened: an
executable name, an absolute path, a `.lnk` shortcut, or a URI such as
`ms-settings:`.
_Avoid_: Command, file, exe

**Catalog**:
Every **launcher entry** read from this machine at startup; a **candidate** is a
catalog row that survived the query filter.
_Avoid_: Index, database, app list

**Candidate**:
A **launcher entry** whose name or command matches the current query.
_Avoid_: Match, hit, option

**Alias**:
A second name a user gives one **launcher entry** by hand. Hitting an **alias**
counts as hitting that entry, but the entry's own name still ranks above it.
_Avoid_: Synonym, tag, nickname

**Pinyin match**:
A **candidate** match that comes from the pinyin of the entry's name — first
letters or full spelling — instead of from its literal characters.
_Avoid_: Fuzzy match, transliteration, romanization

**Usage record**:
How many times a **launcher entry** has been opened and when it was last opened,
kept across restarts. It orders **candidates** only inside the same match rank.
_Avoid_: Frequency, score, history

**Query command**:
A rule that takes over the query and puts a **screen** of its own on the
launcher, with its own Enter action: the leading `=` of a **calculation
draft**, the leading `b64 ` of a **base64 conversion**, the leading `json ` of a
**JSON conversion**, the leading `f ` of a **file search**, and the path-or-URL
shape of a **path draft**. Which **query commands** exist depends on the host: one
that cannot answer a path question has no **path draft**, so a path-shaped query
keeps filtering the **catalog** instead.
_Avoid_: Mode, provider, plugin, prefix handler

**Screen**:
What the query puts on the launcher right now: no **catalog**, no match, the
draft a **query command** produces, or the matching **candidates** with a
highlight that is always inside them.
_Avoid_: View, state, list

**Calculation mode**:
The **query command** entered by a leading `=`; **candidates** are hidden and
the list shows only the **calculation draft**.
_Avoid_: Calculator, math mode

**Calculation draft**:
A transient row derived from the text after the leading `=`; it shows either the
**result** of the **expression** or the reason it cannot be calculated.
_Avoid_: History, saved calculation, scratch pad

**Expression**:
The text after the leading `=`, with surrounding whitespace removed.
_Avoid_: Formula, input, query

**Result**:
The formatted numeric value of a valid **expression**; copying the result writes
that text to the system clipboard.
_Avoid_: Output, answer

**Base64 conversion**:
The **query command** entered by a leading `b64 `; **candidates** are hidden and
the list shows only the **base64 draft**. The trailing space belongs to the prefix,
so a **launcher entry** whose name merely starts with `b64` stays a
**candidate**.
_Avoid_: Encoding mode, cipher, developer tool

**Base64 draft**:
The draft a **base64 conversion** puts on screen: a line naming the **conversion
direction**, the size of the **converted text** and the **reversal**, over that
converted text itself. Unlike a **calculation draft** it is not a row, so
nothing on it can be clicked; copying is Enter's job alone.
_Avoid_: Output pane, preview, result row

**Payload**:
The text a draft converts: for a **base64 conversion**, the text after the
`b64 ` prefix or the clipboard text when that prefix stands alone; for a **JSON
conversion**, the text after the `json ` prefix, read the same way. Surrounding
whitespace is removed either way, as it is for an **expression**.
_Avoid_: Input, argument, query

**Conversion direction**:
Whether a **base64 draft** encodes its **payload** or decodes it, decided by the
payload alone: text that already reads as base64 and decodes to valid UTF-8 is
decoded, every other payload is encoded. Text that is itself valid base64 of
valid UTF-8 therefore has no encoding until it is **reversed**.
_Avoid_: Mode, operation, action

**Reversal**:
Asking a draft for its other direction (Alt+Enter). A **base64 draft** forced to
decode a **payload** it cannot take leaves that payload on screen with the
reason; a **JSON draft** whose payload does not parse fails in both directions,
and reversing again returns to the direction that worked.
_Avoid_: Toggle, swap, flip mode

**Clipboard payload**:
What a draft takes as its **payload** when its prefix stands alone as the whole
query: one clipboard read, trimmed, kept until the query changes. A **payload**
typed into the query always wins over a read still in flight.
_Avoid_: Paste buffer, stash, input source

**Converted text**:
What a draft shows and what copying writes to the system clipboard: for a
**base64 draft**, either the base64 of the **payload** or the text that payload
decodes to; for a **JSON draft**, the payload re-emitted by **formatting** or
**compaction**.
_Avoid_: Result, output, answer

**JSON conversion**:
The **query command** entered by a leading `json `; **candidates** are hidden and
the list shows only the **JSON draft**. The trailing space belongs to the prefix,
so a **launcher entry** whose name merely starts with `json` stays a
**candidate**.
_Avoid_: JSON mode, formatter, beautifier

**JSON draft**:
The draft a **JSON conversion** puts on screen: a line naming the **JSON
direction**, the size of the **converted text** and the **reversal**, over that
text itself in a monospaced, scrollable body. Like a **base64 draft** it is not a
row, so nothing on it can be clicked.
_Avoid_: Pretty printer, output pane, preview

**JSON direction**:
Whether a **JSON draft** formats its **payload** or compacts it. Unlike a
**conversion direction**, the payload does not decide it: a payload starts out
formatted, and only a **reversal** asks for the other one.
_Avoid_: Mode, operation, action

**Formatting**:
The **JSON direction** a **JSON draft** starts in: the **payload** re-emitted as
a document indented two spaces per level.
_Avoid_: Beautify, pretty print, expand

**Compaction**:
The **JSON direction** opposite to **formatting**: the same **payload** re-emitted
with no whitespace between tokens outside strings.
_Avoid_: Minify, flatten, strip

**Path draft**:
The draft a **query command** puts on screen when the query's shape is an
absolute path, a UNC path, a home-relative path, or a URL. Enter hands it to the
system shell; a local path that does not exist stays on screen with the reason.
_Avoid_: Path mode, path target, open mode

**File search**:
The **query command** entered by a leading `f `; its **candidates** are files and
directories under the search roots whose names contain the query. Each one's
**target** is its absolute path.
_Avoid_: Find mode, glob, search index

**Window**:
The launcher's window — its title and the rectangle it opens at — and the layout
that rectangle implies: content width and the height left for the candidate
list.
_Avoid_: Size, dimensions, viewport
