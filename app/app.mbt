///|
using @views {button, center, column, scroll_view, text, text_field}

///|
/// The host focuses this key on startup so the caret is already in the query
/// field when the launcher window appears.
pub const QUERY_FIELD_KEY : String = "launcher-query"

///|
/// What the query puts on screen. One value carries the mode, the rows and the
/// highlight, so a highlight can never point at a row that is not there.
pub(all) enum Screen {
  /// No catalog at all: this machine read no programs and no system rows.
  EmptyCatalog
  /// The catalog exists but the query matches none of it.
  NoMatches
  /// Calculation mode: exactly one row, the draft, always selected.
  Draft(@moon_launcher.CalculationDraft)
  /// Candidate rows, best first, with the highlight already inside the range.
  Candidates(Array[@moon_launcher.LauncherEntry], Int32)
}

///|
/// How many rows the selection can point at.
fn Screen::row_count(self : Screen) -> Int32 {
  match self {
    EmptyCatalog | NoMatches => 0
    Draft(_) => 1
    Candidates(rows, _) => rows.length()
  }
}

///|
/// Rows for a query, with the highlight clamped into them: the one place that
/// turns the catalog and the query into what the launcher shows. A new query
/// starts over at the first row, so the highlight never carries over to a row
/// with a different meaning.
fn resolve_screen(
  entries : Array[@moon_launcher.LauncherEntry],
  query : String,
  desired : Int32,
) -> Screen {
  match @moon_launcher.calculation_draft(query) {
    Some(draft) => Draft(draft)
    None => {
      let candidates = @moon_launcher.filter_entries(entries, query)
      if candidates.is_empty() {
        if entries.is_empty() {
          EmptyCatalog
        } else {
          NoMatches
        }
      } else if desired < 0 {
        Candidates(candidates, 0)
      } else if desired >= candidates.length() {
        Candidates(candidates, candidates.length() - 1)
      } else {
        Candidates(candidates, desired)
      }
    }
  }
}

///|
/// Launcher state: the catalog, the live query, the screen the query produces,
/// and the last opened row.
pub struct Model {
  entries : Array[@moon_launcher.LauncherEntry]
  query : String
  screen : Screen
  status : String
  /// The window the layout is drawn into. The host sizes the runtime and the
  /// placement hook from the same value, so the app never assumes a viewport
  /// it was not told about.
  window : LauncherWindow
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
  window~ : LauncherWindow = LauncherWindow::new(),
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
    screen: resolve_screen(entries, "", 0),
    status,
    window,
    row_epoch: 0,
    clipboard_write,
    open_target,
    dismiss,
  }
}

///|
/// Re-resolve the screen for this model's current query, moving the highlight
/// to `desired` when the rows allow it.
fn Model::with_screen(self : Model, desired : Int32) -> Model {
  let screen = resolve_screen(self.entries, self.query, desired)
  { ..self, screen, }
}

///|
/// The entry under the highlight. The screen keeps the highlight in range, so
/// this only has to read it.
fn selected_entry(model : Model) -> @moon_launcher.LauncherEntry? {
  match model.screen {
    Candidates(rows, selected) =>
      if selected >= 0 && selected < rows.length() {
        Some(rows[selected])
      } else {
        None
      }
    _ => None
  }
}

///|
pub fn update(model : Model, msg : Msg) -> Model {
  match msg {
    QueryChanged(query) => {
      let next = { ..model, query, status: "", }
      next.with_screen(0)
    }
    Next => step_selection(model, 1)
    Previous => step_selection(model, -1)
    Confirm =>
      match model.screen {
        Draft(draft) => confirm_draft(model, draft)
        _ =>
          match selected_entry(model) {
            Some(entry) => open_entry(model, entry)
            None => model
          }
      }
    Clear => {
      let next = { ..model, query: "", status: "", }
      next.with_screen(0)
    }
    Choose(index) =>
      match model.screen {
        Draft(draft) =>
          if index == 0 {
            { ..confirm_draft(model, draft), row_epoch: model.row_epoch + 1, }
          } else {
            model
          }
        Candidates(rows, _) =>
          if index < 0 || index >= rows.length() {
            model
          } else {
            {
              ..model,
              screen: Candidates(rows, index),
              status: selected_label(rows[index]),
              row_epoch: model.row_epoch + 1,
            }
          }
        _ => model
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
  match model.screen {
    Candidates(rows, selected) => {
      let next = @moon_launcher.move_selection(rows.length(), selected, delta)
      { ..model, screen: Candidates(rows, next), status: "", }
    }
    _ => { ..model, status: "", }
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
  let screen = model.screen
  let rows = screen.row_count()
  let content_width = model.window.content_width()
  let list_height = model.window.list_height(status=model.status != "")
  let items : Array[@moui.View[Msg]] = []
  match screen {
    Draft(draft) =>
      items.push(
        candidate_row(
          draft_title(draft),
          index=0,
          selected=true,
          epoch=model.row_epoch,
          width=content_width,
          height=ROW_HEIGHT,
        ),
      )
    Candidates(candidates, selected) =>
      for index, entry in candidates {
        items.push(
          candidate_row(
            entry.name,
            index~,
            selected=selected == index,
            epoch=model.row_epoch,
            width=content_width,
            height=ROW_HEIGHT,
          ),
        )
      }
    EmptyCatalog | NoMatches => ()
  }
  let list : @moui.View[Msg] = if rows == 0 {
    let empty = match screen {
      EmptyCatalog => "没有读到本机的程序或系统项"
      _ => "没有匹配的候选项"
    }
    center(
      text(empty, role=@style.TextRole::Caption),
      width=content_width,
      height=list_height,
    )
  } else {
    scroll_view(
      column(items, spacing=ROW_GAP),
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
      height=INPUT_HEIGHT,
    ),
    list,
  ]
  if model.status != "" {
    children.push(
      text(
        model.status,
        role=@style.TextRole::Caption,
        width=content_width,
        height=STATUS_HEIGHT,
        ellipsis=true,
      ),
    )
  }
  center(column(children, spacing=STACK_GAP).focus_trap())
}

///|
pub fn program(
  entries~ : Array[@moon_launcher.LauncherEntry] = [],
  window~ : LauncherWindow = LauncherWindow::new(),
  clipboard_write~ : (String) -> Bool = fn(_text) { false },
  open_target~ : (String) -> Result[Unit, String] = fn(_target) {
    Err("当前平台不支持打开本机程序")
  },
  dismiss~ : () -> Unit = fn() { () },
  status~ : String = "",
) -> @moui.Program[Model, Msg] {
  @moui.Program::simple(
    init=Model::new(
      entries~,
      window~,
      clipboard_write~,
      open_target~,
      dismiss~,
      status~,
    ),
    update~,
    view~,
  ).with_commands(commands=_model => key_commands())
}
