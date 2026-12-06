///|
using @views {
  button,
  center,
  column,
  padding_edges,
  row,
  scroll_view,
  stack,
  text,
  text_field,
}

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
  /// JSON conversion mode: a caption and the formatted or compacted text, no
  /// candidate row.
  JsonDraft(@jsonfmt.JsonDraft)
  /// Path or URL mode: exactly one row, the path draft, always selected. The
  /// second field is the reason Enter cannot open the target, or `None` when it
  /// can - a local path that does not exist, as the injected probe reported it.
  PathDraft(@moon_launcher.PathDraft, String?)
  /// File search: the hits and which one is highlighted. An empty payload has no
  /// hits, so the list shows the hint row instead of an empty list. Rows are the
  /// same shape a candidate has - the name, and the directory it sits in as the
  /// secondary text.
  FileMatches(@moon_launcher.FileSearch, Int32)
  /// Candidate rows, best first, with the highlight already inside the range.
  Candidates(Array[@moon_launcher.LauncherEntry], Int32)
}

///|
/// One query command: a rule that takes over a query, plus what Enter and a row
/// click mean on the screen it took over. The launcher asks the commands in
/// order (`query_commands`); the first one to accept the query decides the
/// screen, and the same command owns Enter and the click on that screen. A new
/// prefix is therefore one entry in that array: `resolve_screen`, `update`,
/// `view` and `key_commands` read the registry instead of naming each mode.
priv struct QueryCommand {
  /// The screen this command puts up for the query, or `None` to let the next
  /// command ask. `pasted` is the clipboard text a draft may be seeded with.
  accept : (String, String?) -> Screen?
  /// Enter on this command's screen, or `None` when the screen belongs to
  /// someone else — the catalog included, which the launcher handles itself.
  confirm : (Model) -> Model?
  /// A row click on this command's screen, or `None` when the screen belongs to
  /// someone else. A one-row draft answers a click exactly like Enter.
  choose : (Model, Int32) -> Model?
}

///|
/// Rows for a query, with the highlight clamped into them: the one place that
/// turns the catalog and the query into what the launcher shows. The query
/// commands ask in order and the first one to accept the query decides the
/// screen; when none does, the catalog is filtered. A new query starts over at
/// the first row, so the highlight never carries over to a row with a different
/// meaning.
fn resolve_screen(
  commands : Array[QueryCommand],
  entries : Array[@moon_launcher.LauncherEntry],
  query : String,
  desired : Int32,
  pasted : String?,
  state : @moon_launcher.LauncherState,
) -> Screen {
  for command in commands {
    match (command.accept)(query, pasted) {
      Some(screen) => return screen
      None => ()
    }
  }
  candidate_screen(entries, query, desired, state)
}

