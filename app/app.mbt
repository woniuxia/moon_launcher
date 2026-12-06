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
fn draft_detail(draft : @moon_launcher.CalculationDraft) -> String {
  if draft.expression.is_empty() {
    "= 1+2*3"
  } else {
    "= " + draft.expression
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
  let draft = model.draft()
  let rows = model.row_count()
  let content_width = 512.0
  let list_height = 220.0
  let selected_id = if model.selected >= 0 && model.selected < rows {
    row_id(model.row_epoch, model.selected)
  } else {
    ""
  }
  let items : Array[@views.SelectableListItem[Msg]] = []
  match draft {
    Some(draft) =>
      items.push(
        selectable_list_item(
          id=row_id(model.row_epoch, 0),
          title=draft_title(draft),
          detail=draft_detail(draft),
          message=Choose(0),
        ),
      )
    None =>
      for index, entry in matches {
        items.push(
          selectable_list_item(
            id=row_id(model.row_epoch, index),
            title=entry.name,
            detail=entry.target,
            message=Choose(index),
          ),
        )
      }
  }
  let results : @moui.View[Msg] = if rows == 0 {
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
  let hint = match draft {
    Some(_) => "Enter 复制结果 · Esc 清空"
    None => "↑↓ 选择 · Enter 打开 · Esc 清空"
  }
  let footer : @moui.View[Msg] = if model.status == "" {
    text(hint, role=@style.TextRole::Caption, width=content_width, height=20.0)
  } else {
    text(
      model.status,
      role=@style.TextRole::Control,
      width=content_width,
      height=20.0,
      ellipsis=true,
    )
  }
  let count = match draft {
    Some(_) => "计算草稿"
    None => count_label(matches.length())
  }
  let content = column(
    [
      row(
        [
          text("Moon Launcher", role=@style.TextRole::Title),
          spacer(weight=1.0),
          text(count, role=@style.TextRole::Caption),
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
        placeholder="搜索本机程序或系统项，或输入 = 计算",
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
