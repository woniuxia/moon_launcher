///|
/// Native Windows entry: same app program, Skia raster renderer, Win32 window,
/// plus the global Alt+Space hotkey that summons it.
///
/// The catalog is read once here, before the first frame: walking the Start
/// Menu and the `App Paths` keys takes tens of milliseconds, and a launcher that
/// shows its window with an empty list first is worse than one that is ready.
fn main {
  let window = @app.LauncherWindow::new()
  match @hotkey.install_hotkey(title=window.title) {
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
  // Reading is asked for once per request and answers through the callback:
  // Win32 has the text already, the browser has to wait for the user's
  // permission-free async read to come back.
  let read_clipboard = fn(deliver : (String?) -> Unit) {
    let _ = clipboard
      .read_text()
      .start(fn(result) {
        match result {
          @services.Success(text) => deliver(Some(text))
          _ => deliver(None)
        }
      })
  }
  let open_target = fn(target : String) -> Result[Unit, String] {
    @programs.open_target(target)
  }
  // The path draft asks the host two questions - where `~` points and whether a
  // local path exists - and both answers come from the catalog stub's Win32
  // side. Injecting them is what registers the path command at all.
  let path_access = @app.PathAccess::new(home=@programs.home_directory(), exists=fn(
    path,
  ) {
    @programs.path_exists(path)
  })
  let dismiss = fn() { ignore(@hotkey.hide_window()) }
  // The file search asks two questions - where a search starts and what one
  // directory holds - and both answers come from the same Win32 stub. Injecting
  // them is what registers the `f ` command; a host without them keeps filtering
  // the catalog for that prefix.
  let file_access = @app.FileAccess::new(roots=@programs.search_roots(), list_dir=fn(
    path,
  ) {
    @programs.list_directory(path)
  })
  // The state file and the clock are injected together: without them the
  // launcher keeps no aliases and no usage records, and an empty query lists the
  // whole catalog in name order. The backup of a replaced file and the shape of
  // the text are `win_programs`' and the root package's business.
  let state_access = @app.StateAccess::new(
    load=fn() { @programs.read_state() },
    save=fn(text) { @programs.write_state(text) },
    now=Some(fn() { @programs.now_millis() }),
  )
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program(
      entries~,
      window~,
      clipboard_write=write_clipboard,
      clipboard_read=read_clipboard,
      open_target~,
      dismiss~,
      status=notice,
      path_access=Some(path_access),
      file_access=Some(file_access),
      state_access=Some(state_access),
    ),
    width=window.width,
    height=window.height,
  )
  ignore(runtime.focus_key(@app.QUERY_FIELD_KEY))
  // MoUI creates the window without a position and shows it immediately, so the
  // only place a centered window can come from is the creation itself. The hook
  // belongs to this thread; `.run()` below is what creates the window.
  match
    @window_placement.center_on_create(
      width=window.width.to_int(),
      height=window.height.to_int(),
    ) {
    Ok(_) => ()
    Err(reason) => println("窗口居中不可用：\{reason}")
  }
  @apphost.run_app(window.title, runtime)
  .render_all(
    @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::Windows),
  )
  .backend(@platform_host.entry())
  .run()
}
