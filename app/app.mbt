///|
using @views {
  card,
  center,
  column,
  divider,
  row,
  scroll_view,
  selectable_list,
  selectable_list_item,
  spacer,
  text,
  text_field,
}

///|
/// The host focuses this key on startup so the caret is already in the query
/// field when the launcher window appears.
pub const QUERY_FIELD_KEY : String = "launcher-query"

///|
/// Launcher state: the catalog, the live query, the highlighted match and the
/// last opened row.
pub struct Model {
  entries : Array[@moon_launcher.LauncherEntry]
  query : String
  selected : Int32
  status : String
  /// Bumped on a row click so the row keys change; the focus trap then hands
  /// focus back to the query field. MoUI 0.10.7 has no app-level focus
  /// request.
  row_epoch : Int32
}

///|
pub(all) enum Msg {
  QueryChanged(String)
  Next
  Previous
  Confirm
  Clear
  Choose(Int32)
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
    query: "",
    selected: 0,
    status: "",
    row_epoch: 0,
  }
}

///|
/// Candidates for the current query. The view and `update` both derive them
/// from the root package's filter so selection never points at a stale row.
pub fn Model::matches(self : Model) -> Array[@moon_launcher.LauncherEntry] {
  @moon_launcher.filter_entries(self.entries, self.query)
}

///|
pub fn Model::selected_entry(self : Model) -> @moon_launcher.LauncherEntry? {
  let matches = self.matches()
  if self.selected < 0 || self.selected >= matches.length() {
    None
  } else {
    Some(matches[self.selected])
  }
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    QueryChanged(query) => reset_selection({ ..model, query, status: "", })
    Next => step_selection(model, 1)
    Previous => step_selection(model, -1)
    Confirm =>
      match model.selected_entry() {
        Some(entry) => { ..model, status: selected_label(entry), }
        None => model
      }
    Clear => reset_selection({ ..model, query: "", status: "", })
    Choose(index) => {
      let matches = model.matches()
      if index < 0 || index >= matches.length() {
        model
      } else {
        {
          ..model,
          selected: index,
          status: selected_label(matches[index]),
          row_epoch: model.row_epoch + 1,
        }
      }
    }
  }
}

///|
fn step_selection(model : Model, delta : Int32) -> Model {
  let count = model.matches().length()
  {
    ..model,
    selected: @moon_launcher.move_selection(count, model.selected, delta),
    status: "",
  }
}

///|
/// A new query or a cleared one starts over at the first candidate, so the
/// highlight never carries over to a row with a different meaning.
fn reset_selection(model : Model) -> Model {
  if model.matches().length() == 0 {
    { ..model, selected: -1, }
  } else {
    { ..model, selected: 0, }
  }
}

///|
fn selected_label(entry : @moon_launcher.LauncherEntry) -> String {
  "已选择 \{entry.name} · \{entry.command}"
}

///|
fn row_id(epoch : Int32, index : Int32) -> String {
  "\{epoch}-\{index}"
}

///|
fn count_label(count : Int32) -> String {
  if count == 0 {
    "无匹配"
  } else {
    "\{count} 个候选项"
  }
}

///|
/// Launcher-global keys. The query field is a normal text input, so it ignores
/// ArrowUp / ArrowDown; declaring them as program commands is what lets the
/// selection move while the caret stays in the field. Both arrows share the
/// `Activate` intent: no host path dispatches it as a shortcut (Ctrl+C maps to
/// `Interrupt`, so reusing that intent would hijack copy).
fn key_commands() -> Array[@moui.ProgramCommand[Msg]] {
  [
    @moui.ProgramCommand::new(
      command=@core.ActionCommand::new(
        intent=@core.CommandIntent::Activate,
        label="Next candidate",
        shortcut=Some(@core.KeyboardShortcut::new(key="ArrowDown")),
      ),
      message=Next,
    ),
    @moui.ProgramCommand::new(
      command=@core.ActionCommand::new(
        intent=@core.CommandIntent::Activate,
        label="Previous candidate",
        shortcut=Some(@core.KeyboardShortcut::new(key="ArrowUp")),
      ),
      message=Previous,
    ),
    @moui.ProgramCommand::new(
      command=@core.ActionCommand::new(
        intent=@core.CommandIntent::Cancel,
        label="Clear query",
        shortcut=Some(@core.KeyboardShortcut::new(key="Escape")),
      ),
      message=Clear,
    ),
  ]
}

///|
pub fn view(model : Model) -> @moui.View[Msg] {
  let matches = model.matches()
  let content_width = 512.0
  let list_height = 220.0
  let selected_id = if model.selected >= 0 && model.selected < matches.length() {
    row_id(model.row_epoch, model.selected)
  } else {
    ""
  }
  let items : Array[@views.SelectableListItem[Msg]] = []
  for index, entry in matches {
    items.push(
      selectable_list_item(
        id=row_id(model.row_epoch, index),
        title=entry.name,
        detail=entry.command,
        message=Choose(index),
      ),
    )
  }
  let results : @moui.View[Msg] = if matches.length() == 0 {
    center(
      text("没有匹配的候选项", role=@style.TextRole::Caption),
      width=content_width,
      height=list_height,
    )
  } else {
    scroll_view(
      selectable_list(
        items,
        selected=selected_id,
        width=content_width,
        row_height=44.0,
      ),
      width=content_width,
      height=list_height,
      shows_indicator=true,
    )
  }
  let footer : @moui.View[Msg] = if model.status == "" {
    text(
      "↑↓ 选择 · Enter 选中 · Esc 清空",
      role=@style.TextRole::Caption,
      width=content_width,
      height=20.0,
    )
  } else {
    text(
      model.status,
      role=@style.TextRole::Control,
      width=content_width,
      height=20.0,
      ellipsis=true,
    )
  }
  let content = column(
    [
      row(
        [
          text("Moon Launcher", role=@style.TextRole::Title),
          spacer(weight=1.0),
          text(count_label(matches.length()), role=@style.TextRole::Caption),
        ],
        spacing=8.0,
        align=@style.CrossAlign::Center,
      ).frame(width=content_width),
      text_field(
        model.query,
        on_input=fn(value) { QueryChanged(value) },
        on_submit=Some(Confirm),
        on_cancel=Clear,
        key=QUERY_FIELD_KEY,
        placeholder="搜索应用或命令",
        variant=@style.TextFieldVariant::Outline,
        width=content_width,
        height=44.0,
      ),
      divider(),
      results,
      footer,
    ],
    spacing=12.0,
  )
  center(card(content, width=560.0, height=420.0, padding=24.0).focus_trap())
}

///|
pub fn program() -> @moui.Program[Model, Msg] {
  @moui.Program::simple(init=Model::new(), update~, view~).with_commands(commands=_model => {
    key_commands()
  })
}
