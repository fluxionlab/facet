///|
fn make_diag_box(app : @dom.DomElement) -> @dom.DomElement {
  let el = @dom.create_element("div")
  app.as_node().append_child(el.as_node())
  el
}

///|
fn find_comment_child(parent : @dom.DomNode, text : String) -> @dom.DomNode? {
  let kids = parent.child_nodes()
  for k in kids {
    if k.node_type() == 8 && k.node_value() == text {
      return Some(k)
    }
  }
  None
}

///|
fn collect_span_texts(parent : @dom.DomNode) -> String {
  let out : Array[String] = []
  let kids = parent.child_nodes()
  for k in kids {
    match k.as_element() {
      Some(el) => out.push(el.as_node().text_content())
      None => ()
    }
  }
  out.join(",")
}

///|
fn has_error_containing(errors : Array[String], needle : String) -> Bool {
  for e in errors {
    if e.contains(needle) {
      return true
    }
  }
  false
}

///|
/// Verifies that a `@delta.Runtime` can host a fresh `Root`, perform live
/// reactive `Atom` + `RxList` updates, destroy cleanly to 0 DOM nodes, and
/// leave dual-layer retained diagnostics clean.
fn verify_runtime_recoverable(
  r : Runner,
  app : @dom.DomElement,
  rt : @delta.Runtime,
  label : String,
) -> Unit {
  let prev_dev = @core.is_dev_diagnostics_enabled()
  let box = make_diag_box(app)
  let scope = rt.create_scope()
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))
  let mut atom_opt : @delta.Atom[String]? = None
  let mut list_opt : @delta.RxList[String]? = None
  scope.with_scope(fn() {
    let a = @delta.atom(rt, "v0")
    let l = @delta.rx_list(rt, ["r0", "r1"])
    atom_opt = Some(a)
    list_opt = Some(l)
    root.render(
      @core.div()
      ..children([
        @core.p()..rx_text(a).to_view(),
        @core.ul()
        ..rx_list(l, fn(s) { @core.li()..text(s).to_view() })
        .to_view(),
      ])
      .to_view(),
    )
  })
  let a = atom_opt.unwrap()
  let l = list_opt.unwrap()
  a.set("v1")
  l.push("r2")
  l.set(0, "R0")
  let p_el = box.query_selector("p").unwrap()
  let ul_el = box.query_selector("ul").unwrap()
  r.check_eq_str(
    label + ": recovered Atom updates live",
    p_el.as_node().text_content(),
    "v1",
  )
  r.check_eq_str(
    label + ": recovered RxList updates live",
    collect_span_texts(ul_el.as_node()),
    "R0,r1,r2",
  )
  r.check_eq_int(label + ": recovered session zero errors", errors.length(), 0)
  root.destroy()
  scope.dispose()
  r.check_eq_int(
    label + ": recovered container empty after destroy",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean(label + ": recovered dual-layer clean", rt)
  @core.set_dev_diagnostics_enabled(prev_dev)
}

// ---------------------------------------------------------------------------
// Group 1: Dev Diagnostics OFF — Zero Retention & Skip O(N) Scan (R-06, D-06)
// ---------------------------------------------------------------------------

///|
fn test_diag_off_zero_retention(r : Runner, app : @dom.DomElement) -> Unit {
  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
  @core.reset_retained_diagnostics()

  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let portal_box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))

  let mut text_atom_opt : @delta.Atom[String]? = None
  let mut mode_atom_opt : @delta.Atom[Int32]? = None
  let mut list_opt : @delta.RxList[String]? = None
  let mut click_count : Int32 = 0
  let mut cleanup_ran = false
  let reusable = @core.create_reusable(
    @core.span()..text("reuse-off").to_view(),
  )

  scope.with_scope(fn() {
    let txt = @delta.atom(rt, "init")
    let mode = @delta.atom(rt, 0)
    let items = @delta.rx_list(rt, ["a", "b", "c"])
    text_atom_opt = Some(txt)
    mode_atom_opt = Some(mode)
    list_opt = Some(items)
    root.render(
      @core.div()
      ..children([
        @core.button()
        ..id("diag-off-btn")
        ..rx_text(txt)
        ..on_click(fn(_) { click_count = click_count + 1 })
        .to_view(),
        @core.component(name="DiagOffComp", fn(c) {
          c.use_effect(fn() { Some(fn() { cleanup_ran = true }) })
          @core.fragment([
            @core.static_array([@core.span()..text("sa0").to_view()]),
            @core.dynamic(fn() {
              if mode.get() == 0 {
                reusable.to_view()
              } else {
                @core.portal_to_element(
                  portal_box,
                  @core.em()..rx_text(txt).to_view(),
                  portal_key="diag-off-portal",
                )
              }
            }),
          ])
        }),
        @core.ul()
        ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
        .to_view(),
      ])
      .to_view(),
    )
  })

  let txt = text_atom_opt.unwrap()
  let mode = mode_atom_opt.unwrap()
  let items = list_opt.unwrap()
  txt.set("next")
  mode.set(1)
  items.push("d")
  items.swap(0, 2)
  items.sort_self(fn(a, b) { a.compare(b) })
  box.query_selector("#diag-off-btn").unwrap().click()

  let live_snap = @core.get_retained_diagnostics(rt)
  r.check("diag_off_zero_retention: enabled == false", !live_snap.enabled)
  r.check_eq_int(
    "diag_off_zero_retention: live total_active_hosts == 0",
    live_snap.total_active_hosts,
    0,
  )
  r.check(
    "diag_off_zero_retention: live hosts_created empty",
    live_snap.hosts_created.is_empty(),
  )
  r.check(
    "diag_off_zero_retention: live hosts_destroyed empty",
    live_snap.hosts_destroyed.is_empty(),
  )
  r.check(
    "diag_off_zero_retention: live hosts_active empty",
    live_snap.hosts_active.is_empty(),
  )
  r.check_eq_int(
    "diag_off_zero_retention: live light_bindings_created == 0",
    live_snap.light_bindings_created,
    0,
  )
  r.check_eq_int(
    "diag_off_zero_retention: live light_bindings_active == 0",
    live_snap.total_active_light_bindings,
    0,
  )
  r.check_eq_int(
    "diag_off_zero_retention: live dom_listeners_created == 0",
    live_snap.dom_listeners_created,
    0,
  )
  r.check_eq_int(
    "diag_off_zero_retention: live dom_listeners_active == 0",
    live_snap.dom_listeners_active,
    0,
  )
  r.check_eq_int("diag_off_zero_retention: click worked", click_count, 1)
  r.check_eq_int(
    "diag_off_zero_retention: zero false errors",
    errors.length(),
    0,
  )

  root.destroy()
  reusable.destroy()
  scope.dispose()

  r.check("diag_off_zero_retention: component cleanup ran", cleanup_ran)
  r.check_eq_int(
    "diag_off_zero_retention: main container empty",
    box.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "diag_off_zero_retention: portal container empty",
    portal_box.as_node().child_count(),
    0,
  )
  let after_snap = @core.get_retained_diagnostics(rt)
  r.check(
    "diag_off_zero_retention: after destroy hosts_created still empty",
    after_snap.hosts_created.is_empty(),
  )
  r.check(
    "diag_off_zero_retention: after destroy hosts_destroyed still empty",
    after_snap.hosts_destroyed.is_empty(),
  )
  r.check(
    "diag_off_zero_retention: after destroy dual-layer clean",
    after_snap.is_clean(),
  )

  box.as_node().remove()
  portal_box.as_node().remove()
}

