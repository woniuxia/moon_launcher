///|
/// Web host entry: assemble the demo program and hand it to the browser backend.
#export_name("_start")
pub fn start() -> Unit {
  let window = @app.LauncherWindow::new()
  let clipboard = @web.app_environment().services().clipboard()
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
  // The browser answers a clipboard read later, through the same callback: the
  // program dispatches the result as a message instead of waiting for it.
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
  // No path capability on purpose: the browser has no filesystem to ask about a
  // local path, so the path command is not registered here and every query keeps
  // filtering the catalog, exactly as before.
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program(
      window~,
      clipboard_write=write_clipboard,
      clipboard_read=read_clipboard,
      status="浏览器版本没有本机程序列表",
    ),
    width=window.width,
    height=window.height,
  )
  ignore(runtime.focus_key(@app.QUERY_FIELD_KEY))
  @apphost.run_app(window.title, runtime)
  .render_all(@webgpu_adapter.from_env())
  .backend(@web.entry())
  .run()
}

///|
/// The wasm linker only exports `#export_name` definitions owned by this
/// foreign_library package, so every host entry the browser runtime calls is
/// forwarded here.
#export_name("web_dispatch_event")
pub fn web_dispatch_event(
  kind : Int32,
  raw_id : Int32,
  arg0 : Int32,
  arg1 : Int32,
  argd : Double,
  text_id : Int32,
) -> Unit {
  @web.web_dispatch_event(kind, raw_id, arg0, arg1, argd, text_id)
}

///|
#export_name("web_dispatch_pointer_input")
pub fn web_dispatch_pointer_input(
  raw_id : Int32,
  kind : Int32,
  x_px : Double,
  y_px : Double,
  delta_x_px : Double,
  delta_y_px : Double,
  button : Int32,
  modifiers : Int32,
  pointer_id : Int32,
  pressure : Double,
) -> Int32 {
  @web.web_dispatch_pointer_input(
    raw_id, kind, x_px, y_px, delta_x_px, delta_y_px, button, modifiers, pointer_id,
    pressure,
  )
}

///|
#export_name("web_dispatch_route")
pub fn web_dispatch_route(source_code : Int32, text_id : Int32) -> Unit {
  @web.web_dispatch_route(source_code, text_id)
}

///|
#export_name("web_dispatch_semantics_action")
pub fn web_dispatch_semantics_action(
  raw_id : Int32,
  node_id_text_id : Int32,
  generation_text_id : Int32,
  action_code : Int32,
  value_id : Int32,
  direction_code : Int32,
) -> Unit {
  @web.web_dispatch_semantics_action(
    raw_id, node_id_text_id, generation_text_id, action_code, value_id, direction_code,
  )
}

///|
#export_name("web_complete_async_clipboard_read")
pub fn web_complete_async_clipboard_read(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
) -> Unit {
  @web.web_complete_async_clipboard_read(request_id, ok, text_id)
}

///|
#export_name("web_complete_async_clipboard_read_image")
pub fn web_complete_async_clipboard_read_image(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
) -> Unit {
  @web.web_complete_async_clipboard_read_image(request_id, ok, text_id)
}

///|
#export_name("web_complete_async_file_dialog")
pub fn web_complete_async_file_dialog(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
) -> Unit {
  @web.web_complete_async_file_dialog(request_id, ok, text_id)
}

///|
#export_name("web_complete_async_file_open_text")
pub fn web_complete_async_file_open_text(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
  name_id : Int32,
) -> Unit {
  @web.web_complete_async_file_open_text(request_id, ok, text_id, name_id)
}

///|
#export_name("web_complete_async_text_file_read")
pub fn web_complete_async_text_file_read(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
) -> Unit {
  @web.web_complete_async_text_file_read(request_id, ok, text_id)
}

///|
#export_name("web_complete_async_text_file_write")
pub fn web_complete_async_text_file_write(
  request_id : Int32,
  ok : Bool,
  text_id : Int32,
) -> Unit {
  @web.web_complete_async_text_file_write(request_id, ok, text_id)
}
