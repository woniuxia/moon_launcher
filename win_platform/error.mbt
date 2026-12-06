///|
/// Platform failure wording: the status codes the Win32 stubs return, turned
/// into one sentence each. Kept here, away from the stubs, so the wording can be
/// tested on every target instead of only on Windows.
///
/// Turn the placement status code and Win32 error into one readable sentence.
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

///|
/// Turn the hotkey install status code and Win32 error into one readable
/// sentence.
pub fn describe_install_failure(status : Int32, win32_error : Int32) -> String {
  let reason = match status {
    1 => "窗口标题无法编码"
    2 => "无法创建热键线程"
    3 => "无法注册热键窗口类"
    4 => "无法创建热键消息窗口"
    5 => "Alt+Space 已被其他程序占用"
    6 => "等待热键线程就绪超时"
    7 => "热键已经安装过"
    8 => "当前平台不支持全局热键"
    _ => "未知的热键状态码 \{status}"
  }
  if win32_error == 0 {
    reason
  } else {
    "\{reason}（Win32 错误码 \{win32_error}）"
  }
}

///|
/// `ShellExecuteW` 返回的 `SE_ERR_*` 和 Win32 错误码共用同一批数字，常见的翻成
/// 一句话，其余保留原始码。
pub fn describe_win32_error(code : Int32) -> String {
  match code {
    2 => "找不到目标文件"
    3 => "找不到目标路径"
    5 => "没有权限打开"
    8 => "内存不足"
    26 => "文件被其他程序占用"
    27 => "文件关联不完整"
    28 => "DDE 超时"
    29 => "DDE 失败"
    30 => "DDE 忙"
    31 => "没有关联的打开方式"
    32 => "找不到所需的 DLL"
    87 => "目标无效"
    1633 => "win_programs 未编译进当前 target"
    _ => "Win32 错误码 \{code}"
  }
}
