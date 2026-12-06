// Windows bindings for the launcher catalog.
//
// The C stub (`programs.c`) does the Win32 work; this file keeps the platform
// knowledge that belongs in MoonBit: the fixed system entries, the error-code
// wording, and nothing about launcher concepts. Parsing, de-duplication and
// ranking live in the root package so they stay testable.

///|
/// `moon_launcher_programs_scan` 每次调用都重置的硬失败码，只在这轮扫描一行都没
/// 读到时才算数。
extern "C" fn moon_launcher_programs_scan() -> Bytes = "moon_launcher_programs_scan"

///|
extern "C" fn moon_launcher_programs_last_error() -> Int32 = "moon_launcher_programs_last_error"

///|
#borrow(target)
extern "C" fn moon_launcher_programs_open(target : Bytes) -> Int32 = "moon_launcher_programs_open"

///|
/// 一次目录读取的结果：打包好的 `显示名<TAB>目标` 文本，加上可能存在的失败原因。
/// 失败时系统项仍在 `text` 里，这样一台读不到开始菜单的机器上启动器依然能用。
pub(all) struct CatalogScan {
  text : String
  error : String?
}

///|
/// 固定系统项。这些目标都不需要命令行参数，所以 C 层那条
/// `ShellExecuteW(..., lpParameters = NULL)` 就够用；关机、重启、锁屏必须带参数，
/// 刻意不放进这张表。
pub fn system_rows() -> String {
  let rows : Array[(String, String)] = [
    ("设置", "ms-settings:"),
    ("控制面板", "control.exe"),
    ("任务管理器", "taskmgr.exe"),
    ("设备管理器", "devmgmt.msc"),
    ("磁盘管理", "diskmgmt.msc"),
    ("服务", "services.msc"),
    ("注册表编辑器", "regedit.exe"),
    ("系统信息", "msinfo32.exe"),
    ("系统属性", "sysdm.cpl"),
    ("程序和功能", "appwiz.cpl"),
    ("网络连接", "ncpa.cpl"),
    ("电源选项", "powercfg.cpl"),
    ("日期和时间", "timedate.cpl"),
    ("鼠标", "main.cpl"),
    ("终端", "wt.exe"),
    ("Windows PowerShell", "powershell.exe"),
    ("资源管理器", "explorer.exe"),
  ]
  let mut text = ""
  for row in rows {
    text = text + "\{row.0}\t\{row.1}\n"
  }
  text
}

///|
/// 读本机目录：开始菜单快捷方式 + `App Paths` 注册表项 + 固定系统项。
pub fn scan_catalog() -> CatalogScan {
  let bytes = moon_launcher_programs_scan()
  let error = moon_launcher_programs_last_error()
  let scanned = @utf8.decode_lossy(bytes[:], ignore_bom=false)
  let text = scanned + system_rows()
  if scanned.is_empty() && error != 0 {
    { text, error: Some(describe_win32_error(error)), }
  } else {
    { text, error: None, }
  }
}

///|
/// 把候选项目标交给系统 shell。失败时返回可以直接显示的原因。
pub fn open_target(target : String) -> Result[Unit, String] {
  let code = moon_launcher_programs_open(@utf8.encode(target, bom=false))
  if code == 0 {
    Ok(())
  } else {
    Err(describe_win32_error(code))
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
