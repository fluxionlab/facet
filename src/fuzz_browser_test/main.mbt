///|
extern "js" fn js_report_summary(
  suite : String,
  passed : Int32,
  failed : Int32,
  failures_json : String,
) -> Unit =
  #|(suite, passed, failed, failuresJson) => {
  #|  window.__FACET_BROWSER_SUMMARY__ = {
  #|    suite,
  #|    passed,
  #|    failed,
  #|    failures: JSON.parse(failuresJson),
  #|  };
  #|}

///|
extern "js" fn js_report_timing(
  seeds : Int32,
  total_steps : Int32,
  elapsed_ms : Double,
  per_seed_ms : Double,
  total_elapsed_ms : Double,
) -> Unit =
  #|(seeds, totalSteps, elapsedMs, perSeedMs, totalElapsedMs) => {
  #|  window.__FACET_FUZZ_TIMING__ = {
  #|    seeds,
  #|    totalSteps,
  #|    elapsedMs,
  #|    perSeedMs,
  #|    totalElapsedMs,
  #|  };
  #|}

///|
extern "js" fn js_now_ms() -> Double =
  #|() => performance.now()

///|
extern "js" fn js_encode_json_string(s : String) -> String =
  #|(s) => JSON.stringify(s)

///|
priv struct Runner {
  mut passed : Int32
  mut failed : Int32
  failures : Array[String]
}

///|
fn Runner::new() -> Runner {
  { passed: 0, failed: 0, failures: [], }
}

///|
fn Runner::check(self : Runner, name : String, cond : Bool) -> Unit {
  if cond {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(name)
  }
}

///|
fn Runner::check_eq_str(
  self : Runner,
  name : String,
  actual : String,
  expected : String,
) -> Unit {
  if actual == expected {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name + " (actual=" + actual + ", expected=" + expected + ")",
    )
  }
}

///|
fn Runner::check_eq_int(
  self : Runner,
  name : String,
  actual : Int32,
  expected : Int32,
) -> Unit {
  if actual == expected {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name +
      " (actual=" +
      actual.to_string() +
      ", expected=" +
      expected.to_string() +
      ")",
    )
  }
}

///|
fn Runner::check_clean(
  self : Runner,
  name : String,
  rt : @delta.Runtime,
) -> Unit {
  let snap = @core.get_retained_diagnostics(rt)
  if snap.is_clean() {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name +
      " (not clean: hosts=" +
      snap.total_active_hosts.to_string() +
      ", compact=" +
      snap.compact_hosts_active.to_string() +
      ", bindings=" +
      snap.total_active_light_bindings.to_string() +
      ", listeners=" +
      snap.dom_listeners_active.to_string() +
      ", delta_atoms=" +
      snap.delta.active_atoms.to_string() +
      ", delta_effects=" +
      snap.delta.active_effects.to_string() +
      ", delta_scopes=" +
      snap.delta.active_scopes.to_string() +
      ")",
    )
  }
}

///|
fn Runner::report(self : Runner, suite : String) -> Unit {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < self.failures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(js_encode_json_string(self.failures[i]))
  }
  buf.write_char(']')
  js_report_summary(suite, self.passed, self.failed, buf.to_string())
}

///|
/// Collects all descendant `DomElement` nodes in DFS pre-order for verifying
/// 100% DOM element reference identity preservation during Hydration.
fn collect_elements_dfs(
  node : @dom.DomNode,
  out : Array[@dom.DomElement],
) -> Unit {
  for kid in node.child_nodes() {
    if kid.node_type() == 1 {
      match kid.as_element() {
        Some(el) => {
          out.push(el)
          collect_elements_dfs(kid, out)
        }
        None => ()
      }
    }
  }
}

///|
/// Checks recursively whether any residual `<!--facet:*-->` marker comment
/// remains after Hydration.
fn has_residual_facet_markers(node : @dom.DomNode) -> Bool {
  for kid in node.child_nodes() {
    if kid.node_type() == 8 {
      let data = kid.node_value()
      if data.has_prefix("facet:") {
        return true
      }
    } else if kid.node_type() == 1 {
      if has_residual_facet_markers(kid) {
        return true
      }
    }
  }
  false
}

///|
priv struct LiveInnerItem {
  id : Int32
  kind : @fuzz.InnerKind
  tag : @delta.Atom[String]
}

///|
fn LiveInnerItem::from_spec(
  rt : @delta.Runtime,
  spec : @fuzz.InnerItemSpec,
) -> LiveInnerItem {
  { id: spec.id, kind: spec.kind, tag: @delta.atom(rt, spec.tag), }
}

///|
fn LiveInnerItem::dispose(self : LiveInnerItem) -> Unit {
  self.tag.dispose()
}

///|
priv struct LiveOuterRow {
  id : Int32
  label : @delta.Atom[String]
  mode : @delta.Atom[Int32]
  inner : @delta.RxList[LiveInnerItem]
}

