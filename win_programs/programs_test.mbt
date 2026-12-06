// Machine-independent checks for the Windows catalog bindings. Reading the real
// Start Menu is not tested here: the rows depend on what is installed, so a test
// would be flaky. The packed format and the error wording are stable, and the
// root package tests cover the parsing of any packed text.

///|
test "system_rows packs every row as a name and a target" {
  let rows = @win_programs.system_rows().split("\n").to_array()
  let mut count = 0
  for row in rows {
    if row.is_empty() {
      continue
    }
    match row.split_once("\t") {
      None => fail("system row without a target: \{row}")
      Some(fields) => {
        assert_true(!fields.0.is_empty())
        assert_true(!fields.1.is_empty())
      }
    }
    count = count + 1
  }
  assert_true(count >= 10)
}

///|
test "describe_win32_error explains the common shell failures" {
  assert_eq(@win_programs.describe_win32_error(2), "找不到目标文件")
  assert_eq(@win_programs.describe_win32_error(5), "没有权限打开")
  assert_eq(
    @win_programs.describe_win32_error(31),
    "没有关联的打开方式",
  )
  assert_eq(@win_programs.describe_win32_error(1234), "Win32 错误码 1234")
}
