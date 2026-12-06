///|
/// Window title shared by the MoUI window and the Alt+Space hotkey, which
/// locates the window by title when the key is pressed.
const LAUNCHER_TITLE : String = "Moon Launcher"

///|
/// Launcher window size. Shared by the runtime and the placement hook, which
/// recognizes the window MoUI is about to create by its size.
const LAUNCHER_WIDTH : Double = 720.0

///|
const LAUNCHER_HEIGHT : Double = 480.0

///|
/// Native Windows entry: same app program, Skia raster renderer, Win32 window,
/// plus the global Alt+Space hotkey that summons it.
///
/// The catalog is read once here, before the first frame: walking the Start
/// Menu and the `App Paths` keys takes tens of milliseconds, and a launcher that
/// shows its window with an empty list first is worse than one that is ready.
fn main {
  match @hotkey.install_hotkey(title=LAUNCHER_TITLE) {
    Ok(_) => ()
    Err(reason) => println("Alt+Space 热键不可用：\{reason}")
  }
  let scan = @programs.scan_catalog()
  let entries = @moon_launcher.parse_catalog(scan.text)
  let notice = match scan.error {
    Some(reason) => "读取本机程序失败：\{reason}"
    None => ""
  }
  println("已读取 \{entries.length()} 个程序与系统项")
  let clipboard = @platform_host.app_environment().services().clipboard()
  let write_clipboard = fn(text : String) -> Bool {
    let mut copied = false
    let _ = clipboard
      .write_text(text)
      .start(fn(result) {
        match result {
          @services.Success(_) => copied = true
          _ => ()
        }
      })
    copied
  }
  let open_target = fn(target : String) -> Result[Unit, String] {
    @programs.open_target(target)
  }
  let dismiss = fn() { ignore(@hotkey.hide_window()) }
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program(
      entries~,
      clipboard_write=write_clipboard,
      open_target~,
      dismiss~,
      status=notice,
    ),
    width=LAUNCHER_WIDTH,
    height=LAUNCHER_HEIGHT,
  )
  ignore(runtime.focus_key(@app.QUERY_FIELD_KEY))
  // MoUI creates the window without a position and shows it immediately, so the
  // only place a centered window can come from is the creation itself. The hook
  // belongs to this thread; `.run()` below is what creates the window.
  match
    @window_placement.center_on_create(
      width=LAUNCHER_WIDTH.to_int(),
      height=LAUNCHER_HEIGHT.to_int(),
    ) {
    Ok(_) => ()
    Err(reason) => println("窗口居中不可用：\{reason}")
  }
  @apphost.run_app(LAUNCHER_TITLE, runtime)
  .render_all(
    @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::Windows),
  )
  .backend(@platform_host.entry())
  .run()
}
