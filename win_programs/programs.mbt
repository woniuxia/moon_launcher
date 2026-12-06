// Windows bindings for the launcher catalog.
//
// The C stub (`programs.c`) does the Win32 work; this file keeps only what needs
// the stub: reading its packed answer and handing a target to the shell. The
// fixed system rows, the error-code wording, and the parsing, de-duplication and
// ranking of packed text live outside this package, so they stay testable on
// every target.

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
/// 读本机目录：开始菜单快捷方式 + `App Paths` 注册表项 + 固定系统项。
pub fn scan_catalog() -> CatalogScan {
  let bytes = moon_launcher_programs_scan()
  let error = moon_launcher_programs_last_error()
  let scanned = @utf8.decode_lossy(bytes[:], ignore_bom=false)
  let text = scanned + @win_platform.system_rows()
  if scanned.is_empty() && error != 0 {
    let failure = @win_platform.Catalog(error)
    { text, error: Some(failure.describe()), }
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
    let failure = @win_platform.Catalog(code)
    Err(failure.describe())
  }
}
