///|
/// Work area of the monitor under the mouse, as one
/// `left<TAB>top<TAB>width<TAB>height` line. Empty when the query failed.
extern "C" fn moon_launcher_placement_cursor_work_area() -> Bytes = "moon_launcher_placement_cursor_work_area"

///|
/// Place the next window created on this thread at `(x, y)`, provided it asks
/// for `width` × `height`.
extern "C" fn moon_launcher_placement_center_on_create(
  x : Int32,
  y : Int32,
  width : Int32,
  height : Int32,
) -> Int32 = "moon_launcher_placement_center_on_create"

///|
extern "C" fn moon_launcher_placement_last_win32_error() -> Int32 = "moon_launcher_placement_last_win32_error"

///|
/// Center the launcher window on the monitor under the mouse, before it is
/// shown. Must be called on the thread that creates the window and before the
/// MoUI event loop starts. Failing to center is not fatal: the caller prints
/// the reason and the window keeps Win32's default position.
///
/// The arithmetic, the parsing of the C answer and the wording of a failure all
/// live in `win_platform`, so they run on every target.
pub fn center_on_create(
  width~ : Int32,
  height~ : Int32,
) -> Result[Unit, String] {
  let text = @utf8.decode_lossy(
    moon_launcher_placement_cursor_work_area()[:],
    ignore_bom=false,
  )
  let area = match @win_platform.parse_work_area(text) {
    Some(area) => area
    None => return Err("无法读取鼠标所在显示器的工作区")
  }
  let (x, y) = @win_platform.centered_position(area, width~, height~)
  let status = moon_launcher_placement_center_on_create(x, y, width, height)
  if status == 0 {
    Ok(())
  } else {
    Err(
      @win_platform.describe_placement_failure(
        status,
        moon_launcher_placement_last_win32_error(),
      ),
    )
  }
}
