///|
/// Pure-data content-addressed stylesheet entry collected during SSR (`Q-02`)
/// and populated by `src/style/` (`Q-03`) without modifying `src/core/` or `src/ssr/`.
#derive(Eq, Debug)
pub(all) struct StyleSheetEntry {
  class_name : String
  css_text : String
  order_tier : Int32
  order_sub : Int32
  order_key : String
}

///|
/// Constructs a `StyleSheetEntry` with optional deterministic cascade ordering fields.
pub fn StyleSheetEntry::new(
  class_name : String,
  css_text : String,
  order_tier~ : Int32 = 0,
  order_sub~ : Int32 = 0,
  order_key~ : String = "",
) -> StyleSheetEntry {
  { class_name, css_text, order_tier, order_sub, order_key, }
}

///|
/// Pure-data stylesheet slot binding stored on `ElementBlueprint`.
/// Participates in unified `ClassComposer` class merging in CSR/SSR/Hydration
/// and feeds `StyleSheetEntry` snapshots into SSR style buckets.
pub(all) enum StyleSheetBinding {
  Static(StyleSheetEntry)
  RxAtom(@delta.Atom[StyleSheetEntry?])
  RxComputed(@delta.Computed[StyleSheetEntry?])
  RxFn(() -> StyleSheetEntry?)
}

///|
priv struct SsrStyleSinkState {
  sinks : Array[(StyleSheetEntry) -> Unit]
}

///|
let ssr_style_sink_state : SsrStyleSinkState = { sinks: [], }

///|
/// Returns `true` while an SSR style collection sink is active on the stack.
pub fn has_active_ssr_style_sink() -> Bool {
  !ssr_style_sink_state.sinks.is_empty()
}

///|
/// Executes `f` with `sink` pushed as the innermost active SSR style collector.
/// Supports checked error propagation (`raise?`) and unconditionally pops `sink`
/// via `defer` on both normal return and error unwind.
pub fn[R] with_ssr_style_sink(
  sink : (StyleSheetEntry) -> Unit,
  f : () -> R raise?,
) -> R raise? {
  ssr_style_sink_state.sinks.push(sink)
  defer ignore(ssr_style_sink_state.sinks.pop())
  f()
}

///|
/// Emits a `StyleSheetEntry` into the active SSR style sink (if any).
/// Outside SSR this is a single empty-check no-op with zero heap allocation.
pub fn emit_ssr_style(entry : StyleSheetEntry) -> Unit {
  let len = ssr_style_sink_state.sinks.length()
  if len > 0 {
    ssr_style_sink_state.sinks[len - 1](entry)
  }
}

///|
priv struct SsrModeState {
  mut depth : Int32
}

///|
let ssr_mode_state : SsrModeState = { depth: 0, }

///|
/// Returns `true` when executing inside `with_ssr_mode`.
/// Used by `LazyComponent` to synchronously emit fallback without triggering `loader`.
pub fn is_ssr_mode() -> Bool {
  ssr_mode_state.depth > 0
}

///|
/// Executes `f` with the synchronous SSR mode nesting counter incremented.
/// Supports checked error propagation (`raise?`) and unconditionally decrements
/// the counter via `defer` on both normal return and error unwind.
pub fn[R] with_ssr_mode(f : () -> R raise?) -> R raise? {
  ssr_mode_state.depth = ssr_mode_state.depth + 1
  defer {
    ssr_mode_state.depth = ssr_mode_state.depth - 1
  }
  f()
}

