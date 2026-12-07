///|
/// Outcome of attempting to claim an existing DOM element during Hydration.
pub(all) enum ClaimElementResult {
  /// Matched an existing DOM element in place (preserving instance identity).
  Claimed(@dom.DomElement)
  /// Element mismatched; `HydrateAdapter` has already reported the mismatch,
  /// removed any mismatched node, and expects `src/core` to CSR-materialize the
  /// element subtree and insert it into `parent` before `ref_node` (`None` = append).
  FallbackInsertBefore(@dom.DomNode, @dom.DomNode?)
}

///|
/// Outcome of entering one of the 5 balanced SSR non-root host slots
/// (`computed node`, `rx list item`, `array item`, `reusable`, `unhandledChild`)
/// during Hydration.
pub(all) enum SlotEnter {
  /// Matched (or anchor-less) slot: `HydrateAdapter` stripped any opening
  /// `<!--facet:*-->` marker and recorded its balanced closing bound on the
  /// current frame's slot stack, returning a stack mark for `exit_slot(mark)`
  /// cleanup on early abort; caller proceeds with normal hydration claiming.
  Hydrate(Int32)
  /// SSR rendered an unbracketed incompatible unit (e.g. Text in a Dynamic
  /// structure branch, CompactElementHost in a non-element RxList row, or a
  /// plain Element/Text/Dynamic/Empty in an `unhandledChild`/`array item`/
  /// `reusable` slot): `HydrateAdapter` has already reported `TagMismatch` and
  /// removed that unit; caller should locally CSR-mount this slot before
  /// `(parent, ref_node)`.
  FallbackCsr(@dom.DomNode, @dom.DomNode?)
}

///|
/// Outcome of resolving a `Portal` target container during Hydration.
pub(all) enum PortalHydrateTarget {
  /// Claim existing SSR DOM inside `container` using a dedicated portal adapter.
  Claim(@dom.DomElement, &HydrateAdapter)
  /// Target container exists and should be mounted via pure CSR fallback.
  FallbackCsr(@dom.DomElement)
  /// Target container could not be resolved; error/mismatch has been reported.
  Missing(String)
}

