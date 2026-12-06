// ---------------------------------------------------------------------------
// M-03.2: Deterministic 200-step RxListHost differential fuzz suites (pure
// CompactElementHost + rx_list_indexed + mixed/nested/ReusableHost) and full
// dev-diagnostics negative tampering branch verification.
// ---------------------------------------------------------------------------

///|
priv struct DetPrng {
  mut state : UInt32
}

///|
fn DetPrng::new(seed : UInt32) -> DetPrng {
  { state: if seed == 0U { 0x9E37_79B9U } else { seed }, }
}

///|
fn DetPrng::next_u32(self : DetPrng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
fn DetPrng::next_int(self : DetPrng, bound : Int32) -> Int32 {
  if bound <= 1 {
    return 0
  }
  (self.next_u32() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Pure structural DOM serializer skipping comment nodes so differential tests
/// verify exact element tags, classes, ids, data-id attributes, and text order.
fn serialize_dom_tree(node : @dom.DomNode) -> String {
  let buf = StringBuilder()
  write_dom_children(node, buf)
  buf.to_string()
}

///|
fn write_dom_children(node : @dom.DomNode, buf : StringBuilder) -> Unit {
  for kid in node.child_nodes() {
    let nt = kid.node_type()
    if nt == 8 {
      continue
    } else if nt == 3 {
      let txt = kid.node_value()
      if !txt.is_empty() {
        buf.write_string("T(")
        buf.write_string(txt)
        buf.write_char(')')
      }
    } else if nt == 1 {
      match kid.as_element() {
        Some(el) => {
          buf.write_string("<")
          buf.write_string(el.tag_name().to_lower())
          let cls = el.get_class_name()
          if !cls.is_empty() {
            buf.write_string(".")
            buf.write_string(cls)
          }
          match el.get_attribute("id") {
            Some(id_v) if !id_v.is_empty() => {
              buf.write_string("#")
              buf.write_string(id_v)
            }
            _ => ()
          }
          match el.get_attribute("data-id") {
            Some(did) => {
              buf.write_string("[id=")
              buf.write_string(did)
              buf.write_char(']')
            }
            None => ()
          }
          buf.write_char('>')
          write_dom_children(kid, buf)
          buf.write_string("</>")
        }
        None => ()
      }
    }
  }
}

///|
fn[T] model_splice(
  model : Array[T],
  start : Int32,
  delete_count : Int32,
  inserted : Array[T],
) -> Unit {
  let len = model.length()
  let norm_start = if start < 0 { 0 } else if start > len { len } else { start }
  let max_del = len - norm_start
  let norm_del = if delete_count < 0 {
    0
  } else if delete_count > max_del {
    max_del
  } else {
    delete_count
  }
  let next : Array[T] = Array(capacity=len - norm_del + inserted.length())
  for i = 0; i < norm_start; i = i + 1 {
    next.push(model[i])
  }
  for item in inserted {
    next.push(item)
  }
  for i = norm_start + norm_del; i < len; i = i + 1 {
    next.push(model[i])
  }
  model.clear()
  for item in next {
    model.push(item)
  }
}

///|
fn[T] model_swap(
  model : Array[T],
  start : Int32,
  new_start : Int32,
  limit : Int32,
) -> Unit {
  for i = 0; i < limit; i = i + 1 {
    let tmp = model[start + i]
    model[start + i] = model[new_start + i]
    model[new_start + i] = tmp
  }
}

///|
fn[T] model_reposition(
  model : Array[T],
  start : Int32,
  new_start : Int32,
  limit : Int32,
) -> Unit {
  if start == new_start {
    return
  }
  let len = model.length()
  let block : Array[T] = Array(capacity=limit)
  for i = 0; i < limit; i = i + 1 {
    block.push(model[start + i])
  }
  let rest : Array[T] = Array(capacity=len - limit)
  for i = 0; i < start; i = i + 1 {
    rest.push(model[i])
  }
  for i = start + limit; i < len; i = i + 1 {
    rest.push(model[i])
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
  model.clear()
  for item in next {
    model.push(item)
  }
}

///|
/// Stable insertion sort for small reference models so sort comparison is
/// guaranteed deterministic and stable just like `RxList::sort_self`.
fn[T] model_stable_sort(model : Array[T], cmp : (T, T) -> Int32) -> Unit {
  let len = model.length()
  for i = 1; i < len; i = i + 1 {
    let key = model[i]
    let mut j = i - 1
    while j >= 0 && cmp(model[j], key) > 0 {
      model[j + 1] = model[j]
      j = j - 1
    }
    model[j + 1] = key
  }
}

///|
fn[T] model_apply_permutation(
  model : Array[T],
  moves : Array[(Int32, Int32)],
) -> Unit {
  let snapshot : Array[T] = Array(capacity=model.length())
  for item in model {
    snapshot.push(item)
  }
  for pair in moves {
    let (old_idx, new_idx) = pair
    model[new_idx] = snapshot[old_idx]
  }
}

///|
fn make_random_permutation_moves(
  rng : DetPrng,
  len : Int32,
) -> Array[(Int32, Int32)] {
  let perm : Array[Int32] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    perm.push(i)
  }
  // Fisher-Yates shuffle on target positions
  for i = len - 1; i > 0; i = i - 1 {
    let j = rng.next_int(i + 1)
    let tmp = perm[i]
    perm[i] = perm[j]
    perm[j] = tmp
  }
  let moves : Array[(Int32, Int32)] = []
  for old_idx = 0; old_idx < len; old_idx = old_idx + 1 {
    let new_idx = perm[old_idx]
    if old_idx != new_idx {
      moves.push((old_idx, new_idx))
    }
  }
  moves
}

///|
fn serialize_pure_list_dom(ul_node : @dom.DomNode) -> String {
  let parts : Array[String] = []
  for kid in ul_node.child_nodes() {
    let nt = kid.node_type()
    if nt == 8 {
      continue
    } else if nt == 1 {
      let did = match kid.as_element() {
        Some(el) => el.get_attribute("data-id").unwrap_or("?")
        None => "?"
      }
      parts.push(did + "=" + kid.text_content())
    } else {
      parts.push("STRAY:" + nt.to_string() + ":" + kid.node_value())
    }
  }
  parts.join("|")
}

///|
fn expected_pure_list_dom(model : Array[Int32], indexed : Bool) -> String {
  let parts : Array[String] = Array(capacity=model.length())
  for i = 0; i < model.length(); i = i + 1 {
    let id = model[i]
    let id_s = id.to_string()
    if indexed {
      parts.push(id_s + "=" + i.to_string() + ":" + id_s)
    } else {
      parts.push(id_s + "=item-" + id_s)
    }
  }
  parts.join("|")
}

///|
fn snapshot_li_nodes_by_id(ul_node : @dom.DomNode) -> Map[Int32, @dom.DomNode] {
  let m : Map[Int32, @dom.DomNode] = Map([])
  for kid in ul_node.child_nodes() {
    if kid.node_type() == 1 {
      match kid.as_element() {
        Some(el) =>
          match el.get_attribute("data-id") {
            Some(s) =>
              match parse_simple_int32(s) {
                Some(v) => m[v] = kid
                None => ()
              }
            None => ()
          }
        None => ()
      }
    }
  }
  m
}

///|
fn parse_simple_int32(s : String) -> Int32? {
  if s.is_empty() {
    return None
  }
  let mut acc : Int32 = 0
  let mut neg = false
  let mut i = 0
  let len = s.length()
  if s.code_unit_at(0) == '-' {
    neg = true
    i = 1
    if len == 1 {
      return None
    }
  }
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    acc = acc * 10 + (cu - 48)
    i = i + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn run_200_step_pure_compact_suite(
  r : Runner,
  app : @dom.DomElement,
  label : String,
  seed : UInt32,
  indexed : Bool,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let rng = DetPrng::new(seed)
    let next_id = Ref(100)
    let alloc_id = fn() -> Int32 {
      let v = next_id.val
      next_id.val = v + 1
      v
    }
    let init_items : Array[Int32] = [1, 2, 3, 4, 5]
    let model : Array[Int32] = [1, 2, 3, 4, 5]
    let items = @delta.rx_list(rt, init_items)
    let base_custom_signals = rt.diagnostics().active_custom_signals
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let dev_errors : Array[String] = []
    ignore(root.on_error(fn(msg) { dev_errors.push(msg) }))

    let list_view = if indexed {
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list_indexed(items, fn(id, idx) {
        @core.li()
        ..attr("data-id", id.to_string())
        ..rx_text_int(idx)
        ..text(":" + id.to_string())
        .to_view()
      })
      .to_view()
    } else {
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(id) {
        @core.li()
        ..attr("data-id", id.to_string())
        ..text("item-" + id.to_string())
        .to_view()
      })
      .to_view()
    }
    root.render(list_view)

    let ul_node = ul_ref.get().unwrap().as_node()
    // Prove direct subscription on source RxList (zero intermediate derived RxList).
    r.check_eq_int(
      label + ": direct patch_channel subscriber_count == 1",
      items.patch_channel().subscriber_count(),
      1,
    )
    r.check_eq_int(
      label + ": zero intermediate derived RxList (active_custom_signals)",
      rt.diagnostics().active_custom_signals,
      base_custom_signals,
    )
    if !indexed {
      // Only the single direct PatchSubscription effect exists (zero per-row effects).
      r.check_eq_int(
        label +
        ": pure static compact rows allocate only 1 subscription effect (0 per-row)",
        rt.diagnostics().active_effects,
        1,
      )
    }

    let dom_mismatches : Array[String] = []
    let compact_mismatches : Array[String] = []
    let comment_mismatches : Array[String] = []
    let identity_mismatches : Array[String] = []
    let derived_mismatches : Array[String] = []

    let mut op_splice_ins : Int32 = 0
    let mut op_splice_del : Int32 = 0
    let mut op_splice_both : Int32 = 0
    let mut op_splice_noop : Int32 = 0
    let mut op_set_at : Int32 = 0
    let mut op_swap : Int32 = 0
    let mut op_reposition : Int32 = 0
    let mut op_sort_asc : Int32 = 0
    let mut op_sort_desc : Int32 = 0
    let mut op_reorder_perm : Int32 = 0
    let mut op_clear : Int32 = 0
    let mut op_replace_all : Int32 = 0
    let mut op_batch : Int32 = 0

    let steps = 200
    for step = 0; step < steps; step = step + 1 {
      let cur_len = model.length()
      let mut is_reorder_step = false
      let pre_nodes : Map[Int32, @dom.DomNode] = if cur_len > 0 {
        snapshot_li_nodes_by_id(ul_node)
      } else {
        Map([])
      }

      // Deterministic coverage of all operation classes (ensure empty lists refill).
      let choice = if cur_len == 0 {
        if rng.next_int(3) == 0 {
          11 // ReplaceAll non-empty
        } else {
          0 // Splice insert
        }
      } else {
        rng.next_int(13)
      }

      if choice == 0 {
        // Pure insert via Splice (head / middle / tail)
        let pos = if cur_len == 0 {
          0
        } else {
          let mode = rng.next_int(3)
          if mode == 0 {
            0
          } else if mode == 1 {
            cur_len
          } else {
            rng.next_int(cur_len + 1)
          }
        }
        let count = 1 + rng.next_int(4)
        let ins : Array[Int32] = Array(capacity=count)
        for _k = 0; _k < count; _k = _k + 1 {
          ins.push(alloc_id())
        }
        ignore(items.splice(pos, 0, inserted=ins))
        model_splice(model, pos, 0, ins)
        op_splice_ins = op_splice_ins + 1
      } else if choice == 1 {
        // Pure delete via Splice (head / middle / tail)
        let pos = rng.next_int(cur_len)
        let max_d = cur_len - pos
        let del = 1 + rng.next_int(if max_d > 3 { 3 } else { max_d })
        ignore(items.splice(pos, del))
        model_splice(model, pos, del, [])
        op_splice_del = op_splice_del + 1
      } else if choice == 2 {
        // Combined delete + insert Splice
        let pos = rng.next_int(cur_len + 1)
        let max_d = cur_len - pos
        let del = if max_d == 0 {
          0
        } else {
          1 + rng.next_int(if max_d > 3 { 3 } else { max_d })
        }
        let ins_len = 1 + rng.next_int(3)
        let ins : Array[Int32] = Array(capacity=ins_len)
        for _k = 0; _k < ins_len; _k = _k + 1 {
          ins.push(alloc_id())
        }
        ignore(items.splice(pos, del, inserted=ins))
        model_splice(model, pos, del, ins)
        op_splice_both = op_splice_both + 1
      } else if choice == 3 {
        // No-op Splice
        let pos = rng.next_int(cur_len + 1)
        ignore(items.splice(pos, 0, inserted=[]))
        op_splice_noop = op_splice_noop + 1
      } else if choice == 4 {
        // SetAt
        let pos = rng.next_int(cur_len)
        let nv = alloc_id()
        items.set(pos, nv)
        model[pos] = nv
        op_set_at = op_set_at + 1
      } else if choice == 5 && cur_len >= 2 {
        // Swap (single or non-overlapping block limit=1..3)
        let max_lim = cur_len / 2
        let lim = 1 + rng.next_int(if max_lim > 3 { 3 } else { max_lim })
        let a = rng.next_int(cur_len - 2 * lim + 1)
        let b_min = a + lim
        let b = b_min + rng.next_int(cur_len - lim - b_min + 1)
        items.swap(a, b, limit=lim)
        model_swap(model, a, b, lim)
        is_reorder_step = true
        op_swap = op_swap + 1
      } else if choice == 6 && cur_len >= 2 {
        // Reposition (single or block limit=1..3)
        let max_lim = if cur_len > 3 { 3 } else { cur_len - 1 }
        let lim = 1 + rng.next_int(max_lim)
        let max_start = cur_len - lim
        let s = rng.next_int(max_start + 1)
        let ns = rng.next_int(max_start + 1)
        items.reposition(s, ns, limit=lim)
        model_reposition(model, s, ns, lim)
        is_reorder_step = true
        op_reposition = op_reposition + 1
      } else if choice == 7 && cur_len >= 2 {
        // Sort ascending
        let cmp = fn(x : Int32, y : Int32) -> Int32 { x.compare(y) }
        items.sort_self(cmp)
        model_stable_sort(model, cmp)
        is_reorder_step = true
        op_sort_asc = op_sort_asc + 1
      } else if choice == 8 && cur_len >= 2 {
        // Sort descending
        let cmp = fn(x : Int32, y : Int32) -> Int32 { y.compare(x) }
        items.sort_self(cmp)
        model_stable_sort(model, cmp)
        is_reorder_step = true
        op_sort_desc = op_sort_desc + 1
      } else if choice == 9 && cur_len >= 2 {
        // Arbitrary permutation Reorder
        let moves = make_random_permutation_moves(rng, cur_len)
        items.reorder(moves)
        model_apply_permutation(model, moves)
        is_reorder_step = true
        op_reorder_perm = op_reorder_perm + 1
      } else if choice == 10 {
        // Clear
        items.clear()
        model.clear()
        op_clear = op_clear + 1
      } else if choice == 11 {
        // ReplaceAll (occasionally empty, otherwise 1..8 fresh items)
        let next_len = if cur_len > 0 && rng.next_int(4) == 0 {
          0
        } else {
          1 + rng.next_int(8)
        }
        let next_arr : Array[Int32] = Array(capacity=next_len)
        for _k = 0; _k < next_len; _k = _k + 1 {
          next_arr.push(alloc_id())
        }
        items.replace_data(next_arr)
        model.clear()
        for v in next_arr {
          model.push(v)
        }
        op_replace_all = op_replace_all + 1
      } else {
        // Multi-patch rt.batch: push + set + swap + optional splice delete
        let id1 = alloc_id()
        let id2 = alloc_id()
        let id3 = alloc_id()
        rt.batch(fn() {
          items.push(id1)
          model.push(id1)
          items.unshift(id2)
          model_splice(model, 0, 0, [id2])
          let mlen = model.length()
          let set_pos = rng.next_int(mlen)
          items.set(set_pos, id3)
          model[set_pos] = id3
          if mlen >= 2 {
            items.swap(0, mlen - 1)
            model_swap(model, 0, mlen - 1, 1)
          }
          if model.length() > 14 {
            ignore(items.splice(2, 4))
            model_splice(model, 2, 4, [])
          }
        })
        op_batch = op_batch + 1
      }

      // Cap list length gracefully so operations stay dense across 200 steps.
      if model.length() > 24 {
        let trim = model.length() - 12
        ignore(items.splice(6, trim))
        model_splice(model, 6, trim, [])
      }

      // Per-step invariant assertions!
      let actual_dom = serialize_pure_list_dom(ul_node)
      let expected_dom = expected_pure_list_dom(model, indexed)
      if actual_dom != expected_dom && dom_mismatches.length() < 3 {
        dom_mismatches.push(
          "step=" +
          step.to_string() +
          " actual=" +
          actual_dom +
          " expected=" +
          expected_dom,
        )
      }

      let snap = @core.get_retained_diagnostics(rt)
      if snap.compact_hosts_active != model.length() &&
        compact_mismatches.length() < 3 {
        compact_mismatches.push(
          "step=" +
          step.to_string() +
          " compact=" +
          snap.compact_hosts_active.to_string() +
          " model=" +
          model.length().to_string(),
        )
      }

      let total_comments = count_all_comments(ul_node)
      let row_comments = count_comments_with_data(ul_node, "rx list item")
      if (total_comments != 1 || row_comments != 0) &&
        comment_mismatches.length() < 3 {
        comment_mismatches.push(
          "step=" +
          step.to_string() +
          " comments=" +
          total_comments.to_string() +
          " row_comments=" +
          row_comments.to_string(),
        )
      }

      if (
          items.patch_channel().subscriber_count() != 1 ||
          snap.delta.active_custom_signals != base_custom_signals ||
          (!indexed && snap.delta.active_effects != 1)
        ) &&
        derived_mismatches.length() < 3 {
        derived_mismatches.push(
          "step=" +
          step.to_string() +
          " subs=" +
          items.patch_channel().subscriber_count().to_string() +
          " custom_sigs=" +
          snap.delta.active_custom_signals.to_string() +
          " effects=" +
          snap.delta.active_effects.to_string(),
        )
      }

      if is_reorder_step {
        let post_nodes = snapshot_li_nodes_by_id(ul_node)
        for id in model {
          match (pre_nodes.get(id), post_nodes.get(id)) {
            (Some(a), Some(b)) =>
              if !a.same_node(b) && identity_mismatches.length() < 3 {
                identity_mismatches.push(
                  "step=" + step.to_string() + " id=" + id.to_string(),
                )
              }
            _ =>
              if identity_mismatches.length() < 3 {
                identity_mismatches.push(
                  "step=" + step.to_string() + " missing_id=" + id.to_string(),
                )
              }
          }
        }
      }
    }

    r.check_eq_int(
      label + ": zero dev diagnostic errors across 200 steps",
      dev_errors.length(),
      0,
    )
    r.check_eq_str(
      label + ": 200-step DOM verbatim match",
      dom_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      label + ": 200-step 100% CompactElementHost count",
      compact_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      label + ": 200-step exactly 1 <!--rx list--> comment (0 row comments)",
      comment_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      label + ": 200-step Reorder DOM identity === preserved",
      identity_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      label + ": 200-step zero intermediate derived RxList",
      derived_mismatches.join("; "),
      "",
    )
    // Verify every operation category was exercised.
    r.check(
      label + ": all patch & reorder variants exercised",
      op_splice_ins > 0 &&
      op_splice_del > 0 &&
      op_splice_both > 0 &&
      op_splice_noop > 0 &&
      op_set_at > 0 &&
      op_swap > 0 &&
      op_reposition > 0 &&
      op_sort_asc > 0 &&
      op_sort_desc > 0 &&
      op_reorder_perm > 0 &&
      op_clear > 0 &&
      op_replace_all > 0 &&
      op_batch > 0,
    )

    // Final clear check before root.destroy().
    items.clear()
    r.check_eq_int(
      label + ": post-200 clear leaves only <!--rx list-->",
      ul_node.child_count(),
      1,
    )
    r.check_eq_int(
      label + ": post-200 clear compact_hosts_active == 0",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      0,
    )
    r.check_eq_int(
      label + ": post-200 clear light_bindings == 0",
      @core.get_retained_diagnostics(rt).total_active_light_bindings,
      0,
    )
    r.check_eq_int(
      label + ": post-200 clear zero dev errors",
      dev_errors.length(),
      0,
    )

    root.destroy()
    r.check_eq_int(
      label + ": subscriber_count == 0 after root.destroy()",
      items.patch_channel().subscriber_count(),
      0,
    )
  })
  scope.dispose()
  assert_clean_after_destroy(r, label, rt, box, root)
  cleanup_container(box)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_rx_list_200_step_pure_compact_differential(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  run_200_step_pure_compact_suite(
    r, app, "fuzz200_pure_rx_list", 0x5A17_C0DEU, false,
  )
  run_200_step_pure_compact_suite(
    r, app, "fuzz200_pure_rx_list_indexed", 0x1D3E_9F42U, true,
  )
}

///|
priv enum MixedRowItem {
  Compact(Int32)
  EmptyRow(Int32)
  PrimText(Int32)
  BoolRow(Int32, Bool)
  AtomRow(Int32)
  DynRow(Int32)
  CompRow(Int32)
  ReuseDirect(Int32)
  ReuseWrapped(Int32)
  NestedDirect(Int32, Int32) // (uid, inner_slot 0..1)
  NestedWrapped(Int32, Int32) // (uid, inner_slot 0..1)
}

///|
fn MixedRowItem::sort_key(self : MixedRowItem) -> Int32 {
  match self {
    Compact(id) => id
    EmptyRow(id) => id
    PrimText(id) => id
    BoolRow(id, _) => id
    AtomRow(id) => id
    DynRow(id) => id
    CompRow(id) => id
    ReuseDirect(id) => id
    ReuseWrapped(id) => id
    NestedDirect(id, _) => id
    NestedWrapped(id, _) => id
  }
}

///|
fn MixedRowItem::is_reuse_direct(self : MixedRowItem) -> Bool {
  match self {
    ReuseDirect(_) => true
    _ => false
  }
}

///|
fn MixedRowItem::is_reuse_wrapped(self : MixedRowItem) -> Bool {
  match self {
    ReuseWrapped(_) => true
    _ => false
  }
}

///|
fn model_contains_reuse_direct(model : Array[MixedRowItem]) -> Bool {
  for item in model {
    if item.is_reuse_direct() {
      return true
    }
  }
  false
}

///|
fn model_contains_reuse_wrapped(model : Array[MixedRowItem]) -> Bool {
  for item in model {
    if item.is_reuse_wrapped() {
      return true
    }
  }
  false
}

///|
fn expected_mixed_dom(
  model : Array[MixedRowItem],
  atom_val : String,
  dyn_mode : Int32,
  reuse_a_val : Int32,
  reuse_b_val : Int32,
  inner_direct_models : Array[Array[Int32]],
  inner_wrapped_models : Array[Array[Int32]],
) -> String {
  let buf = StringBuilder()
  for item in model {
    match item {
      Compact(id) => {
        buf.write_string("<span.c-row[id=")
        buf.write_string(id.to_string())
        buf.write_string("]>T(C:")
        buf.write_string(id.to_string())
        buf.write_string(")</>")
      }
      EmptyRow(_) => ()
      PrimText(id) => {
        buf.write_string("T([P:")
        buf.write_string(id.to_string())
        buf.write_string("])")
      }
      BoolRow(_, _) => ()
      AtomRow(_) =>
        if !atom_val.is_empty() {
          buf.write_string("T(")
          buf.write_string(atom_val)
          buf.write_char(')')
        }
      DynRow(id) =>
        if dyn_mode == 0 {
          buf.write_string("<b.d-el>T(D:")
          buf.write_string(id.to_string())
          buf.write_string(")</>")
        } else if dyn_mode == 1 {
          buf.write_string("T(DT:")
          buf.write_string(id.to_string())
          buf.write_char(')')
        } else {
          ()
        }
      CompRow(id) => {
        buf.write_string("<em.comp-row>T(K:")
        buf.write_string(id.to_string())
        buf.write_string(")</>")
      }
      ReuseDirect(_) => {
        buf.write_string(
          "<div.ra-box#fuzz-ra-box><input#fuzz-ra-in></>T(RA:)T(",
        )
        buf.write_string(reuse_a_val.to_string())
        buf.write_string(")</>")
      }
      ReuseWrapped(id) => {
        buf.write_string("<div.rw-wrap[id=")
        buf.write_string(id.to_string())
        buf.write_string(
          "]><div.rb-box#fuzz-rb-box><input#fuzz-rb-in></>T(RB:)T(",
        )
        buf.write_string(reuse_b_val.to_string())
        buf.write_string(")</></>")
      }
      NestedDirect(_, slot) =>
        for sub_id in inner_direct_models[slot] {
          buf.write_string("<i.nd-item[id=")
          buf.write_string(sub_id.to_string())
          buf.write_string("]>T(ND:")
          buf.write_string(sub_id.to_string())
          buf.write_string(")</>")
        }
      NestedWrapped(id, slot) => {
        buf.write_string("<section.nw-wrap[id=")
        buf.write_string(id.to_string())
        buf.write_string("]>")
        for sub_id in inner_wrapped_models[slot] {
          buf.write_string("<u.nw-item[id=")
          buf.write_string(sub_id.to_string())
          buf.write_string("]>T(NW:")
          buf.write_string(sub_id.to_string())
          buf.write_string(")</>")
        }
        buf.write_string("</>")
      }
    }
  }
  buf.to_string()
}

///|
fn expected_mixed_compact_count(
  model : Array[MixedRowItem],
  inner_direct_models : Array[Array[Int32]],
  inner_wrapped_models : Array[Array[Int32]],
) -> Int32 {
  let mut count : Int32 = 0
  for item in model {
    match item {
      Compact(_) => count = count + 1
      ReuseWrapped(_) => count = count + 1
      NestedDirect(_, slot) =>
        count = count + inner_direct_models[slot].length()
      NestedWrapped(_, slot) =>
        count = count + 1 + inner_wrapped_models[slot].length()
      _ => ()
    }
  }
  count
}

///|
fn test_rx_list_200_step_mixed_nested_and_reusable_differential(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let rng = DetPrng::new(0xB17E_F00DU)
    let next_id = Ref(10)
    let alloc_id = fn() -> Int32 {
      let v = next_id.val
      next_id.val = v + 1
      v
    }

    let shared_atom = @delta.atom(rt, "[A0]")
    let shared_mode = @delta.atom(rt, 0)
    // Sibling RxList hosting moved ReusableHandles (cross-list move coverage!).
    let side_list : @delta.RxList[String] = @delta.rx_list(rt, [])
    let side_has_a = Ref(false)
    let side_has_b = Ref(false)
    let mut atom_val = "[A0]"
    let mut mode_val : Int32 = 0

    let side_push = fn(tag : String) -> Unit {
      if tag == "A" && !side_has_a.val {
        side_has_a.val = true
        side_list.push("A")
      } else if tag == "B" && !side_has_b.val {
        side_has_b.val = true
        side_list.push("B")
      }
    }
    let side_remove = fn(tag : String) -> Unit {
      let arr = side_list.peek_array()
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i] == tag {
          ignore(side_list.splice(i, 1))
          break
        }
      }
      if tag == "A" {
        side_has_a.val = false
      } else if tag == "B" {
        side_has_b.val = false
      }
    }

    // Two independent ReusableHandles with internal Run-Once components,
    // stateful Atoms, and dirty <input> elements.
    let exec_a = Ref(0)
    let exec_b = Ref(0)
    let reuse_a_state = @delta.atom(rt, 1)
    let reuse_b_state = @delta.atom(rt, 10)
    let mut reuse_a_val : Int32 = 1
    let mut reuse_b_val : Int32 = 10
    let input_a_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let input_b_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

    let reuse_a = @core.create_reusable(
      @core.component(name="FuzzReuseA", fn(_ctx) {
        exec_a.val = exec_a.val + 1
        @core.div()
        ..class("ra-box")
        ..id("fuzz-ra-box")
        ..child_el(
          @core.input()..id("fuzz-ra-in")..ref_el(input_a_ref)..value("init-a"),
        )
        ..text("RA:")
        ..rx_text_int(reuse_a_state)
        .to_view()
      }),
    )
    let reuse_b = @core.create_reusable(
      @core.component(name="FuzzReuseB", fn(_ctx) {
        exec_b.val = exec_b.val + 1
        @core.div()
        ..class("rb-box")
        ..id("fuzz-rb-box")
        ..child_el(
          @core.input()..id("fuzz-rb-in")..ref_el(input_b_ref)..value("init-b"),
        )
        ..text("RB:")
        ..rx_text_int(reuse_b_state)
        .to_view()
      }),
    )

    // Nested inner RxLists (2 direct-row slots, 2 wrapped-row slots).
    let inner_direct_lists : Array[@delta.RxList[Int32]] = [
      @delta.rx_list(rt, [1, 2]),
      @delta.rx_list(rt, [3]),
    ]
    let inner_direct_models : Array[Array[Int32]] = [[1, 2], [3]]
    let inner_wrapped_lists : Array[@delta.RxList[Int32]] = [
      @delta.rx_list(rt, [4, 5]),
      @delta.rx_list(rt, []),
    ]
    let inner_wrapped_models : Array[Array[Int32]] = [[4, 5], []]

    // ComponentHost Run-Once & live cleanup tracking.
    let comp_exec_counts : Map[Int32, Int32] = Map([])
    let live_comp_ids : Map[Int32, Bool] = Map([])
    let row_scope_cleanups = Ref(0)

    let init_rows : Array[MixedRowItem] = [
      Compact(alloc_id()),
      EmptyRow(alloc_id()),
      PrimText(alloc_id()),
      BoolRow(alloc_id(), false),
      AtomRow(alloc_id()),
      DynRow(alloc_id()),
      CompRow(alloc_id()),
      ReuseDirect(alloc_id()),
      ReuseWrapped(alloc_id()),
      NestedDirect(alloc_id(), 0),
      NestedWrapped(alloc_id(), 0),
    ]
    let model : Array[MixedRowItem] = []
    for item in init_rows {
      model.push(item)
    }
    let outer_list = @delta.rx_list(rt, init_rows)
    let base_custom_signals = rt.diagnostics().active_custom_signals
    let mixed_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let dev_errors : Array[String] = []
    ignore(root.on_error(fn(msg) { dev_errors.push(msg) }))

    root.render(
      @core.div()
      ..child_el(
        @core.div()
        ..id("fuzz-mixed-host")
        ..ref_el(mixed_ref)
        ..rx_list(outer_list, fn(item) {
          match item {
            Compact(id) =>
              @core.span()
              ..class("c-row")
              ..attr("data-id", id.to_string())
              ..text("C:" + id.to_string())
              .to_view()
            EmptyRow(_) => @core.empty()
            PrimText(id) => @core.text("[P:" + id.to_string() + "]")
            BoolRow(_, b) => @core.bool_text(b)
            AtomRow(_) => @core.atom_text(shared_atom)
            DynRow(id) =>
              @core.dynamic(fn() {
                let m = shared_mode.get()
                if m == 0 {
                  @core.el("b")
                  ..class("d-el")
                  ..text("D:" + id.to_string())
                  .to_view()
                } else if m == 1 {
                  @core.text("DT:" + id.to_string())
                } else {
                  @core.empty()
                }
              })
            CompRow(id) => {
              // Also register a row-level scope cleanup to verify row OwnerScope disposal!
              rt.on_cleanup(fn() {
                row_scope_cleanups.val = row_scope_cleanups.val + 1
              })
              @core.component(name="FuzzMixedComp", fn(ctx) {
                let prev = comp_exec_counts.get(id).unwrap_or(0)
                comp_exec_counts[id] = prev + 1
                live_comp_ids[id] = true
                let local_label = @delta.atom(
                  ctx.runtime(),
                  "K:" + id.to_string(),
                )
                ctx.on_cleanup(fn() { live_comp_ids.remove(id) })
                @core.el("em")
                ..class("comp-row")
                ..rx_text(local_label)
                .to_view()
              })
            }
            ReuseDirect(_) => reuse_a.view()
            ReuseWrapped(id) =>
              @core.div()
              ..class("rw-wrap")
              ..attr("data-id", id.to_string())
              ..child(reuse_b.view())
              .to_view()
            NestedDirect(_, slot) =>
              @core.rx_list(inner_direct_lists[slot], fn(sub_id) {
                @core.el("i")
                ..class("nd-item")
                ..attr("data-id", sub_id.to_string())
                ..text("ND:" + sub_id.to_string())
                .to_view()
              })
            NestedWrapped(id, slot) =>
              @core.section()
              ..class("nw-wrap")
              ..attr("data-id", id.to_string())
              ..rx_list(inner_wrapped_lists[slot], fn(sub_id) {
                @core.el("u")
                ..class("nw-item")
                ..attr("data-id", sub_id.to_string())
                ..text("NW:" + sub_id.to_string())
                .to_view()
              })
              .to_view()
          }
        }),
      )
      ..child_el(
        @core.div()
        ..id("fuzz-side-list")
        ..rx_list(side_list, fn(tag) {
          if tag == "A" {
            reuse_a.view()
          } else {
            reuse_b.view()
          }
        }),
      )
      .to_view(),
    )

    let mixed_node = mixed_ref.get().unwrap().as_node()
    // Prove zero intermediate derived RxList on outer_list.
    r.check_eq_int(
      "fuzz200_mixed: outer patch_channel subscriber_count == 1",
      outer_list.patch_channel().subscriber_count(),
      1,
    )
    r.check_eq_int(
      "fuzz200_mixed: zero intermediate derived RxList (active_custom_signals)",
      rt.diagnostics().active_custom_signals,
      base_custom_signals,
    )

    // Capture original live <input> DOM elements and set dirty user values!
    let orig_in_a = input_a_ref.get().unwrap()
    let orig_in_b = input_b_ref.get().unwrap()
    orig_in_a.set_input_value(Some("dirty-A-keep"))
    orig_in_b.set_input_value(Some("dirty-B-keep"))
    r.check_eq_str(
      "fuzz200_mixed: orig_in_a dirty value set",
      orig_in_a.get_input_value(),
      "dirty-A-keep",
    )
    r.check_eq_str(
      "fuzz200_mixed: orig_in_b dirty value set",
      orig_in_b.get_input_value(),
      "dirty-B-keep",
    )
    r.check_eq_int("fuzz200_mixed: initial exec_a == 1", exec_a.val, 1)
    r.check_eq_int("fuzz200_mixed: initial exec_b == 1", exec_b.val, 1)

    let make_non_reusable_item = fn() -> MixedRowItem {
      let k = rng.next_int(9)
      let id = alloc_id()
      if k == 0 {
        Compact(id)
      } else if k == 1 {
        EmptyRow(id)
      } else if k == 2 {
        PrimText(id)
      } else if k == 3 {
        BoolRow(id, rng.next_int(2) == 0)
      } else if k == 4 {
        AtomRow(id)
      } else if k == 5 {
        DynRow(id)
      } else if k == 6 {
        CompRow(id)
      } else if k == 7 {
        NestedDirect(id, rng.next_int(2))
      } else {
        NestedWrapped(id, rng.next_int(2))
      }
    }

    let make_candidate_item = fn(
      allow_ra : Bool,
      allow_rb : Bool,
    ) -> MixedRowItem {
      let roll = rng.next_int(12)
      if roll == 10 && allow_ra {
        ReuseDirect(alloc_id())
      } else if roll == 11 && allow_rb {
        ReuseWrapped(alloc_id())
      } else {
        make_non_reusable_item()
      }
    }

    let dom_mismatches : Array[String] = []
    let compact_mismatches : Array[String] = []
    let reuse_mismatches : Array[String] = []
    let comp_mismatches : Array[String] = []

    let mut reuse_cross_moves : Int32 = 0
    let mut inner_mutations : Int32 = 0
    let mut dyn_toggles : Int32 = 0

    let steps = 200
    for step = 0; step < steps; step = step + 1 {
      let cur_len = model.length()
      let op = if cur_len == 0 {
        0 // refill
      } else {
        rng.next_int(14)
      }

      if op == 0 {
        // Splice insert (may insert ReuseDirect / ReuseWrapped if currently unmounted & unparked)
        let pos = if cur_len == 0 { 0 } else { rng.next_int(cur_len + 1) }
        let count = 1 + rng.next_int(3)
        let mut can_ra = !model_contains_reuse_direct(model) && !side_has_a.val
        let mut can_rb = !model_contains_reuse_wrapped(model) && !side_has_b.val
        let ins : Array[MixedRowItem] = Array(capacity=count)
        for _k = 0; _k < count; _k = _k + 1 {
          let it = make_candidate_item(can_ra, can_rb)
          if it.is_reuse_direct() {
            can_ra = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          if it.is_reuse_wrapped() {
            can_rb = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          ins.push(it)
        }
        ignore(outer_list.splice(pos, 0, inserted=ins))
        model_splice(model, pos, 0, ins)
      } else if op == 1 {
        // Splice delete
        let pos = rng.next_int(cur_len)
        let max_d = cur_len - pos
        let del = 1 + rng.next_int(if max_d > 3 { 3 } else { max_d })
        ignore(outer_list.splice(pos, del))
        model_splice(model, pos, del, [])
      } else if op == 2 {
        // Splice replace (delete + insert, potentially rescuing & reinserting a reusable!)
        let pos = rng.next_int(cur_len)
        let max_d = cur_len - pos
        let del = 1 + rng.next_int(if max_d > 2 { 2 } else { max_d })
        let mut del_has_ra = false
        let mut del_has_rb = false
        for i = pos; i < pos + del; i = i + 1 {
          if model[i].is_reuse_direct() {
            del_has_ra = true
          }
          if model[i].is_reuse_wrapped() {
            del_has_rb = true
          }
        }
        let mut can_ra = (!model_contains_reuse_direct(model) || del_has_ra) &&
          !side_has_a.val
        let mut can_rb = (!model_contains_reuse_wrapped(model) || del_has_rb) &&
          !side_has_b.val
        let ins_len = 1 + rng.next_int(2)
        let ins : Array[MixedRowItem] = Array(capacity=ins_len)
        for _k = 0; _k < ins_len; _k = _k + 1 {
          let it = make_candidate_item(can_ra, can_rb)
          if it.is_reuse_direct() {
            can_ra = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          if it.is_reuse_wrapped() {
            can_rb = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          ins.push(it)
        }
        ignore(outer_list.splice(pos, del, inserted=ins))
        model_splice(model, pos, del, ins)
      } else if op == 3 {
        // SetAt
        let pos = rng.next_int(cur_len)
        let can_ra = (
            !model_contains_reuse_direct(model) || model[pos].is_reuse_direct()
          ) &&
          !side_has_a.val
        let can_rb = (
            !model_contains_reuse_wrapped(model) ||
            model[pos].is_reuse_wrapped()
          ) &&
          !side_has_b.val
        let nv = make_candidate_item(can_ra, can_rb)
        if nv.is_reuse_direct() || nv.is_reuse_wrapped() {
          reuse_cross_moves = reuse_cross_moves + 1
        }
        outer_list.set(pos, nv)
        model[pos] = nv
      } else if op == 4 && cur_len >= 2 {
        // Swap (single or block)
        let max_lim = cur_len / 2
        let lim = 1 + rng.next_int(if max_lim > 2 { 2 } else { max_lim })
        let a = rng.next_int(cur_len - 2 * lim + 1)
        let b_min = a + lim
        let b = b_min + rng.next_int(cur_len - lim - b_min + 1)
        outer_list.swap(a, b, limit=lim)
        model_swap(model, a, b, lim)
      } else if op == 5 && cur_len >= 2 {
        // Reposition (single or block)
        let max_lim = if cur_len > 2 { 2 } else { 1 }
        let lim = 1 + rng.next_int(max_lim)
        let max_s = cur_len - lim
        let s = rng.next_int(max_s + 1)
        let ns = rng.next_int(max_s + 1)
        outer_list.reposition(s, ns, limit=lim)
        model_reposition(model, s, ns, lim)
      } else if op == 6 && cur_len >= 2 {
        // Sort (ascending or descending by sort_key)
        let asc = rng.next_int(2) == 0
        let cmp = if asc {
          fn(a : MixedRowItem, b : MixedRowItem) -> Int32 {
            a.sort_key().compare(b.sort_key())
          }
        } else {
          fn(a : MixedRowItem, b : MixedRowItem) -> Int32 {
            b.sort_key().compare(a.sort_key())
          }
        }
        outer_list.sort_self(cmp)
        model_stable_sort(model, cmp)
      } else if op == 7 && cur_len >= 2 {
        // General permutation reorder
        let moves = make_random_permutation_moves(rng, cur_len)
        outer_list.reorder(moves)
        model_apply_permutation(model, moves)
      } else if op == 8 {
        // Clear outer list (rescues any ReusableHost in the list!)
        outer_list.clear()
        model.clear()
      } else if op == 9 {
        // ReplaceAll (rescues & may immediately re-host ReuseDirect/ReuseWrapped!)
        let count = 2 + rng.next_int(6)
        let mut can_ra = !side_has_a.val
        let mut can_rb = !side_has_b.val
        let next_arr : Array[MixedRowItem] = Array(capacity=count)
        for _k = 0; _k < count; _k = _k + 1 {
          let it = make_candidate_item(can_ra, can_rb)
          if it.is_reuse_direct() {
            can_ra = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          if it.is_reuse_wrapped() {
            can_rb = false
            reuse_cross_moves = reuse_cross_moves + 1
          }
          next_arr.push(it)
        }
        outer_list.replace_data(next_arr)
        model.clear()
        for it in next_arr {
          model.push(it)
        }
      } else if op == 10 {
        // Explicit ReusableHost cross-slot / cross-row move + inner state bump!
        if rng.next_int(2) == 0 {
          reuse_a_val = reuse_a_val + 1
          reuse_a_state.set(reuse_a_val)
          if model_contains_reuse_direct(model) {
            // Find and remove from list, optionally park externally or move to another row!
            let mut idx = -1
            for i = 0; i < model.length(); i = i + 1 {
              if model[i].is_reuse_direct() {
                idx = i
                break
              }
            }
            if idx >= 0 {
              ignore(outer_list.splice(idx, 1))
              model_splice(model, idx, 1, [])
              if rng.next_int(2) == 0 {
                side_push("A")
              } else {
                let target = rng.next_int(model.length() + 1)
                let moved = ReuseDirect(alloc_id())
                ignore(outer_list.splice(target, 0, inserted=[moved]))
                model_splice(model, target, 0, [moved])
              }
              reuse_cross_moves = reuse_cross_moves + 1
            }
          } else {
            if side_has_a.val {
              side_remove("A")
            }
            let target = rng.next_int(model.length() + 1)
            let moved = ReuseDirect(alloc_id())
            ignore(outer_list.splice(target, 0, inserted=[moved]))
            model_splice(model, target, 0, [moved])
            reuse_cross_moves = reuse_cross_moves + 1
          }
        } else {
          reuse_b_val = reuse_b_val + 1
          reuse_b_state.set(reuse_b_val)
          if model_contains_reuse_wrapped(model) {
            let mut idx = -1
            for i = 0; i < model.length(); i = i + 1 {
              if model[i].is_reuse_wrapped() {
                idx = i
                break
              }
            }
            if idx >= 0 {
              ignore(outer_list.splice(idx, 1))
              model_splice(model, idx, 1, [])
              if rng.next_int(2) == 0 {
                side_push("B")
              } else {
                let target = rng.next_int(model.length() + 1)
                let moved = ReuseWrapped(alloc_id())
                ignore(outer_list.splice(target, 0, inserted=[moved]))
                model_splice(model, target, 0, [moved])
              }
              reuse_cross_moves = reuse_cross_moves + 1
            }
          } else {
            if side_has_b.val {
              side_remove("B")
            }
            let target = rng.next_int(model.length() + 1)
            let moved = ReuseWrapped(alloc_id())
            ignore(outer_list.splice(target, 0, inserted=[moved]))
            model_splice(model, target, 0, [moved])
            reuse_cross_moves = reuse_cross_moves + 1
          }
        }
      } else if op == 11 || op == 12 {
        // Mutate nested inner RxList (direct or wrapped) synchronously!
        let is_direct = op == 11
        let slot = rng.next_int(2)
        let target_list = if is_direct {
          inner_direct_lists[slot]
        } else {
          inner_wrapped_lists[slot]
        }
        let target_model = if is_direct {
          inner_direct_models[slot]
        } else {
          inner_wrapped_models[slot]
        }
        let ilen = target_model.length()
        let iop = if ilen == 0 { 0 } else { rng.next_int(6) }
        if iop == 0 {
          let nv = alloc_id()
          let pos = if ilen == 0 { 0 } else { rng.next_int(ilen + 1) }
          ignore(target_list.splice(pos, 0, inserted=[nv]))
          model_splice(target_model, pos, 0, [nv])
        } else if iop == 1 {
          let pos = rng.next_int(ilen)
          ignore(target_list.splice(pos, 1))
          model_splice(target_model, pos, 1, [])
        } else if iop == 2 {
          let pos = rng.next_int(ilen)
          let nv = alloc_id()
          target_list.set(pos, nv)
          target_model[pos] = nv
        } else if iop == 3 && ilen >= 2 {
          let a = rng.next_int(ilen - 1)
          let b = a + 1 + rng.next_int(ilen - a - 1)
          target_list.swap(a, b)
          model_swap(target_model, a, b, 1)
        } else if iop == 4 && ilen >= 2 {
          let cmp = fn(x : Int32, y : Int32) -> Int32 { y.compare(x) }
          target_list.sort_self(cmp)
          model_stable_sort(target_model, cmp)
        } else {
          let cnt = rng.next_int(4)
          let arr : Array[Int32] = Array(capacity=cnt)
          for _k = 0; _k < cnt; _k = _k + 1 {
            arr.push(alloc_id())
          }
          target_list.replace_data(arr)
          target_model.clear()
          for v in arr {
            target_model.push(v)
          }
        }
        if target_model.length() > 6 {
          ignore(target_list.splice(3, target_model.length() - 3))
          model_splice(target_model, 3, target_model.length() - 3, [])
        }
        inner_mutations = inner_mutations + 1
      } else {
        // Toggle FunctionHost branch mode & shared Atom text!
        mode_val = (mode_val + 1) % 3
        shared_mode.set(mode_val)
        atom_val = if step % 3 == 0 {
          ""
        } else {
          "[A" + step.to_string() + "]"
        }
        shared_atom.set(atom_val)
        dyn_toggles = dyn_toggles + 1
      }

      // Keep outer mixed list length bounded so every operation stays dense.
      if model.length() > 16 {
        let trim = model.length() - 10
        ignore(outer_list.splice(4, trim))
        model_splice(model, 4, trim, [])
      }

      // 1. Verbatim structural DOM check against independent model!
      let actual_dom = serialize_dom_tree(mixed_node)
      let expected_dom = expected_mixed_dom(
        model, atom_val, mode_val, reuse_a_val, reuse_b_val, inner_direct_models,
        inner_wrapped_models,
      )
      if actual_dom != expected_dom && dom_mismatches.length() < 3 {
        dom_mismatches.push(
          "step=" +
          step.to_string() +
          " actual=" +
          actual_dom +
          " expected=" +
          expected_dom,
        )
      }

      // 2. Exact CompactElementHost count across outer + mounted inner lists!
      let exp_compact = expected_mixed_compact_count(
        model, inner_direct_models, inner_wrapped_models,
      )
      let actual_compact = @core.get_retained_diagnostics(rt).compact_hosts_active
      if actual_compact != exp_compact && compact_mismatches.length() < 3 {
        compact_mismatches.push(
          "step=" +
          step.to_string() +
          " actual=" +
          actual_compact.to_string() +
          " expected=" +
          exp_compact.to_string(),
        )
      }

      // 3. ReusableHost identity, dirty <input> value, and Run-Once == 1 checks!
      if exec_a.val != 1 || exec_b.val != 1 {
        if reuse_mismatches.length() < 3 {
          reuse_mismatches.push(
            "step=" +
            step.to_string() +
            " exec_a=" +
            exec_a.val.to_string() +
            " exec_b=" +
            exec_b.val.to_string(),
          )
        }
      }
      if model_contains_reuse_direct(model) || side_has_a.val {
        match box.query_selector("#fuzz-ra-in") {
          Some(cur_in_a) =>
            if !orig_in_a.same_element(cur_in_a) ||
              cur_in_a.get_input_value() != "dirty-A-keep" {
              if reuse_mismatches.length() < 3 {
                reuse_mismatches.push(
                  "step=" +
                  step.to_string() +
                  " ra_same=" +
                  orig_in_a.same_element(cur_in_a).to_string() +
                  " ra_val=" +
                  cur_in_a.get_input_value(),
                )
              }
            }
          None =>
            if reuse_mismatches.length() < 3 {
              reuse_mismatches.push("step=" + step.to_string() + " ra_missing")
            }
        }
      }
      if model_contains_reuse_wrapped(model) || side_has_b.val {
        match box.query_selector("#fuzz-rb-in") {
          Some(cur_in_b) =>
            if !orig_in_b.same_element(cur_in_b) ||
              cur_in_b.get_input_value() != "dirty-B-keep" {
              if reuse_mismatches.length() < 3 {
                reuse_mismatches.push(
                  "step=" +
                  step.to_string() +
                  " rb_same=" +
                  orig_in_b.same_element(cur_in_b).to_string() +
                  " rb_val=" +
                  cur_in_b.get_input_value(),
                )
              }
            }
          None =>
            if reuse_mismatches.length() < 3 {
              reuse_mismatches.push("step=" + step.to_string() + " rb_missing")
            }
        }
      }

      // 4. ComponentHost live set matches model CompRows exactly (Run-Once & zero leak)!
      let mut model_comp_count : Int32 = 0
      for item in model {
        match item {
          CompRow(id) => {
            model_comp_count = model_comp_count + 1
            if !(live_comp_ids.get(id) == Some(true)) &&
              comp_mismatches.length() < 3 {
              comp_mismatches.push(
                "step=" + step.to_string() + " comp_not_live=" + id.to_string(),
              )
            }
          }
          _ => ()
        }
      }
      if live_comp_ids.length() != model_comp_count &&
        comp_mismatches.length() < 3 {
        comp_mismatches.push(
          "step=" +
          step.to_string() +
          " live_comps=" +
          live_comp_ids.length().to_string() +
          " model_comps=" +
          model_comp_count.to_string(),
        )
      }
    }

    // Verify every CompRow ever created executed strictly ONCE.
    let mut dup_comp_exec = false
    for _, cnt in comp_exec_counts {
      if cnt != 1 {
        dup_comp_exec = true
      }
    }

    r.check_eq_int(
      "fuzz200_mixed: zero dev diagnostic errors across 200 steps",
      dev_errors.length(),
      0,
    )
    r.check_eq_str(
      "fuzz200_mixed: 200-step structural DOM verbatim match",
      dom_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      "fuzz200_mixed: 200-step exact CompactElementHost count",
      compact_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      "fuzz200_mixed: 200-step ReusableHost identity & input value preserved",
      reuse_mismatches.join("; "),
      "",
    )
    r.check_eq_str(
      "fuzz200_mixed: 200-step ComponentHost live set & cleanup exact",
      comp_mismatches.join("; "),
      "",
    )
    r.check(
      "fuzz200_mixed: all ComponentHost rows Run-Once == 1",
      !dup_comp_exec,
    )
    r.check_eq_int("fuzz200_mixed: reuse_a Run-Once == 1", exec_a.val, 1)
    r.check_eq_int("fuzz200_mixed: reuse_b Run-Once == 1", exec_b.val, 1)
    r.check(
      "fuzz200_mixed: exercised reusable cross-moves, inner list mutations, dyn toggles, row cleanups",
      reuse_cross_moves > 0 &&
      inner_mutations > 0 &&
      dyn_toggles > 0 &&
      row_scope_cleanups.val > 0,
    )

    // Clear sibling & outer lists -> zero row residue, both ReusableHandles still rescued alive!
    side_list.clear()
    side_has_a.val = false
    side_has_b.val = false
    outer_list.clear()
    r.check_eq_int(
      "fuzz200_mixed: post-200 clear leaves only <!--rx list-->",
      mixed_node.child_count(),
      1,
    )
    r.check_eq_int(
      "fuzz200_mixed: post-200 clear compact_hosts_active == 0",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      0,
    )
    r.check_eq_int(
      "fuzz200_mixed: post-200 clear live_comp_ids == 0",
      live_comp_ids.length(),
      0,
    )
    r.check(
      "fuzz200_mixed: reuse_a rescued alive after outer clear",
      reuse_a.is_mounted(),
    )
    r.check(
      "fuzz200_mixed: reuse_b rescued alive after outer clear",
      reuse_b.is_mounted(),
    )
    r.check_eq_int(
      "fuzz200_mixed: post-200 clear zero dev errors",
      dev_errors.length(),
      0,
    )

    // Root destroy permanently destroys both ReusableHandles and unsubscribes all lists.
    root.destroy()
    r.check(
      "fuzz200_mixed: reuse_a permanently destroyed on root.destroy()",
      reuse_a.is_destroyed(),
    )
    r.check(
      "fuzz200_mixed: reuse_b permanently destroyed on root.destroy()",
      reuse_b.is_destroyed(),
    )
    r.check_eq_int(
      "fuzz200_mixed: outer subscriber_count == 0 after root.destroy()",
      outer_list.patch_channel().subscriber_count(),
      0,
    )
  })
  scope.dispose()
  assert_clean_after_destroy(r, "fuzz200_mixed_nested_reusable", rt, box, root)
  cleanup_container(box)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_rx_list_dev_diagnostics_all_negative_branches(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // Branch 1: Adjacent two rows swapped in DOM -> detected when dev_diagnostics_enabled == true.
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let items = @delta.rx_list(rt1, ["a0", "a1", "a2"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    ignore(root1.on_error(fn(msg) { errors.push(msg) }))
    root1.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )
    let ul_node = ul_ref.get().unwrap().as_node()
    let kids = ul_node.child_nodes()
    // Tamper ①: swap adjacent rows 0 and 1.
    ul_node.insert_before(kids[1], Some(kids[0]))
    items.push("a3")
    r.check_eq_int(
      "dev_diag branch1 (adjacent swap): reported 1 error",
      errors.length(),
      1,
    )
    r.check(
      "dev_diag branch1 (adjacent swap): message identifies out-of-order row",
      errors.length() > 0 &&
      errors[0].contains("RxListHost invariant broken") &&
      errors[0].contains("out of order"),
    )
    // Restore valid DOM order before teardown.
    ul_node.insert_before(kids[0], Some(kids[1]))
  })
  root1.destroy()
  sc1.dispose()
  assert_clean_after_destroy(
    r, "dev_diag_branch1_adjacent_swap", rt1, box1, root1,
  )
  cleanup_container(box1)

  // Branch 2: Row node moved AFTER list <!--rx list--> placeholder -> detected!
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let items = @delta.rx_list(rt2, ["b0", "b1", "b2"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    ignore(root2.on_error(fn(msg) { errors.push(msg) }))
    root2.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )
    let ul_node = ul_ref.get().unwrap().as_node()
    let kids = ul_node.child_nodes()
    let placeholder = kids[3]
    // Tamper ②a: move LAST row (b2) AFTER <!--rx list--> placeholder.
    ul_node.append_child(kids[2])
    items.set(0, "b0_upd")
    r.check_eq_int(
      "dev_diag branch2a (last row after placeholder): reported 1 error",
      errors.length(),
      1,
    )
    r.check(
      "dev_diag branch2a: message identifies placeholder before rendered rows",
      errors.length() > 0 &&
      errors[0].contains("RxListHost invariant broken") &&
      errors[0].contains("list placeholder appears before rendered rows"),
    )
    // Restore b2 before placeholder, then Tamper ②b: move MIDDLE row (b1) after placeholder + push.
    ul_node.insert_before(kids[2], Some(placeholder))
    errors.clear()
    ul_node.append_child(kids[1])
    items.push("b3")
    r.check_eq_int(
      "dev_diag branch2b (middle row after placeholder): reported 1 error",
      errors.length(),
      1,
    )
    r.check(
      "dev_diag branch2b: message reports RxListHost invariant broken",
      errors.length() > 0 && errors[0].contains("RxListHost invariant broken"),
    )
    // Restore b1 before b2 before teardown.
    ul_node.insert_before(kids[1], Some(kids[2]))
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(
    r, "dev_diag_branch2_after_placeholder", rt2, box2, root2,
  )
  cleanup_container(box2)

  // Branch 3: Row node externally detached from parent container -> detected!
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let items = @delta.rx_list(rt3, ["c0", "c1", "c2"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    ignore(root3.on_error(fn(msg) { errors.push(msg) }))
    root3.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )
    let ul_node = ul_ref.get().unwrap().as_node()
    let kids = ul_node.child_nodes()
    // Tamper ③: externally remove row 1 from parent DOM.
    kids[1].remove()
    items.push("c3")
    r.check_eq_int(
      "dev_diag branch3 (detached row): reported 1 error",
      errors.length(),
      1,
    )
    r.check(
      "dev_diag branch3: message identifies detached row",
      errors.length() > 0 &&
      errors[0].contains("RxListHost invariant broken") &&
      errors[0].contains("detached from the list parent"),
    )
    // Re-attach row 1 in place before teardown.
    ul_node.insert_before(kids[1], Some(kids[2]))
  })
  root3.destroy()
  sc3.dispose()
  assert_clean_after_destroy(
    r, "dev_diag_branch3_detached_row", rt3, box3, root3,
  )
  cleanup_container(box3)

  // Branch 4: Multi-node row internal inversion (last_node moved before first_node) +
  //           abort fallback when no Root::on_error handler is registered.
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt4 = @delta.Runtime::new()
  let sc4 = rt4.create_scope()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  sc4.with_scope(() => {
    let items = @delta.rx_list(rt4, ["m0", "m1"])
    let div_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    let unsub = root4.on_error(fn(msg) { errors.push(msg) })
    root4.render(
      @core.div()
      ..ref_el(div_ref)
      ..rx_list(items, fn(s) {
        @core.fragment([
          @core.view(@core.span()..text(s + ":1")),
          @core.view(@core.span()..text(s + ":2")),
        ])
      })
      .to_view(),
    )
    let host_node = div_ref.get().unwrap().as_node()
    // Children: [<!--fragment start-->(0), span(m0:1)(1), span(m0:2)(2), <!--rx list item-->(3),
    //            <!--fragment start-->(4), span(m1:1)(5), span(m1:2)(6), <!--rx list item-->(7), <!--rx list-->(8)]
    let kids = host_node.child_nodes()
    // Move row 0's last_node (<!--rx list item--> at index 3) BEFORE row 0's first_node (index 0).
    host_node.insert_before(kids[3], Some(kids[0]))
    items.push("m2")
    r.check_eq_int(
      "dev_diag branch4 (multi-node last before first): reported 1 error",
      errors.length(),
      1,
    )
    r.check(
      "dev_diag branch4: message identifies last_node before first_node",
      errors.length() > 0 &&
      errors[0].contains("last_node appears before first_node"),
    )
    // Unsubscribe on_error -> next invariant check throws abort exception!
    unsub()
    let thrown = js_run_catching(fn() { items.push("m3") })
    r.check(
      "dev_diag branch4 (no on_error): throws invariant error",
      thrown.contains("RxListHost invariant broken"),
    )
    // Restore row 0's <!--rx list item--> after span(m0:2) (before row 1's <!--fragment start--> at index 4).
    host_node.insert_before(kids[3], Some(kids[4]))
  })
  root4.destroy()
  sc4.dispose()
  assert_clean_after_destroy(
    r, "dev_diag_branch4_multi_node_and_abort", rt4, box4, root4,
  )
  cleanup_container(box4)

  // Branch 5: set_dev_diagnostics_enabled(false) skips O(N) scan (zero false positives
  //           on normal patches AND silent even on tampered DOM) + clean teardown.
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt5 = @delta.Runtime::new()
  let sc5 = rt5.create_scope()
  let box5 = make_container(app)
  let root5 = @core.create_root(rt5, box5)
  sc5.with_scope(() => {
    let items = @delta.rx_list(rt5, ["z0", "z1", "z2"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    ignore(root5.on_error(fn(msg) { errors.push(msg) }))
    root5.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )
    let ul_node = ul_ref.get().unwrap().as_node()
    // Normal patch suite with dev diagnostics OFF -> zero errors, exact DOM.
    items.push("z3")
    items.swap(0, 3)
    items.reposition(3, 1)
    items.sort_self(fn(a, b) { a.compare(b) })
    items.set(1, "z1_ok")
    r.check_eq_int(
      "dev_diag off: normal patches -> 0 errors",
      errors.length(),
      0,
    )
    r.check_eq_str(
      "dev_diag off: normal patches exact DOM",
      collect_list_texts(ul_node).join(","),
      "z0,z1_ok,z2,z3",
    )
    // Positively prove O(N) check is genuinely skipped when disabled:
    let kids = ul_node.child_nodes()
    ul_node.insert_before(kids[1], Some(kids[0]))
    items.push("z4")
    r.check_eq_int(
      "dev_diag off: skips O(N) invariant check on tampered DOM (0 errors)",
      errors.length(),
      0,
    )
    // Restore order and clear cleanly.
    ul_node.insert_before(kids[0], Some(kids[1]))
    items.clear()
    r.check_eq_int(
      "dev_diag off: clear leaves only <!--rx list-->",
      ul_node.child_count(),
      1,
    )
  })
  root5.destroy()
  sc5.dispose()
  assert_clean_after_destroy(r, "dev_diag_branch5_disabled", rt5, box5, root5)
  cleanup_container(box5)
}

///|
fn test_def07_generation_alive_predicate_convergence(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.set_dev_diagnostics_enabled(true)

  // 7A (P1): Preceding RxListHost + sibling Component use_effect calls
  //          root.destroy(); root.on_error(...); root.render(v2) and mutates the
  //          shared RxList synchronously before outer Root::render(v1) returns.
  @core.enable_retained_diagnostics(reset=true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let items = @delta.rx_list(rt1, ["a", "b"])
    let v1_rendered : Array[String] = []
    let v2_errors : Array[String] = []
    let v2_ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

    let v2 = @core.ul()
      ..id("def07-p1-v2-ul")
      ..ref_el(v2_ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text("v2:" + s).to_view() })
      .to_view()

    let v1 = @core.div()
      ..child_el(
        @core.ul()
        ..id("def07-p1-v1-ul")
        ..rx_list(items, fn(s) {
          v1_rendered.push(s)
          @core.li()..text("v1:" + s).to_view()
        }),
      )
      ..child(
        @core.component(name="Def07P1Trigger", fn(ctx) {
          ctx.use_effect(fn() {
            root1.destroy()
            ignore(root1.on_error(fn(msg) { v2_errors.push(msg) }))
            root1.render(v2)
            // Mutate shared RxList while outer Root::render(v1) is still unwinding!
            items.push("c")
            items.swap(0, 2)
            items.set(1, "B2")
            items.replace_data(["x", "y"])
            items.clear()
            items.push_all(["k0", "k1"])
            None
          })
          @core.span()..text("trigger").to_view()
        }),
      )
      .to_view()

    let err = js_run_catching(fn() { root1.render(v1) })
    r.check_eq_str("DEF-07 7A(P1): no exception", err, "")
    r.check_eq_int(
      "DEF-07 7A(P1): zero spurious dev_diag errors on v2 on_error",
      v2_errors.length(),
      0,
    )
    r.check_eq_str(
      "DEF-07 7A(P1): dead v1 RxList rendered zero extra rows",
      v1_rendered.join(","),
      "a,b",
    )
    r.check_eq_str(
      "DEF-07 7A(P1): live v2 RxList DOM intact",
      collect_list_texts(v2_ul_ref.get().unwrap().as_node()).join(","),
      "v2:k0,v2:k1",
    )
    r.check_eq_int(
      "DEF-07 7A(P1): strictly 1 live subscription (v2 only)",
      items.patch_channel().subscriber_count(),
      1,
    )
    root1.destroy()
    r.check_eq_int(
      "DEF-07 7A(P1): 0 subscribers after root1.destroy()",
      items.patch_channel().subscriber_count(),
      0,
    )
  })
  sc1.dispose()
  assert_clean_after_destroy(
    r, "def07_7a_p1_rerender_shared_list", rt1, box1, root1,
  )
  cleanup_container(box1)

  // 7B (P1b): Preceding RxListHost + sibling Component use_effect calls
  //           root.destroy() (NO on_error registered) then synchronously mutates
  //           the RxList (push/swap/set/replace_data/clear) -> zero uncaught abort,
  //           outer rollback completes cleanly, zero leaked subscriptions & diagnostics.
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let items = @delta.rx_list(rt2, ["m0", "m1"])
    let v1_rendered : Array[String] = []
    let v1 = @core.div()
      ..child_el(
        @core.ul()..rx_list(items, fn(s) {
          v1_rendered.push(s)
          @core.li()..text(s).to_view()
        }),
      )
      ..child(
        @core.component(name="Def07P1bTrigger", fn(ctx) {
          ctx.use_effect(fn() {
            root2.destroy()
            items.push("z")
            items.swap(0, 2)
            items.set(0, "Z0")
            items.replace_data(["r0"])
            items.clear()
            None
          })
          @core.span()..text("trigger-b").to_view()
        }),
      )
      .to_view()

    let err = js_run_catching(fn() { root2.render(v1) })
    r.check_eq_str(
      "DEF-07 7B(P1b): zero uncaught abort on destroy-then-mutate", err, "",
    )
    r.check_eq_str(
      "DEF-07 7B(P1b): dead RxList rendered zero extra rows",
      v1_rendered.join(","),
      "m0,m1",
    )
    r.check_eq_int(
      "DEF-07 7B(P1b): container empty after rollback",
      box2.as_node().child_count(),
      0,
    )
    r.check_eq_int(
      "DEF-07 7B(P1b): zero subscribers left after rollback",
      items.patch_channel().subscriber_count(),
      0,
    )
  })
  sc2.dispose()
  assert_clean_after_destroy(
    r, "def07_7b_p1b_destroy_no_abort", rt2, box2, root2,
  )
  cleanup_container(box2)

  // 7C (P6): Preceding FunctionHost + dual-use_effect ComponentHost with expose_to
  //          and use_layout_effect: first use_effect calls root.destroy() & mutates
  //          FunctionHost signal -> FunctionHost zero recompute, second use_effect
  //          zero run, expose_to & use_layout_effect zero run, cleanup & diagnostics clean.
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let sig = @delta.atom(rt3, "initial")
    let dyn_evals = Ref(0)
    let second_effect_ran = Ref(false)
    let layout_ran = Ref(false)
    let eff1_cleaned = Ref(false)
    let exp_ref : @core.Ref[String] = @core.create_ref()

    let v1 = @core.div()
      ..dynamic(fn() {
        dyn_evals.val = dyn_evals.val + 1
        @core.span()..text(sig.get()).to_view()
      })
      ..child(
        @core.component(name="Def07P6DualEffect", fn(ctx) {
          ctx.expose_to(exp_ref, "dead-handle")
          ctx.use_effect(fn() {
            root3.destroy()
            sig.set("mutated-after-destroy")
            Some(fn() { eff1_cleaned.val = true })
          })
          ctx.use_effect(fn() {
            second_effect_ran.val = true
            None
          })
          ctx.use_layout_effect(fn() {
            layout_ran.val = true
            None
          })
          @core.span()..text("dual").to_view()
        }),
      )
      .to_view()

    root3.render(v1)
    r.check_eq_int(
      "DEF-07 7C(P6): dead FunctionHost did not recompute after root.destroy()",
      dyn_evals.val,
      1,
    )
    r.check(
      "DEF-07 7C(P6): second use_effect did not run after first called root.destroy()",
      !second_effect_ran.val,
    )
    r.check(
      "DEF-07 7C(P6): expose_to did not attach on dead ComponentHost",
      exp_ref.get() is None,
    )
    r.check(
      "DEF-07 7C(P6): use_layout_effect did not run on dead ComponentHost",
      !layout_ran.val,
    )
    r.check(
      "DEF-07 7C(P6): first use_effect returned cleanup ran during rollback",
      eff1_cleaned.val,
    )
    r.check_eq_int(
      "DEF-07 7C(P6): container empty after rollback",
      box3.as_node().child_count(),
      0,
    )
  })
  sc3.dispose()
  assert_clean_after_destroy(
    r, "def07_7c_p6_fn_and_comp_dead_gen", rt3, box3, root3,
  )
  cleanup_container(box3)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_def08_cleanup_closure_and_dead_gen_mount_truncation(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // 8A (Q2c): ComponentHost use_layout_effect synchronously calls root.destroy()
  //           and returns Some(cleanup) -> cleanup executes strictly 1 time,
  //           second use_layout_effect does NOT run, manual resources & diagnostics clean.
  @core.enable_retained_diagnostics(reset=true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let cleanup1_count = Ref(0)
    let layout2_ran = Ref(false)
    let dummy_atom = @delta.atom(rt1, 0)
    let view = @core.component(name="Def08Q2cRootDestroy", fn(ctx) {
      ctx.use_layout_effect(fn() {
        let manual_id = rt1.without_owner(fn() {
          rt1.create_manual_effect(fn() { () })
        })
        rt1.manual_track(manual_id, dummy_atom.id().unwrap())
        root1.destroy()
        Some(fn() {
          cleanup1_count.val = cleanup1_count.val + 1
          rt1.dispose_effect(manual_id)
        })
      })
      ctx.use_layout_effect(fn() {
        layout2_ran.val = true
        None
      })
      @core.div()..text("q2c-a").to_view()
    })
    root1.render(view)
    r.check_eq_int(
      "DEF-08 8A(Q2c): use_layout_effect cleanup ran strictly once after self root.destroy()",
      cleanup1_count.val,
      1,
    )
    r.check(
      "DEF-08 8A(Q2c): second use_layout_effect did not run",
      !layout2_ran.val,
    )
    r.check_eq_int(
      "DEF-08 8A(Q2c): container empty",
      box1.as_node().child_count(),
      0,
    )
  })
  sc1.dispose()
  assert_clean_after_destroy(
    r, "def08_8a_q2c_layout_root_destroy", rt1, box1, root1,
  )
  cleanup_container(box1)

  // 8B (Q2c): use_layout_effect AND dynamic use_effect mutate outer Atom causing
  //           parent FunctionHost to synchronously unmount self and return Some(cleanup).
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let show_layout = @delta.atom(rt2, true)
    let show_effect = @delta.atom(rt2, false)
    let layout_cleanup_count = Ref(0)
    let effect_cleanup_count = Ref(0)
    let dummy_sig = @delta.atom(rt2, 1)

    let view = @core.div()
      ..dynamic(fn() {
        if show_layout.get() {
          @core.component(name="Def08Q2cParentUnmountLayout", fn(ctx) {
            ctx.use_layout_effect(fn() {
              let eid = rt2.without_owner(fn() {
                rt2.create_manual_effect(fn() { () })
              })
              rt2.manual_track(eid, dummy_sig.id().unwrap())
              show_layout.set(false)
              Some(fn() {
                layout_cleanup_count.val = layout_cleanup_count.val + 1
                rt2.dispose_effect(eid)
              })
            })
            @core.span()..text("unmount-me-layout").to_view()
          })
        } else {
          @core.span()..text("gone-layout").to_view()
        }
      })
      ..dynamic(fn() {
        if show_effect.get() {
          @core.component(name="Def08Q2cParentUnmountEffect", fn(ctx) {
            ctx.use_effect(fn() {
              let eid = rt2.without_owner(fn() {
                rt2.create_manual_effect(fn() { () })
              })
              rt2.manual_track(eid, dummy_sig.id().unwrap())
              show_effect.set(false)
              Some(fn() {
                effect_cleanup_count.val = effect_cleanup_count.val + 1
                rt2.dispose_effect(eid)
              })
            })
            @core.span()..text("unmount-me-effect").to_view()
          })
        } else {
          @core.span()..text("gone-effect").to_view()
        }
      })
      .to_view()

    root2.render(view)
    r.check_eq_int(
      "DEF-08 8B(Q2c-layout): parent-unmount use_layout_effect cleanup ran strictly once",
      layout_cleanup_count.val,
      1,
    )
    r.check_eq_str(
      "DEF-08 8B(Q2c-layout): fallback branch rendered",
      box2.as_node().text_content(),
      "gone-layoutgone-effect",
    )

    // Now trigger dynamic use_effect self-unmount via parent FunctionHost!
    show_effect.set(true)
    r.check_eq_int(
      "DEF-08 8B(Q2c-effect): parent-unmount use_effect cleanup ran strictly once",
      effect_cleanup_count.val,
      1,
    )
    r.check_eq_str(
      "DEF-08 8B(Q2c-effect): fallback branch rendered",
      box2.as_node().text_content(),
      "gone-layoutgone-effect",
    )
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(r, "def08_8b_q2c_parent_unmount", rt2, box2, root2)
  cleanup_container(box2)

  // 8C (Q7): Dead v1 with trailing shared ReusableHandle + trailing StaticArray +
  //          trailing Component must truncate immediately on !ctx.gen.alive and
  //          NEVER steal shared ReusableHandle DOM from live v2!
  let container_kinds : Array[String] = ["element_children", "static_array"]
  for kind in container_kinds {
    @core.enable_retained_diagnostics(reset=true)
    let rt3 = @delta.Runtime::new()
    let sc3 = rt3.create_scope()
    let box3 = make_container(app)
    let root3 = @core.create_root(rt3, box3)
    sc3.with_scope(() => {
      let shared_in_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
      let shared_exec = Ref(0)
      let trailing_comp_exec = Ref(0)
      let trailing_arr_comp_exec = Ref(0)
      let shared = @core.create_reusable(
        @core.component(name="Def08Q7Shared", fn(_ctx) {
          shared_exec.val = shared_exec.val + 1
          @core.div()
          ..id("def08-q7-shared")
          ..child_el(
            @core.input()
            ..id("def08-q7-in")
            ..ref_el(shared_in_ref)
            ..value("init"),
          )
          ..text("SHARED")
          .to_view()
        }),
      )

      let v2 = @core.div()..id("def08-q7-v2")..child(shared.view()).to_view()
      let trigger = @core.component(name="Def08Q7Trigger", fn(ctx) {
        ctx.use_effect(fn() {
          root3.destroy()
          root3.render(v2)
          match shared_in_ref.get() {
            Some(inp) => inp.set_input_value(Some("live-v2-val"))
            None => ()
          }
          None
        })
        @core.span()..text("trigger").to_view()
      })
      let trailing_arr = @core.static_array([
        @core.component(name="Def08Q7TrailArrComp", fn(_ctx) {
          trailing_arr_comp_exec.val = trailing_arr_comp_exec.val + 1
          @core.span()..text("NO-ARR").to_view()
        }),
      ])
      let trailing_comp = @core.component(name="Def08Q7TrailComp", fn(_ctx) {
        trailing_comp_exec.val = trailing_comp_exec.val + 1
        @core.span()..text("NO-COMP").to_view()
      })

      let v1 = if kind == "element_children" {
        @core.div()
        ..child(trigger)
        ..child(shared.view())
        ..child(trailing_arr)
        ..child(trailing_comp)
        .to_view()
      } else {
        @core.static_array([trigger, shared.view(), trailing_arr, trailing_comp])
      }

      root3.render(v1)
      r.check_eq_str(
        "DEF-08 8C(Q7 " + kind + "): v2 keeps shared ReusableHandle live in DOM",
        box3.as_node().text_content(),
        "SHARED",
      )
      r.check(
        "DEF-08 8C(Q7 " + kind + "): shared ReusableHandle still mounted",
        shared.is_mounted(),
      )
      r.check_eq_int(
        "DEF-08 8C(Q7 " + kind + "): shared Run-Once == 1",
        shared_exec.val,
        1,
      )
      r.check_eq_str(
        "DEF-08 8C(Q7 " + kind + "): shared input dirty value preserved in v2",
        match box3.query_selector("#def08-q7-in") {
          Some(inp) => inp.get_input_value()
          None => "<missing>"
        },
        "live-v2-val",
      )
      r.check_eq_int(
        "DEF-08 8C(Q7 " +
        kind +
        "): dead v1 trailing StaticArray component never executed",
        trailing_arr_comp_exec.val,
        0,
      )
      r.check_eq_int(
        "DEF-08 8C(Q7 " + kind + "): dead v1 trailing Component never executed",
        trailing_comp_exec.val,
        0,
      )

      root3.destroy()
      r.check(
        "DEF-08 8C(Q7 " + kind + "): shared destroyed on root3.destroy()",
        shared.is_destroyed(),
      )
    })
    sc3.dispose()
    assert_clean_after_destroy(r, "def08_8c_q7_" + kind, rt3, box3, root3)
    cleanup_container(box3)
  }
}
