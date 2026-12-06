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
  /// Calculation mode: exactly one row, the calculation draft, always selected.
  CalculationDraft(@calc.CalculationDraft)
  /// Base64 conversion mode: a caption and the converted text, no candidate row.
  Base64Draft(@b64.Base64Draft)
  /// Candidate rows, best first, with the highlight already inside the range.
  Candidates(Array[@moon_launcher.LauncherEntry], Int32)
}

///|
/// How many rows the selection can point at.
fn Screen::row_count(self : Screen) -> Int32 {
  match self {
    EmptyCatalog | NoMatches => 0
    CalculationDraft(_) | Base64Draft(_) => 1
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
  match @calc.calculation_draft(query) {
    Some(draft) => CalculationDraft(draft)
    None =>
      match @b64.base64_draft(query) {
        Some(draft) => Base64Draft(draft)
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
        CalculationDraft(draft) => confirm_calculation_draft(model, draft)
        Base64Draft(draft) => confirm_base64_draft(model, draft)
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
        // The base64 draft has no row to click; Enter is the copy path.
        Base64Draft(_) => model
        CalculationDraft(draft) =>
          if index == 0 {
            {
              ..confirm_calculation_draft(model, draft),
              row_epoch: model.row_epoch + 1,
            }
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
fn confirm_calculation_draft(
  model : Model,
  draft : @calc.CalculationDraft,
) -> Model {
  match draft.outcome {
    @calc.Value(value) => {
      let result = @calc.format_calculation(value)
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
/// Enter on the base64 draft copies the converted text and reports how many
/// characters were copied. The draft has no clickable row, so this is the only
/// copy path; an empty payload does nothing.
fn confirm_base64_draft(model : Model, draft : @b64.Base64Draft) -> Model {
  match draft.outcome {
    @b64.Converted(_, converted) => {
      let size = converted.char_length()
      if (model.clipboard_write)(converted) {
        { ..model, status: "已复制 \{size} 字符", }
      } else {
        { ..model, status: "复制失败 · \{size} 字符", }
      }
    }
    @b64.Waiting => model
  }
}

///|
fn draft_title(draft : @calc.CalculationDraft) -> String {
  match draft.outcome {
    @calc.Waiting => "输入算式"
    @calc.Value(value) => @calc.format_calculation(value)
    @calc.Failed(error) => calculation_error_label(error)
  }
}

///|
fn calculation_error_label(error : @calc.CalculationError) -> String {
  match error {
    @calc.IncompleteExpression => "算式不完整"
    @calc.UnexpectedToken => "无法解析算式"
    @calc.DivisionByZero => "除数不能为 0"
    @calc.NonFiniteResult => "结果超出范围"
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
/// How much of a converted payload the draft body draws. A payload pasted from
/// a terminal or a file can encode to a megabyte, and one text view holding
/// that stalls typing; a longer body shows its head and its total length while
/// `Enter` still copies every character.
const DRAFT_BODY_LIMIT : Int32 = 2000

///|
/// The text the draft body draws: the whole converted text when it is short
/// enough, otherwise its head plus a trailer naming the total length. The head
/// is cut on character boundaries, so a payload with astral characters never
/// renders half of one.
fn draft_body(converted : String) -> String {
  let size = converted.char_length()
  if size <= DRAFT_BODY_LIMIT {
    return converted
  }
  let head = StringBuilder::StringBuilder()
  let mut taken = 0
  for char in converted.clamped_view() {
    if taken >= DRAFT_BODY_LIMIT {
      break
    }
    head.write_char(char)
    taken = taken + 1
  }
  "\{head.to_string()}\n…（共 \{size} 字符，Enter 复制全部）"
}

///|
/// The base64 draft: a caption naming the direction and the size of the
/// converted text, then that text in a scrollable, wrapped body. There is no
/// clickable row here, so `Enter` is the only copy path.
fn base64_draft_panel(
  draft : @b64.Base64Draft,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  match draft.outcome {
    @b64.Waiting =>
      center(
        text("输入要编码或解码的文本", role=@style.TextRole::Caption),
        width~,
        height~,
      )
    @b64.Converted(direction, converted) => {
      let size = converted.char_length()
      let caption = match direction {
        @b64.Encode => "已编码 · \{size} 字符"
        @b64.Decode => "已解码 · \{size} 字符"
      }
      column(
        [
          text(
            caption,
            role=@style.TextRole::Caption,
            width~,
            height=STATUS_HEIGHT,
            ellipsis=true,
          ),
          scroll_view(
            text(draft_body(converted), wrap=true, width~),
            width~,
            height=height - STATUS_HEIGHT - STACK_GAP,
            shows_indicator=true,
          ),
        ],
        spacing=STACK_GAP,
      )
    }
  }
}

///|
/// The candidate rows, or the calculation draft row: what the launcher shows
/// under the query field when the query is not a base64 conversion.
fn candidate_list(
  model : Model,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  let screen = model.screen
  let items : Array[@moui.View[Msg]] = []
  match screen {
    CalculationDraft(draft) =>
      items.push(
        candidate_row(
          draft_title(draft),
          index=0,
          selected=true,
          epoch=model.row_epoch,
          width~,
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
            width~,
            height=ROW_HEIGHT,
          ),
        )
      }
    EmptyCatalog | NoMatches | Base64Draft(_) => ()
  }
  if screen.row_count() == 0 {
    let empty = match screen {
      EmptyCatalog => "没有读到本机的程序或系统项"
      _ => "没有匹配的候选项"
    }
    center(text(empty, role=@style.TextRole::Caption), width~, height~)
  } else {
    scroll_view(
      column(items, spacing=ROW_GAP),
      width~,
      height~,
      shows_indicator=true,
    )
  }
}

///|
/// Launcher layout: one query field and the candidate list, nothing else. The
/// window title already names the program, so no heading, candidate count or
/// key legend takes a row away from the candidates; the status line appears
/// only when there is something to report.
pub fn view(model : Model) -> @moui.View[Msg] {
  let content_width = model.window.content_width()
  let list_height = model.window.list_height(status=model.status != "")
  let list : @moui.View[Msg] = match model.screen {
    Base64Draft(draft) =>
      base64_draft_panel(draft, width=content_width, height=list_height)
    _ => candidate_list(model, width=content_width, height=list_height)
  }
  let children : Array[@moui.View[Msg]] = [
    text_field(
      model.query,
      on_input=fn(value) { QueryChanged(value) },
      on_submit=Some(Confirm),
      on_cancel=Clear,
      key=QUERY_FIELD_KEY,
      placeholder="搜索本机程序或系统项，或输入 = 计算、b64 编解码",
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