///|
fn LiveOuterRow::from_spec(
  rt : @delta.Runtime,
  spec : @fuzz.OuterRowSpec,
) -> LiveOuterRow {
  let inner_items : Array[LiveInnerItem] = Array(capacity=spec.inner.length())
  for it in spec.inner {
    inner_items.push(LiveInnerItem::from_spec(rt, it))
  }
  {
    id: spec.id,
    label: @delta.atom(rt, spec.label),
    mode: @delta.atom(rt, spec.mode.to_code()),
    inner: @delta.rx_list(rt, inner_items),
  }
}

///|
fn LiveOuterRow::dispose(self : LiveOuterRow) -> Unit {
  for it in self.inner.peek_array() {
    it.dispose()
  }
  self.inner.dispose()
  self.label.dispose()
  self.mode.dispose()
}

///|
/// Strictly isolated runtime + reactive graph + DOM containers for one track
/// (either CSR or SSR/Hydrate).
priv struct LiveTrack {
  rt : @delta.Runtime
  scope : @delta.OwnerScope
  main_container : @dom.DomElement
  portal_containers : Array[@dom.DomElement]
  outer_list : @delta.RxList[LiveOuterRow]
  reusable_owner : @delta.Atom[Int32]
  reusable_label : @delta.Atom[String]
  reusable_handle : @core.ReusableHandle
  reusable_input_ref : @core.Ref[@dom.DomElement]
  portal_owners : Array[@delta.Atom[Int32]]
  portal_texts : Array[@delta.Atom[String]]
  mut captured_reusable_inp : @dom.DomElement?
  mut root : @core.Root?
  dev_errors : Array[String]
  hydrate_mismatches : Array[@hydration.HydrationMismatch]
  pending_outer_disposals : Array[LiveOuterRow]
  pending_inner_disposals : Array[LiveInnerItem]
}

///|
fn LiveTrack::new(
  spec : @fuzz.InitialTreeSpec,
  app : @dom.DomElement,
) -> LiveTrack {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let main_container = @dom.create_element("div")
  let portal_containers : Array[@dom.DomElement] = Array(
    capacity=@fuzz.PORTAL_SLOT_COUNT,
  )
  app.as_node().append_child(main_container.as_node())
  for _slot = 0; _slot < @fuzz.PORTAL_SLOT_COUNT; _slot = _slot + 1 {
    let p = @dom.create_element("div")
    app.as_node().append_child(p.as_node())
    portal_containers.push(p)
  }

  let mut reusable_owner_opt : @delta.Atom[Int32]? = None
  let mut reusable_label_opt : @delta.Atom[String]? = None
  let mut outer_list_opt : @delta.RxList[LiveOuterRow]? = None
  let portal_owners : Array[@delta.Atom[Int32]] = Array(
    capacity=@fuzz.PORTAL_SLOT_COUNT,
  )
  let portal_texts : Array[@delta.Atom[String]] = Array(
    capacity=@fuzz.PORTAL_SLOT_COUNT,
  )

  scope.with_scope(fn() {
    reusable_owner_opt = Some(@delta.atom(rt, spec.reusable_owner))
    reusable_label_opt = Some(@delta.atom(rt, spec.reusable_label))
    for slot = 0; slot < @fuzz.PORTAL_SLOT_COUNT; slot = slot + 1 {
      portal_owners.push(@delta.atom(rt, spec.portal_owners[slot]))
      portal_texts.push(@delta.atom(rt, spec.portal_texts[slot]))
    }
    let init_rows : Array[LiveOuterRow] = Array(capacity=spec.rows.length())
    for rspec in spec.rows {
      init_rows.push(LiveOuterRow::from_spec(rt, rspec))
    }
    outer_list_opt = Some(@delta.rx_list(rt, init_rows))
  })

  let reusable_owner = reusable_owner_opt.unwrap()
  let reusable_label = reusable_label_opt.unwrap()
  let outer_list = outer_list_opt.unwrap()
  let reusable_input_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let reusable_handle = @core.create_reusable(
    @core.div()
    ..class("reuse-box")
    ..attr("data-id", "reuse")
    ..child_el(@core.span()..class("reuse-txt")..rx_text(reusable_label))
    ..child_el(
      @core.input()
      ..class("reuse-inp")
      ..input_type("text")
      ..ref_el(reusable_input_ref),
    )
    .to_view(),
  )

  {
    rt,
    scope,
    main_container,
    portal_containers,
    outer_list,
    reusable_owner,
    reusable_label,
    reusable_handle,
    reusable_input_ref,
    portal_owners,
    portal_texts,
    captured_reusable_inp: None,
    root: None,
    dev_errors: [],
    hydrate_mismatches: [],
    pending_outer_disposals: [],
    pending_inner_disposals: [],
  }
}

