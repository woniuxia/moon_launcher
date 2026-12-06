///|
test "describe_install_failure 带出 Win32 错误码" {
  assert_eq(
    @win_platform.describe_install_failure(5, 1409),
    "Alt+Space 已被其他程序占用（Win32 错误码 1409）",
  )
}

///|
test "describe_install_failure 无 Win32 错误码时不追加后缀" {
  assert_eq(
    @win_platform.describe_install_failure(2, 0),
    "无法创建热键线程",
  )
}

///|
test "describe_install_failure 保留未知状态码" {
  assert_eq(
    @win_platform.describe_install_failure(99, 0),
    "未知的热键状态码 99",
  )
}

///|
test "describe_win32_error explains the common shell failures" {
  assert_eq(@win_platform.describe_win32_error(2), "找不到目标文件")
  assert_eq(@win_platform.describe_win32_error(5), "没有权限打开")
  assert_eq(
    @win_platform.describe_win32_error(31),
    "没有关联的打开方式",
  )
  assert_eq(@win_platform.describe_win32_error(1234), "Win32 错误码 1234")
}
