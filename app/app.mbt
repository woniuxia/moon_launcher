///|
using @views {button, card, center, column, row, text}

///|
/// Demo launcher state: the entries to show plus the highlighted row.
pub struct Model {
  entries : Array[@moon_launcher.LauncherEntry]
  selected : Int32
}

///|
pub(all) enum Msg {
  Next
  Previous
}

///|
pub fn Model::new() -> Model {
  {
    entries: [
      @moon_launcher.LauncherEntry::new(name="Calculator", command="calc.exe"),
      @moon_launcher.LauncherEntry::new(
        name="File Manager",
        command="explorer.exe",
      ),
      @moon_launcher.LauncherEntry::new(name="Terminal", command="wt.exe"),
      @moon_launcher.LauncherEntry::new(
        name="Text Editor",
        command="notepad.exe",
      ),
    ],
    selected: 0,
  }
}

///|
/// Selection movement stays in the root package so the terminal demo and this
/// window share one implementation.
pub fn update(model : Model, msg : Msg) -> Model {
  let delta = match msg {
    Next => 1
    Previous => -1
  }
  {
    entries: model.entries,
    selected: @moon_launcher.move_selection(
      model.entries.length(),
      model.selected,
      delta,
    ),
  }
}

///|
pub fn view(model : Model) -> @moui.View[Msg] {
  let rows : Array[@moui.View[Msg]] = []
  for index, entry in model.entries {
    let marker = if index == model.selected { ">" } else { " " }
    rows.push(text("\{marker} \{entry.name}    \{entry.command}"))
  }
  center(
    card(
      column(
        [
          text("Moon Launcher").title(),
          column(rows, spacing=4.0),
          row([
            button("Previous", on_click=Previous),
            button("Next", on_click=Next),
          ]),
        ],
        spacing=12.0,
      ),
    ),
  )
}

///|
pub fn program() -> @moui.Program[Model, Msg] {
  @moui.Program::simple(init=Model::new(), update~, view~)
}