///|
/// Builds the pure host-decoupled `ViewNode` blueprint shared identically
/// between `create_root`, `render_to_string`, and `hydrate_root`.
fn LiveTrack::build_view(self : LiveTrack) -> @core.ViewNode {
  let reusable_owner = self.reusable_owner
  let reusable_label = self.reusable_label
  let reusable_handle = self.reusable_handle
  let portal_owners = self.portal_owners
  let portal_texts = self.portal_texts
  let portal_containers = self.portal_containers

  @core.div()
  ..class("fuzz-root")
  ..child_el(
    @core.div()
    ..class("fuzz-meta")
    ..child_el(@core.span()..class("meta-reuse")..rx_text(reusable_label)),
  )
  ..child_el(
    @core.div()
    ..class("outer-list")
    ..rx_list_indexed(self.outer_list, fn(row, idx) {
      let id_s = row.id.to_string()
      @core.div()
      ..class("outer-row")
      ..attr("data-id", id_s)
      ..rx_attr("data-lbl", row.label)
      ..child_el(@core.span()..class("row-idx")..rx_text_int(idx))
      ..child_el(@core.span()..class("row-lbl")..rx_text(row.label))
      ..dynamic(fn() {
        match @fuzz.RowMode::from_code(row.mode.get()) {
          ModeEmpty => @core.empty()
          ModeText => @core.text("txt-" + id_s + ":" + row.label.get())
          ModeElement =>
            @core.span()
            ..class("m-el")
            ..attr("data-id", id_s)
            ..rx_text(row.label)
            .to_view()
          ModeFragment =>
            @core.fragment([
              @core.em()..class("f-a")..text("fa-" + id_s).to_view(),
              @core.text("|"),
              @core.strong()..class("f-b")..rx_text(row.label).to_view(),
            ])
          ModeNestedList =>
            @core.div()
            ..class("inner-list")
            ..attr("data-id", id_s)
            ..rx_list(row.inner, fn(item) {
              let iid_s = item.id.to_string()
              match item.kind {
                Compact =>
                  @core.div()
                  ..class("in-c")
                  ..attr("data-id", iid_s)
                  ..rx_text(item.tag)
                  .to_view()
                Dynamic =>
                  @core.fragment([
                    @core.span()
                    ..class("in-da")
                    ..attr("data-id", iid_s)
                    ..text("d" + iid_s + ":")
                    .to_view(),
                    @core.atom_text(item.tag),
                  ])
              }
            })
            .to_view()
        }
      })
      ..dynamic(fn() {
        if reusable_owner.get() == row.id {
          reusable_handle.view()
        } else {
          @core.empty()
        }
      })
      ..dynamic(fn() {
        let key = @fuzz.portal_slot_key(0)
        if portal_owners[0].get() == row.id {
          @core.portal_to_element(
            portal_containers[0],
            @core.div()
            ..class("p-card")
            ..attr("data-id", key + "-" + id_s)
            ..attr("data-slot", key)
            ..attr("data-owner", id_s)
            ..rx_text(portal_texts[0])
            .to_view(),
            portal_key=key,
          )
        } else {
          @core.empty()
        }
      })
      ..dynamic(fn() {
        let key = @fuzz.portal_slot_key(1)
        if portal_owners[1].get() == row.id {
          @core.portal_to_element(
            portal_containers[1],
            @core.div()
            ..class("p-card")
            ..attr("data-id", key + "-" + id_s)
            ..attr("data-slot", key)
            ..attr("data-owner", id_s)
            ..rx_text(portal_texts[1])
            .to_view(),
            portal_key=key,
          )
        } else {
          @core.empty()
        }
      })
      .to_view()
    }),
  )
  .to_view()
}

///|
fn LiveTrack::mount_csr(self : LiveTrack) -> Unit {
  let root = @core.create_root(self.rt, self.main_container)
  ignore(root.on_error(fn(msg) { self.dev_errors.push(msg) }))
  root.render(self.build_view())
  self.root = Some(root)
}