///|
/// The fallback screen no query command claimed: matching candidates, with the
/// highlight clamped into them. The state file's aliases and usage records go in
/// here, at the one place the catalog turns into rows.
fn candidate_screen(
  entries : Array[@moon_launcher.LauncherEntry],
  query : String,
  desired : Int32,
  state : @moon_launcher.LauncherState,
) -> Screen {
  let candidates = @moon_launcher.filter_entries(
    entries,
    query,
    usage=state.usage,
    aliases=state.aliases,
  )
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

///|
/// A base64 draft with an empty payload reads the seeded clipboard text, so the
/// screen stays a function of the query and `pasted` alone instead of a
/// function that also reads the clipboard behind the caller's back.
fn seed_base64_draft(
  draft : @b64.Base64Draft,
  pasted : String?,
) -> @b64.Base64Draft {
  if draft.payload != "" {
    return draft
  }
  match pasted {
    Some(text) => @b64.Base64Draft::from_payload(text)
    None => draft
  }
}

///|
/// A JSON draft with an empty payload reads the seeded clipboard text, for the
/// same rule a base64 draft follows: the screen stays a function of the query
/// and `pasted` alone.
fn seed_json_draft(
  draft : @jsonfmt.JsonDraft,
  pasted : String?,
) -> @jsonfmt.JsonDraft {
  if draft.payload != "" {
    return draft
  }
  match pasted {
    Some(text) => @jsonfmt.JsonDraft::from_payload(text)
    None => draft
  }
}

///|
/// The payload of the draft on screen, or `None` when the query did not put a
/// draft there. Both draft kinds answer a clipboard read the same way, so the two
/// places that handle one ask this instead of naming each mode.
fn draft_payload(model : Model) -> String? {
  match model.screen {
    Base64Draft(draft) => Some(draft.payload)
    JsonDraft(draft) => Some(draft.payload)
    _ => None
  }
}

///|
/// The platform questions a **path draft** asks before it hands a target to the
/// shell. A host entry injects this value; `app` imports no platform package, so
/// a host without a filesystem injects nothing and the path command is then not
/// registered at all.
///
/// This is the shape a capability gate takes here: one record of questions the
/// host can answer, injected optionally, and a query command that only exists
/// while the record does. A later command that needs another platform question
/// grows this record instead of adding a second gate.
pub(all) struct PathAccess {
  /// The home directory `~` expands to, without a trailing separator. Empty when
  /// the platform has none, which leaves `~` unexpanded.
  home : String
  /// Whether an absolute local path names something on this machine. A URL is
  /// never passed to it: the launcher makes no network request.
  exists : (String) -> Bool
}

///|
pub fn PathAccess::new(
  home~ : String,
  exists~ : (String) -> Bool,
) -> PathAccess {
  { home, exists, }
}

///|
/// The launcher's state file as the host sees it: what the file says, how to
/// replace it, and what time it is when a **usage record** is stamped.
///
/// A host entry injects this value; `app` imports no platform package, so a host
/// without a state file injects nothing and the launcher then keeps no
/// **aliases** and no **usage records** at all. This is the same capability shape
/// as `PathAccess`: one record of host answers, injected optionally, and
/// behaviour that only exists while the record does.
pub(all) struct StateAccess {
  /// The state file's text, `Ok(None)` when the file does not exist yet, or why
  /// it could not be read. A missing file is not a failure: the launcher starts
  /// from the empty state and writes the file on the first open.
  load : () -> Result[String?, String]
  /// Replace the state file's text. The host keeps the file it replaces beside
  /// it as `state.json.bak`, so a save never destroys text the launcher failed to
  /// parse; the file that was there is recoverable even after the launcher has
  /// written over it.
  save : (String) -> Result[Unit, String]
  /// Milliseconds since the Unix epoch, or `None` on a host without a clock: a
  /// **usage record** then keeps `last_opened` at 0 and only `count` orders the
  /// rows.
  now : (() -> Int64)?
}

///|
pub fn StateAccess::new(
  load~ : () -> Result[String?, String],
  save~ : (String) -> Result[Unit, String],
  now~ : (() -> Int64)? = None,
) -> StateAccess {
  { load, save, now, }
}

///|
/// What a host needs to answer for a **file search**: where a search starts and
/// what one directory holds.
///
/// This is the same capability gate as `PathAccess` and `StateAccess`: one record
/// of host answers, injected optionally, and the file command that only exists
/// while the record does. A host without a filesystem (`web_wasm`) injects
/// nothing, so `f ` keeps filtering the catalog there instead of pretending to
/// search a machine it cannot see.
///
/// The record does not own the traversal: `@moon_launcher.file_search` walks the
/// tree and enforces both limits, and this record only answers one directory at a
/// time.
pub(all) struct FileAccess {
  /// The directories a search starts from: the known folders this machine
  /// resolved. The state file's `search_roots` are appended to these, so a root
  /// this record never saw is still searched.
  roots : Array[String]
  /// Every item of one directory, or why that directory cannot be read. A
  /// failure skips that root and is reported, never swallowed.
  list_dir : (String) -> Result[Array[@moon_launcher.DirEntry], String]
}

///|
/// Build the filesystem half of a file search.
pub fn FileAccess::new(
  roots~ : Array[String],
  list_dir~ : (String) -> Result[Array[@moon_launcher.DirEntry], String],
) -> FileAccess {
  { roots, list_dir, }
}

///|
/// The query commands, in the order they get to ask. Appending one entry here is
/// the whole change a new prefix needs: the screen comes from its `accept`, Enter
/// and a row click from the same command, and the filtered catalog stays the
/// fallback.
///
/// A command whose mode needs a platform question is only appended when the host
/// answered with the capability to ask it. Without `path_access` the path draft
/// does not exist, so nothing recognises a path shape and the query keeps
/// filtering the catalog: the shipping behaviour of a host that cannot open
/// local paths. `file_access` is the same gate for `f `, and a host without it
/// keeps filtering the catalog for that prefix too.
fn query_commands(
  path_access : PathAccess?,
  file_access : FileAccess?,
  state : @moon_launcher.LauncherState,
) -> Array[QueryCommand] {
  let commands = [calculation_command(), base64_command(), json_command()]
  match file_access {
    Some(access) =>
      commands.push(file_command(search_roots(access, state), access.list_dir))
    None => ()
  }
  match path_access {
    Some(access) => commands.push(path_command(access))
    None => ()
  }
  commands
}

///|
/// The roots one search starts from: the known folders the host resolved, then
/// the extra ones the state file names. The traversal de-duplicates them, so a
/// configured root that is also a known folder is walked once.
fn search_roots(
  access : FileAccess,
  state : @moon_launcher.LauncherState,
) -> Array[String] {
  let roots = access.roots.copy()
  for root in state.search_roots() {
    roots.push(root)
  }
  roots
}

///|
/// The calculation command: a leading `=` always takes over, Enter copies a
/// valid result, and a click on the single row does the same while bumping the
/// row epoch so focus returns to the query field.
fn calculation_command() -> QueryCommand {
  {
    accept: fn(query, _pasted) {
      match @calc.calculation_draft(query) {
        Some(draft) => Some(CalculationDraft(draft))
        None => None
      }
    },
    confirm: fn(model) {
      match model.screen {
        CalculationDraft(draft) => Some(confirm_calculation_draft(model, draft))
        _ => None
      }
    },
    choose: fn(model, index) {
      match model.screen {
        CalculationDraft(draft) =>
          if index == 0 {
            Some({
              ..confirm_calculation_draft(model, draft),
              row_epoch: model.row_epoch + 1,
            })
          } else {
            Some(model)
          }
        _ => None
      }
    },
  }
}

///|
/// The base64 command: a leading `b64 ` takes over, Enter copies the converted
/// text, and the draft has no row for a click to land on, so a click does
/// nothing.
fn base64_command() -> QueryCommand {
  {
    accept: fn(query, pasted) {
      match @b64.base64_draft(query) {
        Some(draft) => Some(Base64Draft(seed_base64_draft(draft, pasted)))
        None => None
      }
    },
    confirm: fn(model) {
      match model.screen {
        Base64Draft(draft) => Some(confirm_base64_draft(model, draft))
        _ => None
      }
    },
    choose: fn(model, _index) {
      match model.screen {
        // The base64 draft has no row to click; Enter is the copy path.
        Base64Draft(_) => Some(model)
        _ => None
      }
    },
  }
}

///|
/// The JSON command: a leading `json ` takes over, Enter copies the formatted or
/// compacted text, and the draft has no row for a click to land on, so a click
/// does nothing.
fn json_command() -> QueryCommand {
  {
    accept: fn(query, pasted) {
      match @jsonfmt.json_draft(query) {
        Some(draft) => Some(JsonDraft(seed_json_draft(draft, pasted)))
        None => None
      }
    },
    confirm: fn(model) {
      match model.screen {
        JsonDraft(draft) => Some(confirm_json_draft(model, draft))
        _ => None
      }
    },
    choose: fn(model, _index) {
      match model.screen {
        JsonDraft(_) => Some(model)
        _ => None
      }
    },
  }
}

///|
/// The file command: a query starting with `f ` takes over and the hits come from
/// one traversal of the search roots, cached for this roots-and-payload pair.
/// Enter opens the highlighted hit through the same `open_target` a candidate
/// uses; a click selects the row it landed on, exactly like a candidate click.
///
/// The cache lives in this closure, not on the model: it is a memo of the last
/// walk, it belongs to this process alone, and a model copy shares it because a
/// copy only copies the reference.
fn file_command(
  roots : Array[String],
  list_dir : (String) -> Result[Array[@moon_launcher.DirEntry], String],
) -> QueryCommand {
  let cache = @moon_launcher.FileSearchCache::new()
  {
    accept: fn(query, _pasted) {
      match @moon_launcher.file_search_payload(query) {
        None => None
        Some(payload) =>
          Some(
            FileMatches(
              @moon_launcher.file_search_cached(
                cache,
                roots,
                payload,
                list_dir~,
              ),
              0,
            ),
          )
      }
    },
    confirm: fn(model) {
      match model.screen {
        FileMatches(search, selected) =>
          Some(confirm_file_search(model, search, selected))
        _ => None
      }
    },
    choose: fn(model, index) {
      match model.screen {
        FileMatches(search, _) => Some(select_file_hit(model, search, index))
        _ => None
      }
    },
  }
}

///|
/// Enter on a highlighted hit hands its path to the shell. No hit is highlighted
/// for an empty payload, so the hint row does nothing. Nothing is written to the
/// **usage record**: a file is not a catalog row, the same rule a **path draft**
/// follows.
fn confirm_file_search(
  model : Model,
  search : @moon_launcher.FileSearch,
  selected : Int32,
) -> Model {
  if selected < 0 || selected >= search.hits.length() {
    return model
  }
  let hit = search.hits[selected]
  open_in_shell(model, hit.path, hit.name)
}

///|
/// Move the highlight to a clicked hit, bumping the row epoch so focus returns to
/// the query field - what a candidate click does.
fn select_file_hit(
  model : Model,
  search : @moon_launcher.FileSearch,
  index : Int32,
) -> Model {
  if index < 0 || index >= search.hits.length() {
    return model
  }
  let hit = search.hits[index]
  {
    ..model,
    screen: FileMatches(search, index),
    status: "已选择 \{hit.name} · \{hit.path}",
    row_epoch: model.row_epoch + 1,
  }
}

///|
/// The path command: a query shaped like a local path or a URL takes over, and
/// Enter hands the target to the system shell. A local path the host already
/// reported as missing keeps the window up with the reason on the draft row, so
/// no open is attempted at all.
///
/// Registered last, so the explicit prefixes (`=`, `b64 `) win over a shape: a
/// URL is never also an expression.
fn path_command(access : PathAccess) -> QueryCommand {
  {
    accept: fn(query, _pasted) {
      match @moon_launcher.path_draft(query, home=access.home) {
        Some(draft) => Some(PathDraft(draft, blocked_reason(draft, access)))
        None => None
      }
    },
    confirm: fn(model) {
      match model.screen {
        PathDraft(draft, blocked) =>
          Some(confirm_path_draft(model, draft, blocked))
        _ => None
      }
    },
    choose: fn(model, index) {
      match model.screen {
        PathDraft(draft, blocked) =>
          if index == 0 {
            Some({
              ..confirm_path_draft(model, draft, blocked),
              row_epoch: model.row_epoch + 1,
            })
          } else {
            Some(model)
          }
        _ => None
      }
    },
  }
}

///|
/// Why a path draft cannot be opened, or `None` when Enter may hand its target to
/// the shell. Only a local path is checked: a URL is never resolved, fetched or
/// validated, because the launcher sends no network request.
fn blocked_reason(
  draft : @moon_launcher.PathDraft,
  access : PathAccess,
) -> String? {
  if !draft.local_path {
    return None
  }
  if (access.exists)(draft.target) {
    None
  } else {
    // The same words `win_platform` uses for `SE_ERR_PATH_NOT_FOUND`, so a
    // missing path reads the same whether the launcher or the shell noticed.
    Some("找不到目标路径")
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
  /// Injected by the host entry: writes a result to the system clipboard and
  /// reports whether the platform accepted it.
  clipboard_write : (String) -> Bool
  /// Injected by the host entry: starts one clipboard read and hands the text
  /// to the callback, or `None` when the clipboard holds no text. The callback
  /// may run later: the browser host answers asynchronously.
  clipboard_read : ((String?) -> Unit) -> Unit
  /// The clipboard text a draft was seeded with. A base64 or JSON draft whose
  /// payload is still empty shows this instead, so the screen stays a function
  /// of the query plus one readable field. Dropped whenever the query changes.
  pasted : String?
  /// Injected by the host entry: hands a candidate's target to the system
  /// shell. `Err` carries the reason to show in the status line.
  open_target : (String) -> Result[Unit, String]
  /// Injected by the host entry: hides the launcher window after a successful
  /// open. MoUI 0.10.7 has no window visibility API.
  dismiss : () -> Unit
  /// The query commands this model asks, in the order they get to ask. Held on
  /// the model so one value carries the dispatch order, and so a test can add a
  /// command without editing `update`.
  priv commands : Array[QueryCommand]
  /// Everything that survives a restart: the **aliases** and **usage records**
  /// read from the state file, plus what this session has added to them.
  state : @moon_launcher.LauncherState
  /// Injected by the host entry: reads and writes the state file and supplies
  /// the clock a **usage record** is stamped with. `None` means the launcher
  /// keeps nothing between runs and opens exactly what it always opened.
  state_access : StateAccess?
}

///|
pub(all) enum Msg {
  QueryChanged(String)
  Next
  Previous
  Confirm
  Clear
  Choose(Int32)
  /// Flip a draft to the other direction. Bound to Alt+Enter and only enabled
  /// while a base64 or JSON draft is on screen.
  Reverse
  /// The answer to a clipboard read the program started. `update` alone never
  /// produces it; the effect dispatches it.
  ClipboardRead(String?)
}

///|
pub fn Model::new(
  entries~ : Array[@moon_launcher.LauncherEntry] = [],
  window~ : LauncherWindow = LauncherWindow::new(),
  clipboard_write~ : (String) -> Bool = fn(_text) { false },
  clipboard_read~ : ((String?) -> Unit) -> Unit = fn(deliver) { deliver(None) },
  open_target~ : (String) -> Result[Unit, String] = fn(_target) {
    Err("当前平台不支持打开本机程序")
  },
  dismiss~ : () -> Unit = fn() { () },
  status~ : String = "",
  /// The filesystem questions a **path draft** needs, or `None` when the host
  /// cannot answer them. `None` means the path command is not registered: no
  /// query is recognised as a path and the catalog filter keeps the query.
  path_access~ : PathAccess? = None,
  /// The filesystem questions a **file search** needs, or `None` when the host
  /// cannot answer them. `None` means the file command is not registered: `f `
  /// keeps filtering the catalog, and no directory is ever walked.
  file_access~ : FileAccess? = None,
  /// The state file and the clock, or `None` when the host keeps nothing between
  /// runs. `None` leaves the catalog in its own order and registers no aliases.
  state_access~ : StateAccess? = None,
) -> Model {
  let (state, state_note) = load_state(state_access)
  let commands = query_commands(path_access, file_access, state)
  {
    entries,
    query: "",
    screen: resolve_screen(commands, entries, "", 0, None, state),
    status: join_status(status, state_note),
    window,
    row_epoch: 0,
    clipboard_write,
    clipboard_read,
    pasted: None,
    open_target,
    dismiss,
    commands,
    state,
    state_access,
  }
}

///|
/// The state the file holds at startup, plus the reason it could not be read.
///
/// Every failure degrades to the empty state instead of stopping the launcher:
/// a launcher that cannot read its own file still opens programs, and the note
/// it returns is what the status line shows so the degradation is visible rather
/// than silent. Nothing is written until the first successful open, so the file
/// that failed to parse is still there to be inspected.
fn load_state(access : StateAccess?) -> (@moon_launcher.LauncherState, String) {
  match access {
    None => (@moon_launcher.LauncherState::new(), "")
    Some(access) => {
      let answer = (access.load)()
      match answer {
        Err(reason) =>
          (
            @moon_launcher.LauncherState::new(),
            "状态文件读取失败：\{reason}",
          )
        Ok(None) => (@moon_launcher.LauncherState::new(), "")
        Ok(Some(text)) =>
          match @moon_launcher.parse_state(text) {
            Ok(state) => (state, "")
            Err(reason) =>
              (
                @moon_launcher.LauncherState::new(),
                "状态文件无法解析：\{reason}",
              )
          }
      }
    }
  }
}

///|
/// The status line with a state-file note beside it; one of them is always empty
/// on its own.
fn join_status(status : String, note : String) -> String {
  if note.is_empty() {
    status
  } else if status.is_empty() {
    note
  } else {
    "\{status} · \{note}"
  }
}

///|
/// Re-resolve the screen for this model's current query, moving the highlight
/// to `desired` when the rows allow it.
fn Model::with_screen(self : Model, desired : Int32) -> Model {
  let screen = resolve_screen(
    self.commands,
    self.entries,
    self.query,
    desired,
    self.pasted,
    self.state,
  )
  { ..self, screen: screen.selection_at(desired), }
}

///|
/// `screen` with its highlight at `desired`, clamped into what the screen holds.
///
/// The catalog screen already clamps inside `candidate_screen`; a **file search**
/// builds its rows in its own command, so this is where its highlight follows a
/// rebuild - after an open, for instance, when the rebuilt screen starts at row
/// zero again.
fn Screen::selection_at(self : Screen, desired : Int32) -> Screen {
  match self {
    FileMatches(search, _) => {
      let count = search.hits.length()
      let at = if desired < 0 {
        0
      } else if desired >= count {
        if count == 0 {
          0
        } else {
          count - 1
        }
      } else {
        desired
      }
      FileMatches(search, at)
    }
    _ => self
  }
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
      let next = { ..model, query, status: "", pasted: None, }
      next.with_screen(0)
    }
    Next => step_selection(model, 1)
    Previous => step_selection(model, -1)
    Confirm =>
      match confirm_screen(model) {
        Some(next) => next
        None =>
          match selected_entry(model) {
            Some(entry) => open_entry(model, entry)
            None => model
          }
      }
    Clear => {
      let next = { ..model, query: "", status: "", pasted: None, }
      next.with_screen(0)
    }
    Reverse =>
      match model.screen {
        Base64Draft(draft) =>
          { ..model, screen: Base64Draft(draft.reversed()), status: "", }
        JsonDraft(draft) =>
          { ..model, screen: JsonDraft(draft.reversed()), status: "", }
        _ => model
      }
    ClipboardRead(text) =>
      match draft_payload(model) {
        Some(payload) =>
          if payload != "" {
            // The user typed a payload while the read was in flight; the typed
            // one wins and the clipboard answer is dropped.
            model
          } else {
            match text {
              Some(pasted) => seed_from_clipboard(model, pasted)
              None => seed_from_clipboard(model, "")
            }
          }
        None => model
      }
    Choose(index) =>
      match choose_screen(model, index) {
        Some(next) => next
        None => select_candidate(model, index)
      }
  }
}

