// Geometry checks for window placement. Placing the real window needs a screen
// and the CBT hook, so it stays manual; the arithmetic and the parsing of the C
// answer are pure and covered here.

///|
test "parse_work_area 读回四段工作区" {
  let area = @win_placement.parse_work_area("0\t0\t1920\t1040").unwrap()
  assert_eq(area.left, 0)
  assert_eq(area.top, 0)
  assert_eq(area.width, 1920)
  assert_eq(area.height, 1040)
}

///|
test "parse_work_area 保留副屏的负坐标" {
  let area = @win_placement.parse_work_area("-1920\t-100\t1920\t1040").unwrap()
  assert_eq(area.left, -1920)
  assert_eq(area.top, -100)
  assert_eq(area.width, 1920)
  assert_eq(area.height, 1040)
}

///|
test "parse_work_area 拒绝格式不对的文本" {
  assert_true(@win_placement.parse_work_area("") is None)
  assert_true(@win_placement.parse_work_area("0\t0\t1920") is None)
  assert_true(@win_placement.parse_work_area("0\t0\t1920\t1040\t7") is None)
  assert_true(@win_placement.parse_work_area("0\tx\t1920\t1040") is None)
}

///|
test "parse_work_area 拒绝空工作区" {
  assert_true(@win_placement.parse_work_area("0\t0\t0\t1040") is None)
  assert_true(@win_placement.parse_work_area("0\t0\t1920\t-1") is None)
}

///|
test "centered_position 居中 720x480 的窗口" {
  let area = @win_placement.WorkArea::{
    left: 0,
    top: 0,
    width: 1920,
    height: 1040,
  }
  assert_eq(
    @win_placement.centered_position(area, width=720, height=480),
    (600, 280),
  )
}

///|
test "centered_position 从工作区原点算起" {
  let area = @win_placement.WorkArea::{
    left: 80,
    top: 40,
    width: 1600,
    height: 900,
  }
  assert_eq(
    @win_placement.centered_position(area, width=720, height=480),
    (520, 250),
  )
}

///|
test "centered_position 在副屏上保留负坐标" {
  let area = @win_placement.WorkArea::{
    left: -1920,
    top: -100,
    width: 1920,
    height: 1040,
  }
  assert_eq(
    @win_placement.centered_position(area, width=720, height=480),
    (-1320, 180),
  )
}

///|
test "centered_position 窗口比工作区大时贴住左上角" {
  let area = @win_placement.WorkArea::{
    left: 10,
    top: 20,
    width: 640,
    height: 400,
  }
  assert_eq(
    @win_placement.centered_position(area, width=720, height=480),
    (10, 20),
  )
}

///|
test "describe_placement_failure 带出 Win32 错误码" {
  assert_eq(
    @win_placement.describe_placement_failure(3, 5),
    "无法安装窗口居中钩子（Win32 错误码 5）",
  )
}

///|
test "describe_placement_failure 无 Win32 错误码时不追加后缀" {
  assert_eq(
    @win_placement.describe_placement_failure(4, 0),
    "窗口尺寸无效",
  )
}

///|
test "describe_placement_failure 保留未知状态码" {
  assert_eq(
    @win_placement.describe_placement_failure(99, 0),
    "未知的窗口居中状态码 99",
  )
}
