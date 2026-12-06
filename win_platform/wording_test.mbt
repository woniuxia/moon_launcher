// Every status code the three Win32 stubs can report, and what the status line
// says for it. The stubs themselves only run on Windows; the wording runs
// everywhere, which is the point of keeping it in this package.

///|
test "Hotkey 带出 Win32 错误码" {
  let error = @win_platform.Hotkey(5, 1409)
  assert_eq(
    error.describe(),
    "Alt+Space 已被其他程序占用（Win32 错误码 1409）",
  )
}

///|
test "Hotkey 无 Win32 错误码时不追加后缀" {
  let error = @win_platform.Hotkey(2, 0)
  assert_eq(error.describe(), "无法创建热键线程")
}

///|
test "未知的热键状态码保留原始数字" {
  let error = @win_platform.Hotkey(99, 0)
  assert_eq(error.describe(), "未知的热键状态码 99")
}

///|
test "Placement 带出 Win32 错误码" {
  let error = @win_platform.Placement(3, 5)
  assert_eq(
    error.describe(),
    "无法安装窗口居中钩子（Win32 错误码 5）",
  )
}

///|
test "Placement 无 Win32 错误码时不追加后缀" {
  let error = @win_platform.Placement(4, 0)
  assert_eq(error.describe(), "窗口尺寸无效")
}

///|
test "未知的窗口居中状态码保留原始数字" {
  let error = @win_platform.Placement(99, 0)
  assert_eq(error.describe(), "未知的窗口居中状态码 99")
}

///|
test "Catalog 把常见的 shell 错误翻成一句话" {
  let missing = @win_platform.Catalog(2)
  assert_eq(missing.describe(), "找不到目标文件")
  let denied = @win_platform.Catalog(5)
  assert_eq(denied.describe(), "没有权限打开")
  let no_association = @win_platform.Catalog(31)
  assert_eq(no_association.describe(), "没有关联的打开方式")
}

///|
test "Catalog 保留不认识的 Win32 错误码" {
  let unknown = @win_platform.Catalog(1234)
  assert_eq(unknown.describe(), "Win32 错误码 1234")
}

///|
test "Catalog 解释没有本机程序 stub 的平台" {
  let unsupported = @win_platform.Catalog(1633)
  assert_eq(unsupported.describe(), "当前平台不支持本机程序")
}
