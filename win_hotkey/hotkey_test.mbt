///|
test "describe_install_failure 带出 Win32 错误码" {
  assert_eq(
    @win_hotkey.describe_install_failure(5, 1409),
    "Alt+Space 已被其他程序占用（Win32 错误码 1409）",
  )
}

///|
test "describe_install_failure 无 Win32 错误码时不追加后缀" {
  assert_eq(
    @win_hotkey.describe_install_failure(2, 0),
    "无法创建热键线程",
  )
}

///|
test "describe_install_failure 保留未知状态码" {
  assert_eq(
    @win_hotkey.describe_install_failure(99, 0),
    "未知的热键状态码 99",
  )
}
