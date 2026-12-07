///|
/// Soft upper bound on outer list rows to keep Chromium differential runs well
/// under the 15s hard timeout while maintaining dense structural churn.
pub const MAX_OUTER : Int32 = 12

///|
/// Soft upper bound on inner nested list items per outer row.
pub const MAX_INNER : Int32 = 6

///|
/// Fixed number of Portal target slots (`p0`, `p1`). Each slot is owned by at
/// most one outer row at any time, upholding SSR unique portal key semantics.
pub const PORTAL_SLOT_COUNT : Int32 = 2

///|
/// Returns the canonical export key for portal slot `slot` (`0 -> "p0"`, `1 -> "p1"`).
pub fn portal_slot_key(slot : Int32) -> String {
  "p" + slot.to_string()
}

///|
/// Five dynamic modes for each outer row's `FunctionHost`.
#derive(Eq, Debug)
pub(all) enum RowMode {
  ModeEmpty
  ModeText
  ModeElement
  ModeFragment
  ModeNestedList
}

///|
/// Converts an integer code (`0..4`) into a `RowMode`.
pub fn RowMode::from_code(code : Int32) -> RowMode {
  match code {
    0 => ModeEmpty
    1 => ModeText
    2 => ModeElement
    3 => ModeFragment
    _ => ModeNestedList
  }
}

///|
/// Converts a `RowMode` into its integer code (`0..4`).
pub fn RowMode::to_code(self : RowMode) -> Int32 {
  match self {
    ModeEmpty => 0
    ModeText => 1
    ModeElement => 2
    ModeFragment => 3
    ModeNestedList => 4
  }
}

///|
/// Human-readable name for failure diagnostics.
pub fn RowMode::name(self : RowMode) -> String {
  match self {
    ModeEmpty => "Empty"
    ModeText => "Text"
    ModeElement => "Element"
    ModeFragment => "Fragment"
    ModeNestedList => "NestedList"
  }
}

///|
/// Inner list item representation: single-element `Compact` (exercises
/// `CompactElementHost`) vs multi-node `Dynamic` Fragment + `AtomHost`.
#derive(Eq, Debug)
pub(all) enum InnerKind {
  Compact
  Dynamic
}

///|
/// Immutable blueprint spec for creating an inner list item identically across
/// Oracle, CSR, and SSR/Hydrate tracks.
#derive(Eq, Debug)
pub(all) struct InnerItemSpec {
  id : Int32
  kind : InnerKind
  tag : String
}

///|
/// Mutable Oracle state for a single inner list item.
#derive(Eq, Debug)
pub(all) struct InnerItemModel {
  id : Int32
  kind : InnerKind
  mut tag : String
}

///|
/// Converts an immutable `InnerItemSpec` into a mutable `InnerItemModel`.
pub fn InnerItemSpec::to_model(self : InnerItemSpec) -> InnerItemModel {
  { id: self.id, kind: self.kind, tag: self.tag, }
}

///|
/// Immutable blueprint spec for creating an outer list row identically across
/// Oracle, CSR, and SSR/Hydrate tracks.
#derive(Eq, Debug)
pub(all) struct OuterRowSpec {
  id : Int32
  label : String
  mode : RowMode
  inner : Array[InnerItemSpec]
}

///|
/// Mutable Oracle state for a single outer list row.
#derive(Eq, Debug)
pub(all) struct OuterRowModel {
  id : Int32
  mut label : String
  mut mode : RowMode
  inner : Array[InnerItemModel]
}

///|
/// Converts an immutable `OuterRowSpec` into a mutable `OuterRowModel`.
pub fn OuterRowSpec::to_model(self : OuterRowSpec) -> OuterRowModel {
  let inner : Array[InnerItemModel] = Array(capacity=self.inner.length())
  for spec in self.inner {
    inner.push(spec.to_model())
  }
  { id: self.id, label: self.label, mode: self.mode, inner, }
}

///|
/// Immutable initial state spec for a deterministic Fuzz seed so Oracle, CSR,
/// and SSR/Hydrate tracks start from the exact same composite tree.
#derive(Eq, Debug)
pub(all) struct InitialTreeSpec {
  seed : UInt32
  rows : Array[OuterRowSpec]
  reusable_owner : Int32
  reusable_label : String
  portal_owners : Array[Int32]
  portal_texts : Array[String]
}

///|
/// Generic representation of all 12 `@delta.RxList` mutating operations.
#derive(Eq, Debug)
pub(all) enum ListOp[T] {
  Push(T)
  Pop
  Shift
  Unshift(T)
  Splice(start~ : Int32, delete_count~ : Int32, inserted~ : Array[T])
  SetAt(index~ : Int32, item~ : T)
  Reorder(Array[(Int32, Int32)])
  Swap(start~ : Int32, new_start~ : Int32, limit~ : Int32)
  Reposition(start~ : Int32, new_start~ : Int32, limit~ : Int32)
  SortSelf(ascending~ : Bool)
  Clear
  ReplaceData(Array[T])
}

///|
/// Formats a `ListOp` concisely for `seed / step / op` failure diagnostics.
pub fn[T] ListOp::describe(self : ListOp[T], prefix : String) -> String {
  match self {
    Push(_) => prefix + ".push"
    Pop => prefix + ".pop"
    Shift => prefix + ".shift"
    Unshift(_) => prefix + ".unshift"
    Splice(start~, delete_count~, inserted~) =>
      prefix +
      ".splice(start=" +
      start.to_string() +
      ",del=" +
      delete_count.to_string() +
      ",ins=" +
      inserted.length().to_string() +
      ")"
    SetAt(index~, ..) => prefix + ".set(" + index.to_string() + ")"
    Reorder(moves) =>
      prefix + ".reorder(moves=" + moves.length().to_string() + ")"
    Swap(start~, new_start~, limit~) =>
      prefix +
      ".swap(" +
      start.to_string() +
      "," +
      new_start.to_string() +
      ",lim=" +
      limit.to_string() +
      ")"
    Reposition(start~, new_start~, limit~) =>
      prefix +
      ".reposition(" +
      start.to_string() +
      "," +
      new_start.to_string() +
      ",lim=" +
      limit.to_string() +
      ")"
    SortSelf(ascending~) =>
      prefix + ".sort_self(" + (if ascending { "asc" } else { "desc" }) + ")"
    Clear => prefix + ".clear"
    ReplaceData(items) =>
      prefix + ".replace_data(len=" + items.length().to_string() + ")"
  }
}