///|
/// Renders via `@ssr.render_to_string`, injects HTML into main & portal
/// containers, snapshots every SSR element reference, then hydrates via
/// `@hydration.hydrate_into_root` and verifies 100% element reference identity
/// preservation and zero residual `<!--facet:*-->` marker comments.
fn LiveTrack::mount_ssr_hydrate(
  self : LiveTrack,
  r : Runner,
  label : String,
) -> Unit {
  let view = self.build_view()
  let ssr_res = @ssr.render_to_string(self.rt, view) catch {
    InvalidPortalKey(m) => {
      r.check(label + ": SSR InvalidPortalKey: " + m, false)
      return
    }
    DuplicatePortalKey(k) => {
      r.check(label + ": SSR DuplicatePortalKey: " + k, false)
      return
    }
    RawTextTerminator(tag~, payload_preview~) => {
      r.check(
        label + ": SSR RawTextTerminator(" + tag + "): " + payload_preview,
        false,
      )
      return
    }
    UnsupportedRawTextChild(tag~) => {
      r.check(label + ": SSR UnsupportedRawTextChild(" + tag + ")", false)
      return
    }
  }
  self.main_container.set_inner_html(ssr_res.html)
  let portal_map : Map[String, @dom.DomElement] = Map([])
  for slot = 0; slot < @fuzz.PORTAL_SLOT_COUNT; slot = slot + 1 {
    let key = @fuzz.portal_slot_key(slot)
    let container = self.portal_containers[slot]
    portal_map[key] = container
    match ssr_res.portals.get(key) {
      Some(payload) => container.set_inner_html(payload.html)
      None => container.as_node().clear_children()
    }
  }

  let pre_elements : Array[@dom.DomElement] = []
  collect_elements_dfs(self.main_container.as_node(), pre_elements)
  for p in self.portal_containers {
    collect_elements_dfs(p.as_node(), pre_elements)
  }

  let root = @core.create_root(self.rt, self.main_container)
  ignore(root.on_error(fn(msg) { self.dev_errors.push(msg) }))
  @hydration.hydrate_into_root(
    root,
    view,
    options=@hydration.HydrateOptions::new(portals=portal_map, on_mismatch=fn(
      m,
    ) {
      self.hydrate_mismatches.push(m)
    }),
  )
  self.root = Some(root)

  let post_elements : Array[@dom.DomElement] = []
  collect_elements_dfs(self.main_container.as_node(), post_elements)
  for p in self.portal_containers {
    collect_elements_dfs(p.as_node(), post_elements)
  }

  let mut identity_ok = pre_elements.length() == post_elements.length()
  if identity_ok {
    for i = 0; i < pre_elements.length(); i = i + 1 {
      if !pre_elements[i].same_element(post_elements[i]) {
        identity_ok = false
        break
      }
    }
  }
  r.check_eq_int(
    label + ": initial zero HydrationMismatch",
    self.hydrate_mismatches.length(),
    0,
  )
  r.check(
    label + ": initial Hydrate preserved 100% DOM element identity",
    identity_ok,
  )
  let mut residual_markers = has_residual_facet_markers(
    self.main_container.as_node(),
  )
  for p in self.portal_containers {
    if has_residual_facet_markers(p.as_node()) {
      residual_markers = true
    }
  }
  r.check(
    label + ": zero residual <!--facet:*--> markers after Hydrate",
    !residual_markers,
  )
}

///|
fn LiveTrack::snapshot(self : LiveTrack) -> String {
  let portals : Array[(String, @dom.DomNode)] = Array(
    capacity=@fuzz.PORTAL_SLOT_COUNT,
  )
  for slot = 0; slot < @fuzz.PORTAL_SLOT_COUNT; slot = slot + 1 {
    portals.push(
      (@fuzz.portal_slot_key(slot), self.portal_containers[slot].as_node()),
    )
  }
  @fuzz.serialize_dom_snapshot(self.main_container.as_node(), portals)
}

///|
/// Verifies that whenever the `ReusableHost` is mounted, its `<input>` is
/// connected and keeps the exact same DOM element identity (`same_element`) and
/// preserved input value across every cross-row move, park/unmount, and row
/// deletion; and while parked, its rescued `<input>` is disconnected.
fn LiveTrack::check_reusable_identity(
  self : LiveTrack,
  is_mounted : Bool,
  expected_val : String,
) -> String? {
  if !is_mounted {
    match self.captured_reusable_inp {
      Some(orig) =>
        if orig.as_node().is_connected() {
          return Some(
            "reusable <input> is still connected while oracle expects parked/unmounted",
          )
        }
      None => ()
    }
    return None
  }
  match self.reusable_input_ref.get() {
    None => Some("reusable_input_ref is None while oracle expects mounted")
    Some(inp) =>
      if !inp.as_node().is_connected() {
        Some("reusable <input> is disconnected while oracle expects mounted")
      } else {
        match self.captured_reusable_inp {
          None => {
            inp.set_input_value(Some(expected_val))
            self.captured_reusable_inp = Some(inp)
            None
          }
          Some(orig) =>
            if !orig.same_element(inp) {
              Some("reusable <input> DOM element identity changed after move")
            } else {
              let actual_val = inp.get_input_value()
              if actual_val != expected_val {
                Some(
                  "reusable <input> value lost (actual=" +
                  actual_val +
                  ", expected=" +
                  expected_val +
                  ")",
                )
              } else {
                None
              }
            }
        }
      }
  }
}

