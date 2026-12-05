///|
/// Native Windows entry: same app program, Skia raster renderer, Win32 window.
fn main {
  let runtime = @runtime.new_program_with_dimensions(
    program=@app.program(),
    width=720.0,
    height=480.0,
  )
  @apphost.run_app("Moon Launcher", runtime)
  .render_all(
    @render_skia.from_env(platform=@render_skia.NativeGpuPlatform::Windows),
  )
  .backend(@platform_host.entry())
  .run()
}