///|
/// Unified Fuzz operation spanning outer/inner `RxList` mutations, inline
/// `Atom` flips, 5-mode `FunctionHost` switches, `ReusableHost` cross-row
/// moves, `Portal` dynamic mounts/unmounts, and batched multi-op sequences.
#derive(Eq, Debug)
pub(all) enum FuzzOp {
  OuterList(ListOp[OuterRowSpec])
  InnerList(row_idx~ : Int32, op~ : ListOp[InnerItemSpec])
  FlipOuterLabel(row_idx~ : Int32, new_label~ : String)
  FlipInnerTag(row_idx~ : Int32, inner_idx~ : Int32, new_tag~ : String)
  SwitchRowMode(row_idx~ : Int32, new_mode~ : RowMode)
  MoveReusable(owner_row_id~ : Int32)
  UpdateReusableLabel(new_label~ : String)
  MovePortal(slot~ : Int32, owner_row_id~ : Int32)
  UpdatePortalText(slot~ : Int32, new_text~ : String)
  BatchMulti(Array[FuzzOp])
}

///|
/// Formats a `FuzzOp` into a concise deterministic string for failure logs.
pub fn FuzzOp::describe(self : FuzzOp) -> String {
  match self {
    OuterList(op) => op.describe("outer")
    InnerList(row_idx~, op~) =>
      op.describe("inner[" + row_idx.to_string() + "]")
    FlipOuterLabel(row_idx~, new_label~) =>
      "flip_outer_label(row=" + row_idx.to_string() + ",lbl=" + new_label + ")"
    FlipInnerTag(row_idx~, inner_idx~, new_tag~) =>
      "flip_inner_tag(row=" +
      row_idx.to_string() +
      ",i=" +
      inner_idx.to_string() +
      ",tag=" +
      new_tag +
      ")"
    SwitchRowMode(row_idx~, new_mode~) =>
      "switch_mode(row=" +
      row_idx.to_string() +
      ",mode=" +
      new_mode.name() +
      ")"
    MoveReusable(owner_row_id~) =>
      "move_reusable(owner=" + owner_row_id.to_string() + ")"
    UpdateReusableLabel(new_label~) =>
      "update_reusable_label(" + new_label + ")"
    MovePortal(slot~, owner_row_id~) =>
      "move_portal(slot=" +
      portal_slot_key(slot) +
      ",owner=" +
      owner_row_id.to_string() +
      ")"
    UpdatePortalText(slot~, new_text~) =>
      "update_portal_text(slot=" +
      portal_slot_key(slot) +
      ",txt=" +
      new_text +
      ")"
    BatchMulti(ops) => {
      let parts : Array[String] = Array(capacity=ops.length())
      for op in ops {
        parts.push(op.describe())
      }
      "batch[" + parts.join(";") + "]"
    }
  }
}

///|
/// Cumulative operation & structural coverage counters across generated runs.
#derive(Eq, Debug)
pub(all) struct OpCoverageStats {
  mut list_push : Int32
  mut list_pop : Int32
  mut list_shift : Int32
  mut list_unshift : Int32
  mut list_splice : Int32
  mut list_splice_neg_or_oob : Int32
  mut list_set : Int32
  mut list_reorder : Int32
  mut list_swap : Int32
  mut list_reposition : Int32
  mut list_sort_self : Int32
  mut list_clear : Int32
  mut list_replace_data : Int32
  mut outer_list_ops : Int32
  mut inner_list_ops : Int32
  mut flip_outer_label : Int32
  mut flip_inner_tag : Int32
  mut mode_empty : Int32
  mut mode_text : Int32
  mut mode_element : Int32
  mut mode_fragment : Int32
  mut mode_nested_list : Int32
  mut move_reusable : Int32
  mut update_reusable_label : Int32
  mut move_portal : Int32
  mut update_portal_text : Int32
  mut batch_multi : Int32
}

///|
/// Creates zeroed coverage counters.
pub fn OpCoverageStats::new() -> OpCoverageStats {
  {
    list_push: 0,
    list_pop: 0,
    list_shift: 0,
    list_unshift: 0,
    list_splice: 0,
    list_splice_neg_or_oob: 0,
    list_set: 0,
    list_reorder: 0,
    list_swap: 0,
    list_reposition: 0,
    list_sort_self: 0,
    list_clear: 0,
    list_replace_data: 0,
    outer_list_ops: 0,
    inner_list_ops: 0,
    flip_outer_label: 0,
    flip_inner_tag: 0,
    mode_empty: 0,
    mode_text: 0,
    mode_element: 0,
    mode_fragment: 0,
    mode_nested_list: 0,
    move_reusable: 0,
    update_reusable_label: 0,
    move_portal: 0,
    update_portal_text: 0,
    batch_multi: 0,
  }
}

///|
/// Records a single `ListOp` into the coverage statistics.
fn[T] OpCoverageStats::record_list_op(
  self : OpCoverageStats,
  op : ListOp[T],
  cur_len : Int32,
  is_outer : Bool,
) -> Unit {
  if is_outer {
    self.outer_list_ops = self.outer_list_ops + 1
  } else {
    self.inner_list_ops = self.inner_list_ops + 1
  }
  match op {
    Push(_) => self.list_push = self.list_push + 1
    Pop => self.list_pop = self.list_pop + 1
    Shift => self.list_shift = self.list_shift + 1
    Unshift(_) => self.list_unshift = self.list_unshift + 1
    Splice(start~, ..) => {
      self.list_splice = self.list_splice + 1
      if start < 0 || start > cur_len {
        self.list_splice_neg_or_oob = self.list_splice_neg_or_oob + 1
      }
    }
    SetAt(..) => self.list_set = self.list_set + 1
    Reorder(_) => self.list_reorder = self.list_reorder + 1
    Swap(..) => self.list_swap = self.list_swap + 1
    Reposition(..) => self.list_reposition = self.list_reposition + 1
    SortSelf(..) => self.list_sort_self = self.list_sort_self + 1
    Clear => self.list_clear = self.list_clear + 1
    ReplaceData(_) => self.list_replace_data = self.list_replace_data + 1
  }
}