///|
fn[T, S] apply_live_list_op(
  list : @delta.RxList[T],
  op : @fuzz.ListOp[S],
  make_live : (S) -> T,
  id_of : (T) -> Int32,
  queue_dispose : (T) -> Unit,
) -> Unit {
  match op {
    Push(spec) => list.push(make_live(spec))
    Pop =>
      match list.pop() {
        Some(removed) => queue_dispose(removed)
        None => ()
      }
    Shift =>
      match list.shift() {
        Some(removed) => queue_dispose(removed)
        None => ()
      }
    Unshift(spec) => list.unshift(make_live(spec))
    Splice(start~, delete_count~, inserted~) => {
      let ins : Array[T] = Array(capacity=inserted.length())
      for s in inserted {
        ins.push(make_live(s))
      }
      let deleted = list.splice(start, delete_count, inserted=ins)
      for d in deleted {
        queue_dispose(d)
      }
    }
    SetAt(index~, item~) =>
      if index >= 0 && index < list.peek_length() {
        match list.peek_at(index) {
          Some(old_item) => {
            list.set(index, make_live(item))
            queue_dispose(old_item)
          }
          None => ()
        }
      }
    Reorder(moves) => list.reorder(moves)
    Swap(start~, new_start~, limit~) => list.swap(start, new_start, limit~)
    Reposition(start~, new_start~, limit~) =>
      list.reposition(start, new_start, limit~)
    SortSelf(ascending~) =>
      list.sort_self(fn(a, b) {
        if ascending {
          id_of(a).compare(id_of(b))
        } else {
          id_of(b).compare(id_of(a))
        }
      })
    Clear => {
      let old_items = list.peek_array()
      list.clear()
      for d in old_items {
        queue_dispose(d)
      }
    }
    ReplaceData(specs) => {
      let old_items = list.peek_array()
      let next_items : Array[T] = Array(capacity=specs.length())
      for s in specs {
        next_items.push(make_live(s))
      }
      list.replace_data(next_items)
      for d in old_items {
        queue_dispose(d)
      }
    }
  }
}

///|
fn LiveTrack::apply_op_inner(self : LiveTrack, op : @fuzz.FuzzOp) -> Unit {
  match op {
    OuterList(lop) =>
      apply_live_list_op(
        self.outer_list,
        lop,
        fn(s) { LiveOuterRow::from_spec(self.rt, s) },
        fn(r) { r.id },
        fn(r) { self.pending_outer_disposals.push(r) },
      )
    InnerList(row_idx~, op=lop) =>
      match self.outer_list.peek_at(row_idx) {
        Some(row) =>
          apply_live_list_op(
            row.inner,
            lop,
            fn(s) { LiveInnerItem::from_spec(self.rt, s) },
            fn(it) { it.id },
            fn(it) { self.pending_inner_disposals.push(it) },
          )
        None => ()
      }
    FlipOuterLabel(row_idx~, new_label~) =>
      match self.outer_list.peek_at(row_idx) {
        Some(row) => row.label.set(new_label)
        None => ()
      }
    FlipInnerTag(row_idx~, inner_idx~, new_tag~) =>
      match self.outer_list.peek_at(row_idx) {
        Some(row) =>
          match row.inner.peek_at(inner_idx) {
            Some(it) => it.tag.set(new_tag)
            None => ()
          }
        None => ()
      }
    SwitchRowMode(row_idx~, new_mode~) =>
      match self.outer_list.peek_at(row_idx) {
        Some(row) => row.mode.set(new_mode.to_code())
        None => ()
      }
    MoveReusable(owner_row_id~) => self.reusable_owner.set(owner_row_id)
    UpdateReusableLabel(new_label~) => self.reusable_label.set(new_label)
    MovePortal(slot~, owner_row_id~) =>
      if slot >= 0 && slot < self.portal_owners.length() {
        self.portal_owners[slot].set(owner_row_id)
      }
    UpdatePortalText(slot~, new_text~) =>
      if slot >= 0 && slot < self.portal_texts.length() {
        self.portal_texts[slot].set(new_text)
      }
    BatchMulti(sub_ops) =>
      self.rt.batch(fn() {
        for sub in sub_ops {
          self.apply_op_inner(sub)
        }
      })
  }
}

///|
fn LiveTrack::apply_op(self : LiveTrack, op : @fuzz.FuzzOp) -> Unit {
  self.scope.with_scope(fn() { self.apply_op_inner(op) })
  // Dispose removed rows/items strictly after any enclosing `rt.batch` has
  // flushed so patch handlers never observe prematurely disposed atoms.
  for row in self.pending_outer_disposals {
    row.dispose()
  }
  self.pending_outer_disposals.clear()
  for it in self.pending_inner_disposals {
    it.dispose()
  }
  self.pending_inner_disposals.clear()
}

///|
fn LiveTrack::destroy(self : LiveTrack) -> Unit {
  match self.root {
    Some(rt_root) => {
      rt_root.destroy()
      self.root = None
    }
    None => ()
  }
  self.reusable_handle.destroy()
  self.scope.dispose()
}

