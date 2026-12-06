///|
using @views {button, center, column, scroll_view, text, text_field}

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
  /// Injected by the host entry: writes the calculation result to the system
  /// clipboard and reports whether the platform accepted it.
  clipboard_write : (String) -> Bool
  /// Injected by the host entry: hands a candidate's target to the system
  /// shell. `Err` carries the reason to show in the status line.
  open_target : (String) -> Result[Unit, String]
  /// Injected by the host entry: hides the launcher window after a successful
  /// open. MoUI 0.10.7 has no window visibility API.
  dismiss : () -> Unit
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
pub fn Model::new(
  entries~ : Array[@moon_launcher.LauncherEntry] = [],
  clipboard_write~ : (String) -> Bool = fn(_text) { false },
  open_target~ : (String) -> Result[Unit, String] = fn(_target) {
    Err("当前平台不支持打开本机程序")
  },
  dismiss~ : () -> Unit = fn() { () },
  status~ : String = "",
) -> Model {
  {
    entries,
    query: "",
    selected: 0,
    status,
    row_epoch: 0,
    clipboard_write,
    open_target,
    dismiss,
  }
}

///|
/// Candidates for the current query. The view and `update` both derive them
/// from the root package's filter so selection never points at a stale row.
pub fn Model::matches(self : Model) -> Array[@moon_launcher.LauncherEntry] {
  match self.draft() {
    Some(_) => []
    None => @moon_launcher.filter_entries(self.entries, self.query)
  }
}

///|
/// The calculation row for the current query, when the query starts with `=`.
pub fn Model::draft(self : Model) -> @moon_launcher.CalculationDraft? {
  @moon_launcher.calculation_draft(self.query)
}