///|
/// Records a `FuzzOp` into the coverage statistics (recursing into batches).
pub fn OpCoverageStats::record_op(
  self : OpCoverageStats,
  op : FuzzOp,
  outer_len : Int32,
  inner_len : Int32,
) -> Unit {
  match op {
    OuterList(lop) => self.record_list_op(lop, outer_len, true)
    InnerList(op=lop, ..) => self.record_list_op(lop, inner_len, false)
    FlipOuterLabel(..) => self.flip_outer_label = self.flip_outer_label + 1
    FlipInnerTag(..) => self.flip_inner_tag = self.flip_inner_tag + 1
    SwitchRowMode(new_mode~, ..) =>
      match new_mode {
        ModeEmpty => self.mode_empty = self.mode_empty + 1
        ModeText => self.mode_text = self.mode_text + 1
        ModeElement => self.mode_element = self.mode_element + 1
        ModeFragment => self.mode_fragment = self.mode_fragment + 1
        ModeNestedList => self.mode_nested_list = self.mode_nested_list + 1
      }
    MoveReusable(..) => self.move_reusable = self.move_reusable + 1
    UpdateReusableLabel(..) =>
      self.update_reusable_label = self.update_reusable_label + 1
    MovePortal(..) => self.move_portal = self.move_portal + 1
    UpdatePortalText(..) =>
      self.update_portal_text = self.update_portal_text + 1
    BatchMulti(ops) => {
      self.batch_multi = self.batch_multi + 1
      for sub in ops {
        self.record_op(sub, outer_len, inner_len)
      }
    }
  }
}

///|
/// Records `op` against `oracle`'s live outer/inner lengths and applies `op` to
/// `oracle`. For `BatchMulti`, each sub-operation is recorded using the exact
/// live `outer_len` and target row `inner_len` immediately before that
/// sub-operation runs, eliminating stale pre-batch length attribution.
pub fn OpCoverageStats::record_and_apply(
  self : OpCoverageStats,
  oracle : OracleState,
  op : FuzzOp,
) -> Unit {
  match op {
    BatchMulti(ops) => {
      self.batch_multi = self.batch_multi + 1
      for sub in ops {
        self.record_and_apply(oracle, sub)
      }
    }
    _ => {
      let outer_len = oracle.rows.length()
      let inner_len = match op {
        InnerList(row_idx~, ..) if row_idx >= 0 && row_idx < outer_len =>
          oracle.rows[row_idx].inner.length()
        _ => 0
      }
      self.record_op(op, outer_len, inner_len)
      oracle.apply(op)
    }
  }
}

///|
/// Accumulates all counters from `other` into `self`.
pub fn OpCoverageStats::merge(
  self : OpCoverageStats,
  other : OpCoverageStats,
) -> Unit {
  self.list_push = self.list_push + other.list_push
  self.list_pop = self.list_pop + other.list_pop
  self.list_shift = self.list_shift + other.list_shift
  self.list_unshift = self.list_unshift + other.list_unshift
  self.list_splice = self.list_splice + other.list_splice
  self.list_splice_neg_or_oob = self.list_splice_neg_or_oob +
    other.list_splice_neg_or_oob
  self.list_set = self.list_set + other.list_set
  self.list_reorder = self.list_reorder + other.list_reorder
  self.list_swap = self.list_swap + other.list_swap
  self.list_reposition = self.list_reposition + other.list_reposition
  self.list_sort_self = self.list_sort_self + other.list_sort_self
  self.list_clear = self.list_clear + other.list_clear
  self.list_replace_data = self.list_replace_data + other.list_replace_data
  self.outer_list_ops = self.outer_list_ops + other.outer_list_ops
  self.inner_list_ops = self.inner_list_ops + other.inner_list_ops
  self.flip_outer_label = self.flip_outer_label + other.flip_outer_label
  self.flip_inner_tag = self.flip_inner_tag + other.flip_inner_tag
  self.mode_empty = self.mode_empty + other.mode_empty
  self.mode_text = self.mode_text + other.mode_text
  self.mode_element = self.mode_element + other.mode_element
  self.mode_fragment = self.mode_fragment + other.mode_fragment
  self.mode_nested_list = self.mode_nested_list + other.mode_nested_list
  self.move_reusable = self.move_reusable + other.move_reusable
  self.update_reusable_label = self.update_reusable_label +
    other.update_reusable_label
  self.move_portal = self.move_portal + other.move_portal
  self.update_portal_text = self.update_portal_text + other.update_portal_text
  self.batch_multi = self.batch_multi + other.batch_multi
}

///|
/// Returns `true` iff all 12 `@delta.RxList` mutating operations were exercised.
pub fn OpCoverageStats::all_twelve_list_ops_covered(
  self : OpCoverageStats,
) -> Bool {
  self.list_push > 0 &&
  self.list_pop > 0 &&
  self.list_shift > 0 &&
  self.list_unshift > 0 &&
  self.list_splice > 0 &&
  self.list_set > 0 &&
  self.list_reorder > 0 &&
  self.list_swap > 0 &&
  self.list_reposition > 0 &&
  self.list_sort_self > 0 &&
  self.list_clear > 0 &&
  self.list_replace_data > 0
}

