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
