///|
/// A failure from one of the Win32 stubs. Each stub owns its own status-code
/// space, so the variant says whose code `code` is, and the Win32 error the stub
/// reported stays next to it instead of being flattened into a sentence early.
pub(all) enum PlatformError {
  /// `ShellExecuteW`'s return value, or `GetLastError()`, from the catalog stub.
  Catalog(Int32)
  /// Hotkey stub status code, plus the Win32 error behind it (0 when none).
  Hotkey(Int32, Int32)
  /// Placement stub status code, plus the Win32 error behind it (0 when none).
  Placement(Int32, Int32)
  /// State-file stub status code, plus the Win32 error behind it (0 when none).
  State(Int32, Int32)
}

///|
/// The one sentence the status line can show. Adding a code means adding one arm
/// to the table of the stub that returns it, in this file.
pub fn PlatformError::describe(self : PlatformError) -> String {
  match self {
    Catalog(code) => describe_catalog(code)
    Hotkey(status, win32_error) =>
      with_win32_error(describe_hotkey(status), win32_error)
    Placement(status, win32_error) =>
      with_win32_error(describe_placement(status), win32_error)
    State(status, win32_error) =>
      with_win32_error(describe_state(status), win32_error)
  }
}

///|
/// Append the Win32 error code when the stub reported one, so a sentence never
/// hides the number a bug report needs.
fn with_win32_error(reason : String, win32_error : Int32) -> String {
  if win32_error == 0 {
    reason
  } else {
    "\{reason}（Win32 错误码 \{win32_error}）"
  }
}

///|
/// `ShellExecuteW` 返回的 `SE_ERR_*` 和 Win32 错误码共用同一批数字，常见的翻成
/// 一句话，其余保留原始码。
fn describe_catalog(code : Int32) -> String {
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
    // Written by the catalog stub's non-Windows branch (programs.c).
    1633 => "当前平台不支持本机程序"
    _ => "Win32 错误码 \{code}"
  }
}

///|
fn describe_hotkey(status : Int32) -> String {
  match status {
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
}

///|
fn describe_placement(status : Int32) -> String {
  match status {
    1 => "当前平台不支持窗口居中"
    2 => "窗口居中已经安装过"
    3 => "无法安装窗口居中钩子"
    4 => "窗口尺寸无效"
    _ => "未知的窗口居中状态码 \{status}"
  }
}

///|
fn describe_state(status : Int32) -> String {
  match status {
    // Written by the state stub: no AppData folder to write under, a failed
    // read or write, and the non-Windows branch's "no state file here".
    1 => "找不到 AppData 目录"
    2 => "状态文件读写失败"
    1633 => "当前平台不支持状态文件"
    _ => "未知的状态文件状态码 \{status}"
  }
}