///|
/// Returns `true` iff all 5 `FunctionHost` row modes were switched into.
pub fn OpCoverageStats::all_five_modes_covered(self : OpCoverageStats) -> Bool {
  self.mode_empty > 0 &&
  self.mode_text > 0 &&
  self.mode_element > 0 &&
  self.mode_fragment > 0 &&
  self.mode_nested_list > 0
}

///|
/// Returns `true` iff all 12 list ops (both outer and inner), all 5 row modes,
/// inline atom flips, reusable moves, portal mounts/updates, and batches were
/// exercised.
pub fn OpCoverageStats::all_composite_ops_covered(
  self : OpCoverageStats,
) -> Bool {
  self.all_twelve_list_ops_covered() &&
  self.all_five_modes_covered() &&
  self.outer_list_ops > 0 &&
  self.inner_list_ops > 0 &&
  self.flip_outer_label > 0 &&
  self.flip_inner_tag > 0 &&
  self.move_reusable > 0 &&
  self.update_reusable_label > 0 &&
  self.move_portal > 0 &&
  self.update_portal_text > 0 &&
  self.batch_multi > 0
}

///|
/// Pure MoonBit reference state (Oracle) mirroring the composite view tree
/// (outer `RxList` + inner nested `RxList` + 5-mode `FunctionHost` + `AtomHost`
/// + cross-row `ReusableHost` + 2 dynamic `Portal` slots).
pub struct OracleState {
  seed : UInt32
  rows : Array[OuterRowModel]
  mut reusable_owner : Int32
  mut reusable_label : String
  portal_owners : Array[Int32]
  portal_texts : Array[String]
}

///|
/// Constructs an `OracleState` from an `InitialTreeSpec`.
pub fn OracleState::from_spec(spec : InitialTreeSpec) -> OracleState {
  let rows : Array[OuterRowModel] = Array(capacity=spec.rows.length())
  for r in spec.rows {
    rows.push(r.to_model())
  }
  {
    seed: spec.seed,
    rows,
    reusable_owner: spec.reusable_owner,
    reusable_label: spec.reusable_label,
    portal_owners: spec.portal_owners.copy(),
    portal_texts: spec.portal_texts.copy(),
  }
}

///|
/// Returns `true` iff `row_id` currently exists in `self.rows`.
pub fn OracleState::has_row_id(self : OracleState, row_id : Int32) -> Bool {
  for r in self.rows {
    if r.id == row_id {
      return true
    }
  }
  false
}

///|
/// Returns `true` iff the `ReusableHost` is currently mounted inside a live row.
pub fn OracleState::is_reusable_mounted(self : OracleState) -> Bool {
  self.reusable_owner >= 0 && self.has_row_id(self.reusable_owner)
}

///|
/// Applies a generic `ListOp` to `arr` matching `@delta.RxList` semantics
/// verbatim (including negative/out-of-bounds `splice` start normalization and
/// stable insertion sort for `sort_self`).
fn[T, S] apply_list_op_model(
  arr : Array[T],
  op : ListOp[S],
  convert : (S) -> T,
  id_of : (T) -> Int32,
) -> Unit {
  match op {
    Push(spec) => arr.push(convert(spec))
    Pop => ignore(arr.pop())
    Shift => if !arr.is_empty() { ignore(arr.remove(0)) }
    Unshift(spec) => arr.insert(0, convert(spec))
    Splice(start~, delete_count~, inserted~) => {
      let origin_len = arr.length()
      // Exact match with `@delta.RxList::splice_unchecked`:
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
      if norm_del == 0 && inserted.is_empty() {
        return
      }
      let next : Array[T] = Array(
        capacity=origin_len - norm_del + inserted.length(),
      )
      for i = 0; i < norm_start; i = i + 1 {
        next.push(arr[i])
      }
      for spec in inserted {
        next.push(convert(spec))
      }
      for i = norm_start + norm_del; i < origin_len; i = i + 1 {
        next.push(arr[i])
      }
      arr.clear()
      for item in next {
        arr.push(item)
      }
    }
    SetAt(index~, item~) =>
      if index >= 0 && index < arr.length() {
        arr[index] = convert(item)
      }
    Reorder(moves) => {
      if moves.is_empty() {
        return
      }
      let snap = arr.copy()
      for pair in moves {
        let (old_idx, new_idx) = pair
        arr[new_idx] = snap[old_idx]
      }
    }
    Swap(start~, new_start~, limit~) =>
      for i = 0; i < limit; i = i + 1 {
        let tmp = arr[start + i]
        arr[start + i] = arr[new_start + i]
        arr[new_start + i] = tmp
      }
    Reposition(start~, new_start~, limit~) => {
      if start == new_start {
        return
      }
      let len = arr.length()
      let block : Array[T] = Array(capacity=limit)
      for i = 0; i < limit; i = i + 1 {
        block.push(arr[start + i])
      }
      let rest : Array[T] = Array(capacity=len - limit)
      for i = 0; i < start; i = i + 1 {
        rest.push(arr[i])
      }
      for i = start + limit; i < len; i = i + 1 {
        rest.push(arr[i])
      }
      let next : Array[T] = Array(capacity=len)
      for i = 0; i < new_start; i = i + 1 {
        next.push(rest[i])
      }
      for item in block {
        next.push(item)
      }
      for i = new_start; i < rest.length(); i = i + 1 {
        next.push(rest[i])
      }
      arr.clear()
      for item in next {
        arr.push(item)
      }
    }
    SortSelf(ascending~) => {
      let len = arr.length()
      for i = 1; i < len; i = i + 1 {
        let key = arr[i]
        let key_id = id_of(key)
        let mut j = i - 1
        while j >= 0 {
          let cur_id = id_of(arr[j])
          let cmp = if ascending {
            cur_id.compare(key_id)
          } else {
            key_id.compare(cur_id)
          }
          if cmp > 0 {
            arr[j + 1] = arr[j]
            j = j - 1
          } else {
            break
          }
        }
        arr[j + 1] = key
      }
    }
    Clear => arr.clear()
    ReplaceData(items) => {
      arr.clear()
      for spec in items {
        arr.push(convert(spec))
      }
    }
  }
}