///|
/// The command that owns Enter on this screen, or `None` when the screen belongs
/// to the catalog: then Enter opens the highlighted candidate.
fn confirm_screen(model : Model) -> Model? {
  for command in model.commands {
    match (command.confirm)(model) {
      Some(next) => return Some(next)
      None => ()
    }
  }
  None
}

///|
/// The command that owns a row click on this screen, or `None` when the screen
/// belongs to the catalog: then the click only moves the highlight.
fn choose_screen(model : Model, index : Int32) -> Model? {
  for command in model.commands {
    match (command.choose)(model, index) {
      Some(next) => return Some(next)
      None => ()
    }
  }
  None
}

///|
/// Hand the row's target to the shell. A successful open also asks the host to
/// hide the launcher and counts the open into the **usage record**; a failed one
/// keeps the window up so the reason is readable. `opened` is the name the
/// status line reports, which is the row's name for a candidate and the target
/// itself for a path draft.
fn open_in_shell(model : Model, target : String, opened : String) -> Model {
  match (model.open_target)(target) {
    Ok(_) => {
      (model.dismiss)()
      let (recorded, note) = record_open(model, target)
      {
        ..recorded.with_screen(current_selection(model)),
        status: join_status("已打开 \{opened}", note),
      }
    }
    Err(reason) => { ..model, status: "打开失败：\{reason}", }
  }
}

