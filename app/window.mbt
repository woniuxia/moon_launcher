///|
/// The launcher window: its title, the rectangle it opens at, and the layout
/// that rectangle implies. Both host entries size the runtime, the placement
/// hook and the window title from this one value.
pub(all) struct LauncherWindow {
  title : String
  width : Double
  height : Double
}

///|
/// Padding between the window edge and the column, on each side.
const WINDOW_PADDING : Double = 20.0

///|
/// Height of the query field.
const INPUT_HEIGHT : Double = 48.0

///|
/// Height of one candidate row.
const ROW_HEIGHT : Double = 36.0

///|
/// Gap between two candidate rows.
const ROW_GAP : Double = 2.0

///|
/// Gap between the query field, the candidate list and the status line.
const STACK_GAP : Double = 8.0

///|
/// Height of the status line.
const STATUS_HEIGHT : Double = 20.0

///|
/// The window the launcher opens at.
pub fn LauncherWindow::new() -> LauncherWindow {
  { title: "Moon Launcher", width: 720.0, height: 480.0, }
}

///|
/// Width shared by the query field, every candidate row and the status line.
pub fn LauncherWindow::content_width(self : LauncherWindow) -> Double {
  self.width - WINDOW_PADDING * 2.0
}

///|
/// Height of the candidate list: what the column has left once the query field
/// and, when there is something to report, the status line take their rows. A
/// status line therefore never pushes the list out of the window, whatever the
/// window size is.
pub fn LauncherWindow::list_height(
  self : LauncherWindow,
  status~ : Bool,
) -> Double {
  let status_row = if status { STATUS_HEIGHT + STACK_GAP } else { 0.0 }
  self.height - WINDOW_PADDING * 2.0 - INPUT_HEIGHT - STACK_GAP - status_row
}