///|
/// Applies a `FuzzOp` to `OracleState`.
pub fn OracleState::apply(self : OracleState, op : FuzzOp) -> Unit {
  match op {
    OuterList(lop) =>
      apply_list_op_model(self.rows, lop, fn(s) { s.to_model() }, fn(r) { r.id })
    InnerList(row_idx~, op=lop) =>
      if row_idx >= 0 && row_idx < self.rows.length() {
        apply_list_op_model(
          self.rows[row_idx].inner,
          lop,
          fn(s) { s.to_model() },
          fn(it) { it.id },
        )
      }
    FlipOuterLabel(row_idx~, new_label~) =>
      if row_idx >= 0 && row_idx < self.rows.length() {
        self.rows[row_idx].label = new_label
      }
    FlipInnerTag(row_idx~, inner_idx~, new_tag~) =>
      if row_idx >= 0 && row_idx < self.rows.length() {
        let inner = self.rows[row_idx].inner
        if inner_idx >= 0 && inner_idx < inner.length() {
          inner[inner_idx].tag = new_tag
        }
      }
    SwitchRowMode(row_idx~, new_mode~) =>
      if row_idx >= 0 && row_idx < self.rows.length() {
        self.rows[row_idx].mode = new_mode
      }
    MoveReusable(owner_row_id~) => self.reusable_owner = owner_row_id
    UpdateReusableLabel(new_label~) => self.reusable_label = new_label
    MovePortal(slot~, owner_row_id~) =>
      if slot >= 0 && slot < self.portal_owners.length() {
        self.portal_owners[slot] = owner_row_id
      }
    UpdatePortalText(slot~, new_text~) =>
      if slot >= 0 && slot < self.portal_texts.length() {
        self.portal_texts[slot] = new_text
      }
    BatchMulti(ops) =>
      for sub in ops {
        self.apply(sub)
      }
  }
}

///|
/// Computes the exact expected structural snapshot string matching
/// `serialize_dom_snapshot(main_container, [("p0", p0), ("p1", p1)])`.
pub fn OracleState::expected_snapshot(self : OracleState) -> String {
  let buf = StringBuilder()
  buf.write_string("MAIN:<div.fuzz-root>")
  // Meta header displaying top-level AtomHost for reusable_label
  buf.write_string("<div.fuzz-meta><span.meta-reuse>")
  if !self.reusable_label.is_empty() {
    buf.write_string("T(")
    buf.write_string(self.reusable_label)
    buf.write_char(')')
  }
  buf.write_string("</></>")
  // Outer list container
  buf.write_string("<div.outer-list>")
  for idx = 0; idx < self.rows.length(); idx = idx + 1 {
    let row = self.rows[idx]
    let id_s = row.id.to_string()
    buf.write_string("<div.outer-row[data-id=")
    buf.write_string(id_s)
    buf.write_string("][data-lbl=")
    buf.write_string(row.label)
    buf.write_string("]>")
    // Row index (IntAtom) & label (StrAtom)
    buf.write_string("<span.row-idx>T(")
    buf.write_string(idx.to_string())
    buf.write_string(")</><span.row-lbl>")
    if !row.label.is_empty() {
      buf.write_string("T(")
      buf.write_string(row.label)
      buf.write_char(')')
    }
    buf.write_string("</>")
    // Five-mode FunctionHost body
    match row.mode {
      ModeEmpty => ()
      ModeText => {
        buf.write_string("T(txt-")
        buf.write_string(id_s)
        buf.write_char(':')
        buf.write_string(row.label)
        buf.write_char(')')
      }
      ModeElement => {
        buf.write_string("<span.m-el[data-id=")
        buf.write_string(id_s)
        buf.write_string("]>")
        if !row.label.is_empty() {
          buf.write_string("T(")
          buf.write_string(row.label)
          buf.write_char(')')
        }
        buf.write_string("</>")
      }
      ModeFragment => {
        buf.write_string("<em.f-a>T(fa-")
        buf.write_string(id_s)
        buf.write_string(")</>T(|)<strong.f-b>")
        if !row.label.is_empty() {
          buf.write_string("T(")
          buf.write_string(row.label)
          buf.write_char(')')
        }
        buf.write_string("</>")
      }
      ModeNestedList => {
        buf.write_string("<div.inner-list[data-id=")
        buf.write_string(id_s)
        buf.write_string("]>")
        for item in row.inner {
          let iid_s = item.id.to_string()
          match item.kind {
            Compact => {
              buf.write_string("<div.in-c[data-id=")
              buf.write_string(iid_s)
              buf.write_string("]>")
              if !item.tag.is_empty() {
                buf.write_string("T(")
                buf.write_string(item.tag)
                buf.write_char(')')
              }
              buf.write_string("</>")
            }
            Dynamic => {
              buf.write_string("<span.in-da[data-id=")
              buf.write_string(iid_s)
              buf.write_string("]>T(d")
              buf.write_string(iid_s)
              buf.write_string(":)</>")
              if !item.tag.is_empty() {
                buf.write_string("T(")
                buf.write_string(item.tag)
                buf.write_char(')')
              }
            }
          }
        }
        buf.write_string("</>")
      }
    }
    // Cross-row ReusableHost slot
    if self.reusable_owner == row.id {
      buf.write_string("<div.reuse-box[data-id=reuse]><span.reuse-txt>")
      if !self.reusable_label.is_empty() {
        buf.write_string("T(")
        buf.write_string(self.reusable_label)
        buf.write_char(')')
      }
      buf.write_string("</><input.reuse-inp[type=text]></></>")
    }
    buf.write_string("</>")
  }
  buf.write_string("</></>")
  // Portal slot containers
  for slot = 0; slot < PORTAL_SLOT_COUNT; slot = slot + 1 {
    let key = portal_slot_key(slot)
    buf.write_string("|PORTAL[")
    buf.write_string(key)
    buf.write_string("]:")
    let owner = self.portal_owners[slot]
    if owner >= 0 && self.has_row_id(owner) {
      let owner_s = owner.to_string()
      buf.write_string("<div.p-card[data-id=")
      buf.write_string(key)
      buf.write_char('-')
      buf.write_string(owner_s)
      buf.write_string("][data-slot=")
      buf.write_string(key)
      buf.write_string("][data-owner=")
      buf.write_string(owner_s)
      buf.write_string("]>")
      let ptxt = self.portal_texts[slot]
      if !ptxt.is_empty() {
        buf.write_string("T(")
        buf.write_string(ptxt)
        buf.write_char(')')
      }
      buf.write_string("</>")
    }
  }
  buf.to_string()
}