///|
/// Count one successful open of `target` into the **usage record** and save the
/// state file. The returned note is why the save failed, empty when it was
/// written or when there was nothing to write.
///
/// Only a target the catalog holds is recorded: a **path draft** opens a file or
/// a URL that is not a row, and a record for it would ask the next session's
/// recent list about something it can never show. The save is attempted even
/// after a load failed, because the host backs the old file up before replacing
/// it: the session's records survive the restart, and the file that could not be
/// parsed survives as `state.json.bak`.
fn record_open(model : Model, target : String) -> (Model, String) {
  match model.state_access {
    None => (model, "")
    Some(access) => {
      if !model.entries.any(entry => entry.target == target) {
        return (model, "")
      }
      let now = match access.now {
        Some(clock) => clock()
        None => 0L
      }
      let state = model.state.record_open(target, now)
      let next = { ..model, state, }
      match (access.save)(@moon_launcher.render_state(state)) {
        Ok(_) => (next, "")
        Err(reason) => (next, "状态未保存：\{reason}")
      }
    }
  }
}

///|
/// The highlighted row index, or 0 when nothing is highlighted: what a rebuilt
/// screen should keep pointing at.
fn current_selection(model : Model) -> Int32 {
  match model.screen {
    Candidates(_, selected) => if selected < 0 { 0 } else { selected }
    FileMatches(_, selected) => if selected < 0 { 0 } else { selected }
    _ => 0
  }
}