///|
/// Minimal cursor-claiming interface implemented by `src/hydration/` and driven
/// by `src/core/` during `Root::hydrate_with`.
///
/// Reuses all flat `Host` implementations and `RetainedDiagnostics` accounting in
/// `src/core/` with zero code duplication and zero steady-state CSR overhead.
pub(open) trait HydrateAdapter {
  /// Claims an element matching `(tag, is_svg)` (optionally anchored by static `expected_id`).
  fn claim_element(Self, tag : String, is_svg : Bool, expected_id : String?) -> ClaimElementResult
  /// Verifies a static attribute on a claimed element before CSR sync overwrites it.
  fn verify_static_attr(
    Self,
    el : @dom.DomElement,
    name : String,
    expected : String?,
    is_svg : Bool,
  ) -> Unit
  /// Verifies a static boolean attribute on a claimed element before CSR sync overwrites it.
  fn verify_static_bool_attr(
    Self,
    el : @dom.DomElement,
    name : String,
    expected : Bool,
    is_svg : Bool,
  ) -> Unit
  /// Verifies a static composed class string on a claimed element before CSR sync overwrites it.
  fn verify_static_class(
    Self,
    el : @dom.DomElement,
    expected : String,
    is_svg : Bool,
  ) -> Unit
  /// Enters a claimed element's child list to begin claiming its children.
  fn enter_element(Self, el : @dom.DomElement, tag : String, is_svg : Bool) -> Unit
  /// Enters the explicit/implicit `<tbody>` inside a `<table>` satisfying
  /// `table_needs_tbody_wrap(bp.children)`. Returns `true` if a `<tbody>` frame
  /// was entered (must be paired with `exit_table_tbody`), or `false` if absent.
  fn enter_table_tbody(Self, table_el : @dom.DomElement) -> Bool
  /// Exits the `<tbody>` frame entered by `enter_table_tbody`.
  fn exit_table_tbody(Self) -> Unit
  /// Exits the current element's child list and cleans up trailing orphan nodes.
  fn exit_element(Self) -> Unit
  /// Claims a text unit (stripping `<!--facet:t-->`/`<!--facet:/t-->` or
  /// replacing `<!--facet:0-->` in Normal mode; raw text in RCDATA/RAWTEXT mode),
  /// self-healing on mismatch.
  fn claim_text(Self, expected : String) -> @dom.DomText
  /// Claims a structural comment anchor with exact data `expected`, or reports
  /// `CommentAnchorMissing` and inserts a fresh comment at the current cursor.
  fn claim_comment(Self, expected : String) -> @dom.DomNode
  /// Reconciles the tail of an `RxList` up to `<!--anchor_label-->`: removes extra
  /// SSR rows (reporting `ListLengthMismatch`) and claims/inserts the anchor.
  fn reconcile_rx_list_tail(Self, anchor_label : String) -> @dom.DomNode
  /// Enters one of the 5 balanced non-root host slots (looked up via
  /// `ssr_slot_open_marker(close_anchor)`): strips its `<!--facet:*-->` opening
  /// marker and pushes its balanced closing bound onto the frame's slot stack
  /// (`SlotEnter::Hydrate(mark)`), or detects an incompatible unbracketed SSR
  /// unit and returns `SlotEnter::FallbackCsr` for local CSR mount.
  fn enter_slot(Self, close_anchor : String) -> SlotEnter = _
  /// Releases any unconsumed slot bounds above `mark` if hydration aborts early
  /// (e.g. synchronous reentrant self-destroy during claiming). Idempotent when
  /// the slot was already closed normally via `claim_comment`.
  fn exit_slot(Self, mark : Int32) -> Unit = _
  /// Claims a `FunctionHost` text branch, self-healing if SSR rendered a
  /// structure branch (`<!--facet:d-->...<!--computed node-->[<!--facet:0-->]`) in this slot.
  fn claim_function_text(Self, expected : String, anchor_label : String?) -> @dom.DomText = _
  /// Returns `true` if the current cursor is already sitting at `<!--expected-->`.
  fn is_at_comment(Self, expected : String) -> Bool
  /// Returns `(parent, ref_node)` at the current cursor for local CSR insertion.
  fn current_insertion_point(Self) -> (@dom.DomNode, @dom.DomNode?)
  /// Reports an `RxList` length mismatch when SSR rendered fewer rows than client.
  fn report_list_length_mismatch(
    Self,
    expected_count : Int32,
    actual_count : Int32,
  ) -> Unit
  /// Resolves a `Portal` container and returns its hydration strategy.
  fn resolve_portal_container(Self, export_key : String?, target : PortalTarget) -> PortalHydrateTarget
  /// Finalizes root hydration (cleans container leading/trailing orphan nodes
  /// outside `[first_node .. root_placeholder]`, preserving `<style data-facet-ssr>`).
  fn finish_root(
    Self,
    first_node : @dom.DomNode,
    root_placeholder : @dom.DomNode,
  ) -> Unit
}

///|
impl HydrateAdapter with fn enter_slot(_self, _close_anchor) {
  SlotEnter::Hydrate(-1)
}

///|
impl HydrateAdapter with fn exit_slot(_self, _mark) {
  ()
}

///|
impl HydrateAdapter with fn claim_function_text(self, expected, _anchor_label) {
  self.claim_text(expected)
}

///|
/// Extracts the effective static `id` attribute (if any) from `attrs` for
/// hydration element matching. Returns `None` if no static `id` is present or
/// if overridden by a reactive `id` binding / `None`.
pub fn extract_static_id(attrs : Array[AttrBinding]) -> String? {
  let mut found : String? = None
  for ab in attrs {
    match ab {
      StaticStr(name, v) =>
        if name == "id" {
          found = if v != "" { Some(v) } else { None }
        }
      StaticOptStr(name, v) =>
        if name == "id" {
          found = match v {
            Some(s) if s != "" => Some(s)
            _ => None
          }
        }
      RxStr(name, _)
      | RxStrComputed(name, _)
      | RxOptStr(name, _)
      | RxOptStrComputed(name, _)
      | RxStrFn(name, _) => if name == "id" { found = None }
      _ => ()
    }
  }
  found
}