///|
/// Pure ASCII lowercase helper for HTML tag comparisons without allocations when
/// already lowercase.
pub fn ascii_lower_tag(tag : String) -> String {
  let len = tag.length()
  let mut has_upper = false
  for i = 0; i < len; i = i + 1 {
    let cu = tag.code_unit_at(i)
    if cu >= 65 && cu <= 90 {
      has_upper = true
      break
    }
  }
  if !has_upper {
    return tag
  }
  let buf = StringBuilder()
  for i = 0; i < len; i = i + 1 {
    let cu = tag.code_unit_at(i)
    if cu >= 65 && cu <= 90 {
      buf.write_char((cu.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(cu.to_int().unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn children_have_explicit_table_section(children : Array[ViewNode]) -> Bool {
  for child in children {
    match child {
      ViewNode::Element(bp) =>
        if !bp.is_svg {
          let t = ascii_lower_tag(bp.tag)
          if t == "tbody" ||
            t == "thead" ||
            t == "tfoot" ||
            t == "caption" ||
            t == "colgroup" {
            return true
          }
        }
      ViewNode::Fragment(inner) =>
        if children_have_explicit_table_section(inner) {
          return true
        }
      ViewNode::ContextProvider(cp) =>
        if children_have_explicit_table_section([cp.child]) {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
fn children_have_bare_table_rows(children : Array[ViewNode]) -> Bool {
  for child in children {
    match child {
      ViewNode::Element(bp) =>
        if !bp.is_svg && ascii_lower_tag(bp.tag) == "tr" {
          return true
        }
      ViewNode::RxList(_) | ViewNode::Dynamic(_) | ViewNode::StaticArray(_) =>
        return true
      ViewNode::Fragment(inner) =>
        if children_have_bare_table_rows(inner) {
          return true
        }
      ViewNode::ContextProvider(cp) =>
        if children_have_bare_table_rows([cp.child]) {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
/// Single-source-of-truth predicate shared by `src/ssr/` and `src/hydration/`
/// determining whether a `<table>`'s children require an explicit `<tbody>`
/// wrapper to prevent HTML5 parser implicit `<tbody>` insertion / foster-parenting.
///
/// Returns `true` iff no direct child (penetrating `Fragment` and `ContextProvider`)
/// is an explicit table section (`tbody`/`thead`/`tfoot`/`caption`/`colgroup`) AND
/// at least one child (penetrating `Fragment` and `ContextProvider`) is a bare
/// HTML `<tr>`, `RxList`, `Dynamic`, or `StaticArray`.
pub fn table_needs_tbody_wrap(children : Array[ViewNode]) -> Bool {
  if children_have_explicit_table_section(children) {
    return false
  }
  children_have_bare_table_rows(children)
}

///|
/// Single-source-of-truth HTML5 element text serialization/parsing mode shared
/// across `src/ssr/` and `src/hydration/`.
#derive(Eq, Debug)
pub(all) enum ElementTextMode {
  /// Normal HTML/SVG elements: emit/claim `<!--facet:t-->...<!--facet:/t-->` and `<!--facet:0-->`.
  Normal
  /// HTML RCDATA elements (`textarea`, `title`): escaped text, no `<!--facet:*-->` comments.
  Rcdata
  /// HTML RAWTEXT elements (`style`, `script`, `xmp`, `iframe`, `noembed`, `noframes`, `noscript`):
  /// unescaped raw text guarded against `</<tag>` terminators, no `<!--facet:*-->` comments.
  Rawtext
}

///|
/// Single-source-of-truth HTML5 text mode classifier shared across `src/ssr/`
/// and `src/hydration/`. SVG elements always use `ElementTextMode::Normal`.
pub fn element_text_mode(tag : String, is_svg : Bool) -> ElementTextMode {
  if is_svg {
    return ElementTextMode::Normal
  }
  match ascii_lower_tag(tag) {
    "textarea" | "title" => ElementTextMode::Rcdata
    "style"
    | "script"
    | "xmp"
    | "iframe"
    | "noembed"
    | "noframes"
    | "noscript" => ElementTextMode::Rawtext
    _ => ElementTextMode::Normal
  }
}

///|
/// Single-source-of-truth classification of how an element's children are owned
/// across SSR (`src/ssr/`) and Hydration (`src/core/` `hydrate_element`).
#derive(Eq, Debug)
pub(all) enum ElementChildrenMode {
  /// HTML void element (`br`, `img`, `input`, etc.): no children and no end tag.
  Void
  /// Non-SVG element whose inner HTML is controlled by a static or reactive
  /// `dangerouslySetInnerHTML` attribute binding.
  InnerHtmlControlled
  /// Non-SVG `<textarea>` with empty `bp.children` whose text body is driven by
  /// a `value` binding in `bp.form_bindings` or `bp.attrs`.
  TextareaValueControlled
  /// Normal traversal of `bp.children`.
  NormalChildren
}

///|
fn attr_binding_name(ab : AttrBinding) -> String {
  match ab {
    StaticStr(n, _)
    | StaticOptStr(n, _)
    | StaticBool(n, _)
    | RxStr(n, _)
    | RxStrComputed(n, _)
    | RxOptStr(n, _)
    | RxOptStrComputed(n, _)
    | RxStrFn(n, _)
    | RxBool(n, _)
    | RxBoolComputed(n, _)
    | RxBoolFn(n, _) => n
  }
}

///|
fn attr_binding_is_string_named(ab : AttrBinding, target : String) -> Bool {
  match ab {
    StaticStr(n, _)
    | StaticOptStr(n, _)
    | RxStr(n, _)
    | RxStrComputed(n, _)
    | RxOptStr(n, _)
    | RxOptStrComputed(n, _)
    | RxStrFn(n, _) => n == target
    _ => false
  }
}

///|
fn form_bindings_have_value(bindings : Array[FormBinding]) -> Bool {
  for fb in bindings {
    match fb {
      StaticValue(_)
      | RxValueAtom(_)
      | RxValueOptAtom(_)
      | RxValueComputed(_)
      | RxValueFn(_) => return true
      _ => ()
    }
  }
  false
}

///|
fn form_bindings_shadow_attr_key(
  bindings : Array[FormBinding],
  canonical_key : String,
) -> Bool {
  if canonical_key != "value" &&
    canonical_key != "checked" &&
    canonical_key != "selected" {
    return false
  }
  for fb in bindings {
    match fb {
      StaticValue(_)
      | RxValueAtom(_)
      | RxValueOptAtom(_)
      | RxValueComputed(_)
      | RxValueFn(_)
      | StaticSelectValues(_)
      | RxSelectValuesAtom(_)
      | RxSelectValuesFn(_) => if canonical_key == "value" { return true }
      StaticChecked(_)
      | RxCheckedAtom(_)
      | RxCheckedComputed(_)
      | RxCheckedFn(_) => if canonical_key == "checked" { return true }
      StaticSelected(_)
      | RxSelectedAtom(_)
      | RxSelectedComputed(_)
      | RxSelectedFn(_) => if canonical_key == "selected" { return true }
    }
  }
  false
}

///|
/// Single-source-of-truth predicate returning `true` when `self` is a non-SVG
/// HTML `<select>` whose selection is controlled by a `value` or `select_values`
/// binding in `self.form_bindings` or `self.attrs`.
pub fn ElementBlueprint::is_controlled_select(self : ElementBlueprint) -> Bool {
  if self.is_svg || ascii_lower_tag(self.tag) != "select" {
    return false
  }
  if form_bindings_shadow_attr_key(self.form_bindings, "value") {
    return true
  }
  for ab in self.attrs {
    if attr_binding_is_string_named(ab, "value") {
      return true
    }
  }
  false
}

///|
/// Single-source-of-truth derivation determining whether an element's children
/// are skipped/owned by HTML void semantics, `dangerouslySetInnerHTML`, or
/// `<textarea>` controlled `value` (from `form_bindings` or `attrs`).
///
/// Shared by `src/ssr/` (`serialize_element`) and `src/core/` (`hydrate_element`).
pub fn ElementBlueprint::children_mode(
  self : ElementBlueprint,
) -> ElementChildrenMode {
  if !self.is_svg {
    let tag_lower = ascii_lower_tag(self.tag)
    if @dom.is_void_html_tag(tag_lower) {
      return ElementChildrenMode::Void
    }
    for ab in self.attrs {
      if attr_binding_is_string_named(ab, "dangerouslySetInnerHTML") {
        return ElementChildrenMode::InnerHtmlControlled
      }
    }
    if tag_lower == "textarea" && self.children.is_empty() {
      if form_bindings_have_value(self.form_bindings) {
        return ElementChildrenMode::TextareaValueControlled
      }
      for ab in self.attrs {
        if attr_binding_is_string_named(ab, "value") {
          return ElementChildrenMode::TextareaValueControlled
        }
      }
    }
  }
  ElementChildrenMode::NormalChildren
}

///|
/// Single-source-of-truth canonical DOM/HTML attribute key normalization shared
/// across `src/core/`, `src/ssr/`, and `src/hydration/`.
///
/// Normalizes:
/// - `class` / `className` -> `"class"`
/// - HTML `htmlFor` -> `"for"`
/// - SVG `xlink:*` / `xlinkHref` -> `"xlink:<local>"`
/// - SVG camelCase presentation attrs (`strokeWidth` -> `"stroke-width"`, etc.)
/// - All other attribute names unchanged.
pub fn canonical_attr_key(name : String, is_svg : Bool) -> String {
  if @dom.is_class_attr(name) {
    return "class"
  }
  if is_svg {
    match @dom.strip_xlink_prefix(name) {
      Some(local_name) => "xlink:" + local_name
      None => @dom.normalize_svg_attr_name(name)
    }
  } else if name == "htmlFor" {
    "for"
  } else {
    name
  }
}

///|
/// Single-source-of-truth shadowing predicate determining whether a static
/// attribute at `self.attrs[attr_index]` is shadowed or overlaid by:
/// - `self.classes` / `self.style_sheets` (for canonical `"class"`),
/// - a later binding in `self.attrs` with the same `canonical_attr_key`,
/// - `self.styles` (for canonical `"style"`), or
/// - `self.form_bindings` (for canonical `"value"`, `"checked"`, or `"selected"`).
pub fn ElementBlueprint::is_static_attr_shadowed(
  self : ElementBlueprint,
  attr_index : Int32,
) -> Bool {
  let len = self.attrs.length()
  if attr_index < 0 || attr_index >= len {
    return false
  }
  let target_key = canonical_attr_key(
    attr_binding_name(self.attrs[attr_index]),
    self.is_svg,
  )
  if target_key == "class" &&
    (!self.classes.is_empty() || !self.style_sheets.is_empty()) {
    return true
  }
  if target_key == "style" && !self.styles.is_empty() {
    return true
  }
  if form_bindings_shadow_attr_key(self.form_bindings, target_key) {
    return true
  }
  for j = attr_index + 1; j < len; j = j + 1 {
    if canonical_attr_key(attr_binding_name(self.attrs[j]), self.is_svg) ==
      target_key {
      return true
    }
  }
  false
}

///|
/// Single-source-of-truth mapping from each of the 5 non-root host-slot closing
/// anchor labels to its 1:1 balanced SSR opening marker (`<!--facet:*-->`).
///
/// Shared by `src/ssr/`, `src/core/`, and `src/hydration/`:
/// - `"computed node"`  <-> `"facet:d"` (`Dynamic` structure branch)
/// - `"rx list item"`   <-> `"facet:r"` (`RxList` non-element row)
/// - `"array item"`     <-> `"facet:a"` (`StaticArray` non-text item)
/// - `"reusable"`       <-> `"facet:u"` (`Reusable` live inner slot)
/// - `"unhandledChild"` <-> `"facet:c"` (children-list composite host slot)
pub fn ssr_slot_open_marker(close_anchor : String) -> String? {
  match close_anchor {
    "computed node" => Some("facet:d")
    "rx list item" => Some("facet:r")
    "array item" => Some("facet:a")
    "reusable" => Some("facet:u")
    "unhandledChild" => Some("facet:c")
    _ => None
  }
}

///|
/// Single-source-of-truth inverse mapping from an SSR balanced host-slot
/// opening marker (`"facet:d"`, `"facet:r"`, `"facet:a"`, `"facet:u"`,
/// `"facet:c"`) to its paired closing anchor label.
pub fn ssr_slot_close_anchor(open_marker : String) -> String? {
  match open_marker {
    "facet:d" => Some("computed node")
    "facet:r" => Some("rx list item")
    "facet:a" => Some("array item")
    "facet:u" => Some("reusable")
    "facet:c" => Some("unhandledChild")
    _ => None
  }
}