///|
/// Stateful deterministic Fuzz scenario generator producing an initial composite
/// tree spec plus a replayable step-by-step `FuzzOp` stream that exercises all
/// 5 composite structures and all 12 `@delta.RxList` operations.
pub struct FuzzGenerator {
  priv rng : DetPrng
  priv mut next_outer_id : Int32
  priv mut next_inner_id : Int32
  priv mut text_seq : Int32
}

///|
/// Creates a new deterministic generator for `seed`.
pub fn FuzzGenerator::new(seed : UInt32) -> FuzzGenerator {
  {
    rng: DetPrng::new(seed),
    next_outer_id: 1,
    next_inner_id: 1000,
    text_seq: 1,
  }
}

///|
fn FuzzGenerator::alloc_outer_id(self : FuzzGenerator) -> Int32 {
  let id = self.next_outer_id
  self.next_outer_id = id + 1
  id
}

///|
fn FuzzGenerator::alloc_inner_id(self : FuzzGenerator) -> Int32 {
  let id = self.next_inner_id
  self.next_inner_id = id + 1
  id
}

///|
fn FuzzGenerator::next_label(self : FuzzGenerator, prefix : String) -> String {
  let seq = self.text_seq
  self.text_seq = seq + 1
  // Occasionally produce an empty string to test empty-text sentinel edges.
  if self.rng.next_int(10) == 0 {
    ""
  } else {
    prefix + seq.to_string()
  }
}

///|
fn FuzzGenerator::make_inner_spec(self : FuzzGenerator) -> InnerItemSpec {
  let id = self.alloc_inner_id()
  let kind = if self.rng.next_bool() {
    InnerKind::Compact
  } else {
    InnerKind::Dynamic
  }
  let tag = self.next_label("in")
  { id, kind, tag, }
}

///|
fn FuzzGenerator::make_outer_spec(
  self : FuzzGenerator,
  forced_mode? : RowMode,
) -> OuterRowSpec {
  let id = self.alloc_outer_id()
  let mode = match forced_mode {
    Some(m) => m
    None => RowMode::from_code(self.rng.next_int(5))
  }
  let inner_count = self.rng.next_range(1, 3)
  let inner : Array[InnerItemSpec] = Array(capacity=inner_count)
  for _i = 0; _i < inner_count; _i = _i + 1 {
    inner.push(self.make_inner_spec())
  }
  let label = self.next_label("r")
  { id, label, mode, inner, }
}

///|
/// Generates a deterministic initial composite tree for `seed`.
/// Starts with 3–6 outer rows covering diverse initial modes, plus initial
/// `ReusableHost` and `Portal` owners (both mounted and unmounted cases).
pub fn FuzzGenerator::generate_initial(
  self : FuzzGenerator,
  seed : UInt32,
) -> InitialTreeSpec {
  let row_count = self.rng.next_range(3, 6)
  let rows : Array[OuterRowSpec] = Array(capacity=row_count)
  for i = 0; i < row_count; i = i + 1 {
    // Seed initial modes so nested lists, fragments, elements, text, and empty
    // all appear right at SSR -> Hydrate time.
    let mode = if i < 5 {
      RowMode::from_code((i + self.rng.next_int(5)) % 5)
    } else {
      RowMode::from_code(self.rng.next_int(5))
    }
    rows.push(self.make_outer_spec(forced_mode=mode))
  }
  // ~75% of seeds mount ReusableHost initially (testing SSR->Hydrate claim);
  // ~25% start parked at -1 (testing dynamic post-hydrate first mount).
  let reusable_owner = if !rows.is_empty() && self.rng.next_int(4) != 0 {
    rows[self.rng.next_int(rows.length())].id
  } else {
    -1
  }
  let reusable_label = "ru-" + seed.to_string()
  let portal_owners : Array[Int32] = Array(capacity=PORTAL_SLOT_COUNT)
  let portal_texts : Array[String] = Array(capacity=PORTAL_SLOT_COUNT)
  for slot = 0; slot < PORTAL_SLOT_COUNT; slot = slot + 1 {
    let owner = if !rows.is_empty() && self.rng.next_int(3) != 0 {
      rows[self.rng.next_int(rows.length())].id
    } else {
      -1
    }
    portal_owners.push(owner)
    portal_texts.push("pt" + slot.to_string() + "-" + seed.to_string())
  }
  { seed, rows, reusable_owner, reusable_label, portal_owners, portal_texts, }
}