///|
fn open_entry(model : Model, entry : @moon_launcher.LauncherEntry) -> Model {
  open_in_shell(model, entry.target, entry.name)
}

///|
/// Enter on the path draft hands its target to the shell: a file goes to its
/// default program, a directory to Explorer, a URL to the browser - the shell
/// decides from the target itself, exactly as it does for a catalog row. A
/// draft that already knows it cannot be opened stays on screen: its row carries
/// the reason and no open is attempted, so the window is never hidden for a
/// target that could not have opened.
fn confirm_path_draft(
  model : Model,
  draft : @moon_launcher.PathDraft,
  blocked : String?,
) -> Model {
  match blocked {
    Some(_) => model
    None => open_in_shell(model, draft.target, draft.target)
  }
}

///|
/// Write a draft's text to the clipboard and report the outcome. A rejected
/// write keeps the text readable on screen next to the reason. Each mode names
/// what it copied in its own words, so both labels come from the caller.
fn copy_to_clipboard(
  model : Model,
  text~ : String,
  copied~ : String,
  failed~ : String,
) -> Model {
  if (model.clipboard_write)(text) {
    { ..model, status: "已复制 \{copied}", }
  } else {
    { ..model, status: "复制失败 · \{failed}", }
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
      copy_to_clipboard(
        model,
        text=result,
        copied=result,
        failed="结果 \{result}",
      )
    }
    _ => model
  }
}

