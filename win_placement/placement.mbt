// Windows window placement.
//
// MoUI 0.10.7 has no way to say where its primary window goes: it creates the
// window from `WindowAttributes::default()` plus a title and a size, and Win32
// then uses CW_USEDEFAULT, which lands the launcher near the top-left corner.
// The window is visible from the moment CreateWindowExW returns, so moving it
// after creation shows a jump. This package therefore installs a one-shot CBT
// hook (see `placement.c`) that rewrites the window rectangle before the window
// appears.
//
// Only the Win32 calls live in C. Choosing the monitor, the work area, the
// centering arithmetic and the wording of a failure stay here, so they can be
// tested without a screen.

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
/// A monitor's usable rectangle: the screen minus the taskbar and any docked
/// appbar.
pub(all) struct WorkArea {
  left : Int32
  top : Int32
  width : Int32
  height : Int32
}

///|
/// Read `left<TAB>top<TAB>width<TAB>height`. Anything else -- missing fields,
/// non-numeric text, an empty or negative area -- is `None`, so a broken C
/// answer can never turn into a window placed somewhere odd.
pub fn parse_work_area(text : String) -> WorkArea? {
  let fields = text.split("\t").to_array()
  if fields.length() != 4 {
    return None
  }
  let values : Array[Int32] = []
  for field in fields {
    let value = @string.parse_int(field) catch { _ => return None }
    values.push(value)
  }
  let area = WorkArea::{
    left: values[0],
    top: values[1],
    width: values[2],
    height: values[3],
  }
  if area.width <= 0 || area.height <= 0 {
    return None
  }
  Some(area)
}

///|
/// Top-left corner that centers a `width` × `height` window in `area`. A window
/// larger than the area sticks to the area's top-left corner instead of being
/// pushed off screen.
pub fn centered_position(
  area : WorkArea,
  width~ : Int32,
  height~ : Int32,
) -> (Int32, Int32) {
  let x = area.left + (area.width - width) / 2
  let y = area.top + (area.height - height) / 2
  let left_aligned = if x < area.left { area.left } else { x }
  let top_aligned = if y < area.top { area.top } else { y }
  (left_aligned, top_aligned)
}

///|
/// Center the launcher window on the monitor under the mouse, before it is
/// shown. Must be called on the thread that creates the window and before the
/// MoUI event loop starts. Failing to center is not fatal: the caller prints
/// the reason and the window keeps Win32's default position.
pub fn center_on_create(
  width~ : Int32,
  height~ : Int32,
) -> Result[Unit, String] {
  let text = @utf8.decode_lossy(
    moon_launcher_placement_cursor_work_area()[:],
    ignore_bom=false,
  )
  let area = match parse_work_area(text) {
    Some(area) => area
    None => return Err("无法读取鼠标所在显示器的工作区")
  }
  let (x, y) = centered_position(area, width~, height~)
  let status = moon_launcher_placement_center_on_create(x, y, width, height)
  if status == 0 {
    Ok(())
  } else {
    Err(
      describe_placement_failure(
        status,
        moon_launcher_placement_last_win32_error(),
      ),
    )
  }
}

///|
/// Turn the C status code and Win32 error into one readable sentence.
pub fn describe_placement_failure(
  status : Int32,
  win32_error : Int32,
) -> String {
  let reason = match status {
    1 => "当前平台不支持窗口居中"
    2 => "窗口居中已经安装过"
    3 => "无法安装窗口居中钩子"
    4 => "窗口尺寸无效"
    _ => "未知的窗口居中状态码 \{status}"
  }
  if win32_error == 0 {
    reason
  } else {
    "\{reason}（Win32 错误码 \{win32_error}）"
  }
}