///|
/// Generates one of the 12 `@delta.RxList` operations given current length
/// `cur_len` and soft capacity `max_len`.
fn[S] FuzzGenerator::generate_list_op(
  self : FuzzGenerator,
  cur_len : Int32,
  max_len : Int32,
  make_item : () -> S,
) -> ListOp[S] {
  if cur_len == 0 {
    let pick = self.rng.next_int(5)
    if pick == 0 {
      return ListOp::Push(make_item())
    } else if pick == 1 {
      return ListOp::Unshift(make_item())
    } else if pick == 2 {
      let ins = [make_item(), make_item()]
      return ListOp::Splice(start=0, delete_count=0, inserted=ins)
    } else if pick == 3 {
      let count = self.rng.next_range(1, 3)
      let items : Array[S] = Array(capacity=count)
      for _i = 0; _i < count; _i = _i + 1 {
        items.push(make_item())
      }
      return ListOp::ReplaceData(items)
    } else {
      // Edge case: pop/shift/clear/splice on empty list
      let empty_pick = self.rng.next_int(3)
      if empty_pick == 0 {
        return ListOp::Pop
      } else if empty_pick == 1 {
        return ListOp::Shift
      } else {
        return ListOp::Clear
      }
    }
  }

  let at_cap = cur_len >= max_len
  let choice = self.rng.next_int(12)
  match choice {
    0 => if at_cap { ListOp::Pop } else { ListOp::Push(make_item()) }
    1 => ListOp::Pop
    2 => ListOp::Shift
    3 => if at_cap { ListOp::Shift } else { ListOp::Unshift(make_item()) }
    4 => {
      // Splice: include negative start, out-of-bounds start, pure insert,
      // pure delete, combined delete+insert, and no-op splice.
      let variant = self.rng.next_int(5)
      if variant == 0 {
        // Negative start index (shifted from end)
        let neg_start = -self.rng.next_range(1, cur_len + 2)
        let del = self.rng.next_range(0, 2)
        let ins_len = if at_cap { 0 } else { self.rng.next_range(0, 2) }
        let ins : Array[S] = Array(capacity=ins_len)
        for _i = 0; _i < ins_len; _i = _i + 1 {
          ins.push(make_item())
        }
        ListOp::Splice(start=neg_start, delete_count=del, inserted=ins)
      } else if variant == 1 {
        // Out-of-bounds start (> len)
        let oob_start = cur_len + self.rng.next_range(1, 4)
        let ins = if at_cap { [] } else { [make_item()] }
        ListOp::Splice(start=oob_start, delete_count=2, inserted=ins)
      } else if variant == 2 {
        // Pure delete
        let pos = self.rng.next_int(cur_len)
        let max_d = cur_len - pos
        let del = 1 + self.rng.next_int(if max_d > 3 { 3 } else { max_d })
        ListOp::Splice(start=pos, delete_count=del, inserted=[])
      } else if variant == 3 {
        // Combined delete + insert
        let pos = self.rng.next_int(cur_len + 1)
        let max_d = cur_len - pos
        let del = if max_d == 0 {
          0
        } else {
          1 + self.rng.next_int(if max_d > 2 { 2 } else { max_d })
        }
        let ins_len = if at_cap && del == 0 {
          0
        } else {
          self.rng.next_range(1, 2)
        }
        let ins : Array[S] = Array(capacity=ins_len)
        for _i = 0; _i < ins_len; _i = _i + 1 {
          ins.push(make_item())
        }
        ListOp::Splice(start=pos, delete_count=del, inserted=ins)
      } else {
        // No-op splice
        let pos = self.rng.next_int(cur_len + 1)
        ListOp::Splice(start=pos, delete_count=0, inserted=[])
      }
    }
    5 => {
      let idx = self.rng.next_int(cur_len)
      ListOp::SetAt(index=idx, item=make_item())
    }
    6 =>
      if cur_len >= 2 {
        ListOp::Reorder(self.rng.make_permutation_moves(cur_len))
      } else {
        ListOp::SetAt(index=0, item=make_item())
      }
    7 =>
      if cur_len >= 2 {
        let max_lim = cur_len / 2
        let lim = 1 + self.rng.next_int(if max_lim > 3 { 3 } else { max_lim })
        let a = self.rng.next_int(cur_len - 2 * lim + 1)
        let b_min = a + lim
        let b = b_min + self.rng.next_int(cur_len - lim - b_min + 1)
        ListOp::Swap(start=a, new_start=b, limit=lim)
      } else {
        ListOp::Push(make_item())
      }
    8 =>
      if cur_len >= 2 {
        let max_lim = if cur_len > 3 { 3 } else { cur_len - 1 }
        let lim = 1 + self.rng.next_int(max_lim)
        let max_start = cur_len - lim
        let s = self.rng.next_int(max_start + 1)
        let ns = self.rng.next_int(max_start + 1)
        ListOp::Reposition(start=s, new_start=ns, limit=lim)
      } else {
        ListOp::Unshift(make_item())
      }
    9 => ListOp::SortSelf(ascending=self.rng.next_bool())
    10 => ListOp::Clear
    _ => {
      let next_len = if self.rng.next_int(5) == 0 {
        0
      } else {
        self.rng.next_range(1, if max_len > 5 { 5 } else { max_len })
      }
      let items : Array[S] = Array(capacity=next_len)
      for _i = 0; _i < next_len; _i = _i + 1 {
        items.push(make_item())
      }
      ListOp::ReplaceData(items)
    }
  }
}

///|
/// Picks an outer row index, strongly preferring rows currently in
/// `ModeNestedList` so live nested list DOM mutations are heavily exercised.
fn FuzzGenerator::pick_inner_target_row(
  self : FuzzGenerator,
  state : OracleState,
) -> Int32 {
  let nested_indices : Array[Int32] = []
  for i = 0; i < state.rows.length(); i = i + 1 {
    if state.rows[i].mode == RowMode::ModeNestedList {
      nested_indices.push(i)
    }
  }
  if !nested_indices.is_empty() && self.rng.next_int(5) != 0 {
    nested_indices[self.rng.next_int(nested_indices.length())]
  } else {
    self.rng.next_int(state.rows.length())
  }
}