///|
fn test_diag_off_skips_tamper_scan(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)

  // Part A: RxListHost skips O(N) tampering scan when dev_diagnostics == false,
  // emits zero errors/aborts, and still cleans up DOM & dual-layer counters on destroy.
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))
  let mut list_opt : @delta.RxList[String]? = None
  scope.with_scope(fn() {
    let items = @delta.rx_list(rt, ["a", "b", "c"])
    list_opt = Some(items)
    root.render(
      @core.ul()
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )
  })
  let items = list_opt.unwrap()
  let ul_node = box.query_selector("ul").unwrap().as_node()
  let kids = ul_node.child_nodes()
  // Tamper: move row 0 ("a") to the very end (after `<!--rx list-->`).
  ul_node.append_child(kids[0])
  let push_err = @dom.run_catching_abort(fn() {
    items.push("d")
    ignore(items.splice(0, 1))
  })
  r.check("diag_off_skip_scan: list patch did not abort", push_err == None)
  r.check_eq_int(
    "diag_off_skip_scan: list patch reported 0 dev errors",
    errors.length(),
    0,
  )
  let destroy_err = @dom.run_catching_abort(fn() { root.destroy() })
  r.check("diag_off_skip_scan: list destroy did not abort", destroy_err == None)
  scope.dispose()
  r.check_eq_int(
    "diag_off_skip_scan: list container empty after destroy despite tamper",
    box.as_node().child_count(),
    0,
  )
  r.check_clean("diag_off_skip_scan: list dual-layer clean", rt)
  box.as_node().remove()

  // Part B: Root Fragment range inversion under dev_diagnostics == false:
  // skips diagnostic reporting, does NOT throw, and STILL removes all DOM nodes.
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt2 = @delta.Runtime::new()
  let box2 = make_diag_box(app)
  let root2 = @core.create_root(rt2, box2)
  let errors2 : Array[String] = []
  ignore(root2.on_error(fn(msg) { errors2.push(msg) }))
  root2.render(
    @core.fragment([
      @core.span()..text("f0").to_view(),
      @core.span()..text("f1").to_view(),
    ]),
  )
  let root_ph = find_comment_child(box2.as_node(), "root").unwrap()
  let first_child = box2.as_node().first_child().unwrap()
  box2.as_node().insert_before(root_ph, Some(first_child))
  let frag_err = @dom.run_catching_abort(fn() { root2.destroy() })
  r.check(
    "diag_off_skip_scan: fragment destroy did not abort",
    frag_err == None,
  )
  r.check_eq_int(
    "diag_off_skip_scan: fragment destroy reported 0 dev errors",
    errors2.length(),
    0,
  )
  r.check_eq_int(
    "diag_off_skip_scan: fragment container empty after inverted destroy",
    box2.as_node().child_count(),
    0,
  )
  r.check_clean("diag_off_skip_scan: fragment dual-layer clean", rt2)
  box2.as_node().remove()
}

// ---------------------------------------------------------------------------
// Group 2: Dev Diagnostics ON — All 5 Illegal DOM Tampering Classes (R-06, D-06)
// ---------------------------------------------------------------------------