///|
/// Enter on the base64 draft copies the converted text and reports how many
/// characters were copied. The draft has no clickable row, so this is the only
/// copy path; an empty or failed payload does nothing.
fn confirm_base64_draft(model : Model, draft : @b64.Base64Draft) -> Model {
  match draft.outcome {
    @b64.Converted(_, converted) => {
      let size = converted.char_length()
      copy_to_clipboard(
        model,
        text=converted,
        copied="\{size} 字符",
        failed="\{size} 字符",
      )
    }
    @b64.Waiting | @b64.Failed(_, _) => model
  }
}

///|
/// Enter on the JSON draft copies the formatted or compacted text and reports how
/// many characters were copied. An empty or failed payload does nothing.
fn confirm_json_draft(model : Model, draft : @jsonfmt.JsonDraft) -> Model {
  match draft.outcome {
    @jsonfmt.Converted(_, converted) => {
      let size = converted.char_length()
      copy_to_clipboard(
        model,
        text=converted,
        copied="\{size} 字符",
        failed="\{size} 字符",
      )
    }
    @jsonfmt.Waiting | @jsonfmt.Failed(_, _) => model
  }
}

///|
/// Put clipboard text into the model as the draft payload and re-resolve. Text
/// that is empty after trimming counts as no text: a base64 payload cannot be
/// whitespace, the same way an empty **expression** is not a calculation.
fn seed_from_clipboard(model : Model, text : String) -> Model {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return { ..model, pasted: None, status: "剪贴板里没有文本", }
  }
  let seeded = { ..model, pasted: Some(trimmed), }
  {
    ..seeded.with_screen(0),
    status: "已从剪贴板读取 \{trimmed.char_length()} 字符",
  }
}