///|
/// Generates a single non-batch atomic `FuzzOp` valid for the current `state`.
fn FuzzGenerator::generate_atomic_op(
  self : FuzzGenerator,
  state : OracleState,
) -> FuzzOp {
  let outer_len = state.rows.length()
  if outer_len == 0 {
    // Repopulate quickly when outer list is empty while still exercising
    // reusable/portal atom updates occasionally.
    if self.rng.next_int(6) == 0 {
      return FuzzOp::UpdateReusableLabel(new_label=self.next_label("ru"))
    }
    let lop = self.generate_list_op(0, MAX_OUTER, fn() {
      self.make_outer_spec()
    })
    return FuzzOp::OuterList(lop)
  }

  // Weighted category distribution across all 5 composite structures:
  // 0..9   (33%): OuterList (all 12 RxList ops)
  // 10..15 (20%): InnerList (all 12 RxList ops on nested list)
  // 16..18 (10%): SwitchRowMode (5-mode FunctionHost transitions)
  // 19..20 ( 7%): FlipOuterLabel (AtomHost + rx_attr + FunctionHost text)
  // 21..22 ( 7%): FlipInnerTag (nested AtomHost inside inner RxList)
  // 23..25 (10%): MoveReusable / UpdateReusableLabel
  // 26..29 (13%): MovePortal / UpdatePortalText
  let bucket = self.rng.next_int(30)
  if bucket < 10 {
    let lop = self.generate_list_op(outer_len, MAX_OUTER, fn() {
      self.make_outer_spec()
    })
    FuzzOp::OuterList(lop)
  } else if bucket < 16 {
    let row_idx = self.pick_inner_target_row(state)
    let cur_inner = state.rows[row_idx].inner.length()
    let lop = self.generate_list_op(cur_inner, MAX_INNER, fn() {
      self.make_inner_spec()
    })
    FuzzOp::InnerList(row_idx~, op=lop)
  } else if bucket < 19 {
    let row_idx = self.rng.next_int(outer_len)
    let cur_code = state.rows[row_idx].mode.to_code()
    // Prefer switching to a different mode to maximize transition density.
    let delta = 1 + self.rng.next_int(4)
    let next_mode = RowMode::from_code((cur_code + delta) % 5)
    FuzzOp::SwitchRowMode(row_idx~, new_mode=next_mode)
  } else if bucket < 21 {
    let row_idx = self.rng.next_int(outer_len)
    FuzzOp::FlipOuterLabel(row_idx~, new_label=self.next_label("lbl"))
  } else if bucket < 23 {
    let row_idx = self.pick_inner_target_row(state)
    let inner_len = state.rows[row_idx].inner.length()
    if inner_len > 0 {
      let inner_idx = self.rng.next_int(inner_len)
      FuzzOp::FlipInnerTag(row_idx~, inner_idx~, new_tag=self.next_label("it"))
    } else {
      FuzzOp::InnerList(row_idx~, op=ListOp::Push(self.make_inner_spec()))
    }
  } else if bucket < 26 {
    if self.rng.next_int(3) == 0 {
      FuzzOp::UpdateReusableLabel(new_label=self.next_label("ru"))
    } else {
      // ~25% park/unmount (-1), ~75% move to a live row (preferring a different row)
      let owner_row_id = if self.rng.next_int(4) == 0 {
        -1
      } else {
        state.rows[self.rng.next_int(outer_len)].id
      }
      FuzzOp::MoveReusable(owner_row_id~)
    }
  } else {
    let slot = self.rng.next_int(PORTAL_SLOT_COUNT)
    if self.rng.next_int(3) == 0 {
      FuzzOp::UpdatePortalText(
        slot~,
        new_text=self.next_label("pt" + slot.to_string() + "-"),
      )
    } else {
      let owner_row_id = if self.rng.next_int(4) == 0 {
        -1
      } else {
        state.rows[self.rng.next_int(outer_len)].id
      }
      FuzzOp::MovePortal(slot~, owner_row_id~)
    }
  }
}

///|
/// Generates the next `FuzzOp` given the current `OracleState`, occasionally
/// wrapping 2–3 sub-operations into a `BatchMulti` (using a scratch oracle copy
/// so every sub-op is guaranteed valid against the intermediate post-sub-op
/// state).
pub fn FuzzGenerator::next_op(
  self : FuzzGenerator,
  state : OracleState,
) -> FuzzOp {
  // ~10% of steps produce a 2-3 op batch sequence to test `rt.batch` coalescing.
  if self.rng.next_int(10) == 0 {
    let scratch : OracleState = {
      seed: state.seed,
      rows: Array(capacity=state.rows.length()),
      reusable_owner: state.reusable_owner,
      reusable_label: state.reusable_label,
      portal_owners: state.portal_owners.copy(),
      portal_texts: state.portal_texts.copy(),
    }
    for r in state.rows {
      let inner_copy : Array[InnerItemModel] = Array(capacity=r.inner.length())
      for it in r.inner {
        inner_copy.push({ id: it.id, kind: it.kind, tag: it.tag, })
      }
      scratch.rows.push({
        id: r.id,
        label: r.label,
        mode: r.mode,
        inner: inner_copy,
      })
    }
    let count = self.rng.next_range(2, 3)
    let sub_ops : Array[FuzzOp] = Array(capacity=count)
    for _i = 0; _i < count; _i = _i + 1 {
      let sub = self.generate_atomic_op(scratch)
      scratch.apply(sub)
      sub_ops.push(sub)
    }
    FuzzOp::BatchMulti(sub_ops)
  } else {
    self.generate_atomic_op(state)
  }
}

///|
/// Pre-generates an entire deterministic scenario (`InitialTreeSpec` + `steps`
/// `FuzzOp`s) along with coverage statistics so the same replayable plan can
/// be inspected, tested, and applied identically across Oracle, CSR, and
/// SSR/Hydrate tracks.
pub(all) struct FuzzScenario {
  initial : InitialTreeSpec
  ops : Array[FuzzOp]
  coverage : OpCoverageStats
}

///|
/// Generates a complete replayable `FuzzScenario` for `(seed, steps)`.
pub fn generate_scenario(seed : UInt32, steps : Int32) -> FuzzScenario {
  let gen = FuzzGenerator::new(seed)
  let initial = gen.generate_initial(seed)
  let oracle = OracleState::from_spec(initial)
  let ops : Array[FuzzOp] = Array(capacity=steps)
  let coverage = OpCoverageStats::new()
  for _step = 0; _step < steps; _step = _step + 1 {
    let op = gen.next_op(oracle)
    coverage.record_and_apply(oracle, op)
    ops.push(op)
  }
  { initial, ops, coverage, }
}
