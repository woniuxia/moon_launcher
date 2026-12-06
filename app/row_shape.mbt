///|
/// Horizontal padding inside a candidate row, on each side. The value is the
/// control padding a button puts its own label at
/// (`LayoutScale::default().control_padding_x`), so moving the label out of the
/// button keeps the text where it was.
const ROW_PADDING : Double = 16.0

///|
/// Gap between the name column and the target column.
const ROW_COLUMN_GAP : Double = 16.0

///|
/// Share of a row the target column takes, and the narrowest it may get. The
/// name column takes the rest, so a long path shortens itself with `…` instead
/// of squeezing the name - the part of the row a user reads first.
const ROW_TARGET_SHARE : Double = 0.35

///|
const ROW_TARGET_MIN_WIDTH : Double = 120.0

///|
/// Opacity of the band a matched fragment sits on: the accent, low enough that
/// the glyphs stay readable both on a flat row and on the selected row fill.
const MATCH_BAND_ALPHA : Double = 0.2

///|
/// How a row label is tinted. This is the color the row's button variant used to
/// give the label: a selected row's name is the accent, an idle one is the
/// surface foreground, and a secondary label is muted like every other caption.
priv enum LabelTone {
  Selected
  Normal
  Muted
}

///|
/// One single-line label of a candidate row.
///
/// MoUI 0.10.7 has no span-level text style: a fragment is only styled by
/// splitting the string over several `text` views. That would make the label's
/// drawn text depend on the current query, and the whole label is what the row's
/// semantics and every lookup by full string see. This node therefore keeps the
/// label in one drawn run and paints the characters the query matched as a band
/// behind the glyphs. Its single-line branch mirrors `text` (font from the role
/// or an ambient font, color from the view style, `…` at the frame edge, glyphs
/// aligned inside the frame) so a row reads like a `text` view otherwise.
priv struct RowLabel {
  text : String
  font_role : @style.TextRole
  tone : LabelTone
  /// Where the glyphs sit inside the frame: `TextStart` for a name, `TextEnd`
  /// for a secondary label flush with the row's trailing edge.
  align : @core.TextAlign
  /// The column this label reports whatever its text measures: two labels side
  /// by side only add up to the row width if each reports its own column.
  column : Double
  /// Character ranges of `text` the query matched, ascending.
  bands : Array[@moon_launcher.CharRange]
}

///|
fn row_label(
  text : String,
  font_role~ : @style.TextRole,
  tone~ : LabelTone,
  align~ : @core.TextAlign,
  column~ : Double,
  bands~ : Array[@moon_launcher.CharRange],
) -> @moui.View[Msg] {
  @core.View::from_node(RowLabel::{
    text,
    font_role,
    tone,
    align,
    column,
    bands,
  })
}

///|
impl @core.ViewNode for RowLabel with fn identity(_self) {
  @core.ViewIdentity::new(kind="RowLabel")
}

///|
impl @core.ViewNode for RowLabel with fn layout(self, context) {
  let theme = context.effective_theme()
  let font = row_label_font(self, context.style.font, theme)
  let measured = context.text_system.measure_text(
    @core.TextLayoutInput::new(
      text=self.text,
      font~,
      direction=context.environment.layout_direction,
    ),
  )
  @core.ViewLayoutResult::new(
    size=context.constraints.constrain(
      @core.Size::new(width=self.column, height=measured.size.height),
    ),
  )
}

///|
impl @core.ViewNode for RowLabel with fn paint(self, context) {
  let theme = context.effective_theme()
  let font = row_label_font(self, context.style.font, theme)
  let color = if context.environment.enabled {
    row_label_color(self.tone, theme)
  } else {
    row_label_color(self.tone, theme).multiply_alpha(0.7)
  }
  let frame = context.frame
  let direction = context.environment.layout_direction
  // The same fit `text` applies, measured with the layout's text system, so the
  // label shortens at a grapheme boundary instead of being clipped mid-glyph.
  let fitted = @text.text_fit_ellipsis(
    context.text_system,
    self.text,
    font,
    frame.size.width,
    direction~,
  )
  let drawn_width = row_label_text_width(
    context.text_system,
    fitted,
    font,
    direction,
  )
  let origin = row_label_origin(self.align, frame, drawn_width)
  let commands : Array[@core.DrawCommand] = []
  let chars = self.text.to_array()
  let visible = if fitted == self.text {
    self.text.char_length()
  } else {
    // The fit cut the string and appended `…`: what is drawn is still a prefix
    // of the row's text, so a range ending inside the visible head still lands
    // on its own glyphs.
    fitted.char_length() - 1
  }
  if visible > 0 {
    let band = theme.palette.primary.multiply_alpha(MATCH_BAND_ALPHA)
    for range in self.bands {
      let stop = if range.end < visible { range.end } else { visible }
      if range.start >= 0 && range.start < stop && stop <= chars.length() {
        let left = row_label_text_width(
          context.text_system,
          String::from_array(chars[0:range.start]),
          font,
          direction,
        )
        let right = row_label_text_width(
          context.text_system,
          String::from_array(chars[0:stop]),
          font,
          direction,
        )
        commands.push(
          @core.DrawCommand::FillRoundedRect(
            @core.RoundedRect::new(
              rect=@core.Rect::new(
                x=origin + left,
                y=frame.origin.y,
                width=right - left,
                height=frame.size.height,
              ),
              radius=theme.radius_scale.sm,
            ),
            band,
          ),
        )
      }
    }
  }
  commands.push(
    @core.DrawCommand::DrawText(
      @core.TextRun::new(text=fitted, frame~, font~, color~, align=self.align),
    ),
  )
  @core.ViewPaintPlan::commands(commands)
}

///|
impl @core.ViewNode for RowLabel with fn semantics(self) {
  @core.ViewSemanticsInfo::leaf(
    role=@core.SemanticsRole::Text,
    label=self.text,
    value=self.text,
  )
}

///|
/// The font a label draws with: an ambient `font` modifier wins, otherwise the
/// label's role picks it out of the theme, exactly as `text` does.
fn row_label_font(
  label : RowLabel,
  ambient : @core.FontSpec?,
  theme : @core.Theme,
) -> @core.FontSpec {
  match ambient {
    Some(font) => font
    None => label.font_role.font(theme)
  }
}

///|
fn row_label_color(tone : LabelTone, theme : @core.Theme) -> @core.Color {
  match tone {
    Selected => theme.palette.primary
    Normal => theme.palette.foreground
    Muted => theme.palette.muted
  }
}

///|
fn row_label_text_width(
  text_system : @core.TextSystem,
  text : String,
  font : @core.FontSpec,
  direction : @core.LayoutDirection,
) -> Double {
  if text.is_empty() {
    return 0.0
  }
  text_system.measure_text(@core.TextLayoutInput::new(text~, font~, direction~)).size.width
}

///|
/// Where the glyphs start inside the frame. The renderer aligns a text run the
/// same way, so a band placed at `origin` plus a prefix width sits exactly on
/// the characters it marks.
fn row_label_origin(
  align : @core.TextAlign,
  frame : @core.Rect,
  text_width : Double,
) -> Double {
  match align {
    @core.TextAlign::TextStart => frame.origin.x
    @core.TextAlign::TextCenter =>
      frame.origin.x + (frame.size.width - text_width) / 2.0
    @core.TextAlign::TextEnd => frame.origin.x + frame.size.width - text_width
  }
}

///|
fn wider(left : Double, right : Double) -> Double {
  if left > right {
    left
  } else {
    right
  }
}