///|
/// Rows the selection can point at: the calculation draft counts as one row.
fn Model::row_count(self : Model) -> Int32 {
  match self.draft() {
    Some(_) => 1
    None => self.matches().length()
  }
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
      match model.draft() {
        Some(draft) => confirm_draft(model, draft)
        None =>
          match model.selected_entry() {
            Some(entry) => open_entry(model, entry)
            None => model
          }
      }
    Clear => reset_selection({ ..model, query: "", status: "", })
    Choose(index) =>
      match model.draft() {
        Some(draft) =>
          if index == 0 {
            { ..confirm_draft(model, draft), row_epoch: model.row_epoch + 1, }
          } else {
            model
          }
        None => {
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
}

///|
/// Hand the row's target to the shell. A successful open also asks the host to
/// hide the launcher; a failed one keeps the window up so the reason is
/// readable.
fn open_entry(model : Model, entry : @moon_launcher.LauncherEntry) -> Model {
  match (model.open_target)(entry.target) {
    Ok(_) => {
      (model.dismiss)()
      { ..model, status: "已打开 \{entry.name}", }
    }
    Err(reason) => { ..model, status: "打开失败：\{reason}", }
  }
}

///|
/// Enter or click on the calculation row copies a valid result. An unfinished
/// or invalid expression stays on screen and does nothing.
fn confirm_draft(
  model : Model,
  draft : @moon_launcher.CalculationDraft,
) -> Model {
  match draft.outcome {
    @moon_launcher.Value(value) => {
      let result = @moon_launcher.format_calculation(value)
      if (model.clipboard_write)(result) {
        { ..model, status: "已复制 \{result}", }
      } else {
        { ..model, status: "复制失败 · 结果 \{result}", }
      }
    }
    _ => model
  }
}

///|
fn draft_title(draft : @moon_launcher.CalculationDraft) -> String {
  match draft.outcome {
    @moon_launcher.Waiting => "输入算式"
    @moon_launcher.Value(value) => @moon_launcher.format_calculation(value)
    @moon_launcher.Failed(error) => calculation_error_label(error)
  }
}

///|
fn calculation_error_label(error : @moon_launcher.CalculationError) -> String {
  match error {
    @moon_launcher.IncompleteExpression => "算式不完整"
    @moon_launcher.UnexpectedToken => "无法解析算式"
    @moon_launcher.DivisionByZero => "除数不能为 0"
    @moon_launcher.NonFiniteResult => "结果超出范围"
  }
}

///|
fn step_selection(model : Model, delta : Int32) -> Model {
  let count = model.row_count()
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
  if model.row_count() == 0 {
    { ..model, selected: -1, }
  } else {
    { ..model, selected: 0, }
  }
}

///|
fn selected_label(entry : @moon_launcher.LauncherEntry) -> String {
  "已选择 \{entry.name} · \{entry.target}"
}

///|
/// One candidate row: a single left-aligned line the whole row can click. The
/// highlighted row takes the tonal fill so the keyboard selection stays
/// visible; every other row stays flat until it is hovered.
fn candidate_row(
  label : String,
  index~ : Int32,
  selected~ : Bool,
  epoch~ : Int32,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  let variant = if selected {
    @style.ButtonVariant::Tonal
  } else {
    @style.ButtonVariant::Ghost
  }
  button(
    label,
    on_click=Choose(index),
    variant~,
    width~,
    height~,
    label_align=@core.TextAlign::TextStart,
    ellipsis=true,
  )
  // The key carries the epoch so a click rebuilds the rows and the focus trap
  // hands focus back to the query field (MoUI 0.10.7 has no focus request).
  .key("row-\{epoch}-\{index}")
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
/// Launcher layout: one query field and the candidate list, nothing else. The
/// window title already names the program, so no heading, candidate count or
/// key legend takes a row away from the candidates; the status line appears
/// only when there is something to report.
pub fn view(model : Model) -> @moui.View[Msg] {
  let matches = model.matches()
  let draft = model.draft()
  let rows = model.row_count()
  let content_width = 680.0
  let input_height = 48.0
  let row_height = 36.0
  let row_gap = 2.0
  let gap = 8.0
  // The window opens at 720×480; the field and the list share that height so a
  // status line never pushes the list out of the window.
  let status_height = if model.status == "" { 0.0 } else { 20.0 + gap }
  let list_height = 440.0 - input_height - gap - status_height
  let items : Array[@moui.View[Msg]] = []
  match draft {
    Some(draft) =>
      items.push(
        candidate_row(
          draft_title(draft),
          index=0,
          selected=model.selected == 0,
          epoch=model.row_epoch,
          width=content_width,
          height=row_height,
        ),
      )
    None =>
      for index, entry in matches {
        items.push(
          candidate_row(
            entry.name,
            index~,
            selected=model.selected == index,
            epoch=model.row_epoch,
            width=content_width,
            height=row_height,
          ),
        )
      }
  }
  let list : @moui.View[Msg] = if rows == 0 {
    let empty = if model.entries.is_empty() {
      "没有读到本机的程序或系统项"
    } else {
      "没有匹配的候选项"
    }
    center(
      text(empty, role=@style.TextRole::Caption),
      width=content_width,
      height=list_height,
    )
  } else {
    scroll_view(
      column(items, spacing=row_gap),
      width=content_width,
      height=list_height,
      shows_indicator=true,
    )
  }
  let children : Array[@moui.View[Msg]] = [
    text_field(
      model.query,
      on_input=fn(value) { QueryChanged(value) },
      on_submit=Some(Confirm),
      on_cancel=Clear,
      key=QUERY_FIELD_KEY,
      placeholder="搜索本机程序或系统项，或输入 = 计算",
      variant=@style.TextFieldVariant::Outline,
      width=content_width,
      height=input_height,
    ),
    list,
  ]
  if model.status != "" {
    children.push(
      text(
        model.status,
        role=@style.TextRole::Caption,
        width=content_width,
        height=20.0,
        ellipsis=true,
      ),
    )
  }
  center(column(children, spacing=gap).focus_trap())
}

///|
pub fn program(
  entries~ : Array[@moon_launcher.LauncherEntry] = [],
  clipboard_write~ : (String) -> Bool = fn(_text) { false },
  open_target~ : (String) -> Result[Unit, String] = fn(_target) {
    Err("当前平台不支持打开本机程序")
  },
  dismiss~ : () -> Unit = fn() { () },
  status~ : String = "",
) -> @moui.Program[Model, Msg] {
  @moui.Program::simple(
    init=Model::new(entries~, clipboard_write~, open_target~, dismiss~, status~),
    update~,
    view~,
  ).with_commands(commands=_model => key_commands())
}