///|
fn LiveTrack::assert_containers_empty_and_cleanup(
  self : LiveTrack,
  r : Runner,
  label : String,
) -> Unit {
  r.check_eq_int(
    label + ": main container child_count == 0 after destroy",
    self.main_container.as_node().child_count(),
    0,
  )
  for slot = 0; slot < self.portal_containers.length(); slot = slot + 1 {
    r.check_eq_int(
      label +
      ": portal[" +
      @fuzz.portal_slot_key(slot) +
      "] child_count == 0 after destroy",
      self.portal_containers[slot].as_node().child_count(),
      0,
    )
    self.portal_containers[slot].as_node().remove()
  }
  self.main_container.as_node().remove()
}

///|
/// Runs one full deterministic CSR × SSR/Hydrate dual-track differential seed
/// for `steps` operations, verifying initial identity, every step's three-way
/// DOM snapshot equality, ReusableHost identity + input value preservation,
/// zero dev errors, and dual-layer retained diagnostics cleanup.
fn run_dual_track_seed(
  r : Runner,
  app : @dom.DomElement,
  seed : UInt32,
  steps : Int32,
  enable_dev_diag : Bool,
  total_cov : @fuzz.OpCoverageStats,
) -> Unit {
  let label = "seed=" + seed.to_string() + "(" + steps.to_string() + "steps)"
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(enable_dev_diag)

  let scenario = @fuzz.generate_scenario(seed, steps)
  total_cov.merge(scenario.coverage)
  let oracle = @fuzz.OracleState::from_spec(scenario.initial)

  let csr = LiveTrack::new(scenario.initial, app)
  let hyd = LiveTrack::new(scenario.initial, app)

  csr.mount_csr()
  hyd.mount_ssr_hydrate(r, label)

  let expected_input_val = "keep-seed-" + seed.to_string()

  // Step -1: initial state verification (before any mutations).
  let init_diff = @fuzz.check_three_way_diff(
    seed,
    -1,
    "initial_mount",
    oracle.expected_snapshot(),
    csr.snapshot(),
    hyd.snapshot(),
  )
  match init_diff {
    None => r.check(label + ": initial CSR == Hydrate == Oracle", true)
    Some(df) => r.check(label + ": " + @fuzz.format_diff_failure(df), false)
  }

  let reusable_issues : Array[String] = []
  let diff_failures : Array[String] = []

  match
    csr.check_reusable_identity(
      oracle.is_reusable_mounted(),
      expected_input_val,
    ) {
    Some(err) => reusable_issues.push("step=-1(csr): " + err)
    None => ()
  }
  match
    hyd.check_reusable_identity(
      oracle.is_reusable_mounted(),
      expected_input_val,
    ) {
    Some(err) => reusable_issues.push("step=-1(hyd): " + err)
    None => ()
  }

  for step = 0; step < scenario.ops.length(); step = step + 1 {
    let op = scenario.ops[step]
    oracle.apply(op)
    csr.apply_op(op)
    hyd.apply_op(op)

    match
      @fuzz.check_three_way_diff(
        seed,
        step,
        op.describe(),
        oracle.expected_snapshot(),
        csr.snapshot(),
        hyd.snapshot(),
      ) {
      None => ()
      Some(df) =>
        if diff_failures.length() < 3 {
          diff_failures.push(@fuzz.format_diff_failure(df))
        }
    }

    let is_mounted = oracle.is_reusable_mounted()
    match csr.check_reusable_identity(is_mounted, expected_input_val) {
      Some(err) =>
        if reusable_issues.length() < 3 {
          reusable_issues.push(
            "step=" +
            step.to_string() +
            " op=" +
            op.describe() +
            " (csr): " +
            err,
          )
        }
      None => ()
    }
    match hyd.check_reusable_identity(is_mounted, expected_input_val) {
      Some(err) =>
        if reusable_issues.length() < 3 {
          reusable_issues.push(
            "step=" +
            step.to_string() +
            " op=" +
            op.describe() +
            " (hyd): " +
            err,
          )
        }
      None => ()
    }
  }

  r.check_eq_str(
    label + ": zero 3-way DOM snapshot diffs across all steps",
    diff_failures.join(" || "),
    "",
  )
  r.check_eq_str(
    label + ": ReusableHost DOM identity & input value preserved",
    reusable_issues.join(" || "),
    "",
  )
  r.check_eq_int(label + ": CSR zero dev_errors", csr.dev_errors.length(), 0)
  r.check_eq_int(
    label + ": Hydrate zero dev_errors",
    hyd.dev_errors.length(),
    0,
  )

  // Destroy BOTH tracks before checking global facet + per-Runtime delta diagnostics.
  csr.destroy()
  hyd.destroy()
  csr.assert_containers_empty_and_cleanup(r, label + " csr")
  hyd.assert_containers_empty_and_cleanup(r, label + " hyd")
  r.check_clean(label + ": CSR dual-layer retained diagnostics clean", csr.rt)
  r.check_clean(
    label + ": Hydrate dual-layer retained diagnostics clean",
    hyd.rt,
  )

  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}

