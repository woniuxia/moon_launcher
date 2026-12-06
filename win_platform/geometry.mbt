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
