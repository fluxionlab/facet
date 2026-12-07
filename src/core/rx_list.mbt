// ---------------------------------------------------------------------------
// CompactElementHost (100% zero-comment fast path for single-element list rows)
// ---------------------------------------------------------------------------

///|
/// Flat zero-comment Host for single-element `RxList` rows (`ViewNode::Element`).
///
/// - Allocates NO `<!--rx list item-->` comment anchor (`first_node() == last_node() == element`).
/// - Reuses the exact same `materialize_element` / `schedule_element_refs` pipeline as `StaticHost`.
/// - Propagates `force_handle_element()` from any child host (e.g. an inner `ReusableHost`).
/// - Matches `StaticHost::detach_own_refs()` and deterministic teardown semantics.
pub struct CompactElementHost {
  priv element : @dom.DomNode
  priv bindings : Array[LightBindingEffect]?
  priv listeners : Array[BoundEventListener]?
  priv child_hosts : Array[&Host]?
  priv refs : Array[AttachedElementRef]?
  priv mut refs_detached : Bool
  priv attach_cancels : Array[() -> Unit]?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn mount_compact_element_host(
  ctx : MountCtx,
  bp : ElementBlueprint,
  frag_node : @dom.DomNode,
) -> CompactElementHost {
  let diag_epoch = track_host_created(HostKind::CompactElementHost)
  let collector = StaticResourceCollector::new()
  let mut el_opt : @dom.DomElement? = None
  let mat_err = @dom.run_catching_abort(fn() {
    el_opt = Some(materialize_element(ctx, bp, collector))
  })
  match mat_err {
    Some(msg) => {
      collector.cleanup_on_abort()
      track_host_destroyed(HostKind::CompactElementHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  let el = el_opt.unwrap()
  let element = el.as_node()
  frag_node.append_child(element)
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  {
    element,
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    refs_detached: false,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
}

///|
pub impl Host for CompactElementHost with fn first_node(self) {
  self.element
}

///|
pub impl Host for CompactElementHost with fn last_node(self) {
  self.element
}

///|
pub impl Host for CompactElementHost with fn force_handle_element(self) {
  match self.child_hosts {
    Some(hosts) => {
      for h in hosts {
        if h.force_handle_element() {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
pub impl Host for CompactElementHost with fn detach_own_refs(self) {
  if !self.refs_detached {
    self.refs_detached = true
    match self.refs {
      Some(refs) =>
        for r in refs {
          detach_element_ref(r)
        }
      None => ()
    }
  }
  match self.child_hosts {
    Some(hosts) =>
      for h in hosts {
        h.detach_own_refs()
      }
    None => ()
  }
}

///|
pub impl Host for CompactElementHost with fn has_lifecycle_cleanup(self) {
  match self.child_hosts {
    Some(hosts) => {
      for h in hosts {
        if h.has_lifecycle_cleanup() {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
pub impl Host for CompactElementHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::CompactElementHost, self.diag_epoch)
  let mut unhandled_error : String? = None
  match self.attach_cancels {
    Some(cancels) =>
      for c in cancels {
        c()
      }
    None => ()
  }
  match self.bindings {
    Some(bindings) =>
      for b in bindings {
        match @dom.run_catching_abort(fn() { b.dispose() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    None => ()
  }
  match self.listeners {
    Some(listeners) =>
      for l in listeners {
        l.el.remove_event_listener(l.event_name, l.capture, l.handle)
        track_dom_listener_destroyed(l.diag_epoch)
      }
    None => ()
  }
  match self.child_hosts {
    Some(hosts) =>
      for h in hosts {
        match
          @dom.run_catching_abort(fn() { h.destroy(!h.force_handle_element()) }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    None => ()
  }
  if !self.refs_detached {
    self.refs_detached = true
    match self.refs {
      Some(refs) =>
        for r in refs {
          detach_element_ref(r)
        }
      None => ()
    }
  }
  if !parent_handle {
    self.element.remove()
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

// ---------------------------------------------------------------------------
// O(k log k) Longest Increasing Subsequence (LIS) for minimal DOM reorder moves
// ---------------------------------------------------------------------------

///|
/// Returns the ascending indices of a longest strictly increasing subsequence
/// of `sequence` in O(n log n) time.
fn longest_increasing_subsequence_indices(
  sequence : Array[Int32],
) -> Array[Int32] {
  let n = sequence.length()
  if n == 0 {
    return []
  }
  let predecessors : Array[Int32] = Array::make(n, -1)
  let tails : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let value = sequence[i]
    let mut low = 0
    let mut high = tails.length()
    while low < high {
      let mid = (low + high) / 2
      if sequence[tails[mid]] < value {
        low = mid + 1
      } else {
        high = mid
      }
    }
    if low > 0 {
      predecessors[i] = tails[low - 1]
    }
    if low == tails.length() {
      tails.push(i)
    } else {
      tails[low] = i
    }
  }
  let lis_len = tails.length()
  let result : Array[Int32] = Array::make(lis_len, 0)
  let mut current = tails[lis_len - 1]
  for k = lis_len - 1; k >= 0; k = k - 1 {
    result[k] = current
    current = predecessors[current]
  }
  result
}

// ---------------------------------------------------------------------------
// Host-Decoupled RxListBlueprint & Public Constructors
// ---------------------------------------------------------------------------

///|
/// Host-decoupled, type-erased blueprint for an `@delta.RxList[T]` view.
///
/// Constructing an `RxListBlueprint` performs zero DOM operations and allocates
/// zero intermediate derived `RxList`s, `@delta` atoms, or subscriptions.
/// Usable in Node, `native`, `wasm-gc`, and future DOM-free SSR via
/// `peek_length()` and `peek_views()`.
pub struct RxListBlueprint {
  priv peek_len_fn : () -> Int32
  priv peek_views_fn : () -> Array[ViewNode]
  priv mount_fn : (MountCtx, @dom.DomNode) -> RxListHost
  priv hydrate_fn : (MountCtx, &HydrateAdapter, String) -> (
    RxListHost,
    @dom.DomNode,
  )
}

///|
/// Returns the current item count of the underlying `RxList` without tracking
/// or touching DOM.
pub fn RxListBlueprint::peek_length(self : RxListBlueprint) -> Int32 {
  (self.peek_len_fn)()
}

///|
/// Evaluates the current row `ViewNode` blueprints without creating any DOM
/// nodes, intermediate `RxList`, or `@delta` subscriptions. For indexed lists,
/// passes zero-cost `@delta.fixed_atom(index)` so zero Arena slots are allocated.
pub fn RxListBlueprint::peek_views(self : RxListBlueprint) -> Array[ViewNode] {
  (self.peek_views_fn)()
}

///|
/// Creates a host-decoupled `ViewNode::RxList` directly driven by `list`'s
/// `ListPatch` stream (zero intermediate derived `RxList`).
///
/// Whenever `render(item)` returns `ViewNode::Element(_)`, `RxListHost` 100%
/// materializes a zero-comment `CompactElementHost`.
pub fn[T] rx_list(
  list : @delta.RxList[T],
  render : (T) -> ViewNode,
) -> ViewNode {
  let render_row = fn(item : T, _idx : @delta.Atom[Int32]?) -> ViewNode {
    render(item)
  }
  ViewNode::RxList({
    peek_len_fn: fn() { list.peek_length() },
    peek_views_fn: fn() {
      let items = list.peek_array()
      let views : Array[ViewNode] = Array(capacity=items.length())
      for item in items {
        views.push(render(item))
      }
      views
    },
    mount_fn: fn(ctx, placeholder) {
      mount_rx_list_typed(ctx, list, false, render_row, placeholder)
    },
    hydrate_fn: fn(ctx, adapter, anchor_label) {
      mount_rx_list_typed_hydrate(
        ctx, adapter, list, false, render_row, anchor_label,
      )
    },
  })
}

///|
/// Creates a host-decoupled `ViewNode::RxList` passing each row a reactive
/// `@delta.Atom[Int32]` index owned by that row's `OwnerScope` and kept
/// synchronized across `Splice`, `Reorder`, and `ReplaceAll`.
pub fn[T] rx_list_indexed(
  list : @delta.RxList[T],
  render : (T, @delta.Atom[Int32]) -> ViewNode,
) -> ViewNode {
  let render_row = fn(item : T, idx_opt : @delta.Atom[Int32]?) -> ViewNode {
    match idx_opt {
      Some(idx) => render(item, idx)
      None => render(item, @delta.fixed_atom(0))
    }
  }
  ViewNode::RxList({
    peek_len_fn: fn() { list.peek_length() },
    peek_views_fn: fn() {
      let items = list.peek_array()
      let len = items.length()
      let views : Array[ViewNode] = Array(capacity=len)
      for i = 0; i < len; i = i + 1 {
        views.push(render(items[i], @delta.fixed_atom(i)))
      }
      views
    },
    mount_fn: fn(ctx, placeholder) {
      mount_rx_list_typed(ctx, list, true, render_row, placeholder)
    },
    hydrate_fn: fn(ctx, adapter, anchor_label) {
      mount_rx_list_typed_hydrate(
        ctx, adapter, list, true, render_row, anchor_label,
      )
    },
  })
}

///|
/// Creates a host-decoupled `ViewNode::RxList` directly from an
/// `@delta.RxList[ViewNode]`.
pub fn rx_list_views(list : @delta.RxList[ViewNode]) -> ViewNode {
  rx_list(list, fn(v) { v })
}

// ---------------------------------------------------------------------------
// RxListHost (Direct ListPatch-driven Host with row OwnerScopes & LIS reorder)
// ---------------------------------------------------------------------------

///|
priv struct RxListRow {
  host : &Host
  mut scope : @delta.OwnerScope?
  mut index_atom : @delta.Atom[Int32]?
}

///|
/// Returns `true` when this row cannot be bulk-removed before `destroy(true)`:
/// either it contains a `ReusableHost` (`force_handle_element`), a descendant
/// component/dynamic lifecycle cleanup (`has_lifecycle_cleanup`), or a
/// user-populated row `OwnerScope`.
fn RxListRow::needs_individual_destroy(self : RxListRow) -> Bool {
  self.host.force_handle_element() ||
  self.host.has_lifecycle_cleanup() ||
  self.scope is Some(_)
}

///|
fn RxListRow::destroy(self : RxListRow, parent_handle : Bool) -> Unit {
  let mut unhandled_error : String? = None
  match @dom.run_catching_abort(fn() { self.host.destroy(parent_handle) }) {
    Some(msg) => unhandled_error = Some(msg)
    None => ()
  }
  match self.scope {
    Some(sc) => {
      self.scope = None
      match @dom.run_catching_abort(fn() { sc.dispose() }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    }
    None => ()
  }
  match self.index_atom {
    Some(atom) => {
      self.index_atom = None
      atom.dispose()
    }
    None => ()
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

///|
/// Flat Host directly subscribing to `@delta.RxList::on_change` (`ListPatch`
/// stream) with zero intermediate derived `RxList`.
///
/// - Uses `CompactElementHost` (zero comment nodes) for 100% of single-element rows.
/// - Manages per-row `OwnerScope`s (immediately reclaimed when empty).
/// - Handles `Splice`, `SetAt`, `Reorder` (O(k log k) LIS minimal DOM moves),
///   `Clear`, and `ReplaceAll`.
/// - Propagates `force_handle_element()` from any row host (e.g. `ReusableHost`).
/// - Performs O(N) DOM order invariant checks only when `is_dev_diagnostics_enabled()`.
pub struct RxListHost {
  priv rt : @delta.Runtime
  priv root : Root
  priv render_gen : RenderGeneration
  priv placeholder : @dom.DomNode
  priv context_env : ContextFrame?
  priv has_index_atoms : Bool
  priv peek_data_len : () -> Int32
  priv mut rows : Array[RxListRow]
  priv mut subscription : @delta.PatchSubscription?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn RxListHost::is_dead(self : RxListHost) -> Bool {
  self.destroyed || !self.render_gen.alive
}

///|
/// Returns the number of currently mounted rows.
pub fn RxListHost::row_count(self : RxListHost) -> Int32 {
  self.rows.length()
}

///|
fn report_list_invariant_error(root : Root, message : String) -> Unit {
  if !root.dispatch_error(message) {
    abort(message)
  }
}

///|
/// Checks in O(parent.child_count) that `first` precedes or equals `last`
/// within `parent`'s direct children. Used only when `is_dev_diagnostics_enabled()`.
/// Returns `Some(error_message)` on violation without aborting prematurely so
/// callers can finish destroying rows and DOM before reporting/aborting.
fn RxListHost::assert_range_ordered_in_parent(
  _self : RxListHost,
  parent : @dom.DomNode,
  first : @dom.DomNode,
  last : @dom.DomNode,
) -> String? {
  if first.same_node(last) {
    return None
  }
  let kids = parent.child_nodes()
  let mut found_first = false
  for kid in kids {
    if !found_first {
      if kid.same_node(first) {
        found_first = true
      } else if kid.same_node(last) {
        return Some(
          "RxListHost invariant broken: deletion range end appears before range start in DOM",
        )
      }
    } else if kid.same_node(last) {
      return None
    }
  }
  Some(
    "RxListHost invariant broken: deletion range endpoints are not reachable in DOM parent",
  )
}

///|
/// Development-mode invariant verifier (called after each patch batch only when
/// `is_dev_diagnostics_enabled()` is `true`):
/// 1. `self.rows.length() == list.peek_length()`
/// 2. Every row's `[first_node .. last_node]` interval is present in `parent`,
///    internally ordered, strictly follows the previous row, and precedes
///    `self.placeholder`.
fn RxListHost::assert_list_invariants(
  self : RxListHost,
  check_len : Bool,
) -> Unit {
  let row_len = self.rows.length()
  if check_len {
    let data_len = (self.peek_data_len)()
    if row_len != data_len {
      report_list_invariant_error(
        self.root,
        "RxListHost invariant broken: row count (" +
        row_len.to_string() +
        ") != list.peek_length() (" +
        data_len.to_string() +
        ")",
      )
      return
    }
  }
  match self.placeholder.parent_node() {
    None => ()
    Some(parent) => {
      let kids = parent.child_nodes()
      let klen = kids.length()
      let mut cursor = 0
      for i = 0; i < row_len; i = i + 1 {
        let row_host = self.rows[i].host
        let first = row_host.first_node()
        let last = row_host.last_node()
        let first_in_parent = match first.parent_node() {
          Some(p) => p.same_node(parent)
          None => false
        }
        let last_in_parent = match last.parent_node() {
          Some(p) => p.same_node(parent)
          None => false
        }
        if !first_in_parent || !last_in_parent {
          report_list_invariant_error(
            self.root,
            "RxListHost invariant broken: row " +
            i.to_string() +
            " is detached from the list parent",
          )
          return
        }
        let mut found_first = false
        while cursor < klen {
          if kids[cursor].same_node(first) {
            found_first = true
            break
          }
          cursor = cursor + 1
        }
        if !found_first {
          report_list_invariant_error(
            self.root,
            "RxListHost invariant broken: row " +
            i.to_string() +
            " appears out of order before its predecessor in DOM",
          )
          return
        }
        if !first.same_node(last) {
          let mut found_last = false
          cursor = cursor + 1
          while cursor < klen {
            if kids[cursor].same_node(last) {
              found_last = true
              break
            }
            cursor = cursor + 1
          }
          if !found_last {
            report_list_invariant_error(
              self.root,
              "RxListHost invariant broken: row " +
              i.to_string() +
              " last_node appears before first_node in DOM",
            )
            return
          }
        }
        cursor = cursor + 1
      }
      let mut found_ph = false
      while cursor < klen {
        if kids[cursor].same_node(self.placeholder) {
          found_ph = true
          break
        }
        cursor = cursor + 1
      }
      if !found_ph {
        report_list_invariant_error(
          self.root,
          "RxListHost invariant broken: list placeholder appears before rendered rows in DOM",
        )
      }
    }
  }
}

///|
fn build_fallback_empty_rows(len : Int32) -> (@dom.DomNode, Array[RxListRow]) {
  let frag = @dom.create_document_fragment()
  let frag_node = frag.as_node()
  let rows : Array[RxListRow] = Array(capacity=len)
  for _i = 0; _i < len; _i = _i + 1 {
    let empty_node = @dom.create_comment("empty").as_node()
    frag_node.append_child(empty_node)
    let h = mount_empty_host(empty_node, Some(empty_node)) as &Host
    rows.push({ host: h, scope: None, index_atom: None, })
  }
  (frag_node, rows)
}

///|
priv enum RowBatchResult {
  Mounted(@dom.DomNode, Array[RxListRow])
  Dead
  FailedFallback(@dom.DomNode, Array[RxListRow], String?)
}

///|
fn[T] mount_rx_list_row(
  ctx : MountCtx,
  item : T,
  index : Int32,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  frag_node : @dom.DomNode,
) -> Result[RxListRow, String] {
  // Allocate index_atom outside row_scope (owned directly by RxListRow) so pure
  // indexed rows with zero user scope allocations reclaim row_scope immediately
  // and remain eligible for O(1) bulk DOM removal.
  let idx_atom : @delta.Atom[Int32]? = if indexed {
    Some(ctx.rt.without_owner(fn() { @delta.atom(ctx.rt, index) }))
  } else {
    None
  }
  let row_scope = ctx.rt.create_detached_scope()
  let mut view_opt : ViewNode? = None
  let render_err = ctx.rt.untrack(fn() {
    ctx.rt.with_scope(row_scope, fn() {
      @dom.run_catching_abort(fn() { view_opt = Some(render(item, idx_atom)) })
    })
  })
  match render_err {
    Some(msg) => {
      ignore(@dom.run_catching_abort(fn() { row_scope.dispose() }))
      match idx_atom {
        Some(a) => a.dispose()
        None => ()
      }
      return Err(msg)
    }
    None => ()
  }
  let view = view_opt.unwrap()
  let kept_scope : @delta.OwnerScope? = if ctx.rt.is_scope_empty(row_scope.id()) {
    row_scope.dispose()
    None
  } else {
    Some(row_scope)
  }
  let mut host_opt : &Host? = None
  let mut row_ph_opt : @dom.DomNode? = None
  let mount_err = match view {
    ViewNode::Element(el_bp) =>
      ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          host_opt = Some(
            mount_compact_element_host(ctx, el_bp, frag_node) as &Host,
          )
        })
      })
    _ => {
      let row_ph = @dom.create_comment("rx list item").as_node()
      row_ph_opt = Some(row_ph)
      frag_node.append_child(row_ph)
      ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          host_opt = Some(mount_view(ctx, view, row_ph))
        })
      })
    }
  }
  match mount_err {
    Some(msg) => {
      match row_ph_opt {
        Some(ph) => ph.remove()
        None => ()
      }
      match kept_scope {
        Some(sc) => ignore(@dom.run_catching_abort(fn() { sc.dispose() }))
        None => ()
      }
      match idx_atom {
        Some(a) => a.dispose()
        None => ()
      }
      return Err(msg)
    }
    None => ()
  }
  Ok({ host: host_opt.unwrap(), scope: kept_scope, index_atom: idx_atom, })
}

///|
/// Single source of truth for mounting a batch of rows into a DocumentFragment
/// with reentrant `host.is_dead()` guard and row-render abort isolation (used by
/// initial mount, `Splice`, `SetAt`, and `ReplaceAll`).
///
/// - If mounting any row triggers synchronous destruction of `host`, destroys
///   every row mounted so far in this batch and returns `Dead`.
/// - If any row's `render` or view materialization aborts, immediately disposes
///   the failed row's `row_scope`/`idx_atom`, destroys every previously mounted
///   row in this batch, dispatches to `host.root.dispatch_error(...)`, and
///   returns `len` fallback empty rows so `host.rows.length()` and DOM order
///   invariants remain intact for subsequent recovery mutations.
fn[T] mount_rx_list_rows_guarded(
  host : RxListHost,
  row_ctx : MountCtx,
  items : Array[T],
  start_index : Int32,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
) -> RowBatchResult {
  let len = items.length()
  let frag = @dom.create_document_fragment()
  let frag_node = frag.as_node()
  let new_rows : Array[RxListRow] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    if host.is_dead() {
      for r in new_rows {
        ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
      }
      return RowBatchResult::Dead
    }
    match
      mount_rx_list_row(
        row_ctx,
        items[i],
        start_index + i,
        indexed,
        render,
        frag_node,
      ) {
      Err(msg) => {
        for r in new_rows {
          ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
        }
        let full_msg = "RxListHost row render error: " + msg
        let handled = host.root.dispatch_error(full_msg)
        // DEF-02: if `on_error` synchronously destroyed the Root/RxListHost,
        // never allocate fallback EmptyHosts that would leak after teardown.
        if host.is_dead() {
          return RowBatchResult::Dead
        }
        let unhandled : String? = if handled { None } else { Some(full_msg) }
        let (fb_frag, fb_rows) = build_fallback_empty_rows(len)
        return RowBatchResult::FailedFallback(fb_frag, fb_rows, unhandled)
      }
      Ok(row) => {
        new_rows.push(row)
        if host.is_dead() {
          for r in new_rows {
            ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
          }
          return RowBatchResult::Dead
        }
      }
    }
  }
  RowBatchResult::Mounted(frag_node, new_rows)
}

///|
/// Single source of truth for tearing down a contiguous slice of `RxListRow`s
/// (used by `Splice`, `Clear`, `ReplaceAll`, and `RxListHost::destroy(false)`).
///
/// - Takes O(1) `replaceChildren`/`clear_children` or single `delete_node_range`
///   ONLY when every removed row has `!needs_individual_destroy()` (pure
///   `CompactElementHost` / primitive / atom rows with no component cleanups,
///   no `ReusableHost`, and no user `row.scope`).
/// - Otherwise destroys each row individually with `row.destroy(false)` so
///   every component cleanup runs while DOM is still connected
///   (`is_connected() == true`) and refs are valid, `ReusableHost` rescues its
///   range, and cleanup-time DOM mutations leave zero orphan nodes.
fn RxListHost::destroy_rows_and_dom(
  self : RxListHost,
  deleted_rows : Array[RxListRow],
  all_rows_removed : Bool,
  include_placeholder : Bool,
) -> Unit {
  if deleted_rows.is_empty() {
    if include_placeholder {
      self.placeholder.remove()
    }
    return
  }
  let mut can_bulk_remove = true
  for row in deleted_rows {
    if row.needs_individual_destroy() {
      can_bulk_remove = false
      break
    }
  }
  let mut range_err : String? = None
  if can_bulk_remove {
    let first_node = deleted_rows[0].host.first_node()
    let last_node = if include_placeholder {
      self.placeholder
    } else {
      deleted_rows[deleted_rows.length() - 1].host.last_node()
    }
    match (first_node.parent_node(), last_node.parent_node()) {
      (Some(p1), Some(p2)) if p1.same_node(p2) => {
        range_err = if is_dev_diagnostics_enabled() {
          self.assert_range_ordered_in_parent(p1, first_node, last_node)
        } else {
          None
        }
        if range_err is None {
          let ph_same_parent = match self.placeholder.parent_node() {
            Some(pp) => pp.same_node(p1)
            None => false
          }
          let is_sole_content = all_rows_removed &&
            ph_same_parent &&
            self.placeholder.next_sibling() is None &&
            first_node.previous_sibling() is None
          if is_sole_content {
            if include_placeholder {
              p1.clear_children()
            } else {
              p1.replace_children_with_node(self.placeholder)
            }
            let mut unhandled_row_err : String? = None
            for row in deleted_rows {
              match @dom.run_catching_abort(fn() { row.destroy(true) }) {
                Some(msg) =>
                  if unhandled_row_err is None {
                    unhandled_row_err = Some(msg)
                  }
                None => ()
              }
            }
            match unhandled_row_err {
              Some(msg) => abort(msg)
              None => ()
            }
            return
          } else if is_range_reachable(first_node, last_node) {
            // Only take bulk delete_node_range when [first_node..last_node] is
            // actually ordered; otherwise fall through to individual row.destroy(false)
            // so inverted multi-node Fragment rows remove all interior children (DEF-01).
            @dom.delete_node_range(first_node, last_node)
            let mut unhandled_row_err : String? = None
            for row in deleted_rows {
              let still_in_dom = row.host.first_node().parent_node() is Some(_) ||
                row.host.last_node().parent_node() is Some(_)
              match
                @dom.run_catching_abort(fn() { row.destroy(!still_in_dom) }) {
                Some(msg) =>
                  if unhandled_row_err is None {
                    unhandled_row_err = Some(msg)
                  }
                None => ()
              }
            }
            if include_placeholder && self.placeholder.parent_node() is Some(_) {
              self.placeholder.remove()
            }
            match unhandled_row_err {
              Some(msg) => abort(msg)
              None => ()
            }
            return
          }
        }
      }
      _ => ()
    }
  }
  let mut unhandled_error : String? = None
  for row in deleted_rows {
    match @dom.run_catching_abort(fn() { row.destroy(false) }) {
      Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
      None => ()
    }
  }
  if include_placeholder {
    self.placeholder.remove()
  }
  match range_err {
    Some(msg) =>
      if !self.root.dispatch_error(msg) && unhandled_error is None {
        unhandled_error = Some(msg)
      }
    None => ()
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

///|
fn RxListHost::sync_index_atoms_from(
  self : RxListHost,
  start_index : Int32,
) -> Unit {
  if !self.has_index_atoms {
    return
  }
  let len = self.rows.length()
  if start_index >= len {
    return
  }
  self.rt.batch(fn() {
    for i = start_index; i < len; i = i + 1 {
      match self.rows[i].index_atom {
        Some(atom) => atom.set(i)
        None => ()
      }
    }
  })
}

///|
fn[T] apply_splice_patch(
  host : RxListHost,
  row_ctx : MountCtx,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  start : Int32,
  delete_count : Int32,
  inserted : Array[T],
) -> String? {
  let origin_len = host.rows.length()
  let norm_start = if start < 0 {
    let shifted = origin_len + start
    if shifted < 0 {
      0
    } else {
      shifted
    }
  } else if start > origin_len {
    origin_len
  } else {
    start
  }
  let max_del = origin_len - norm_start
  let norm_del = if delete_count <= 0 {
    0
  } else if delete_count > max_del {
    max_del
  } else {
    delete_count
  }
  let ins_len = inserted.length()
  if norm_del == 0 && ins_len == 0 {
    return None
  }
  let mut unhandled_error : String? = None
  // 1. Remove deleted rows from `host.rows` and destroy them first so any
  //    ReusableHost is rescued before replacement rows mount, and any surviving
  //    anchor node is queried fresh afterwards.
  if norm_del > 0 {
    let deleted_rows : Array[RxListRow] = Array(capacity=norm_del)
    for i = 0; i < norm_del; i = i + 1 {
      deleted_rows.push(host.rows[norm_start + i])
    }
    if norm_start == 0 && norm_del == origin_len {
      host.rows = []
    } else if norm_start + norm_del == origin_len {
      for _i = 0; _i < norm_del; _i = _i + 1 {
        ignore(host.rows.pop())
      }
    } else {
      let next_rows : Array[RxListRow] = Array(capacity=origin_len - norm_del)
      for i = 0; i < norm_start; i = i + 1 {
        next_rows.push(host.rows[i])
      }
      for i = norm_start + norm_del; i < origin_len; i = i + 1 {
        next_rows.push(host.rows[i])
      }
      host.rows = next_rows
    }
    match
      @dom.run_catching_abort(fn() {
        host.destroy_rows_and_dom(deleted_rows, host.rows.is_empty(), false)
      }) {
      Some(msg) => unhandled_error = Some(msg)
      None => ()
    }
    if host.is_dead() {
      return unhandled_error
    }
  }
  // 2. Mount newly inserted rows via guarded batch helper and insert before anchor.
  let mut insert_pos = if norm_start > host.rows.length() {
    host.rows.length()
  } else {
    norm_start
  }
  if ins_len > 0 {
    let batch_pair : (@dom.DomNode, Array[RxListRow])? = match
      mount_rx_list_rows_guarded(
        host, row_ctx, inserted, insert_pos, indexed, render,
      ) {
      RowBatchResult::Dead => return unhandled_error
      RowBatchResult::Mounted(frag_node, new_rows) =>
        Some((frag_node, new_rows))
      RowBatchResult::FailedFallback(frag_node, fb_rows, err_opt) => {
        if unhandled_error is None {
          unhandled_error = err_opt
        }
        Some((frag_node, fb_rows))
      }
    }
    match batch_pair {
      None => return unhandled_error
      Some((frag_node, new_rows)) => {
        let cur_len = host.rows.length()
        if insert_pos > cur_len {
          insert_pos = cur_len
        }
        let anchor = if insert_pos < cur_len {
          host.rows[insert_pos].host.first_node()
        } else {
          host.placeholder
        }
        if insert_pos == cur_len {
          for r in new_rows {
            host.rows.push(r)
          }
        } else {
          let next_rows : Array[RxListRow] = Array(capacity=cur_len + ins_len)
          for i = 0; i < insert_pos; i = i + 1 {
            next_rows.push(host.rows[i])
          }
          for r in new_rows {
            next_rows.push(r)
          }
          for i = insert_pos; i < cur_len; i = i + 1 {
            next_rows.push(host.rows[i])
          }
          host.rows = next_rows
        }
        insert_node_before_placeholder(frag_node, anchor)
      }
    }
  }
  // 3. Synchronize shifted tail index atoms BEFORE flushing attach_queue so
  //    newly attached row layout effects observe final indices.
  if host.has_index_atoms && ins_len != norm_del {
    host.sync_index_atoms_from(insert_pos + ins_len)
  }
  if ins_len > 0 && !host.is_dead() && host.placeholder.is_connected() {
    match
      @dom.run_catching_abort(fn() { host.render_gen.flush_attach_queue() }) {
      Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
      None => ()
    }
  }
  unhandled_error
}

///|
fn[T] apply_set_at_patch(
  host : RxListHost,
  row_ctx : MountCtx,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  index : Int32,
  new_value : T,
) -> String? {
  let len = host.rows.length()
  if index < 0 || index >= len {
    let msg = "RxListHost SetAt index out of range: " +
      index.to_string() +
      " (row count = " +
      len.to_string() +
      ")"
    if !host.root.dispatch_error(msg) {
      return Some(msg)
    }
    return None
  }
  let mut unhandled_error : String? = None
  let old_row = host.rows[index]
  match @dom.run_catching_abort(fn() { old_row.destroy(false) }) {
    Some(msg) => unhandled_error = Some(msg)
    None => ()
  }
  if host.is_dead() || index >= host.rows.length() {
    return unhandled_error
  }
  let batch_pair : (@dom.DomNode, Array[RxListRow])? = match
    mount_rx_list_rows_guarded(
      host,
      row_ctx,
      [new_value],
      index,
      indexed,
      render,
    ) {
    RowBatchResult::Dead => return unhandled_error
    RowBatchResult::Mounted(frag_node, new_rows) => Some((frag_node, new_rows))
    RowBatchResult::FailedFallback(frag_node, fb_rows, err_opt) => {
      if unhandled_error is None {
        unhandled_error = err_opt
      }
      Some((frag_node, fb_rows))
    }
  }
  match batch_pair {
    None => return unhandled_error
    Some((frag_node, new_rows)) => {
      if host.is_dead() || index >= host.rows.length() {
        for r in new_rows {
          ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
        }
        return unhandled_error
      }
      let anchor = if index + 1 < host.rows.length() {
        host.rows[index + 1].host.first_node()
      } else {
        host.placeholder
      }
      host.rows[index] = new_rows[0]
      insert_node_before_placeholder(frag_node, anchor)
      if !host.is_dead() && host.placeholder.is_connected() {
        match
          @dom.run_catching_abort(fn() { host.render_gen.flush_attach_queue() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    }
  }
  unhandled_error
}

///|
fn apply_clear_patch(host : RxListHost) -> String? {
  if host.rows.is_empty() {
    return None
  }
  let old_rows = host.rows
  host.rows = []
  @dom.run_catching_abort(fn() {
    host.destroy_rows_and_dom(old_rows, true, false)
  })
}

///|
fn[T] apply_replace_all_patch(
  host : RxListHost,
  row_ctx : MountCtx,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  new_items : Array[T],
) -> String? {
  let mut unhandled_error = apply_clear_patch(host)
  if host.is_dead() || new_items.is_empty() {
    return unhandled_error
  }
  let batch_pair : (@dom.DomNode, Array[RxListRow])? = match
    mount_rx_list_rows_guarded(host, row_ctx, new_items, 0, indexed, render) {
    RowBatchResult::Dead => return unhandled_error
    RowBatchResult::Mounted(frag_node, new_rows) => Some((frag_node, new_rows))
    RowBatchResult::FailedFallback(frag_node, fb_rows, err_opt) => {
      if unhandled_error is None {
        unhandled_error = err_opt
      }
      Some((frag_node, fb_rows))
    }
  }
  match batch_pair {
    None => return unhandled_error
    Some((frag_node, new_rows)) => {
      host.rows = new_rows
      insert_node_before_placeholder(frag_node, host.placeholder)
      if !host.is_dead() && host.placeholder.is_connected() {
        match
          @dom.run_catching_abort(fn() { host.render_gen.flush_attach_queue() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    }
  }
  unhandled_error
}

///|
fn apply_reorder_patch(host : RxListHost, info : @delta.ReorderInfo) -> Unit {
  let moves = info.moves
  let mlen = moves.length()
  if info.moved_count == 0 || mlen == 0 {
    return
  }
  let row_len = host.rows.length()
  let moved_rows : Array[RxListRow] = Array(capacity=mlen)
  for i = 0; i < mlen; i = i + 1 {
    let (old_idx, _) = moves[i]
    moved_rows.push(host.rows[old_idx])
  }
  let mut has_changed = false
  let mut min_changed : Int32 = 0
  let mut max_changed : Int32 = -1
  for i = 0; i < mlen; i = i + 1 {
    let (old_idx, new_idx) = moves[i]
    host.rows[new_idx] = moved_rows[i]
    if old_idx != new_idx {
      let lo = if old_idx < new_idx { old_idx } else { new_idx }
      let hi = if old_idx > new_idx { old_idx } else { new_idx }
      if !has_changed {
        has_changed = true
        min_changed = lo
        max_changed = hi
      } else {
        if lo < min_changed {
          min_changed = lo
        }
        if hi > max_changed {
          max_changed = hi
        }
      }
    }
  }
  match info.affected_range {
    Some((lo, hi)) => {
      min_changed = lo
      max_changed = hi
      has_changed = lo <= hi
    }
    None => ()
  }
  if !has_changed || max_changed < min_changed {
    return
  }
  // Build old_positions for [min_changed ..= max_changed] and compute O(k log k) LIS.
  let range_len = max_changed - min_changed + 1
  let old_positions : Array[Int32] = Array(capacity=range_len)
  for i = 0; i < range_len; i = i + 1 {
    old_positions.push(min_changed + i)
  }
  for i = 0; i < mlen; i = i + 1 {
    let (old_idx, new_idx) = moves[i]
    if new_idx >= min_changed && new_idx <= max_changed {
      old_positions[new_idx - min_changed] = old_idx
    }
  }
  let lis_indices = longest_increasing_subsequence_indices(old_positions)
  let mut anchor = if max_changed + 1 < row_len {
    host.rows[max_changed + 1].host.first_node()
  } else {
    host.placeholder
  }
  let mut lis_ptr = lis_indices.length() - 1
  for i = range_len - 1; i >= 0; i = i - 1 {
    let row_host = host.rows[min_changed + i].host
    if lis_ptr >= 0 && lis_indices[lis_ptr] == i {
      // Already in correct relative order: zero DOM mutation for LIS rows.
      lis_ptr = lis_ptr - 1
    } else {
      @dom.insert_range_before(
        row_host.first_node(),
        row_host.last_node(),
        anchor,
      )
    }
    anchor = row_host.first_node()
  }
  // Synchronize moved index atoms after DOM is in final order.
  if host.has_index_atoms {
    host.rt.batch(fn() {
      for i = 0; i < mlen; i = i + 1 {
        let (old_idx, new_idx) = moves[i]
        if old_idx != new_idx {
          match host.rows[new_idx].index_atom {
            Some(atom) => atom.set(new_idx)
            None => ()
          }
        }
      }
    })
  }
}

///|
fn[T] handle_rx_list_patches(
  host : RxListHost,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  patches : Array[@delta.ListPatch[T]],
) -> Unit {
  if host.is_dead() || patches.is_empty() {
    return
  }
  let pre_data_len = (host.peek_data_len)()
  let row_ctx : MountCtx = {
    rt: host.rt,
    root: host.root,
    gen: host.render_gen,
    context_env: host.context_env,
    hydrate: None,
    in_controlled_select: false,
  }
  let mut unhandled_error : String? = None
  with_context_env(host.context_env, fn() {
    host.rt.untrack(fn() {
      for patch in patches {
        if host.is_dead() {
          break
        }
        let patch_err : String? = match patch {
          @delta.ListPatch::Splice(start~, delete_count~, deleted=_, inserted~) =>
            apply_splice_patch(
              host, row_ctx, indexed, render, start, delete_count, inserted,
            )
          @delta.ListPatch::SetAt(index~, old_value=_, new_value~) =>
            apply_set_at_patch(host, row_ctx, indexed, render, index, new_value)
          @delta.ListPatch::Reorder(info) => {
            apply_reorder_patch(host, info)
            None
          }
          @delta.ListPatch::Clear(deleted=_) => apply_clear_patch(host)
          @delta.ListPatch::ReplaceAll(old_items=_, new_items~) =>
            apply_replace_all_patch(host, row_ctx, indexed, render, new_items)
        }
        if unhandled_error is None {
          unhandled_error = patch_err
        }
      }
    })
  })
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
  if !host.is_dead() && is_dev_diagnostics_enabled() {
    // If a cleanup/effect reentrantly mutated the list during this batch, the
    // follow-up patch is already queued on PatchChannel and will re-verify length
    // once delivered; still verify DOM ordering of current rows immediately.
    let reentrant_len_changed = (host.peek_data_len)() != pre_data_len
    host.assert_list_invariants(!reentrant_len_changed)
  }
}

///|
fn[T] mount_rx_list_typed(
  ctx : MountCtx,
  list : @delta.RxList[T],
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  placeholder : @dom.DomNode,
) -> RxListHost {
  let diag_epoch = track_host_created(HostKind::RxListHost)
  let initial = list.peek_array()
  let len = initial.length()
  let host : RxListHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    placeholder,
    context_env: ctx.context_env,
    has_index_atoms: indexed,
    peek_data_len: fn() { list.peek_length() },
    rows: [],
    subscription: None,
    destroyed: false,
    diag_epoch,
  }
  let mut buffering = true
  let mut queued_patches : Array[@delta.ListPatch[T]]? = None
  // Subscribe BEFORE mounting initial rows and keep `buffering = true` across
  // the entire initial drain loop so single-level and multi-level chained
  // reentrant mutations (triggered outside `@delta.Runtime::flush()`) are
  // serialized in strict FIFO order (DEF-04), with zero allocation when none.
  let sub = ctx.rt.without_owner(fn() {
    list.on_change(fn(patches) {
      if buffering {
        match queued_patches {
          Some(q) =>
            for p in patches {
              q.push(p)
            }
          None => {
            let q : Array[@delta.ListPatch[T]] = Array(
              capacity=patches.length(),
            )
            for p in patches {
              q.push(p)
            }
            queued_patches = Some(q)
          }
        }
      } else {
        handle_rx_list_patches(host, indexed, render, patches)
      }
    })
  })
  host.subscription = Some(sub)
  if len > 0 {
    match mount_rx_list_rows_guarded(host, ctx, initial, 0, indexed, render) {
      RowBatchResult::Dead => {
        buffering = false
        queued_patches = None
        match host.subscription {
          Some(s) => {
            host.subscription = None
            s.dispose()
          }
          None => ()
        }
        return host
      }
      RowBatchResult::Mounted(frag_node, new_rows) => {
        host.rows = new_rows
        insert_node_before_placeholder(frag_node, placeholder)
      }
      RowBatchResult::FailedFallback(frag_node, fb_rows, unhandled_opt) =>
        match unhandled_opt {
          Some(msg) => {
            buffering = false
            queued_patches = None
            for r in fb_rows {
              r.destroy(false)
            }
            Host::destroy(host, true)
            abort(msg)
          }
          None => {
            host.rows = fb_rows
            insert_node_before_placeholder(frag_node, placeholder)
          }
        }
    }
  }
  if host.is_dead() {
    buffering = false
    queued_patches = None
    match host.subscription {
      Some(s) => {
        host.subscription = None
        s.dispose()
      }
      None => ()
    }
    return host
  }
  while !host.is_dead() {
    match queued_patches {
      None => break
      Some(pending) => {
        queued_patches = None
        match
          @dom.run_catching_abort(fn() {
            handle_rx_list_patches(host, indexed, render, pending)
          }) {
          Some(msg) => {
            buffering = false
            queued_patches = None
            ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
            abort(msg)
          }
          None => ()
        }
      }
    }
  }
  buffering = false
  if host.is_dead() {
    queued_patches = None
    match host.subscription {
      Some(s) => {
        host.subscription = None
        s.dispose()
      }
      None => ()
    }
    return host
  }
  if !host.is_dead() && !host.rows.is_empty() && placeholder.is_connected() {
    match @dom.run_catching_abort(fn() { ctx.gen.flush_attach_queue() }) {
      Some(msg) => {
        ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
        abort(msg)
      }
      None => ()
    }
  }
  host
}

///|
fn mount_compact_element_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : ElementBlueprint,
) -> CompactElementHost {
  let diag_epoch = track_host_created(HostKind::CompactElementHost)
  let collector = StaticResourceCollector::new()
  let mut el_opt : @dom.DomElement? = None
  let hyd_err = @dom.run_catching_abort(fn() {
    el_opt = Some(hydrate_element(ctx, adapter, bp, collector))
  })
  match hyd_err {
    Some(msg) => {
      collector.cleanup_on_abort()
      track_host_destroyed(HostKind::CompactElementHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  let el = el_opt.unwrap()
  let element = el.as_node()
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  {
    element,
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    refs_detached: false,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
}

///|
fn[T] mount_rx_list_row_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  item : T,
  index : Int32,
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
) -> Result[RxListRow, String] {
  let idx_atom : @delta.Atom[Int32]? = if indexed {
    Some(ctx.rt.without_owner(fn() { @delta.atom(ctx.rt, index) }))
  } else {
    None
  }
  let row_scope = ctx.rt.create_detached_scope()
  let mut view_opt : ViewNode? = None
  let render_err = ctx.rt.untrack(fn() {
    ctx.rt.with_scope(row_scope, fn() {
      @dom.run_catching_abort(fn() { view_opt = Some(render(item, idx_atom)) })
    })
  })
  match render_err {
    Some(msg) => {
      ignore(@dom.run_catching_abort(fn() { row_scope.dispose() }))
      match idx_atom {
        Some(a) => a.dispose()
        None => ()
      }
      return Err(msg)
    }
    None => ()
  }
  let view = view_opt.unwrap()
  let kept_scope : @delta.OwnerScope? = if ctx.rt.is_scope_empty(row_scope.id()) {
    row_scope.dispose()
    None
  } else {
    Some(row_scope)
  }
  let mut host_opt : &Host? = None
  let mut row_ph_opt : @dom.DomNode? = None
  let mount_err : String? = match view {
    ViewNode::Element(el_bp) =>
      ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          host_opt = Some(
            mount_compact_element_host_hydrate(ctx, adapter, el_bp) as &Host,
          )
        })
      })
    _ =>
      match adapter.enter_slot("rx list item") {
        SlotEnter::FallbackCsr(parent, ref_node) => {
          let csr_ctx : MountCtx = {
            rt: ctx.rt,
            root: ctx.root,
            gen: ctx.gen,
            context_env: ctx.context_env,
            hydrate: None,
            in_controlled_select: ctx.in_controlled_select,
          }
          let frag = @dom.create_document_fragment()
          let row_ph = @dom.create_comment("rx list item").as_node()
          row_ph_opt = Some(row_ph)
          frag.as_node().append_child(row_ph)
          let err = ctx.rt.without_owner(fn() {
            @dom.run_catching_abort(fn() {
              host_opt = Some(mount_view(csr_ctx, view, row_ph))
            })
          })
          if err is None && ctx.gen.alive {
            parent.insert_before(frag.as_node(), ref_node)
          }
          err
        }
        SlotEnter::Hydrate(mark) => {
          defer adapter.exit_slot(mark)
          ctx.rt.without_owner(fn() {
            @dom.run_catching_abort(fn() {
              let (h, _row_ph) = mount_view_hydrate(
                ctx, adapter, view, "rx list item",
              )
              host_opt = Some(h)
            })
          })
        }
      }
  }
  match mount_err {
    Some(msg) => {
      match row_ph_opt {
        Some(ph) => ph.remove()
        None => ()
      }
      match kept_scope {
        Some(sc) => ignore(@dom.run_catching_abort(fn() { sc.dispose() }))
        None => ()
      }
      match idx_atom {
        Some(a) => a.dispose()
        None => ()
      }
      return Err(msg)
    }
    None => ()
  }
  Ok({ host: host_opt.unwrap(), scope: kept_scope, index_atom: idx_atom, })
}

///|
fn[T] mount_rx_list_typed_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  list : @delta.RxList[T],
  indexed : Bool,
  render : (T, @delta.Atom[Int32]?) -> ViewNode,
  anchor_label : String,
) -> (RxListHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::RxListHost)
  let initial = list.peek_array()
  let len = initial.length()
  let rows : Array[RxListRow] = Array(capacity=len)
  let mut length_mismatch_reported = false
  let csr_ctx : MountCtx = {
    rt: ctx.rt,
    root: ctx.root,
    gen: ctx.gen,
    context_env: ctx.context_env,
    hydrate: None,
    in_controlled_select: ctx.in_controlled_select,
  }
  let mut buffering = true
  let mut queued_patches : Array[@delta.ListPatch[T]]? = None
  let mut host_opt : RxListHost? = None
  let sub = ctx.rt.without_owner(fn() {
    list.on_change(fn(patches) {
      if buffering {
        match queued_patches {
          Some(q) =>
            for p in patches {
              q.push(p)
            }
          None => {
            let q : Array[@delta.ListPatch[T]] = Array(
              capacity=patches.length(),
            )
            for p in patches {
              q.push(p)
            }
            queued_patches = Some(q)
          }
        }
      } else {
        match host_opt {
          Some(h) => handle_rx_list_patches(h, indexed, render, patches)
          None => ()
        }
      }
    })
  })
  for i = 0; i < len; i = i + 1 {
    if !ctx.gen.alive {
      break
    }
    if adapter.is_at_comment(anchor_label) {
      if !length_mismatch_reported {
        length_mismatch_reported = true
        adapter.report_list_length_mismatch(len, i)
      }
      let (parent, ref_node) = adapter.current_insertion_point()
      let frag = @dom.create_document_fragment()
      match
        mount_rx_list_row(
          csr_ctx,
          initial[i],
          i,
          indexed,
          render,
          frag.as_node(),
        ) {
        Ok(row) => {
          parent.insert_before(frag.as_node(), ref_node)
          rows.push(row)
        }
        Err(msg) => {
          let full_msg = "RxListHost row render error: " + msg
          let handled = ctx.root.dispatch_error(full_msg)
          if !ctx.gen.alive {
            break
          }
          if !handled {
            buffering = false
            queued_patches = None
            sub.dispose()
            for r in rows {
              ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
            }
            track_host_destroyed(HostKind::RxListHost, diag_epoch)
            abort(full_msg)
          }
          let empty_node = @dom.create_comment("empty").as_node()
          parent.insert_before(empty_node, ref_node)
          let h = mount_empty_host(empty_node, Some(empty_node)) as &Host
          rows.push({ host: h, scope: None, index_atom: None, })
        }
      }
    } else {
      match
        mount_rx_list_row_hydrate(ctx, adapter, initial[i], i, indexed, render) {
        Ok(row) => rows.push(row)
        Err(msg) => {
          let full_msg = "RxListHost row render error: " + msg
          let handled = ctx.root.dispatch_error(full_msg)
          if !ctx.gen.alive {
            break
          }
          if !handled {
            buffering = false
            queued_patches = None
            sub.dispose()
            for r in rows {
              ignore(@dom.run_catching_abort(fn() { r.destroy(false) }))
            }
            track_host_destroyed(HostKind::RxListHost, diag_epoch)
            abort(full_msg)
          }
          let (parent, ref_node) = adapter.current_insertion_point()
          let empty_node = @dom.create_comment("empty").as_node()
          parent.insert_before(empty_node, ref_node)
          let h = mount_empty_host(empty_node, Some(empty_node)) as &Host
          rows.push({ host: h, scope: None, index_atom: None, })
        }
      }
    }
  }
  let placeholder = if ctx.gen.alive {
    adapter.reconcile_rx_list_tail(anchor_label)
  } else {
    @dom.create_comment(anchor_label).as_node()
  }
  let host : RxListHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    placeholder,
    context_env: ctx.context_env,
    has_index_atoms: indexed,
    peek_data_len: fn() { list.peek_length() },
    rows,
    subscription: Some(sub),
    destroyed: false,
    diag_epoch,
  }
  host_opt = Some(host)
  if host.is_dead() {
    buffering = false
    queued_patches = None
    host.subscription = None
    sub.dispose()
    let old_rows = host.rows
    host.rows = []
    for r in old_rows {
      r.destroy(false)
    }
    return (host, placeholder)
  }
  while !host.is_dead() {
    match queued_patches {
      None => break
      Some(pending) => {
        queued_patches = None
        match
          @dom.run_catching_abort(fn() {
            handle_rx_list_patches(host, indexed, render, pending)
          }) {
          Some(msg) => {
            buffering = false
            queued_patches = None
            ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
            abort(msg)
          }
          None => ()
        }
      }
    }
  }
  buffering = false
  if host.is_dead() {
    queued_patches = None
    match host.subscription {
      Some(s) => {
        host.subscription = None
        s.dispose()
      }
      None => ()
    }
  }
  (host, placeholder)
}

///|
fn mount_rx_list_host(
  ctx : MountCtx,
  bp : RxListBlueprint,
  placeholder : @dom.DomNode,
) -> RxListHost {
  (bp.mount_fn)(ctx, placeholder)
}

///|
fn mount_rx_list_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : RxListBlueprint,
  anchor_label : String,
) -> (RxListHost, @dom.DomNode) {
  (bp.hydrate_fn)(ctx, adapter, anchor_label)
}

///|
pub impl Host for RxListHost with fn first_node(self) {
  if self.rows.is_empty() {
    self.placeholder
  } else {
    self.rows[0].host.first_node()
  }
}

///|
pub impl Host for RxListHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for RxListHost with fn force_handle_element(self) {
  for row in self.rows {
    if row.host.force_handle_element() {
      return true
    }
  }
  false
}

///|
pub impl Host for RxListHost with fn detach_own_refs(self) {
  for row in self.rows {
    row.host.detach_own_refs()
  }
}

///|
pub impl Host for RxListHost with fn has_lifecycle_cleanup(self) {
  for row in self.rows {
    if row.needs_individual_destroy() {
      return true
    }
  }
  false
}

///|
pub impl Host for RxListHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::RxListHost, self.diag_epoch)
  match self.subscription {
    Some(sub) => {
      self.subscription = None
      sub.dispose()
    }
    None => ()
  }
  let old_rows = self.rows
  self.rows = []
  if parent_handle {
    for row in old_rows {
      row.destroy(!row.host.force_handle_element())
    }
    return
  }
  self.destroy_rows_and_dom(old_rows, true, true)
}