///|
/// Creates a synthetic DOM element `<tag class="cls">text</tag>` for negative
/// differential tampering tests.
fn make_tamper_element(
  tag : String,
  cls : String,
  text : String,
) -> @dom.DomElement {
  let el = @dom.create_element(tag)
  el.set_class_name(cls, false)
  el.as_node().append_child(@dom.create_text_node(text).as_node())
  el
}

///|
/// Runs one deterministic in-browser negative differential injection case:
/// executes `target_step + 1` steps cleanly, verifies pre-tamper 3-way match,
/// applies `tamper(csr, hyd)`, asserts `check_three_way_diff` returns `Some(df)`
/// and `format_diff_failure(df)` contains exact `seed=<seed>`, `step=<step>`,
/// `op=<op>`, `diff=<expected_diff_kind>`, and `expected_marker`, then reverts
/// the DOM tamper, destroys both tracks, and asserts empty containers + clean
/// dual-layer retained diagnostics.
fn run_negative_diff_case(
  r : Runner,
  app : @dom.DomElement,
  case_name : String,
  seed : UInt32,
  target_step : Int32,
  expected_diff_kind : String,
  expected_marker : String,
  tamper : (LiveTrack, LiveTrack) -> Array[@dom.DomNode],
) -> Unit {
  let label = "neg[" + case_name + "]"
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)

  let scenario = @fuzz.generate_scenario(seed, target_step + 1)
  let oracle = @fuzz.OracleState::from_spec(scenario.initial)
  let csr = LiveTrack::new(scenario.initial, app)
  let hyd = LiveTrack::new(scenario.initial, app)

  csr.mount_csr()
  hyd.mount_ssr_hydrate(r, label)

  let mut last_op_desc = "initial_mount"
  for step = 0; step <= target_step; step = step + 1 {
    let op = scenario.ops[step]
    last_op_desc = op.describe()
    oracle.apply(op)
    csr.apply_op(op)
    hyd.apply_op(op)
  }

  let pre_tamper = @fuzz.check_three_way_diff(
    seed,
    target_step,
    last_op_desc,
    oracle.expected_snapshot(),
    csr.snapshot(),
    hyd.snapshot(),
  )
  r.check(label + ": clean three-way match before tamper", pre_tamper == None)

  let injected_nodes = tamper(csr, hyd)
  match
    @fuzz.check_three_way_diff(
      seed,
      target_step,
      last_op_desc,
      oracle.expected_snapshot(),
      csr.snapshot(),
      hyd.snapshot(),
    ) {
    Some(df) => {
      let msg = @fuzz.format_diff_failure(df)
      r.check(
        label + ": format contains exact seed=" + seed.to_string(),
        msg.contains("seed=" + seed.to_string() + " "),
      )
      r.check(
        label + ": format contains exact step=" + target_step.to_string(),
        msg.contains("step=" + target_step.to_string() + " "),
      )
      r.check(
        label + ": format contains exact op=" + last_op_desc,
        msg.contains("op=" + last_op_desc + " "),
      )
      r.check(
        label + ": format contains exact diff=" + expected_diff_kind,
        msg.contains("diff=" + expected_diff_kind + " "),
      )
      r.check(
        label + ": format captures tampered DOM marker " + expected_marker,
        msg.contains(expected_marker),
      )
    }
    None =>
      r.check(
        label + ": check_three_way_diff MUST detect injected DOM tamper",
        false,
      )
  }

  // Remove synthetic nodes before track teardown, confirm clean match restored,
  // then assert complete cleanup.
  for n in injected_nodes {
    n.remove()
  }
  let post_revert = @fuzz.check_three_way_diff(
    seed,
    target_step,
    last_op_desc,
    oracle.expected_snapshot(),
    csr.snapshot(),
    hyd.snapshot(),
  )
  r.check(
    label + ": clean three-way match restored after removing tamper",
    post_revert == None,
  )
  csr.destroy()
  hyd.destroy()
  csr.assert_containers_empty_and_cleanup(r, label + " csr")
  hyd.assert_containers_empty_and_cleanup(r, label + " hyd")
  r.check_eq_int(label + ": CSR zero dev_errors", csr.dev_errors.length(), 0)
  r.check_eq_int(
    label + ": Hydrate zero dev_errors",
    hyd.dev_errors.length(),
    0,
  )
  r.check_clean(label + ": CSR dual-layer retained diagnostics clean", csr.rt)
  r.check_clean(
    label + ": Hydrate dual-layer retained diagnostics clean",
    hyd.rt,
  )

  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}

