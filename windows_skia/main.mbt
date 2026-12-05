///|
/// Window title shared by the MoUI window and the Alt+Space hotkey, which
/// locates the window by title when the key is pressed.
const LAUNCHER_TITLE : String = "Moon Launcher"

///|
/// Native Windows entry: same app program, Skia raster renderer, Win32 window,
/// plus the global Alt+Space hotkey that summons it.
fn main {
  match @hotkey.install_hotkey(title=LAUNCHER_TITLE) {
    Ok(_) => ()
    Err(reason) => println("Alt+Space 热键不可用：\{reason}")
  }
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
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program(clipboard_write=write_clipboard),
    width=720.0,
    height=480.0,
  )
  ignore(runtime.focus_key(@app.QUERY_FIELD_KEY))
  @apphost.run_app(LAUNCHER_TITLE, runtime)
  .render_all(
    @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::Windows),
  )
  .backend(@platform_host.entry())
  .run()
}
