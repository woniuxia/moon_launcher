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

**Screen**:
What the query puts on the launcher right now: no **catalog**, no match, the
**calculation draft**, or the matching **candidates** with a highlight that is
always inside them.
_Avoid_: View, state, list

**Calculation mode**:
The query state entered by a leading `=`; **candidates** are hidden and the list
shows only the **calculation draft**.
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

**Window**:
The launcher's window — its title and the rectangle it opens at — and the layout
that rectangle implies: content width and the height left for the candidate
list.
_Avoid_: Size, dimensions, viewport