///|
/// In-browser qualification tests proving `check_three_way_diff` +
/// `format_diff_failure` catch real DOM tampering in main tree, Portal
/// containers, and dual divergence with exact `seed / step / op` output while
/// leaving zero retained objects and zero pollution for subsequent seeds.
fn run_negative_diff_injection_suite(r : Runner, app : @dom.DomElement) -> Unit {
  // 1. Main-tree CSR DOM tamper -> diff=csr_vs_oracle
  run_negative_diff_case(
    r,
    app,
    "main_csr_tamper",
    101U,
    7,
    "csr_vs_oracle",
    "<span.injected-bug>T(tamper)</>",
    fn(csr, _hyd) {
      let bad = make_tamper_element("span", "injected-bug", "tamper")
      csr.main_container.as_node().append_child(bad.as_node())
      [bad.as_node()]
    },
  )

  // 2. Portal-container Hydrate DOM tamper -> diff=hydrate_vs_oracle
  run_negative_diff_case(
    r,
    app,
    "portal_hydrate_tamper",
    102U,
    5,
    "hydrate_vs_oracle",
    "<div.portal-tamper>T(bad-portal)</>",
    fn(_csr, hyd) {
      let bad = make_tamper_element("div", "portal-tamper", "bad-portal")
      hyd.portal_containers[0].as_node().append_child(bad.as_node())
      [bad.as_node()]
    },
  )

  // 3. Both tracks tampered differently -> diff=csr_and_hydrate_diverged
  run_negative_diff_case(
    r,
    app,
    "dual_track_diverged",
    103U,
    3,
    "csr_and_hydrate_diverged",
    "<b.hyd-err>T(y)</>",
    fn(csr, hyd) {
      let bad_csr = make_tamper_element("i", "csr-err", "x")
      let bad_hyd = make_tamper_element("b", "hyd-err", "y")
      csr.main_container.as_node().append_child(bad_csr.as_node())
      hyd.portal_containers[1].as_node().append_child(bad_hyd.as_node())
      [bad_csr.as_node(), bad_hyd.as_node()]
    },
  )
}

///|
fn main {
  let r = Runner::new()
  let app = @dom.get_element_by_id("app").unwrap()
  app.as_node().clear_children()

  let total_start_ms = js_now_ms()

  // Run in-browser negative differential injection tests first so the
  // subsequent 32 normal seeds also verify zero cross-case pollution.
  run_negative_diff_injection_suite(r, app)

  // M-01.2 full matrix: 32 deterministic seeds (28 x 60 steps + 4 x 100 steps
  // = 2080 steps), alternating `dev_diagnostics` on even/odd seeds, exercising
  // all 5 composite structures and all 12 RxList operations.
  let seed_count : Int32 = 32
  let mut total_steps : Int32 = 0
  let total_cov = @fuzz.OpCoverageStats::new()
  let fuzz_start_ms = js_now_ms()
  for s = 1; s <= seed_count; s = s + 1 {
    let steps = if s <= 28 { 60 } else { 100 }
    total_steps = total_steps + steps
    let dev_diag = s % 2 == 0
    run_dual_track_seed(
      r,
      app,
      s.reinterpret_as_uint(),
      steps,
      dev_diag,
      total_cov,
    )
  }
  let fuzz_elapsed_ms = js_now_ms() - fuzz_start_ms
  let per_seed_ms = fuzz_elapsed_ms / seed_count.to_double()
  r.check_eq_int(
    "matrix: 32 seeds executed 2080 total steps", total_steps, 2080,
  )
  r.check(
    "coverage: all 12 RxList ops + 5 RowModes + composite ops exercised across 32 seeds",
    total_cov.all_composite_ops_covered() &&
    total_cov.list_splice_neg_or_oob > 0,
  )

  // M-02.1: dev diagnostics switch zero-retention, full-branch DOM tampering,
  // and all 6 callback exception isolation & recovery classes.
  run_diagnostics_hardening_suite(r, app)

  // M-02.2: fatalBugs*.spec.tsx deep-water regressions (F52, BUG 4a/4b, F22/F47,
  // F33/F34/F35/F37/F39/F46/F49 forms, synchronous reentrant mutations & self-destroy).
  run_fatal_bugs_regression_suite(r, app)

  let total_elapsed_ms = js_now_ms() - total_start_ms
  js_report_timing(
    seed_count, total_steps, fuzz_elapsed_ms, per_seed_ms, total_elapsed_ms,
  )
  // Guard that full 32-seed + negative + diagnostics hardening suite stays safely below 15000ms hard cap.
  r.check(
    "timing budget: 32 seeds (2080 steps) elapsed=" +
    fuzz_elapsed_ms.to_string() +
    "ms, total=" +
    total_elapsed_ms.to_string() +
    "ms (< 10000ms)",
    total_elapsed_ms < 10000.0,
  )

  r.report("fuzz_browser_test")
}