///|
/// The program's update: the same state transitions as `update`, plus the one
/// message whose work is a host side effect. Kept beside `update` so a test can
/// drive the state machine without an effect runner, and so the request lives
/// in exactly one place.
///
/// Enter on an empty draft payload asks for the clipboard: that is the only
/// way to convert text that is already copied, and it cannot be confused with
/// copying, because there is nothing on screen to copy yet.
pub fn update_with_effects(
  model : Model,
  msg : Msg,
) -> (Model, @moui.Effect[Msg]) {
  let reads_clipboard = match msg {
    Confirm =>
      match draft_payload(model) {
        Some(payload) => payload == ""
        None => false
      }
    _ => false
  }
  let next = update(model, msg)
  if reads_clipboard {
    let effect = @moui.Effect::dispatch(fn(dispatch) {
      (model.clipboard_read)(fn(text) { dispatch(ClipboardRead(text)) })
    })
    (next, effect)
  } else {
    (next, @moui.Effect::none())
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
/// Move the highlight to a clicked candidate row, keeping the row epoch bump so
/// the focus trap hands focus back to the query field.
fn select_candidate(model : Model, index : Int32) -> Model {
  match model.screen {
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

///|
fn step_selection(model : Model, delta : Int32) -> Model {
  match model.screen {
    Candidates(rows, selected) => {
      let next = @moon_launcher.move_selection(rows.length(), selected, delta)
      { ..model, screen: Candidates(rows, next), status: "", }
    }
    FileMatches(search, selected) => {
      let next = @moon_launcher.move_selection(
        search.hits.length(),
        selected,
        delta,
      )
      { ..model, screen: FileMatches(search, next), status: "", }
    }
    _ => { ..model, status: "", }
  }
}

///|
fn selected_label(entry : @moon_launcher.LauncherEntry) -> String {
  "已选择 \{entry.name} · \{entry.target}"
}

///|
/// One candidate row: the name on the left, the target it would open on the
/// right, over a single line the whole row can click. The highlighted row takes
/// the tonal fill so the keyboard selection stays visible; every other row stays
/// flat until it is hovered.
///
/// The labels sit on top of a label-less button so the row keeps the button's
/// hover and press feedback while the text carries the query's marks. Both
/// columns are declared, so the row adds up to the field's width and neither
/// column can grow into the other: a long path shortens itself, never the name.
fn candidate_row(
  name : String,
  target~ : String,
  name_bands~ : Array[@moon_launcher.CharRange],
  target_bands~ : Array[@moon_launcher.CharRange],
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
  let tone = if selected { Selected } else { Normal }
  let available = width - ROW_PADDING * 2.0
  let labels : Array[@moui.View[Msg]] = []
  if target.is_empty() {
    labels.push(
      row_label(
        name,
        font_role=@style.TextRole::Control,
        tone~,
        align=@core.TextAlign::TextStart,
        column=available,
        bands=name_bands,
      ),
    )
  } else {
    let target_column = wider(
      ROW_TARGET_MIN_WIDTH,
      available * ROW_TARGET_SHARE,
    )
    let target_column = if target_column > available {
      available
    } else {
      target_column
    }
    let name_column = wider(0.0, available - target_column - ROW_COLUMN_GAP)
    labels.push(
      row_label(
        name,
        font_role=@style.TextRole::Control,
        tone~,
        align=@core.TextAlign::TextStart,
        column=name_column,
        bands=name_bands,
      ),
    )
    labels.push(
      row_label(
        target,
        font_role=@style.TextRole::Caption,
        tone=Muted,
        align=@core.TextAlign::TextEnd,
        column=target_column,
        bands=target_bands,
      ),
    )
  }
  stack([
    button("", on_click=Choose(index), variant~, width~, height~),
    center(
      padding_edges(
        row(labels, spacing=ROW_COLUMN_GAP, align=@style.CrossAlign::Center),
        left=ROW_PADDING,
        right=ROW_PADDING,
      ),
      width~,
      height~,
    ),
  ])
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
fn key_commands(model : Model) -> Array[@moui.ProgramCommand[Msg]] {
  // Reversing only means something while a draft with a direction is on screen,
  // so the command is disabled everywhere else instead of firing on an unrelated
  // row.
  let reversing = draft_payload(model) is Some(_)
  let reverse_label = match model.screen {
    JsonDraft(_) => "Reverse JSON direction"
    _ => "Reverse base64 direction"
  }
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
    @moui.ProgramCommand::new(
      command=@core.ActionCommand::new(
        intent=@core.CommandIntent::Activate,
        label=reverse_label,
        shortcut=Some(
          @core.KeyboardShortcut::new(
            key="Enter",
            modifiers=@core.KeyModifiers::new(alt=true),
          ),
        ),
        enabled=reversing,
      ),
      message=Reverse,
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
/// Why a base64 draft could not decode. Only a reversal asks for a decode
/// unconditionally, so these never replace the automatic direction.
fn base64_error_label(error : @b64.Base64Error) -> String {
  match error {
    @b64.Malformed => "不是合法的 base64"
    @b64.InvalidUtf8 => "解码结果不是 UTF-8 文本"
  }
}

///|
/// What Alt+Enter does to a draft that ended in `direction`: it flips to the
/// other one.
fn reverse_hint(direction : @b64.Base64Direction) -> String {
  match direction {
    @b64.Encode => "Alt+Enter 解码"
    @b64.Decode => "Alt+Enter 编码"
  }
}

///|
/// The caption line above a base64 body, or the whole draft while it is still
/// waiting: the direction, the size and what Alt+Enter would do.
fn base64_caption(draft : @b64.Base64Draft) -> (String, String?) {
  match draft.outcome {
    @b64.Waiting => ("输入要编码或解码的文本", None)
    @b64.Converted(direction, converted) => {
      let label = match direction {
        @b64.Encode => "已编码"
        @b64.Decode => "已解码"
      }
      (
        "\{label} · \{converted.char_length()} 字符 · \{reverse_hint(direction)}",
        Some(draft_body(converted)),
      )
    }
    @b64.Failed(direction, error) =>
      (
        "\{base64_error_label(error)} · \{draft.payload.char_length()} 字符 · \{reverse_hint(direction)}",
        Some(draft.payload),
      )
  }
}

///|
/// The draft panel both drafts share: a caption row naming what the draft is and
/// what Enter and Alt+Enter do, over a scrollable, wrapped body. `None` as the
/// body leaves the caption alone in the middle of the panel, which is how a draft
/// with nothing to show yet reads. No row here is clickable, so the keys are the
/// only way to act on one.
fn draft_panel(
  caption : String,
  body : String?,
  role~ : @style.TextRole,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  match body {
    None =>
      center(text(caption, role=@style.TextRole::Caption), width~, height~)
    Some(converted) =>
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
            text(converted, role~, wrap=true, width~),
            width~,
            height=height - STATUS_HEIGHT - STACK_GAP,
            shows_indicator=true,
          ),
        ],
        spacing=STACK_GAP,
      )
  }
}

///|
/// The base64 draft: a caption naming the direction, the size and the reversal,
/// then the payload in a scrollable, wrapped body. A failed decode keeps the
/// payload on screen so the user can see what could not be read. The body keeps
/// the body role it had before the JSON draft shared this panel.
fn base64_draft_panel(
  draft : @b64.Base64Draft,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  let (caption, body) = base64_caption(draft)
  draft_panel(caption, body, role=@style.TextRole::Body, width~, height~)
}

///|
/// Why a JSON draft converted nothing, in the launcher's own words.
fn json_error_label(error : @jsonfmt.JsonError) -> String {
  match error {
    @jsonfmt.Incomplete => "JSON 不完整"
    @jsonfmt.Malformed(line, column) =>
      "不是合法的 JSON（第 \{line} 行第 \{column} 列）"
    @jsonfmt.TooDeep => "JSON 嵌套太深（上限 256 层）"
  }
}

///|
/// What Alt+Enter does to a JSON draft that ended in `direction`: it flips to the
/// other one.
fn json_reverse_hint(direction : @jsonfmt.JsonDirection) -> String {
  match direction {
    @jsonfmt.Format => "Alt+Enter 压缩"
    @jsonfmt.Compact => "Alt+Enter 格式化"
  }
}

///|
/// The caption line above a JSON body, or the whole draft while it is still
/// waiting: the direction, the size and what Alt+Enter would do.
fn json_caption(draft : @jsonfmt.JsonDraft) -> (String, String?) {
  match draft.outcome {
    @jsonfmt.Waiting => ("输入要格式化或压缩的 JSON", None)
    @jsonfmt.Converted(direction, converted) => {
      let label = match direction {
        @jsonfmt.Format => "已格式化"
        @jsonfmt.Compact => "已压缩"
      }
      (
        "\{label} · \{converted.char_length()} 字符 · \{json_reverse_hint(direction)}",
        Some(draft_body(converted)),
      )
    }
    @jsonfmt.Failed(direction, error) =>
      (
        "\{json_error_label(error)} · \{draft.payload.char_length()} 字符 · \{json_reverse_hint(direction)}",
        Some(draft.payload),
      )
  }
}

///|
/// The JSON draft: a caption naming the direction, the size and the reversal,
/// then the formatted or compacted text in a monospaced, scrollable body, so the
/// indentation lines up. A payload that did not parse keeps itself on screen so
/// the user can see what the caption is complaining about.
fn json_draft_panel(
  draft : @jsonfmt.JsonDraft,
  width~ : Double,
  height~ : Double,
) -> @moui.View[Msg] {
  let (caption, body) = json_caption(draft)
  draft_panel(caption, body, role=@style.TextRole::Mono, width~, height~)
}

///|
/// The caption a **file search** shows while its payload is still empty: the
/// `f ` prefix on its own has nothing to search for, and an empty list would read
/// as "nothing found" - the same reason the base64 draft shows a waiting line.
const FILE_SEARCH_WAITING : String = "输入要搜索的文件名，结果限前 50 条"

///|
/// The line a file search adds when a limit cut it short.
const FILE_SEARCH_TRUNCATED : String = "结果已截断，可再输入几个字缩小范围"

///|
/// A caption row under a file search's hits: a skipped root or the truncation
/// notice. It is not a candidate, so it carries no index and no click.
fn file_note_row(label : String, width~ : Double) -> @moui.View[Msg] {
  padding_edges(
    text(
      label,
      role=@style.TextRole::Caption,
      width~,
      height=ROW_HEIGHT,
      ellipsis=true,
    ),
    left=ROW_PADDING,
    right=ROW_PADDING,
  )
}

///|
/// The candidate rows, or the calculation draft row: what the launcher shows
/// under the query field when the query did not put a draft panel there.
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
          target="",
          name_bands=[],
          target_bands=[],
          index=0,
          selected=true,
          epoch=model.row_epoch,
          width~,
          height=ROW_HEIGHT,
        ),
      )
    PathDraft(draft, blocked) =>
      // The left column names what Enter would open; a target that cannot be
      // opened puts the reason where a candidate puts its secondary label, so
      // the draft row still says what it was about to do.
      items.push(
        candidate_row(
          draft.target,
          target=match blocked {
            Some(reason) => reason
            None => ""
          },
          name_bands=[],
          target_bands=[],
          index=0,
          selected=true,
          epoch=model.row_epoch,
          width~,
          height=ROW_HEIGHT,
        ),
      )
    Candidates(candidates, selected) =>
      for index, entry in candidates {
        // The mark comes from the same rank the filter ordered by, so it can
        // only land on a row that is already on screen.
        let mut name_bands : Array[@moon_launcher.CharRange] = []
        let mut target_bands : Array[@moon_launcher.CharRange] = []
        match @moon_launcher.match_highlight(entry, model.query) {
          Some(hit) =>
            if hit.in_name {
              name_bands = hit.ranges
            } else {
              target_bands = hit.ranges
            }
          None => ()
        }
        items.push(
          candidate_row(
            entry.name,
            target=entry.target,
            name_bands~,
            target_bands~,
            index~,
            selected=selected == index,
            epoch=model.row_epoch,
            width~,
            height=ROW_HEIGHT,
          ),
        )
      }
    EmptyCatalog | NoMatches | Base64Draft(_) | JsonDraft(_) => ()
    FileMatches(search, selected) => {
      // The same row shape a candidate has: the name, and the directory it sits
      // in as the secondary text. The mark comes from the rank the search kept
      // the row by, so it can only land on a row that is on screen.
      for index, hit in search.hits {
        items.push(
          candidate_row(
            hit.name,
            target=hit.directory,
            name_bands=@moon_launcher.file_hit_ranges(hit.name, search.payload),
            target_bands=[],
            index~,
            selected=selected == index,
            epoch=model.row_epoch,
            width~,
            height=ROW_HEIGHT,
          ),
        )
      }
      // What the traversal could not deliver is a row of its own, so a search
      // that hit a limit or skipped a root never looks like a complete answer.
      if search.truncated {
        items.push(file_note_row(FILE_SEARCH_TRUNCATED, width~))
      }
      for note in search.notes {
        items.push(file_note_row(note, width~))
      }
    }
  }
  if items.is_empty() {
    let empty = match screen {
      EmptyCatalog => "没有读到本机的程序或系统项"
      FileMatches(search, _) =>
        if search.payload.is_empty() {
          FILE_SEARCH_WAITING
        } else {
          "没有匹配的文件"
        }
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
    JsonDraft(draft) =>
      json_draft_panel(draft, width=content_width, height=list_height)
    _ => candidate_list(model, width=content_width, height=list_height)
  }
  let children : Array[@moui.View[Msg]] = [
    text_field(
      model.query,
      on_input=fn(value) { QueryChanged(value) },
      on_submit=Some(Confirm),
      on_cancel=Clear,
      key=QUERY_FIELD_KEY,
      placeholder="搜索本机程序或系统项，或输入 = 计算、b64 编解码、json 格式化",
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
  clipboard_read~ : ((String?) -> Unit) -> Unit = fn(deliver) { deliver(None) },
  open_target~ : (String) -> Result[Unit, String] = fn(_target) {
    Err("当前平台不支持打开本机程序")
  },
  dismiss~ : () -> Unit = fn() { () },
  status~ : String = "",
  path_access~ : PathAccess? = None,
  file_access~ : FileAccess? = None,
  state_access~ : StateAccess? = None,
) -> @moui.Program[Model, Msg] {
  @moui.Program::new(
    init=fn() {
      (
        Model::new(
          entries~,
          window~,
          clipboard_write~,
          clipboard_read~,
          open_target~,
          dismiss~,
          status~,
          path_access~,
          file_access~,
          state_access~,
        ),
        @moui.Effect::none(),
      )
    },
    update=update_with_effects,
    view~,
  ).with_commands(commands=model => key_commands(model))
}