///|
fn run_list_tamper_case(
  r : Runner,
  app : @dom.DomElement,
  case_name : String,
  use_fragment_rows : Bool,
  with_on_error : Bool,
  expected_substr : String,
  tamper_and_trigger : (@dom.DomNode, @delta.RxList[String]) -> Unit,
) -> Unit {
  let label = "tamper[" +
    case_name +
    (if with_on_error { ":on_error" } else { ":abort" }) +
    "]"
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  if with_on_error {
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
  }
  let mut list_opt : @delta.RxList[String]? = None
  scope.with_scope(fn() {
    let items = @delta.rx_list(rt, ["a", "b", "c"])
    list_opt = Some(items)
    if use_fragment_rows {
      root.render(
        @core.div()
        ..id("list-host")
        ..rx_list(items, fn(s) {
          @core.fragment([
            @core.span()..text(s).to_view(),
            @core.em()..text("!").to_view(),
          ])
        })
        .to_view(),
      )
    } else {
      root.render(
        @core.div()
        ..id("list-host")
        ..rx_list(items, fn(s) { @core.span()..text(s).to_view() })
        .to_view(),
      )
    }
  })
  let items = list_opt.unwrap()
  let host_node = box.query_selector("#list-host").unwrap().as_node()

  let thrown = @dom.run_catching_abort(fn() {
    tamper_and_trigger(host_node, items)
  })
  if with_on_error {
    r.check(label + ": did not abort when on_error registered", thrown == None)
    r.check(
      label + ": on_error captured invariant violation",
      has_error_containing(errors, expected_substr),
    )
  } else {
    match thrown {
      Some(msg) =>
        r.check(
          label + ": aborted with expected invariant message (" + msg + ")",
          msg.contains(expected_substr),
        )
      None => r.check(label + ": MUST abort without on_error", false)
    }
  }

  // Destroy damaged root (may also report/abort on broken range if dev_diagnostics still on without on_error).
  let _ = @dom.run_catching_abort(fn() { root.destroy() })
  scope.dispose()
  r.check_eq_int(
    label + ": container empty after destroy",
    box.as_node().child_count(),
    0,
  )
  r.check_clean(label + ": dual-layer clean after destroy", rt)
  box.as_node().remove()

  // Recovery per D-06:
  // - with_on_error: SAME Runtime fully recoverable with live Atom/RxList updates.
  // - without on_error (abort escaped @delta::flush): fresh independent Runtime recoverable.
  if with_on_error {
    verify_runtime_recoverable(r, app, rt, label + ":same_rt")
  } else {
    let rt_fresh = @delta.Runtime::new()
    verify_runtime_recoverable(r, app, rt_fresh, label + ":fresh_rt")
  }
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn run_root_range_inversion_case(
  r : Runner,
  app : @dom.DomElement,
  case_name : String,
  view : @core.ViewNode,
  with_on_error : Bool,
) -> Unit {
  let label = "root_inv[" +
    case_name +
    (if with_on_error { ":on_error" } else { ":abort" }) +
    "]"
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  let rt = @delta.Runtime::new()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  if with_on_error {
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
  }
  root.render(view)

  // Move `<!--root-->` placeholder before the first child to invert [first..last].
  let root_ph = find_comment_child(box.as_node(), "root").unwrap()
  let first_child = box.as_node().first_child().unwrap()
  box.as_node().insert_before(root_ph, Some(first_child))

  let thrown = @dom.run_catching_abort(fn() { root.destroy() })
  if with_on_error {
    r.check(label + ": did not abort when on_error registered", thrown == None)
    r.check(
      label + ": on_error captured DOM boundary broken",
      has_error_containing(errors, "DOM boundary broken"),
    )
  } else {
    match thrown {
      Some(msg) =>
        r.check(
          label + ": aborted with DOM boundary broken (" + msg + ")",
          msg.contains("DOM boundary broken"),
        )
      None => r.check(label + ": MUST abort without on_error", false)
    }
  }

  // Both paths MUST complete DOM cleanup (zero orphan children!) and clean dual-layer diagnostics.
  r.check_eq_int(
    label + ": container empty after inverted destroy",
    box.as_node().child_count(),
    0,
  )
  r.check_clean(label + ": dual-layer clean after inverted destroy", rt)
  box.as_node().remove()

  // Per D-06: Root::destroy is NOT inside @delta::flush, so BOTH with_on_error AND
  // without_on_error paths MUST recover on the SAME @delta.Runtime!
  verify_runtime_recoverable(r, app, rt, label + ":same_rt")
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_dev_diag_on_all_dom_tampering(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // 1. List Tamper 1: cross-row reorder (row 2 moved before row 0)
  for with_on_error in [true, false] {
    run_list_tamper_case(
      r,
      app,
      "list_reorder",
      false,
      with_on_error,
      "RxListHost invariant broken",
      fn(host_node, items) {
        let kids = host_node.child_nodes()
        host_node.insert_before(kids[2], Some(kids[0]))
        items.push("d")
      },
    )
  }

  // 2. List Tamper 2: row node moved AFTER `<!--rx list-->` placeholder
  for with_on_error in [true, false] {
    run_list_tamper_case(
      r,
      app,
      "list_after_placeholder",
      false,
      with_on_error,
      "RxListHost invariant broken",
      fn(host_node, items) {
        let kids = host_node.child_nodes()
        host_node.append_child(kids[0])
        items.push("d")
      },
    )
  }

  // 3. List Tamper 3: multi-node row `last_node` (`<!--rx list item-->`) moved BEFORE `first_node`
  //    Test both next-patch detection (`push`) and bulk-deletion range detection (`splice(0, 1)`).
  for with_on_error in [true, false] {
    run_list_tamper_case(
      r,
      app,
      "list_multinode_inverted_push",
      true,
      with_on_error,
      "RxListHost invariant broken",
      fn(host_node, items) {
        let item_ph = find_comment_child(host_node, "rx list item").unwrap()
        let first = host_node.first_child().unwrap()
        host_node.insert_before(item_ph, Some(first))
        items.push("d")
      },
    )
    run_list_tamper_case(
      r,
      app,
      "list_multinode_inverted_splice",
      true,
      with_on_error,
      "RxListHost invariant broken",
      fn(host_node, items) {
        let item_ph = find_comment_child(host_node, "rx list item").unwrap()
        let first = host_node.first_child().unwrap()
        host_node.insert_before(item_ph, Some(first))
        ignore(items.splice(0, 1))
      },
    )
  }

  // 4. List Tamper 4: row node externally removed from parent
  for with_on_error in [true, false] {
    run_list_tamper_case(
      r,
      app,
      "list_external_remove",
      false,
      with_on_error,
      "RxListHost invariant broken",
      fn(host_node, items) {
        let kids = host_node.child_nodes()
        kids[1].remove()
        items.push("d")
      },
    )
  }

  // 5a. Non-list root range inversion: StaticHost Fragment (with & without on_error)
  for with_on_error in [true, false] {
    run_root_range_inversion_case(
      r,
      app,
      "static_fragment",
      @core.fragment([
        @core.span()..text("frag-a").to_view(),
        @core.span()..text("frag-b").to_view(),
      ]),
      with_on_error,
    )
  }

  // 5b. Non-list root range inversion: StaticArrayHost (with & without on_error)
  for with_on_error in [true, false] {
    run_root_range_inversion_case(
      r,
      app,
      "static_array",
      @core.static_array([
        @core.span()..text("arr-a").to_view(),
        @core.span()..text("arr-b").to_view(),
      ]),
      with_on_error,
    )
  }

  // 5b2. Non-list root range inversion: StaticHost Element (with & without on_error)
  for with_on_error in [true, false] {
    run_root_range_inversion_case(
      r,
      app,
      "static_element",
      @core.div()..text("single-el").to_view(),
      with_on_error,
    )
  }

  // 5b3. Root Fragment with `first` (`<!--fragment start-->`) externally detached while `last` remains
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_det = @delta.Runtime::new()
  let box_det = make_diag_box(app)
  let root_det = @core.create_root(rt_det, box_det)
  let errs_det : Array[String] = []
  ignore(root_det.on_error(fn(msg) { errs_det.push(msg) }))
  root_det.render(
    @core.fragment([
      @core.span()..text("det-a").to_view(),
      @core.span()..text("det-b").to_view(),
    ]),
  )
  box_det.as_node().first_child().unwrap().remove()
  let det_abort = @dom.run_catching_abort(fn() { root_det.destroy() })
  r.check("root_detached_first: destroy did not abort", det_abort == None)
  r.check(
    "root_detached_first: on_error captured DOM boundary broken",
    has_error_containing(errs_det, "DOM boundary broken"),
  )
  r.check_eq_int(
    "root_detached_first: container empty after cleanup",
    box_det.as_node().child_count(),
    0,
  )
  r.check_clean("root_detached_first: dual-layer clean", rt_det)
  box_det.as_node().remove()
  verify_runtime_recoverable(r, app, rt_det, "root_detached_first:same_rt")
  @core.set_dev_diagnostics_enabled(false)

  // 5c. Portal destroy-time root range inversion forwards to outer `parent_error_root` (N-04)
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let box = make_diag_box(app)
  let portal_box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let outer_errors : Array[String] = []
  ignore(root.on_error(fn(msg) { outer_errors.push(msg) }))
  root.render(
    @core.div()
    ..children([
      @core.portal_to_element(
        portal_box,
        @core.fragment([
          @core.span()..text("p-a").to_view(),
          @core.span()..text("p-b").to_view(),
        ]),
        portal_key="inv-portal",
      ),
    ])
    .to_view(),
  )
  let portal_root_ph = find_comment_child(portal_box.as_node(), "root").unwrap()
  let portal_first = portal_box.as_node().first_child().unwrap()
  portal_box.as_node().insert_before(portal_root_ph, Some(portal_first))
  let portal_destroy_err = @dom.run_catching_abort(fn() { root.destroy() })
  r.check(
    "portal_root_inv: outer destroy did not abort",
    portal_destroy_err == None,
  )
  r.check(
    "portal_root_inv: outer parent_error_root received DOM boundary broken",
    has_error_containing(outer_errors, "DOM boundary broken"),
  )
  r.check_eq_int(
    "portal_root_inv: main container empty",
    box.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "portal_root_inv: portal container empty",
    portal_box.as_node().child_count(),
    0,
  )
  r.check_clean("portal_root_inv: dual-layer clean", rt)
  box.as_node().remove()
  portal_box.as_node().remove()
  verify_runtime_recoverable(r, app, rt, "portal_root_inv:same_rt")
  @core.set_dev_diagnostics_enabled(false)
}

// ---------------------------------------------------------------------------
// Group 3: All 6 Callback Exception Isolation, Cleanup & Recovery (R-07, D-07)
// ---------------------------------------------------------------------------

///|
/// Class 1: `Root::on_error` hook itself throws -> must NOT mask original error,
/// must NOT block subsequent listeners on the same Root, and must NOT block
/// forwarding to outer Portal `parent_error_root`.
fn test_cb_exc_on_error_hook_throws(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt = @delta.Runtime::new()
  let box = make_diag_box(app)
  let portal_box = make_diag_box(app)
  let outer_root = @core.create_root(rt, box)
  let outer_errors : Array[String] = []
  let inner_errors : Array[String] = []
  let portal_root_ref : @core.Ref[@core.Root] = @core.create_ref()
  let mut throwing_hook_called = false

  ignore(outer_root.on_error(fn(msg) { outer_errors.push(msg) }))
  outer_root.render(
    @core.portal_to_element(
      portal_box,
      @core.span()..text("in-portal").to_view(),
      portal_key="err-portal",
      root_ref=portal_root_ref,
    ),
  )
  let inner_root = portal_root_ref.get().unwrap()
  ignore(
    inner_root.on_error(fn(_msg) {
      throwing_hook_called = true
      abort("broken-on-error-hook")
    }),
  )
  ignore(inner_root.on_error(fn(msg) { inner_errors.push(msg) }))

  let mut handled = false
  let dispatch_abort = @dom.run_catching_abort(fn() {
    handled = inner_root.dispatch_error("original-error-payload")
  })
  r.check(
    "cb_exc_on_error: dispatch_error did not abort",
    dispatch_abort == None,
  )
  r.check("cb_exc_on_error: throwing hook was invoked", throwing_hook_called)
  r.check("cb_exc_on_error: dispatch_error returned true", handled)
  r.check_eq_str(
    "cb_exc_on_error: second listener still received original error",
    inner_errors.join("|"),
    "original-error-payload",
  )
  r.check_eq_str(
    "cb_exc_on_error: outer parent_error_root still received original error",
    outer_errors.join("|"),
    "original-error-payload",
  )

  outer_root.destroy()
  r.check_eq_int("cb_exc_on_error: main empty", box.as_node().child_count(), 0)
  r.check_eq_int(
    "cb_exc_on_error: portal empty",
    portal_box.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_on_error: dual-layer clean", rt)
  box.as_node().remove()
  portal_box.as_node().remove()
  verify_runtime_recoverable(r, app, rt, "cb_exc_on_error:same_rt")
}

///|
/// Class 2: `ComponentHost` unmount cleanups (`use_layout_effect`, `use_effect`,
/// `on_cleanup`) throw -> sibling cleanups, `detach_refs`, `comp_scope.dispose()`,
/// `inner_host.destroy()`, Portal error forwarding, and dual-layer clean ALL complete.
fn test_cb_exc_component_unmount_cleanups(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt = @delta.Runtime::new()
  let box = make_diag_box(app)
  let portal_box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))

  let mut layout2_ran = false
  let mut effect2_ran = false
  let mut cleanup2_ran = false
  let mut child_comp_cleanup_ran = false
  let exposed_ref : @core.Ref[Int32] = @core.create_ref()
  let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

  root.render(
    @core.div()
    ..children([
      @core.component(name="ThrowingUnmountComp", fn(c) {
        let _owned_atom = @delta.atom(c.runtime(), 123)
        c.expose_to(exposed_ref, 77)
        c.use_layout_effect(fn() { Some(fn() { abort("layout-cleanup-boom") }) })
        c.use_layout_effect(fn() { Some(fn() { layout2_ran = true }) })
        c.use_effect(fn() { Some(fn() { abort("effect-cleanup-boom") }) })
        c.use_effect(fn() { Some(fn() { effect2_ran = true }) })
        c.on_cleanup(fn() { abort("on-cleanup-boom") })
        c.on_cleanup(fn() { cleanup2_ran = true })
        @core.div()
        ..ref_el(el_ref)
        ..children([
          @core.component(name="ChildComp", fn(cc) {
            cc.on_cleanup(fn() { child_comp_cleanup_ran = true })
            @core.span()..text("child").to_view()
          }),
        ])
        .to_view()
      }),
      @core.portal_to_element(
        portal_box,
        @core.component(name="PortalThrowingUnmount", fn(pc) {
          pc.on_cleanup(fn() { abort("portal-cleanup-boom") })
          @core.span()..text("portal-child").to_view()
        }),
        portal_key="unmount-portal",
      ),
    ])
    .to_view(),
  )
  r.check(
    "cb_exc_unmount: expose_to attached before destroy",
    exposed_ref.get() == Some(77),
  )
  r.check(
    "cb_exc_unmount: element ref attached before destroy",
    el_ref.get() is Some(_),
  )

  let destroy_abort = @dom.run_catching_abort(fn() { root.destroy() })
  r.check("cb_exc_unmount: root.destroy did not abort", destroy_abort == None)
  r.check(
    "cb_exc_unmount: captured layout_effect cleanup error",
    has_error_containing(errors, "layout-cleanup-boom"),
  )
  r.check(
    "cb_exc_unmount: captured use_effect cleanup error",
    has_error_containing(errors, "effect-cleanup-boom"),
  )
  r.check(
    "cb_exc_unmount: captured on_cleanup error",
    has_error_containing(errors, "on-cleanup-boom"),
  )
  r.check(
    "cb_exc_unmount: captured portal unmount cleanup error via parent_error_root",
    has_error_containing(errors, "portal-cleanup-boom"),
  )
  r.check("cb_exc_unmount: sibling layout cleanup still ran", layout2_ran)
  r.check("cb_exc_unmount: sibling effect cleanup still ran", effect2_ran)
  r.check("cb_exc_unmount: sibling on_cleanup still ran", cleanup2_ran)
  r.check(
    "cb_exc_unmount: child ComponentHost cleanup still ran", child_comp_cleanup_ran,
  )
  r.check("cb_exc_unmount: expose_to ref detached", exposed_ref.get() == None)
  r.check("cb_exc_unmount: element ref detached", el_ref.get() is None)
  r.check_eq_int(
    "cb_exc_unmount: main container empty",
    box.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "cb_exc_unmount: portal container empty",
    portal_box.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_unmount: dual-layer clean", rt)
  box.as_node().remove()
  portal_box.as_node().remove()
  verify_runtime_recoverable(r, app, rt, "cb_exc_unmount:same_rt")

  // Also test ComponentHost unmount cleanup throw WITHOUT on_error:
  // sibling cleanups + detach_refs + comp_scope + inner_host + gen.dispose STILL
  // complete before deferred abort, and SAME Runtime recovers (not inside @delta::flush).
  @core.enable_retained_diagnostics(reset=true)
  let rt_no = @delta.Runtime::new()
  let box_no = make_diag_box(app)
  let root_no = @core.create_root(rt_no, box_no)
  let mut sib_cleanup_ran = false
  let ref_no : @core.Ref[Int32] = @core.create_ref()
  root_no.render(
    @core.component(name="UnmountNoHandlerComp", fn(c) {
      let _a = @delta.atom(c.runtime(), 1)
      c.expose_to(ref_no, 5)
      c.on_cleanup(fn() { abort("unhandled-unmount-boom") })
      c.on_cleanup(fn() { sib_cleanup_ran = true })
      @core.span()..text("no-handler").to_view()
    }),
  )
  let no_err = @dom.run_catching_abort(fn() { root_no.destroy() })
  match no_err {
    Some(msg) =>
      r.check(
        "cb_exc_unmount_no_handler: aborted with expected message",
        msg.contains("unhandled-unmount-boom"),
      )
    None =>
      r.check("cb_exc_unmount_no_handler: MUST abort without on_error", false)
  }
  r.check(
    "cb_exc_unmount_no_handler: sibling cleanup still ran", sib_cleanup_ran,
  )
  r.check(
    "cb_exc_unmount_no_handler: expose_to ref detached",
    ref_no.get() == None,
  )
  r.check_eq_int(
    "cb_exc_unmount_no_handler: container empty",
    box_no.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_unmount_no_handler: dual-layer clean", rt_no)
  box_no.as_node().remove()
  verify_runtime_recoverable(r, app, rt_no, "cb_exc_unmount_no_handler:same_rt")
}

///|
/// Class 3: `ComponentHost` render / `use_effect` / `use_layout_effect` throws
/// -> render throw does NOT commit side effects or leak `comp_scope`/`Context`;
/// effect/layout_effect throws are isolated cleanly and same `Runtime` recovers.
fn test_cb_exc_component_render_and_effects(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  let ctx = @core.create_context("default")

  // 3a. Component render throws inside Context::provide
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt = @delta.Runtime::new()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))
  let mut effect_ran = false
  let mut layout_ran = false
  let mut cleanup_ran = false
  let exposed_ref : @core.Ref[Int32] = @core.create_ref()

  let render_abort = @dom.run_catching_abort(fn() {
    root.render(
      ctx.provide(
        "provided-val",
        @core.component(name="ThrowingRenderComp", fn(c) {
          let _leaked_atom = @delta.atom(c.runtime(), "temp")
          let _temp_reusable = c.reusable(@core.span()..text("never").to_view())
          c.expose_to(exposed_ref, 99)
          c.use_effect(fn() {
            effect_ran = true
            None
          })
          c.use_layout_effect(fn() {
            layout_ran = true
            None
          })
          c.on_cleanup(fn() { cleanup_ran = true })
          abort("comp-render-boom:" + c.use_context(ctx))
        }),
      ),
    )
  })
  r.check(
    "cb_exc_comp_render: did not abort with on_error",
    render_abort == None,
  )
  r.check(
    "cb_exc_comp_render: captured render error",
    has_error_containing(errors, "comp-render-boom:provided-val"),
  )
  r.check("cb_exc_comp_render: use_effect NOT committed", !effect_ran)
  r.check("cb_exc_comp_render: use_layout_effect NOT committed", !layout_ran)
  r.check("cb_exc_comp_render: on_cleanup NOT committed", !cleanup_ran)
  r.check(
    "cb_exc_comp_render: expose_to NOT committed",
    exposed_ref.get() == None,
  )
  r.check_eq_int(
    "cb_exc_comp_render: Context stack balanced (depth == 0)",
    ctx.stack_depth(),
    0,
  )
  root.destroy()
  r.check("cb_exc_comp_render: cleanup still not run on destroy", !cleanup_ran)
  r.check_eq_int(
    "cb_exc_comp_render: container empty",
    box.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_comp_render: dual-layer clean", rt)
  box.as_node().remove()
  verify_runtime_recoverable(r, app, rt, "cb_exc_comp_render:same_rt")

  // 3b. Component use_effect & use_layout_effect throw
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let box2 = make_diag_box(app)
  let root2 = @core.create_root(rt2, box2)
  let errors2 : Array[String] = []
  ignore(root2.on_error(fn(msg) { errors2.push(msg) }))
  let mut eff2_ran = false
  let mut eff2_cleaned = false
  let mut leff2_ran = false
  let mut leff2_cleaned = false

  let eff_abort = @dom.run_catching_abort(fn() {
    root2.render(
      ctx.provide(
        "eff-ctx",
        @core.component(name="ThrowingEffectsComp", fn(c) {
          c.use_effect(fn() { abort("comp-use-effect-boom") })
          c.use_effect(fn() {
            eff2_ran = true
            Some(fn() { eff2_cleaned = true })
          })
          c.use_layout_effect(fn() { abort("comp-use-layout-effect-boom") })
          c.use_layout_effect(fn() {
            leff2_ran = true
            Some(fn() { leff2_cleaned = true })
          })
          @core.span()..text("effects-body").to_view()
        }),
      ),
    )
  })
  r.check("cb_exc_comp_effects: did not abort with on_error", eff_abort == None)
  r.check(
    "cb_exc_comp_effects: captured use_effect error",
    has_error_containing(errors2, "comp-use-effect-boom"),
  )
  r.check(
    "cb_exc_comp_effects: captured use_layout_effect error",
    has_error_containing(errors2, "comp-use-layout-effect-boom"),
  )
  r.check("cb_exc_comp_effects: sibling use_effect still ran", eff2_ran)
  r.check("cb_exc_comp_effects: sibling use_layout_effect still ran", leff2_ran)
  r.check_eq_int(
    "cb_exc_comp_effects: Context stack balanced",
    ctx.stack_depth(),
    0,
  )
  root2.destroy()
  r.check("cb_exc_comp_effects: sibling use_effect cleanup ran", eff2_cleaned)
  r.check(
    "cb_exc_comp_effects: sibling use_layout_effect cleanup ran", leff2_cleaned,
  )
  r.check_eq_int(
    "cb_exc_comp_effects: container empty",
    box2.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_comp_effects: dual-layer clean", rt2)
  box2.as_node().remove()
  verify_runtime_recoverable(r, app, rt2, "cb_exc_comp_effects:same_rt")

  // 3c. Component render throws WITHOUT on_error under Context::provide:
  // Context stack still unwinds to 0, comp_scope & root_scope disposed, SAME Runtime recovers!
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let box3 = make_diag_box(app)
  let root3 = @core.create_root(rt3, box3)
  let no_err3 = @dom.run_catching_abort(fn() {
    root3.render(
      ctx.provide(
        "unhandled-ctx",
        @core.component(name="UnhandledRenderComp", fn(c) {
          let _a = @delta.atom(c.runtime(), 42)
          abort("comp-render-unhandled-boom")
        }),
      ),
    )
  })
  match no_err3 {
    Some(msg) =>
      r.check(
        "cb_exc_comp_render_no_handler: aborted with expected message",
        msg.contains("comp-render-unhandled-boom"),
      )
    None =>
      r.check(
        "cb_exc_comp_render_no_handler: MUST abort without on_error", false,
      )
  }
  r.check_eq_int(
    "cb_exc_comp_render_no_handler: Context stack balanced (depth == 0)",
    ctx.stack_depth(),
    0,
  )
  root3.destroy()
  r.check_eq_int(
    "cb_exc_comp_render_no_handler: container empty",
    box3.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_comp_render_no_handler: dual-layer clean", rt3)
  box3.as_node().remove()
  verify_runtime_recoverable(
    r, app, rt3, "cb_exc_comp_render_no_handler:same_rt",
  )
}

///|
/// Class 4: `FunctionHost` recompute / branch-cleanup / eval-scope-cleanup throws
/// -> isolated via `on_error` without escaping `@delta::flush`, no OwnerScope or
/// Context leak, subsequent recompute on SAME FunctionHost & new Root on SAME Runtime work.
fn test_cb_exc_function_host(r : Runner, app : @dom.DomElement) -> Unit {
  let ctx = @core.create_context("default-fn")

  // 4a. FunctionHost recompute throws inside Context::provide + @delta::flush
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(false)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))
  let mut mode_opt : @delta.Atom[Int32]? = None

  scope.with_scope(fn() {
    let mode = @delta.atom(rt, 0)
    mode_opt = Some(mode)
    root.render(
      ctx.provide(
        "fn-ctx",
        @core.div()
        ..children([
          @core.dynamic(fn() {
            let m = mode.get()
            let tag = ctx.get()
            if m == 1 {
              // Allocate an atom inside eval_scope before aborting to ensure zero scope leak!
              let _temp = @delta.atom(rt, 777)
              abort("fn-recompute-boom:" + tag)
            }
            @core.span()..text(tag + ":" + m.to_string()).to_view()
          }),
        ])
        .to_view(),
      ),
    )
  })
  let mode = mode_opt.unwrap()
  r.check_eq_str(
    "cb_exc_fn_recompute: initial text",
    box.as_node().text_content(),
    "fn-ctx:0",
  )

  let set1_abort = @dom.run_catching_abort(fn() { mode.set(1) })
  r.check(
    "cb_exc_fn_recompute: mode.set(1) did not escape @delta::flush",
    set1_abort == None,
  )
  r.check(
    "cb_exc_fn_recompute: captured recompute error",
    has_error_containing(errors, "fn-recompute-boom:fn-ctx"),
  )
  r.check_eq_int(
    "cb_exc_fn_recompute: Context stack balanced after throw",
    ctx.stack_depth(),
    0,
  )

  // Recover on the SAME FunctionHost & SAME Runtime!
  let set2_abort = @dom.run_catching_abort(fn() { mode.set(2) })
  r.check(
    "cb_exc_fn_recompute: mode.set(2) succeeded on same Runtime",
    set2_abort == None,
  )
  r.check_eq_str(
    "cb_exc_fn_recompute: FunctionHost recovered to fn-ctx:2",
    box.as_node().text_content(),
    "fn-ctx:2",
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "cb_exc_fn_recompute: container empty",
    box.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_fn_recompute: dual-layer clean", rt)
  box.as_node().remove()
  verify_runtime_recoverable(r, app, rt, "cb_exc_fn_recompute:same_rt")

  // 4b. FunctionHost branch switch cleanup throws & eval_scope cleanup throws on destroy
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let scope2 = rt2.create_scope()
  let box2 = make_diag_box(app)
  let root2 = @core.create_root(rt2, box2)
  let errors2 : Array[String] = []
  ignore(root2.on_error(fn(msg) { errors2.push(msg) }))
  let mut branch_opt : @delta.Atom[Int32]? = None

  scope2.with_scope(fn() {
    let branch = @delta.atom(rt2, 0)
    branch_opt = Some(branch)
    root2.render(
      @core.dynamic(fn() {
        let b = branch.get()
        if b == 0 {
          @core.component(name="FnBranchComp", fn(c) {
            c.on_cleanup(fn() { abort("fn-branch-cleanup-boom") })
            @core.span()..text("branch-0").to_view()
          })
        } else {
          rt2.on_cleanup(fn() { abort("fn-eval-cleanup-boom") })
          @core.span()..text("branch-" + b.to_string()).to_view()
        }
      }),
    )
  })
  let branch = branch_opt.unwrap()
  let sw_abort = @dom.run_catching_abort(fn() { branch.set(1) })
  r.check(
    "cb_exc_fn_cleanup: branch switch did not escape @delta::flush",
    sw_abort == None,
  )
  r.check(
    "cb_exc_fn_cleanup: captured branch cleanup error",
    has_error_containing(errors2, "fn-branch-cleanup-boom"),
  )
  r.check_eq_str(
    "cb_exc_fn_cleanup: new branch mounted cleanly",
    box2.as_node().text_content(),
    "branch-1",
  )
  let destroy2_abort = @dom.run_catching_abort(fn() { root2.destroy() })
  r.check(
    "cb_exc_fn_cleanup: destroy with throwing eval_scope cleanup did not abort",
    destroy2_abort == None,
  )
  r.check(
    "cb_exc_fn_cleanup: captured eval_scope cleanup error",
    has_error_containing(errors2, "fn-eval-cleanup-boom"),
  )
  scope2.dispose()
  r.check_eq_int(
    "cb_exc_fn_cleanup: container empty",
    box2.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_fn_cleanup: dual-layer clean", rt2)
  box2.as_node().remove()
  verify_runtime_recoverable(r, app, rt2, "cb_exc_fn_cleanup:same_rt")

  // 4c. FunctionHost throws on INITIAL mount (mode==0), then recovers when mode.set(1)!
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_diag_box(app)
  let root3 = @core.create_root(rt3, box3)
  let errs3 : Array[String] = []
  ignore(root3.on_error(fn(msg) { errs3.push(msg) }))
  let mut init_mode_opt : @delta.Atom[Int32]? = None
  sc3.with_scope(fn() {
    let m = @delta.atom(rt3, 0)
    init_mode_opt = Some(m)
    root3.render(
      @core.dynamic(fn() {
        let v = m.get()
        if v == 0 {
          abort("fn-init-boom")
        }
        @core.span()..text("fn-recovered-" + v.to_string()).to_view()
      }),
    )
  })
  r.check(
    "cb_exc_fn_init: captured initial render error",
    has_error_containing(errs3, "fn-init-boom"),
  )
  let init_mode = init_mode_opt.unwrap()
  init_mode.set(1)
  r.check_eq_str(
    "cb_exc_fn_init: recovered live after initial mount error",
    box3.as_node().text_content(),
    "fn-recovered-1",
  )
  root3.destroy()
  sc3.dispose()
  r.check_eq_int(
    "cb_exc_fn_init: container empty",
    box3.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_fn_init: dual-layer clean", rt3)
  box3.as_node().remove()
  verify_runtime_recoverable(r, app, rt3, "cb_exc_fn_init:same_rt")
}

///|
/// Class 5a: `RxListHost` initial mount row `render` throws.
fn test_cb_exc_rx_list_init(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_init = @delta.Runtime::new()
  let sc_init = rt_init.create_scope()
  let box_init = make_diag_box(app)
  let root_init = @core.create_root(rt_init, box_init)
  let errs_init : Array[String] = []
  ignore(root_init.on_error(fn(msg) { errs_init.push(msg) }))
  let mut list_init_opt : @delta.RxList[String]? = None
  let mut ok0_cleaned = false

  let init_abort = @dom.run_catching_abort(fn() {
    sc_init.with_scope(fn() {
      let items = @delta.rx_list(rt_init, ["ok0", "BAD_INIT", "ok2"])
      list_init_opt = Some(items)
      root_init.render(
        @core.ul()
        ..id("rx-init-ul")
        ..rx_list_indexed(items, fn(s, idx) {
          let _row_atom = @delta.atom(rt_init, s)
          if s == "BAD_INIT" {
            abort("rx-init-render-boom")
          }
          if s == "ok0" {
            @core.component(name="Ok0Row", fn(c) {
              c.on_cleanup(fn() { ok0_cleaned = true })
              @core.li()..text(s + ":" + idx.peek().to_string()).to_view()
            })
          } else {
            @core.li()..text(s + ":" + idx.peek().to_string()).to_view()
          }
        })
        .to_view(),
      )
    })
  })
  r.check("cb_exc_rx_init: did not abort with on_error", init_abort == None)
  r.check(
    "cb_exc_rx_init: captured initial mount row error",
    has_error_containing(errs_init, "rx-init-render-boom"),
  )
  r.check(
    "cb_exc_rx_init: previously mounted row ok0 in failed batch was rolled back",
    ok0_cleaned,
  )
  let list_init = list_init_opt.unwrap()
  errs_init.clear()
  let init_recover_abort = @dom.run_catching_abort(fn() {
    list_init.replace_data(["r0", "r1"])
  })
  r.check(
    "cb_exc_rx_init: subsequent replace_data succeeded",
    init_recover_abort == None,
  )
  r.check_eq_int(
    "cb_exc_rx_init: zero invariant errors after recovery",
    errs_init.length(),
    0,
  )
  let ul_init_text = match box_init.query_selector("#rx-init-ul") {
    Some(el) => collect_span_texts(el.as_node())
    None => "<missing>"
  }
  r.check_eq_str(
    "cb_exc_rx_init: recovered list DOM matches", ul_init_text, "r0:0,r1:1",
  )
  root_init.destroy()
  sc_init.dispose()
  r.check_eq_int(
    "cb_exc_rx_init: container empty",
    box_init.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_rx_init: dual-layer clean", rt_init)
  box_init.as_node().remove()
  verify_runtime_recoverable(r, app, rt_init, "cb_exc_rx_init:same_rt")
  @core.set_dev_diagnostics_enabled(false)
}

///|
/// Class 5b: `RxListHost` `Splice` row `render` throws.
fn test_cb_exc_rx_list_splice(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_sp = @delta.Runtime::new()
  let sc_sp = rt_sp.create_scope()
  let box_sp = make_diag_box(app)
  let root_sp = @core.create_root(rt_sp, box_sp)
  let errs_sp : Array[String] = []
  ignore(root_sp.on_error(fn(msg) { errs_sp.push(msg) }))
  let mut list_sp_opt : @delta.RxList[String]? = None
  let mut x_ok_cleaned = false

  sc_sp.with_scope(fn() {
    let items = @delta.rx_list(rt_sp, ["a", "b"])
    list_sp_opt = Some(items)
    root_sp.render(
      @core.ul()
      ..id("rx-sp-ul")
      ..rx_list_indexed(items, fn(s, _idx) {
        let _row_atom = @delta.atom(rt_sp, s)
        if s == "BAD_SPLICE" {
          abort("rx-splice-render-boom")
        }
        if s == "x_ok" {
          @core.component(name="XOkRow", fn(c) {
            c.on_cleanup(fn() { x_ok_cleaned = true })
            @core.li()..text(s).to_view()
          })
        } else {
          @core.li()..text(s).to_view()
        }
      })
      .to_view(),
    )
  })
  let list_sp = list_sp_opt.unwrap()
  let sp_abort = @dom.run_catching_abort(fn() {
    ignore(list_sp.splice(1, 0, inserted=["x_ok", "BAD_SPLICE"]))
  })
  r.check(
    "cb_exc_rx_splice: splice did not escape @delta::flush",
    sp_abort == None,
  )
  r.check(
    "cb_exc_rx_splice: captured splice row error",
    has_error_containing(errs_sp, "rx-splice-render-boom"),
  )
  r.check(
    "cb_exc_rx_splice: zero RxListHost invariant errors",
    !has_error_containing(errs_sp, "RxListHost invariant broken"),
  )
  r.check(
    "cb_exc_rx_splice: previously mounted row x_ok rolled back", x_ok_cleaned,
  )
  errs_sp.clear()
  let sp_recover_abort = @dom.run_catching_abort(fn() {
    ignore(list_sp.splice(1, 2, inserted=["y"]))
  })
  r.check(
    "cb_exc_rx_splice: follow-up splice succeeded",
    sp_recover_abort == None,
  )
  r.check_eq_int(
    "cb_exc_rx_splice: follow-up splice 0 errors",
    errs_sp.length(),
    0,
  )
  r.check_eq_str(
    "cb_exc_rx_splice: recovered DOM is a,y,b",
    collect_span_texts(box_sp.query_selector("#rx-sp-ul").unwrap().as_node()),
    "a,y,b",
  )
  root_sp.destroy()
  sc_sp.dispose()
  r.check_eq_int(
    "cb_exc_rx_splice: container empty",
    box_sp.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_rx_splice: dual-layer clean", rt_sp)
  box_sp.as_node().remove()
  verify_runtime_recoverable(r, app, rt_sp, "cb_exc_rx_splice:same_rt")
  @core.set_dev_diagnostics_enabled(false)
}

///|
/// Class 5c: `RxListHost` `SetAt` row `render` throws.
fn test_cb_exc_rx_list_set_at(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_set = @delta.Runtime::new()
  let sc_set = rt_set.create_scope()
  let box_set = make_diag_box(app)
  let root_set = @core.create_root(rt_set, box_set)
  let errs_set : Array[String] = []
  ignore(root_set.on_error(fn(msg) { errs_set.push(msg) }))
  let mut list_set_opt : @delta.RxList[String]? = None

  sc_set.with_scope(fn() {
    let items = @delta.rx_list(rt_set, ["a", "b", "c"])
    list_set_opt = Some(items)
    root_set.render(
      @core.ul()
      ..id("rx-set-ul")
      ..rx_list_indexed(items, fn(s, _idx) {
        let _row_atom = @delta.atom(rt_set, s)
        if s == "BAD_SET" {
          abort("rx-setat-render-boom")
        }
        @core.li()..text(s).to_view()
      })
      .to_view(),
    )
  })
  let list_set = list_set_opt.unwrap()
  let set_abort = @dom.run_catching_abort(fn() { list_set.set(1, "BAD_SET") })
  r.check(
    "cb_exc_rx_setat: set did not escape @delta::flush",
    set_abort == None,
  )
  r.check(
    "cb_exc_rx_setat: captured SetAt row error",
    has_error_containing(errs_set, "rx-setat-render-boom"),
  )
  r.check(
    "cb_exc_rx_setat: zero RxListHost invariant errors",
    !has_error_containing(errs_set, "RxListHost invariant broken"),
  )
  errs_set.clear()
  let set_recover_abort = @dom.run_catching_abort(fn() { list_set.set(1, "B2") })
  r.check(
    "cb_exc_rx_setat: follow-up set(1, B2) succeeded",
    set_recover_abort == None,
  )
  r.check_eq_int(
    "cb_exc_rx_setat: follow-up set 0 errors",
    errs_set.length(),
    0,
  )
  r.check_eq_str(
    "cb_exc_rx_setat: recovered DOM is a,B2,c",
    collect_span_texts(box_set.query_selector("#rx-set-ul").unwrap().as_node()),
    "a,B2,c",
  )
  root_set.destroy()
  sc_set.dispose()
  r.check_eq_int(
    "cb_exc_rx_setat: container empty",
    box_set.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_rx_setat: dual-layer clean", rt_set)
  box_set.as_node().remove()
  verify_runtime_recoverable(r, app, rt_set, "cb_exc_rx_setat:same_rt")

  // 5c2. SetAt throw WITHOUT on_error under Context::provide:
  // Context stack unwinds to 0, failed row's scope/idx_atom disposed, destroy
  // leaves container empty & dual-layer clean, fresh Runtime recovers per D-06.
  let rx_ctx = @core.create_context("rx-default")
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_set2 = @delta.Runtime::new()
  let sc_set2 = rt_set2.create_scope()
  let box_set2 = make_diag_box(app)
  let root_set2 = @core.create_root(rt_set2, box_set2)
  let mut list_set2_opt : @delta.RxList[String]? = None
  sc_set2.with_scope(fn() {
    let items = @delta.rx_list(rt_set2, ["a", "b", "c"])
    list_set2_opt = Some(items)
    root_set2.render(
      rx_ctx.provide(
        "rx-provided",
        @core.ul()
        ..rx_list_indexed(items, fn(s, _idx) {
          let _row_atom = @delta.atom(rt_set2, s)
          if s == "BAD_NO_HANDLER" {
            abort("rx-setat-unhandled:" + rx_ctx.get())
          }
          @core.li()..text(s).to_view()
        })
        .to_view(),
      ),
    )
  })
  let list_set2 = list_set2_opt.unwrap()
  let set2_err = @dom.run_catching_abort(fn() {
    list_set2.set(1, "BAD_NO_HANDLER")
  })
  match set2_err {
    Some(msg) =>
      r.check(
        "cb_exc_rx_setat_no_handler: aborted with context-bearing message",
        msg.contains("rx-setat-unhandled:rx-provided"),
      )
    None =>
      r.check("cb_exc_rx_setat_no_handler: MUST abort without on_error", false)
  }
  r.check_eq_int(
    "cb_exc_rx_setat_no_handler: Context stack balanced (depth == 0)",
    rx_ctx.stack_depth(),
    0,
  )
  root_set2.destroy()
  sc_set2.dispose()
  r.check_eq_int(
    "cb_exc_rx_setat_no_handler: container empty",
    box_set2.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_rx_setat_no_handler: dual-layer clean", rt_set2)
  box_set2.as_node().remove()
  let rt_fresh = @delta.Runtime::new()
  verify_runtime_recoverable(
    r, app, rt_fresh, "cb_exc_rx_setat_no_handler:fresh_rt",
  )
  @core.set_dev_diagnostics_enabled(false)
}

///|
/// Class 5d: `RxListHost` `ReplaceAll` row `render` throws.
fn test_cb_exc_rx_list_replace_all(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_rep = @delta.Runtime::new()
  let sc_rep = rt_rep.create_scope()
  let box_rep = make_diag_box(app)
  let root_rep = @core.create_root(rt_rep, box_rep)
  let errs_rep : Array[String] = []
  ignore(root_rep.on_error(fn(msg) { errs_rep.push(msg) }))
  let mut list_rep_opt : @delta.RxList[String]? = None
  let mut r_ok_cleaned = false

  sc_rep.with_scope(fn() {
    let items = @delta.rx_list(rt_rep, ["a", "b"])
    list_rep_opt = Some(items)
    root_rep.render(
      @core.ul()
      ..id("rx-rep-ul")
      ..rx_list_indexed(items, fn(s, _idx) {
        let _row_atom = @delta.atom(rt_rep, s)
        if s == "BAD_REPLACE" {
          abort("rx-replace-render-boom")
        }
        if s == "r_ok" {
          @core.component(name="ROkRow", fn(c) {
            c.on_cleanup(fn() { r_ok_cleaned = true })
            @core.li()..text(s).to_view()
          })
        } else {
          @core.li()..text(s).to_view()
        }
      })
      .to_view(),
    )
  })
  let list_rep = list_rep_opt.unwrap()
  let rep_abort = @dom.run_catching_abort(fn() {
    list_rep.replace_data(["r_ok", "BAD_REPLACE", "r2"])
  })
  r.check(
    "cb_exc_rx_replace: replace_data did not escape @delta::flush",
    rep_abort == None,
  )
  r.check(
    "cb_exc_rx_replace: captured ReplaceAll row error",
    has_error_containing(errs_rep, "rx-replace-render-boom"),
  )
  r.check(
    "cb_exc_rx_replace: zero RxListHost invariant errors",
    !has_error_containing(errs_rep, "RxListHost invariant broken"),
  )
  r.check(
    "cb_exc_rx_replace: previously mounted row r_ok rolled back", r_ok_cleaned,
  )
  errs_rep.clear()
  let rep_recover_abort = @dom.run_catching_abort(fn() {
    list_rep.replace_data(["z0", "z1"])
  })
  r.check(
    "cb_exc_rx_replace: follow-up replace_data succeeded",
    rep_recover_abort == None,
  )
  r.check_eq_int(
    "cb_exc_rx_replace: follow-up replace_data 0 errors",
    errs_rep.length(),
    0,
  )
  r.check_eq_str(
    "cb_exc_rx_replace: recovered DOM is z0,z1",
    collect_span_texts(box_rep.query_selector("#rx-rep-ul").unwrap().as_node()),
    "z0,z1",
  )
  root_rep.destroy()
  sc_rep.dispose()
  r.check_eq_int(
    "cb_exc_rx_replace: container empty",
    box_rep.as_node().child_count(),
    0,
  )
  r.check_clean("cb_exc_rx_replace: dual-layer clean", rt_rep)
  box_rep.as_node().remove()
  verify_runtime_recoverable(r, app, rt_rep, "cb_exc_rx_replace:same_rt")

  @core.set_dev_diagnostics_enabled(false)
}

///|
fn run_guarded_subtest(r : Runner, name : String, f : () -> Unit) -> Unit {
  match @dom.run_catching_abort(f) {
    Some(msg) => r.check(name + ": uncaught abort (" + msg + ")", false)
    None => ()
  }
}

///|
fn run_diagnostics_hardening_suite(r : Runner, app : @dom.DomElement) -> Unit {
  run_guarded_subtest(r, "test_diag_off_zero_retention", fn() {
    test_diag_off_zero_retention(r, app)
  })
  run_guarded_subtest(r, "test_diag_off_skips_tamper_scan", fn() {
    test_diag_off_skips_tamper_scan(r, app)
  })
  run_guarded_subtest(r, "test_dev_diag_on_all_dom_tampering", fn() {
    test_dev_diag_on_all_dom_tampering(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_on_error_hook_throws", fn() {
    test_cb_exc_on_error_hook_throws(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_component_unmount_cleanups", fn() {
    test_cb_exc_component_unmount_cleanups(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_component_render_and_effects", fn() {
    test_cb_exc_component_render_and_effects(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_function_host", fn() {
    test_cb_exc_function_host(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_rx_list_init", fn() {
    test_cb_exc_rx_list_init(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_rx_list_splice", fn() {
    test_cb_exc_rx_list_splice(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_rx_list_set_at", fn() {
    test_cb_exc_rx_list_set_at(r, app)
  })
  run_guarded_subtest(r, "test_cb_exc_rx_list_replace_all", fn() {
    test_cb_exc_rx_list_replace_all(r, app)
  })
  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}
