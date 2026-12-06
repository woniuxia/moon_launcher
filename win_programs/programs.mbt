// Windows bindings for the launcher catalog.
//
// The C stub (`programs.c`) does the Win32 work; this file keeps only what needs
// the stub: reading its packed answer, handing a target to the shell, and the two
// questions a path draft asks about the local filesystem. The fixed system rows,
// the error-code wording, and the parsing, de-duplication and ranking of packed
// text live outside this package, so they stay testable on every target.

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
/// `USERPROFILE`，UTF-8 字节数；系统没给这个变量时是空字节串。
extern "C" fn moon_launcher_programs_home_directory() -> Bytes = "moon_launcher_programs_home_directory"

///|
/// 非 0 表示这个路径在本机存在。
#borrow(path)
extern "C" fn moon_launcher_programs_path_exists(path : Bytes) -> Int32 = "moon_launcher_programs_path_exists"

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

///|
/// 家目录：路径草稿把 `~` 展开到这里。系统没给 `USERPROFILE` 时返回空串，展开那一
/// 步会保留 `~` 原样，草稿行随之给出原因，而不是猜一个目录。
pub fn home_directory() -> String {
  let bytes = moon_launcher_programs_home_directory()
  @utf8.decode_lossy(bytes[:], ignore_bom=false)
}

///|
/// 本机路径是否存在。这里只回答“能不能拿到属性”：没权限、父目录不存在、名字非法
/// 一律算不存在，草稿行按“找不到目标路径”给出原因并且不发起打开。
pub fn path_exists(path : String) -> Bool {
  moon_launcher_programs_path_exists(@utf8.encode(path, bom=false)) != 0
}
