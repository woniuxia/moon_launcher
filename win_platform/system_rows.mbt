///|
/// 固定系统项。这些目标都不需要命令行参数，所以 C 层那条
/// `ShellExecuteW(..., lpParameters = NULL)` 就够用；关机、重启、锁屏必须带参数，
/// 刻意不放进这张表。
///
/// The rows stay here, next to the packed `显示名<TAB>目标` format, because they
/// are platform data rather than Win32 calls: the catalog parser in the root
/// package consumes them on every target.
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
