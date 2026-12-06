///|
/// Alt+Space 全局热键（Windows）。
///
/// MoUI 0.10.7 没有全局热键 API，这里直接调 Win32 `RegisterHotKey`：独立线程
/// 上创建一个只收消息的隐藏窗口，按下 Alt+Space 时切换启动器窗口的显隐
/// （不在前台就显示并聚焦，已在前台就隐藏）。窗口本身仍归 MoUI 管理，本包只
/// 做显隐与置前。

///|
/// 与 `hotkey.c` 的 `MOON_LAUNCHER_HOTKEY_*` 状态码一一对应，改动时两边同步。
#borrow(title)
extern "C" fn moon_launcher_hotkey_install(title : Bytes) -> Int32 = "moon_launcher_hotkey_install"

///|
extern "C" fn moon_launcher_hotkey_last_win32_error() -> Int32 = "moon_launcher_hotkey_last_win32_error"

///|
extern "C" fn moon_launcher_hotkey_hide_window() -> Int32 = "moon_launcher_hotkey_hide_window"

///|
/// 安装 Alt+Space 全局热键，`title` 是启动器窗口标题（用于按键时定位窗口）。
///
/// 注册结果在这里就能确定：失败返回可以直接打印的原因，最常见的是热键已被
/// 别的程序占用。按键时的失败（窗口还没创建、前台锁拒绝置前）只写
/// `OutputDebugString`，因为热键线程上跑不了 MoonBit 代码。
pub fn install_hotkey(title~ : String) -> Result[Unit, String] {
  let status = moon_launcher_hotkey_install(@utf8.encode(title))
  if status == 0 {
    Ok(())
  } else {
    Err(
      describe_install_failure(status, moon_launcher_hotkey_last_win32_error()),
    )
  }
}

///|
/// 把安装状态码和 Win32 错误码翻成一句话。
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
/// 隐藏启动器窗口（打开候选项后收起）。`false` 表示还没定位到窗口，调用方应把
/// 窗口继续留在屏幕上。
pub fn hide_window() -> Bool {
  moon_launcher_hotkey_hide_window() != 0
}
