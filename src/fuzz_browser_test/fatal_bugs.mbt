///|
extern "js" fn js_control_form_id(id : String) -> String =
  #|(id) => {
  #|  const el = document.getElementById(id);
  #|  return el && el.form && el.form.id ? String(el.form.id) : '';
  #|}

///|
extern "js" fn js_simulate_user_range_input(id : String, val : String) -> Unit =
  #|(id, val) => {
  #|  const el = document.getElementById(id);
  #|  if (el) {
  #|    el.value = val;
  #|    el.dispatchEvent(new Event('input', { bubbles: true }));
  #|  }
  #|}

///|
fn collect_child_tags(parent : @dom.DomNode) -> String {
  let out : Array[String] = []
  for k in parent.child_nodes() {
    match k.as_element() {
      Some(el) => out.push(el.tag_name())
      None => ()
    }
  }
  out.join(",")
}

///|
fn collect_selected_option_values(select_el : @dom.DomElement) -> String {
  let out : Array[String] = []
  for opt in select_el.query_selector_all("option") {
    if opt.get_selected() {
      out.push(opt.get_input_value())
    }
  }
  out.join(",")
}

///|
fn collect_selector_texts(
  parent : @dom.DomElement,
  selector : String,
) -> String {
  let out : Array[String] = []
  for el in parent.query_selector_all(selector) {
    out.push(el.as_node().text_content())
  }
  out.join(",")
}

// ---------------------------------------------------------------------------
// Category 1: F52 & F50 — ReusableHost Survival Across Fragment & RxList
// Teardown (CSR + Hydrate, Element Identity, Input State, Context & Cleanup)
// ---------------------------------------------------------------------------

///|
fn test_f52_reusable_fragment_branch_switch(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let errors : Array[String] = []
  ignore(root.on_error(fn(msg) { errors.push(msg) }))

  let mut use_first_opt : @delta.Atom[Bool]? = None
  let mut inner_renders : Int32 = 0
  let mut inner_cleanups : Int32 = 0
  let mut layout_runs : Int32 = 0
  let mut layout_cleanups : Int32 = 0
  let ctx_theme : @core.Context[String] = @core.create_context("default")
  let mut seen_theme = ""

  scope.with_scope(fn() {
    let use_first = @delta.atom(rt, true)
    use_first_opt = Some(use_first)
    let inner_comp = @core.component(name="F52Inner", fn(c) {
      inner_renders = inner_renders + 1
      seen_theme = c.use_context(ctx_theme)
      c.on_cleanup(fn() { inner_cleanups = inner_cleanups + 1 })
      c.use_layout_effect(fn() {
        layout_runs = layout_runs + 1
        Some(fn() { layout_cleanups = layout_cleanups + 1 })
      })
      @core.div()
      ..id("f52a-moved")
      ..children([
        @core.span()..text("M").to_view(),
        @core.input()..id("f52a-input")..value("init").to_view(),
      ])
      .to_view()
    })
    let owner = @core.component(name="F52Owner", fn(c) {
      let moved = c.reusable(inner_comp)
      @core.div()
      ..id("f52a-wrap")
      ..dynamic(fn() {
        if use_first.get() {
          @core.fragment([moved.view(), @core.el("b")..text("A").to_view()])
        } else {
          @core.fragment([moved.view(), @core.el("i")..text("B").to_view()])
        }
      })
      .to_view()
    })
    root.render(ctx_theme.provide("owner-theme", owner))
  })

  let use_first = use_first_opt.unwrap()
  let moved_el0 = box.query_selector("#f52a-moved").unwrap()
  let input_el0 = box.query_selector("#f52a-input").unwrap()
  input_el0.set_input_value(Some("user-typed-f52a"))

  r.check_eq_str(
    "F52a/F50: reusable saw ancestor context", seen_theme, "owner-theme",
  )
  r.check_eq_str(
    "F52a: initial branch A has <b>A</b>",
    box.query_selector("b").unwrap().as_node().text_content(),
    "A",
  )

  // Switch Fragment A -> Fragment B
  use_first.set(false)
  let moved_el1 = box.query_selector("#f52a-moved").unwrap()
  let input_el1 = box.query_selector("#f52a-input").unwrap()
  r.check(
    "F52a: branch A->B preserves real DOM element identity",
    moved_el0.same_element(moved_el1) && input_el0.same_element(input_el1),
  )
  r.check_eq_str(
    "F52a: branch A->B preserves input value",
    input_el1.get_input_value(),
    "user-typed-f52a",
  )
  r.check(
    "F52a: branch A->B removed <b> and mounted <i>B</i>",
    box.query_selector("b") is None &&
    box.query_selector("i").unwrap().as_node().text_content() == "B",
  )
  r.check_eq_int("F52a: inner component still rendered once", inner_renders, 1)
  r.check_eq_int("F52a: inner cleanup not prematurely fired", inner_cleanups, 0)
  r.check_eq_int(
    "F52a: layout cleanup not prematurely fired", layout_cleanups, 0,
  )

  // Switch Fragment B -> Fragment A
  use_first.set(true)
  let moved_el2 = box.query_selector("#f52a-moved").unwrap()
  let input_el2 = box.query_selector("#f52a-input").unwrap()
  r.check(
    "F52a: branch B->A preserves real DOM element identity",
    moved_el0.same_element(moved_el2) && input_el0.same_element(input_el2),
  )
  r.check_eq_str(
    "F52a: branch B->A preserves input value",
    input_el2.get_input_value(),
    "user-typed-f52a",
  )
  r.check(
    "F52a: branch B->A removed <i> and mounted <b>A</b>",
    box.query_selector("i") is None &&
    box.query_selector("b").unwrap().as_node().text_content() == "A",
  )
  r.check_eq_int("F52a: zero errors across branch switches", errors.length(), 0)

  // Permanent teardown must destroy reusable strictly once
  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "F52a: inner cleanup fired once on root.destroy", inner_cleanups, 1,
  )
  r.check_eq_int(
    "F52a: layout cleanup fired once on root.destroy", layout_cleanups, 1,
  )
  r.check_eq_int("F52a: layout ran once", layout_runs, 1)
  r.check_eq_int("F52a: container empty", box.as_node().child_count(), 0)
  box.as_node().remove()
  r.check_clean("F52a: dual-layer clean", rt)
}

///|
fn test_f52_reusable_rx_list_and_fragment_teardown(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // Part B: Reusable row of an RxList mounted inside a Fragment survives Fragment teardown
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut use_first_opt : @delta.Atom[Bool]? = None
    let mut inner_cleanups : Int32 = 0

    scope.with_scope(fn() {
      let use_first = @delta.atom(rt, true)
      use_first_opt = Some(use_first)
      let app_comp = @core.component(name="F52bApp", fn(c) {
        let moved = c.reusable(
          @core.component(name="F52bInner", fn(ic) {
            ic.on_cleanup(fn() { inner_cleanups = inner_cleanups + 1 })
            @core.div()
            ..id("f52b-moved")
            ..children([
              @core.span()..text("L").to_view(),
              @core.input()..id("f52b-input")..value("v0").to_view(),
            ])
            .to_view()
          }),
        )
        let list = @delta.rx_list(rt, [moved.view()])
        @core.div()
        ..id("f52b-wrap")
        ..dynamic(fn() {
          if use_first.get() {
            @core.fragment([
              @core.span()..text("first").to_view(),
              @core.rx_list_views(list),
            ])
          } else {
            @core.p()..id("f52b-second")..text("second").to_view()
          }
        })
        .to_view()
      })
      root.render(app_comp)
    })

    let use_first = use_first_opt.unwrap()
    let moved0 = box.query_selector("#f52b-moved").unwrap()
    let inp0 = box.query_selector("#f52b-input").unwrap()
    inp0.set_input_value(Some("keep-f52b"))

    use_first.set(false)
    r.check_eq_int("F52b: zero errors on fragment teardown", errors.length(), 0)
    r.check(
      "F52b: detached while on second branch without destroying inner component",
      box.query_selector("#f52b-moved") is None &&
      !moved0.as_node().is_connected() &&
      box.query_selector("#f52b-second").unwrap().as_node().text_content() ==
      "second" &&
      inner_cleanups == 0,
    )

    use_first.set(true)
    let moved1 = box.query_selector("#f52b-moved").unwrap()
    let inp1 = box.query_selector("#f52b-input").unwrap()
    r.check(
      "F52b: remounted with identical DOM element & input value",
      moved0.same_element(moved1) &&
      inp0.same_element(inp1) &&
      inp1.get_input_value() == "keep-f52b" &&
      errors.is_empty(),
    )

    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "F52b: inner cleanup fired once on destroy", inner_cleanups, 1,
    )
    r.check_eq_int("F52b: container empty", box.as_node().child_count(), 0)
    box.as_node().remove()
    r.check_clean("F52b: dual-layer clean", rt)
  }

  // Part C: Reusable inside multi-node Fragment RxList row AND CompactElementHost row
  // survives splice(0, 1), clear() (sole-content fast path), replace_data, and remounts
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))

    let mut list_opt : @delta.RxList[Int32]? = None
    let mut handle_opt : @core.ReusableHandle? = None
    let mut inner_cleanups : Int32 = 0

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, [1])
      list_opt = Some(list)
      let app_comp = @core.component(name="F52cApp", fn(c) {
        let moved = c.reusable(
          @core.component(name="F52cInner", fn(ic) {
            ic.on_cleanup(fn() { inner_cleanups = inner_cleanups + 1 })
            @core.div()
            ..id("f52c-moved")
            ..children([
              @core.span()..text("R").to_view(),
              @core.input()..id("f52c-input")..value("r0").to_view(),
            ])
            .to_view()
          }),
        )
        handle_opt = Some(moved)
        // mode 1 = multi-node Fragment row; mode 2 = CompactElementHost single-element row; mode 3 = direct Reusable row
        @core.div()
        ..id("f52c-wrap")
        ..rx_list(list, fn(mode) {
          if mode == 1 {
            @core.fragment([
              @core.span()..class("row-head")..text("frag-head").to_view(),
              moved.view(),
            ])
          } else if mode == 2 {
            @core.div()..class("compact-row")..child(moved.view()).to_view()
          } else {
            moved.view()
          }
        })
        .to_view()
      })
      root.render(app_comp)
    })

    let list = list_opt.unwrap()
    let moved0 = box.query_selector("#f52c-moved").unwrap()
    let inp0 = box.query_selector("#f52c-input").unwrap()
    inp0.set_input_value(Some("survive-rows"))

    // 1. splice(0, 1) on multi-node Fragment row
    ignore(list.splice(0, 1))
    r.check(
      "F52c: splice(0,1) detached Fragment row without destroying reusable",
      box.query_selector("#f52c-moved") is None &&
      !moved0.as_node().is_connected() &&
      inner_cleanups == 0 &&
      errors.is_empty(),
    )

    // 2. push(2) mounts reusable inside CompactElementHost row
    list.push(2)
    let moved1 = box.query_selector("#f52c-moved").unwrap()
    let inp1 = box.query_selector("#f52c-input").unwrap()
    r.check(
      "F52c: remount into CompactElementHost row preserves identity & input",
      moved0.same_element(moved1) &&
      inp0.same_element(inp1) &&
      inp1.get_input_value() == "survive-rows",
    )

    // 3. clear() on sole-content RxList with CompactElementHost wrapping ReusableHost
    list.clear()
    r.check(
      "F52c: clear() rescued reusable from CompactElementHost row",
      box.query_selector("#f52c-moved") is None &&
      !moved0.as_node().is_connected() &&
      inner_cleanups == 0 &&
      errors.is_empty(),
    )

    // 4. replace_data([3]) mounts direct ReusableHost row, then replace_data([1]) moves back to Fragment row
    list.replace_data([3])
    let moved2 = box.query_selector("#f52c-moved").unwrap()
    r.check(
      "F52c: replace_data([3]) direct row preserves identity & input",
      moved0.same_element(moved2) &&
      box.query_selector("#f52c-input").unwrap().get_input_value() ==
      "survive-rows",
    )
    list.replace_data([1])
    let moved3 = box.query_selector("#f52c-moved").unwrap()
    r.check(
      "F52c: replace_data([1]) back to Fragment row preserves identity & input",
      moved0.same_element(moved3) &&
      box.query_selector("#f52c-input").unwrap().get_input_value() ==
      "survive-rows" &&
      errors.is_empty(),
    )

    let handle = handle_opt.unwrap()
    r.check(
      "F52c: handle not destroyed while root alive",
      !handle.is_destroyed(),
    )

    root.destroy()
    scope.dispose()
    r.check("F52c: handle destroyed after root.destroy", handle.is_destroyed())
    r.check_eq_int("F52c: inner cleanup fired once", inner_cleanups, 1)
    r.check_eq_int("F52c: container empty", box.as_node().child_count(), 0)
    box.as_node().remove()
    r.check_clean("F52c: dual-layer clean", rt)
  }

  // Part D: SSR + Hydrate of ReusableHost inside Fragment & RxList row
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let mismatches : Array[@hydration.HydrationMismatch] = []
  let errors : Array[String] = []
  let mut use_first_opt : @delta.Atom[Bool]? = None
  let mut list_opt : @delta.RxList[Int32]? = None

  let mut view_opt : @core.ViewNode? = None
  scope.with_scope(fn() {
    let use_first = @delta.atom(rt, true)
    let list = @delta.rx_list(rt, [1])
    use_first_opt = Some(use_first)
    list_opt = Some(list)
    let moved = @core.create_reusable(
      @core.div()
      ..id("f52d-moved")
      ..children([
        @core.span()..text("HYD").to_view(),
        @core.input()..id("f52d-input")..value("h0").to_view(),
      ])
      .to_view(),
    )
    view_opt = Some(
      @core.div()
      ..id("f52d-root")
      ..dynamic(fn() {
        if use_first.get() {
          @core.fragment([
            @core.span()..text("hdr").to_view(),
            @core.rx_list(list, fn(_x) {
              @core.fragment([@core.em()..text("r").to_view(), moved.view()])
            }),
          ])
        } else {
          @core.fragment([moved.view(), @core.strong()..text("alt").to_view()])
        }
      })
      .to_view(),
    )
  })

  let view = view_opt.unwrap()
  let ssr_res = try! @ssr.render_to_string(rt, view)
  box.set_inner_html(ssr_res.html)
  let ssr_moved = box.query_selector("#f52d-moved").unwrap()
  let ssr_input = box.query_selector("#f52d-input").unwrap()

  let root = @hydration.hydrate_root(
    rt,
    box,
    view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )
  ignore(root.on_error(fn(msg) { errors.push(msg) }))
  r.check_eq_int("F52d Hydrate: zero HydrationMismatch", mismatches.length(), 0)
  r.check(
    "F52d Hydrate: claimed exact SSR DOM nodes",
    ssr_moved.same_element(box.query_selector("#f52d-moved").unwrap()) &&
    ssr_input.same_element(box.query_selector("#f52d-input").unwrap()),
  )
  ssr_input.set_input_value(Some("hyd-typed"))

  let use_first = use_first_opt.unwrap()
  let list = list_opt.unwrap()
  // Move from Fragment->RxList->Fragment row into alternate Fragment branch
  use_first.set(false)
  r.check(
    "F52d Hydrate: moved to alt Fragment preserving SSR element & input",
    ssr_moved.same_element(box.query_selector("#f52d-moved").unwrap()) &&
    ssr_input.get_input_value() == "hyd-typed" &&
    errors.is_empty(),
  )
  // Move back and delete RxList row then re-add
  use_first.set(true)
  ignore(list.splice(0, 1))
  r.check(
    "F52d Hydrate: row splice detached without error",
    !ssr_moved.as_node().is_connected() && errors.is_empty(),
  )
  list.push(2)
  r.check(
    "F52d Hydrate: row push remounted exact SSR element & input",
    ssr_moved.same_element(box.query_selector("#f52d-moved").unwrap()) &&
    ssr_input.get_input_value() == "hyd-typed" &&
    errors.is_empty(),
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "F52d Hydrate: container empty",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean("F52d Hydrate: dual-layer clean", rt)
}

// ---------------------------------------------------------------------------
// Category 2: BUG 4a/4b + F22 + F47 — RxList with Preceding & Trailing
// Static Siblings + Strong-Typed Negative / Out-of-Range Integer Indices
// ---------------------------------------------------------------------------

///|
fn test_bug4_rx_list_with_static_siblings_and_bounds(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // 1. CompactElementHost rows flanked by preceding <h1> and trailing <footer>
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[Int32]? = None

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, [3, 1, 2])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("b4-wrap")
        ..children([
          @core.h1()..id("b4-head")..text("title").to_view(),
          @core.rx_list(list, fn(n) {
            @core.span()..text(n.to_string()).to_view()
          }),
          @core.footer()..id("b4-foot")..text("end").to_view(),
        ])
        .to_view(),
      )
    })

    let list = list_opt.unwrap()
    let wrap = box.query_selector("#b4-wrap").unwrap()
    let h1 = box.query_selector("#b4-head").unwrap()
    let foot = box.query_selector("#b4-foot").unwrap()

    let assert_flanked = fn(step : String, expected_spans : String) {
      let kids = wrap.as_node().child_nodes()
      let els : Array[@dom.DomElement] = []
      for k in kids {
        match k.as_element() {
          Some(e) => els.push(e)
          None => ()
        }
      }
      r.check(
        "BUG4 compact(" + step + "): h1 first & footer last with same_element",
        els.length() >= 2 &&
        els[0].same_element(h1) &&
        els[els.length() - 1].same_element(foot),
      )
      r.check_eq_str(
        "BUG4 compact(" + step + "): spans order",
        collect_selector_texts(wrap, "span"),
        expected_spans,
      )
    }

    assert_flanked("init", "3,1,2")

    // BUG 4a: sort_self keeps preceding sibling in place
    list.sort_self(fn(a, b) { a - b })
    assert_flanked("sort_self", "1,2,3")

    // BUG 4b: set(0, 9) keeps new item after h1
    list.set(0, 9)
    assert_flanked("set(0,9)", "9,2,3")

    // reorder, swap, reposition
    list.swap(0, 2)
    assert_flanked("swap(0,2)", "3,2,9")
    list.reposition(2, 0)
    assert_flanked("reposition(2,0)", "9,3,2")
    list.reorder([(0, 1), (1, 2), (2, 0)])
    assert_flanked("reorder", "2,9,3")

    // F22: negative & out-of-range splice indices
    ignore(list.splice(-1, 0, inserted=[7]))
    assert_flanked("splice(-1,0,[7])", "2,9,7,3")
    ignore(list.splice(-2, 1))
    assert_flanked("splice(-2,1,[])", "2,9,3")
    ignore(list.splice(-100, 0, inserted=[5]))
    assert_flanked("splice(-100,0,[5])", "5,2,9,3")
    ignore(list.splice(999, 0, inserted=[8]))
    assert_flanked("splice(999,0,[8])", "5,2,9,3,8")
    ignore(list.splice(3, 999))
    assert_flanked("splice(3,999,[])", "5,2,9")
    ignore(list.splice(1, -5, inserted=[4]))
    assert_flanked("splice(1,-5,[4])", "5,4,2,9")

    // F47 strong-typed equivalent: out-of-range set(-1) / set(len) / set(len+5)
    let neg_set_err = @dom.run_catching_abort(fn() { list.set(-1, 99) })
    let eq_set_err = @dom.run_catching_abort(fn() { list.set(4, 99) })
    let oob_set_err = @dom.run_catching_abort(fn() { list.set(9, 99) })
    r.check(
      "F47: out-of-range set(-1/len/len+5) rejected cleanly without mutating DOM",
      neg_set_err is Some(_) && eq_set_err is Some(_) && oob_set_err is Some(_),
    )
    assert_flanked("after_oob_set", "5,4,2,9")

    // Single-item set(0, ...) (BUG 4b single-item case)
    list.replace_data([1])
    assert_flanked("replace_data([1])", "1")
    list.set(0, 99)
    assert_flanked("single_set(0,99)", "99")

    // clear() -> push/unshift -> splice into empty -> replace_data([]) -> replace_data([..])
    list.clear()
    assert_flanked("clear", "")
    ignore(list.splice(0, 0, inserted=[10, 20]))
    assert_flanked("splice_into_empty", "10,20")
    list.replace_data([])
    assert_flanked("replace_data_empty", "")
    list.unshift(30)
    list.push(40)
    assert_flanked("unshift_push_after_empty", "30,40")

    r.check_eq_int("BUG4 compact: zero dev_errors", errors.length(), 0)
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "BUG4 compact: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("BUG4 compact: dual-layer clean", rt)
  }

  // 2. Multi-node Fragment rows flanked by preceding <h1> and trailing <footer>
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[Int32]? = None

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, [3, 1, 2])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("b4f-wrap")
        ..children([
          @core.h1()..id("b4f-head")..text("H").to_view(),
          @core.rx_list(list, fn(n) {
            @core.fragment([
              @core.el("b")..text("k" + n.to_string()).to_view(),
              @core.span()..text("v" + n.to_string()).to_view(),
            ])
          }),
          @core.footer()..id("b4f-foot")..text("F").to_view(),
        ])
        .to_view(),
      )
    })

    let list = list_opt.unwrap()
    let wrap = box.query_selector("#b4f-wrap").unwrap()
    let h1 = box.query_selector("#b4f-head").unwrap()
    let foot = box.query_selector("#b4f-foot").unwrap()

    list.sort_self(fn(a, b) { a - b })
    r.check_eq_str(
      "BUG4 frag(sort_self): child tags",
      collect_child_tags(wrap.as_node()),
      "H1,B,SPAN,B,SPAN,B,SPAN,FOOTER",
    )
    r.check_eq_str(
      "BUG4 frag(sort_self): span texts",
      collect_selector_texts(wrap, "span"),
      "v1,v2,v3",
    )
    list.set(0, 9)
    r.check_eq_str(
      "BUG4 frag(set 0): span texts",
      collect_selector_texts(wrap, "span"),
      "v9,v2,v3",
    )
    ignore(list.splice(-1, 1, inserted=[8]))
    r.check_eq_str(
      "BUG4 frag(splice -1): span texts",
      collect_selector_texts(wrap, "span"),
      "v9,v2,v8",
    )
    list.clear()
    r.check_eq_str(
      "BUG4 frag(clear): child tags",
      collect_child_tags(wrap.as_node()),
      "H1,FOOTER",
    )
    list.replace_data([5, 6])
    r.check_eq_str(
      "BUG4 frag(replace_data): span texts",
      collect_selector_texts(wrap, "span"),
      "v5,v6",
    )
    let kids = wrap.as_node().child_nodes()
    let els : Array[@dom.DomElement] = []
    for k in kids {
      match k.as_element() {
        Some(e) => els.push(e)
        None => ()
      }
    }
    r.check(
      "BUG4 frag: h1 & footer kept exact identity",
      els[0].same_element(h1) && els[els.length() - 1].same_element(foot),
    )
    r.check_eq_int("BUG4 frag: zero dev_errors", errors.length(), 0)

    root.destroy()
    scope.dispose()
    r.check_eq_int("BUG4 frag: container empty", box.as_node().child_count(), 0)
    box.as_node().remove()
    r.check_clean("BUG4 frag: dual-layer clean", rt)
  }

  // 3. Sole-child RxList sort_self control (BUG 4a second test)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let mut list_opt : @delta.RxList[Int32]? = None
  scope.with_scope(fn() {
    let list = @delta.rx_list(rt, [3, 1, 2])
    list_opt = Some(list)
    root.render(
      @core.div()
      ..id("b4s-wrap")
      ..rx_list(list, fn(n) { @core.span()..text(n.to_string()).to_view() })
      .to_view(),
    )
  })
  let list = list_opt.unwrap()
  list.sort_self(fn(a, b) { a - b })
  r.check_eq_str(
    "BUG4 sole-child sort_self: spans sorted",
    collect_selector_texts(box.query_selector("#b4s-wrap").unwrap(), "span"),
    "1,2,3",
  )
  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "BUG4 sole-child: container empty",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean("BUG4 sole-child: dual-layer clean", rt)
}

// ---------------------------------------------------------------------------
// Category 3: F33 / F34 / F35 / F37 / F39 / F46 / F49 — Controlled Form
// Controls, Select/Optgroup, Checkbox, Range Constraints & Null/Bool Rules
// ---------------------------------------------------------------------------

///|
fn test_form_select_optgroup_and_multi(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // F33a + F33b + F33c + F33d + F37 + F9
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let mut opts_a_opt : @delta.RxList[String]? = None
  let mut opt_val_b_opt : @delta.Atom[String]? = None
  let mut show_c_opt : @delta.Atom[Bool]? = None
  let mut opt_text_f37_opt : @delta.Atom[String]? = None
  let mut mult_f39b_opt : @delta.Atom[Bool]? = None
  let mut sel_vals_opt : @delta.Atom[Array[String]]? = None

  scope.with_scope(fn() {
    let opts_a = @delta.rx_list(rt, ["a", "b", "c"])
    let opt_val_b = @delta.atom(rt, "x")
    let selected_b = @delta.atom(rt, "b")
    let show_c = @delta.atom(rt, false)
    let opts_d = @delta.rx_list(rt, ["d1", "d2"])
    let opt_text_f37 = @delta.atom(rt, "old")
    let mult_f39b = @delta.atom(rt, false)
    let sel_vals = @delta.atom(rt, ["m1", "m3"])
    let opts_m = @delta.rx_list(rt, ["m1", "m2", "m3"])

    opts_a_opt = Some(opts_a)
    opt_val_b_opt = Some(opt_val_b)
    show_c_opt = Some(show_c)
    opt_text_f37_opt = Some(opt_text_f37)
    mult_f39b_opt = Some(mult_f39b)
    sel_vals_opt = Some(sel_vals)

    root.render(
      @core.div()
      ..children([
        // F33a: RxList options inside optgroup
        @core.select()
        ..id("f33a-sel")
        ..value("b")
        ..child_el(
          @core.optgroup()
          ..attr("label", "group-a")
          ..rx_list(opts_a, fn(o) {
            @core.option()..value(o)..text(o).to_view()
          }),
        )
        .to_view(),
        // F33b: reactive option value inside optgroup re-applies select value
        @core.select()
        ..id("f33b-sel")
        ..rx_value(selected_b)
        ..child_el(
          @core.optgroup()
          ..attr("label", "group-b")
          ..children([
            @core.option()..rx_value(opt_val_b)..text("dynamic").to_view(),
            @core.option()..value("a")..text("a").to_view(),
          ]),
        )
        .to_view(),
        // F33c: function child options inside optgroup keep select value
        @core.select()
        ..id("f33c-sel")
        ..value("two")
        ..child_el(
          @core.optgroup()
          ..attr("label", "group-c")
          ..dynamic(fn() {
            if show_c.get() {
              @core.static_array([
                @core.option()..value("one")..text("one").to_view(),
                @core.option()..value("two")..text("two").to_view(),
              ])
            } else {
              @core.empty()
            }
          }),
        )
        .to_view(),
        // F33d + F9a: uncontrolled select with RxList options keeps first selected
        @core.select()
        ..id("f9a-sel")
        ..rx_list(opts_d, fn(o) { @core.option()..value(o)..text(o).to_view() })
        .to_view(),
        // F9c: controlled select with value_opt(None) renders no selection
        @core.select()
        ..id("f9c-sel")
        ..value_opt(None)
        ..children([
          @core.option()..value("null")..text("null").to_view(),
          @core.option()..value("ok")..text("ok").to_view(),
        ])
        .to_view(),
        // F37c: reactive option text inside optgroup re-matches select value
        @core.select()
        ..id("f37c-sel")
        ..value("target")
        ..child_el(
          @core.optgroup()
          ..attr("label", "group-37")
          ..children([
            @core.option()..rx_text(opt_text_f37).to_view(),
            @core.option()..text("other").to_view(),
          ]),
        )
        .to_view(),
        // F39a: select_values written BEFORE multiple(true)
        @core.select()
        ..id("f39a-sel")
        ..select_values(["a", "c"])
        ..multiple(true)
        ..children([
          @core.option()..value("a")..text("a").to_view(),
          @core.option()..value("b")..text("b").to_view(),
          @core.option()..value("c")..text("c").to_view(),
        ])
        .to_view(),
        // F39b: reactive multiple flipping false -> true re-applies select_values
        @core.select()
        ..id("f39b-sel")
        ..rx_bool_attr("multiple", mult_f39b)
        ..rx_select_values(sel_vals)
        ..child_el(
          @core.optgroup()
          ..attr("label", "group-m")
          ..rx_list(opts_m, fn(o) {
            @core.option()..value(o)..text(o).to_view()
          }),
        )
        .to_view(),
        // F39f: multiple static selected options survive
        @core.select()
        ..id("f39f-sel")
        ..multiple(true)
        ..children([
          @core.option()..selected(true)..value("x")..text("x").to_view(),
          @core.option()..value("y")..text("y").to_view(),
          @core.option()..selected(true)..value("z")..text("z").to_view(),
        ])
        .to_view(),
      ])
      .to_view(),
    )
  })

  let sel_a = box.query_selector("#f33a-sel").unwrap()
  let sel_b = box.query_selector("#f33b-sel").unwrap()
  let sel_c = box.query_selector("#f33c-sel").unwrap()
  let sel_f9a = box.query_selector("#f9a-sel").unwrap()
  let sel_f9c = box.query_selector("#f9c-sel").unwrap()
  let sel_f37 = box.query_selector("#f37c-sel").unwrap()
  let sel_f39a = box.query_selector("#f39a-sel").unwrap()
  let sel_f39b = box.query_selector("#f39b-sel").unwrap()
  let sel_f39f = box.query_selector("#f39f-sel").unwrap()

  r.check_eq_str(
    "F33a: initial select value inside optgroup",
    sel_a.get_input_value(),
    "b",
  )
  // Mutate RxList inside optgroup: remove "b", then push "b" back
  let opts_a = opts_a_opt.unwrap()
  ignore(opts_a.splice(1, 1))
  opts_a.push("b")
  r.check_eq_str(
    "F33a: select value restored after optgroup RxList splice+push",
    sel_a.get_input_value(),
    "b",
  )

  // F33b: flip option value inside optgroup to match "b"
  opt_val_b_opt.unwrap().set("b")
  r.check_eq_str(
    "F33b: reactive option value inside optgroup restores select",
    sel_b.get_input_value(),
    "b",
  )

  // F33c: toggle FunctionHost options inside optgroup false -> true
  show_c_opt.unwrap().set(true)
  r.check_eq_str(
    "F33c: dynamic options inside optgroup keep select value",
    sel_c.get_input_value(),
    "two",
  )

  // F9a & F9c
  r.check_eq_str(
    "F9a: uncontrolled select keeps first option",
    sel_f9a.get_input_value(),
    "d1",
  )
  r.check_eq_str(
    "F9c: select value_opt(None) selects nothing (not literal 'null')",
    sel_f9c.get_input_value(),
    "",
  )

  // F37c: reactive option text inside optgroup
  opt_text_f37_opt.unwrap().set("target")
  r.check_eq_str(
    "F37c: reactive option text inside optgroup re-matches select",
    sel_f37.get_input_value(),
    "target",
  )

  // F39a / F39b / F39f
  r.check_eq_str(
    "F39a: select_values before multiple keeps full selection",
    collect_selected_option_values(sel_f39a),
    "a,c",
  )
  mult_f39b_opt.unwrap().set(true)
  r.check_eq_str(
    "F39b: reactive multiple true re-applies select_values inside optgroup",
    collect_selected_option_values(sel_f39b),
    "m1,m3",
  )
  sel_vals_opt.unwrap().set(["m2", "m3"])
  r.check_eq_str(
    "F35c: reactive select_values updates multi-selection",
    collect_selected_option_values(sel_f39b),
    "m2,m3",
  )
  r.check_eq_str(
    "F39f: multiple static selected options survive",
    collect_selected_option_values(sel_f39f),
    "x,z",
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "F33/F39 select: container empty",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean("F33/F39 select: dual-layer clean", rt)
}

///|
fn test_form_checkbox_range_and_null_boundaries(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)

  let mut checked_atom_opt : @delta.Atom[Bool]? = None
  let mut max_atom_opt : @delta.Atom[String]? = None
  let mut min_atom_opt : @delta.Atom[String]? = None
  let mut step_atom_opt : @delta.Atom[String]? = None
  let mut min_opt_atom_opt : @delta.Atom[String?]? = None
  let mut max_opt_atom_opt : @delta.Atom[String?]? = None
  let mut step_opt_atom_opt : @delta.Atom[String?]? = None
  let mut user_max_atom_opt : @delta.Atom[String]? = None
  let mut prog_val_opt : @delta.Atom[String?]? = None
  let mut opt_val_f49_opt : @delta.Atom[String?]? = None
  let mut form_id_atom_opt : @delta.Atom[String?]? = None
  let mut bool_text_atom_opt : @delta.Atom[Bool]? = None
  let mut opt_text_atom_opt : @delta.Atom[String?]? = None

  scope.with_scope(fn() {
    let checked_atom = @delta.atom(rt, false)
    let max_atom = @delta.atom(rt, "100")
    let min_atom = @delta.atom(rt, "100")
    let step_atom = @delta.atom(rt, "4")
    let min_opt_atom : @delta.Atom[String?] = @delta.atom(rt, Some("100"))
    let max_opt_atom : @delta.Atom[String?] = @delta.atom(rt, Some("20"))
    let step_opt_atom : @delta.Atom[String?] = @delta.atom(rt, Some("4"))
    let user_max_atom = @delta.atom(rt, "100")
    let prog_val : @delta.Atom[String?] = @delta.atom(rt, Some("50"))
    let opt_val_f49 : @delta.Atom[String?] = @delta.atom(rt, Some("a-value"))
    let form_id_atom : @delta.Atom[String?] = @delta.atom(
      rt,
      Some("f34-form-1"),
    )
    let bool_text_atom = @delta.atom(rt, false)
    let opt_text_atom : @delta.Atom[String?] = @delta.atom(rt, None)

    checked_atom_opt = Some(checked_atom)
    max_atom_opt = Some(max_atom)
    min_atom_opt = Some(min_atom)
    step_atom_opt = Some(step_atom)
    min_opt_atom_opt = Some(min_opt_atom)
    max_opt_atom_opt = Some(max_opt_atom)
    step_opt_atom_opt = Some(step_opt_atom)
    user_max_atom_opt = Some(user_max_atom)
    prog_val_opt = Some(prog_val)
    opt_val_f49_opt = Some(opt_val_f49)
    form_id_atom_opt = Some(form_id_atom)
    bool_text_atom_opt = Some(bool_text_atom)
    opt_text_atom_opt = Some(opt_text_atom)

    root.render(
      @core.div()
      ..children([
        // Checkbox: checked written BEFORE input_type + reactive checked + value_opt(None)
        @core.input()
        ..id("cb-before")
        ..checked(true)
        ..input_type("checkbox")
        .to_view(),
        @core.input()
        ..id("cb-rx")
        ..input_type("checkbox")
        ..rx_checked(checked_atom)
        ..value_opt(None)
        .to_view(),
        // F39d: range value written BEFORE input_type & max (both .value and .attr("value"))
        @core.input()
        ..id("rng-val-order")
        ..value("150")
        ..input_type("range")
        ..attr("max", "200")
        .to_view(),
        @core.input()
        ..id("rng-attr-order")
        ..attr("value", "150")
        ..attr("type", "range")
        ..attr("max", "200")
        .to_view(),
        // F46: reactive max / min / step constraints replay declared value
        @core.input()
        ..id("rng-rx-max")
        ..input_type("range")
        ..value("150")
        ..rx_attr("max", max_atom)
        .to_view(),
        @core.input()
        ..id("rng-rx-min")
        ..input_type("range")
        ..value("50")
        ..rx_attr("min", min_atom)
        .to_view(),
        @core.input()
        ..id("rng-rx-step")
        ..input_type("range")
        ..attr("min", "0")
        ..attr("max", "10")
        ..value("5")
        ..rx_attr("step", step_atom)
        .to_view(),
        // F46 edge: removing reactive min / max / step constraints restores declared value
        @core.input()
        ..id("rng-rx-min-remove")
        ..input_type("range")
        ..value("50")
        ..rx_attr_opt("min", min_opt_atom)
        .to_view(),
        @core.input()
        ..id("rng-rx-max-remove")
        ..input_type("range")
        ..value("50")
        ..rx_attr_opt("max", max_opt_atom)
        .to_view(),
        @core.input()
        ..id("rng-rx-step-remove")
        ..input_type("range")
        ..attr("min", "0")
        ..attr("max", "10")
        ..value("5")
        ..rx_attr_opt("step", step_opt_atom)
        .to_view(),
        @core.input()
        ..id("rng-rx-min-remove-user")
        ..input_type("range")
        ..attr("max", "200")
        ..value("50")
        ..rx_attr_opt("min", min_opt_atom)
        .to_view(),
        // F46b: user-selected range value is NOT overwritten by later constraint change
        @core.input()
        ..id("rng-user")
        ..input_type("range")
        ..value("150")
        ..rx_attr("max", user_max_atom)
        .to_view(),
        // F49: null/None values on progress, meter, option, button
        @core.el("progress")
        ..id("prog-static")
        ..value_opt(None)
        ..attr("max", "100")
        .to_view(),
        @core.el("progress")
        ..id("prog-rx")
        ..rx_value_opt(prog_val)
        ..attr("max", "100")
        .to_view(),
        @core.el("meter")
        ..id("meter-static")
        ..value_opt(None)
        ..attr("max", "10")
        .to_view(),
        @core.select()
        ..id("f49-sel-static")
        ..value("apple")
        ..children([
          @core.option()
          ..id("f49-opt-static")
          ..value_opt(None)
          ..text("apple")
          .to_view(),
          @core.option()..value("banana")..text("banana").to_view(),
        ])
        .to_view(),
        @core.select()
        ..id("f49-sel-rx")
        ..value("fallback-text")
        ..children([
          @core.option()
          ..id("f49-opt-rx")
          ..rx_value_opt(opt_val_f49)
          ..text("fallback-text")
          .to_view(),
          @core.option()..value("other")..text("other").to_view(),
        ])
        .to_view(),
        @core.button()..id("f49-btn")..value_opt(None)..text("x").to_view(),
        // F34: form attribute associates input/button with non-ancestor <form>
        @core.form()..id("f34-form-1").to_view(),
        @core.form()..id("f34-form-2").to_view(),
        @core.input()..id("f34-input")..attr("form", "f34-form-1").to_view(),
        @core.button()
        ..id("f34-btn")
        ..rx_attr_opt("form", form_id_atom)
        ..text("go")
        .to_view(),
        // Bool & optional text + boolean attribute normalization
        @core.span()
        ..id("norm-text")
        ..children([
          @core.bool_text(false),
          @core.bool_text(true),
          @core.atom_bool_text(bool_text_atom),
          @core.atom_text_opt(opt_text_atom),
        ])
        .to_view(),
        @core.div()
        ..id("norm-attrs")
        ..bool_attr("aria-hidden", false)
        ..bool_attr("data-flag", false)
        ..bool_attr("contenteditable", false)
        ..bool_attr("hidden", false)
        ..disabled(false)
        .to_view(),
      ])
      .to_view(),
    )
  })

  // Checkbox assertions
  let cb_before = box.query_selector("#cb-before").unwrap()
  let cb_rx = box.query_selector("#cb-rx").unwrap()
  r.check(
    "F39c: checkbox checked before type stays checked",
    cb_before.get_checked(),
  )
  r.check(
    "F49: checkbox value_opt(None) unchecked & no literal 'null'",
    !cb_rx.get_checked() && cb_rx.get_input_value() != "null",
  )
  checked_atom_opt.unwrap().set(true)
  r.check("Checkbox: rx_checked false->true", cb_rx.get_checked())
  checked_atom_opt.unwrap().set(false)
  r.check("Checkbox: rx_checked true->false", !cb_rx.get_checked())

  // Range order & constraint replay assertions
  r.check_eq_str(
    "F39d: range .value before input_type/max not clamped",
    box.query_selector("#rng-val-order").unwrap().get_input_value(),
    "150",
  )
  r.check_eq_str(
    "F39d: range .attr('value') before type/max not clamped",
    box.query_selector("#rng-attr-order").unwrap().get_input_value(),
    "150",
  )

  let rng_max = box.query_selector("#rng-rx-max").unwrap()
  let rng_min = box.query_selector("#rng-rx-min").unwrap()
  let rng_step = box.query_selector("#rng-rx-step").unwrap()
  let rng_min_rm = box.query_selector("#rng-rx-min-remove").unwrap()
  let rng_max_rm = box.query_selector("#rng-rx-max-remove").unwrap()
  let rng_step_rm = box.query_selector("#rng-rx-step-remove").unwrap()
  let rng_min_rm_user = box.query_selector("#rng-rx-min-remove-user").unwrap()
  let rng_user = box.query_selector("#rng-user").unwrap()

  r.check_eq_str(
    "F46 max: initial clamped to 100",
    rng_max.get_input_value(),
    "100",
  )
  max_atom_opt.unwrap().set("200")
  r.check_eq_str(
    "F46 max: restored to 150 after max->200",
    rng_max.get_input_value(),
    "150",
  )

  r.check_eq_str(
    "F46 min: initial clamped to 100",
    rng_min.get_input_value(),
    "100",
  )
  min_atom_opt.unwrap().set("0")
  r.check_eq_str(
    "F46 min: restored to 50 after min->0",
    rng_min.get_input_value(),
    "50",
  )

  r.check_eq_str(
    "F46 step: initial quantized to 4",
    rng_step.get_input_value(),
    "4",
  )
  step_atom_opt.unwrap().set("1")
  r.check_eq_str(
    "F46 step: restored to 5 after step->1",
    rng_step.get_input_value(),
    "5",
  )

  r.check_eq_str(
    "F46 min-remove: initial clamped to 100",
    rng_min_rm.get_input_value(),
    "100",
  )
  r.check_eq_str(
    "F46 max-remove: initial clamped to 20",
    rng_max_rm.get_input_value(),
    "20",
  )
  r.check_eq_str(
    "F46 step-remove: initial quantized to 4",
    rng_step_rm.get_input_value(),
    "4",
  )
  r.check_eq_str(
    "F46 min-remove-user: initial clamped to 100",
    rng_min_rm_user.get_input_value(),
    "100",
  )
  js_simulate_user_range_input("rng-rx-min-remove-user", "150")
  min_opt_atom_opt.unwrap().set(None)
  max_opt_atom_opt.unwrap().set(None)
  step_opt_atom_opt.unwrap().set(None)
  r.check_eq_str(
    "F46 min-remove: restored to 50 after min attribute removed",
    rng_min_rm.get_input_value(),
    "50",
  )
  r.check_eq_str(
    "F46 max-remove: restored to 50 after max attribute removed",
    rng_max_rm.get_input_value(),
    "50",
  )
  r.check_eq_str(
    "F46 step-remove: restored to 5 after step attribute removed",
    rng_step_rm.get_input_value(),
    "5",
  )
  r.check_eq_str(
    "F46 min-remove-user: user-selected 150 preserved after min removed",
    rng_min_rm_user.get_input_value(),
    "150",
  )

  r.check_eq_str(
    "F46b user: initial clamped to 100",
    rng_user.get_input_value(),
    "100",
  )
  js_simulate_user_range_input("rng-user", "80")
  r.check_eq_str(
    "F46b user: user selected 80",
    rng_user.get_input_value(),
    "80",
  )
  user_max_atom_opt.unwrap().set("200")
  r.check_eq_str(
    "F46b user: constraint change does NOT overwrite user-selected 80",
    rng_user.get_input_value(),
    "80",
  )

  // F49: progress, meter, option, button
  let prog_static = box.query_selector("#prog-static").unwrap()
  let prog_rx = box.query_selector("#prog-rx").unwrap()
  r.check(
    "F49: static progress value_opt(None) has no value attr",
    !prog_static.has_attribute("value"),
  )
  r.check_eq_str("F49: rx progress initial 50", prog_rx.get_input_value(), "50")
  prog_val_opt.unwrap().set(None)
  r.check(
    "F49: rx progress None removes value attr",
    !prog_rx.has_attribute("value"),
  )
  prog_val_opt.unwrap().set(Some("80"))
  r.check_eq_str(
    "F49: rx progress recovers to 80",
    prog_rx.get_input_value(),
    "80",
  )
  r.check(
    "F49: meter value_opt(None) mounted safely",
    box.query_selector("#meter-static") is Some(_),
  )

  let f49_sel_static = box.query_selector("#f49-sel-static").unwrap()
  let f49_opt_static = box.query_selector("#f49-opt-static").unwrap()
  r.check_eq_str(
    "F49: option value_opt(None) falls back to text",
    f49_opt_static.get_input_value(),
    "apple",
  )
  r.check_eq_str(
    "F49: select matches fallback option text",
    f49_sel_static.get_input_value(),
    "apple",
  )

  let f49_sel_rx = box.query_selector("#f49-sel-rx").unwrap()
  let f49_opt_rx = box.query_selector("#f49-opt-rx").unwrap()
  r.check_eq_str(
    "F49 rx option: initial value",
    f49_opt_rx.get_input_value(),
    "a-value",
  )
  opt_val_f49_opt.unwrap().set(None)
  r.check_eq_str(
    "F49 rx option: None falls back to text",
    f49_opt_rx.get_input_value(),
    "fallback-text",
  )
  r.check_eq_str(
    "F49 rx option: select re-matches fallback text",
    f49_sel_rx.get_input_value(),
    "fallback-text",
  )

  let f49_btn = box.query_selector("#f49-btn").unwrap()
  r.check(
    "F49: button value_opt(None) has no value attr and empty value",
    !f49_btn.has_attribute("value") && f49_btn.get_input_value() == "",
  )

  // F34: form attribute
  r.check_eq_str(
    "F34a: input form attr associates with form-1",
    js_control_form_id("f34-input"),
    "f34-form-1",
  )
  r.check_eq_str(
    "F34b: button rx form attr initial form-1",
    js_control_form_id("f34-btn"),
    "f34-form-1",
  )
  form_id_atom_opt.unwrap().set(Some("f34-form-2"))
  r.check_eq_str(
    "F34b: button rx form attr updated form-2",
    js_control_form_id("f34-btn"),
    "f34-form-2",
  )
  form_id_atom_opt.unwrap().set(None)
  r.check(
    "F34b: button rx form attr None removes attribute",
    !box.query_selector("#f34-btn").unwrap().has_attribute("form") &&
    js_control_form_id("f34-btn") == "",
  )

  // Text & boolean attr normalization
  let norm_text = box.query_selector("#norm-text").unwrap()
  r.check_eq_str(
    "Normalization: bool_text & None text render empty string",
    norm_text.as_node().text_content(),
    "",
  )
  bool_text_atom_opt.unwrap().set(true)
  opt_text_atom_opt.unwrap().set(Some("hi"))
  r.check_eq_str(
    "Normalization: bool true still empty, Some('hi') renders",
    norm_text.as_node().text_content(),
    "hi",
  )

  let norm_attrs = box.query_selector("#norm-attrs").unwrap()
  r.check(
    "Normalization: aria/data/contenteditable keep 'false', hidden/disabled removed",
    norm_attrs.get_attribute("aria-hidden") == Some("false") &&
    norm_attrs.get_attribute("data-flag") == Some("false") &&
    norm_attrs.get_attribute("contenteditable") == Some("false") &&
    !norm_attrs.has_attribute("hidden") &&
    !norm_attrs.has_attribute("disabled"),
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "F39/F46/F49 forms: container empty",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean("F39/F46/F49 forms: dual-layer clean", rt)
}

///|
fn test_form_ssr_hydrate_parity(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let mismatches : Array[@hydration.HydrationMismatch] = []
  let mut view_opt : @core.ViewNode? = None
  let mut opts_opt : @delta.RxList[String]? = None

  scope.with_scope(fn() {
    let opts = @delta.rx_list(rt, ["a", "b"])
    opts_opt = Some(opts)
    view_opt = Some(
      @core.div()
      ..children([
        @core.select()
        ..id("fhyd-sel")
        ..value("b")
        ..child_el(
          @core.optgroup()
          ..attr("label", "g")
          ..rx_list(opts, fn(o) { @core.option()..value(o)..text(o).to_view() }),
        )
        .to_view(),
        @core.input()
        ..id("fhyd-cb")
        ..input_type("checkbox")
        ..checked(true)
        .to_view(),
        @core.input()
        ..id("fhyd-rng")
        ..value("150")
        ..input_type("range")
        ..attr("max", "200")
        .to_view(),
      ])
      .to_view(),
    )
  })

  let view = view_opt.unwrap()
  let ssr_res = try! @ssr.render_to_string(rt, view)
  box.set_inner_html(ssr_res.html)
  let ssr_sel = box.query_selector("#fhyd-sel").unwrap()
  let ssr_cb = box.query_selector("#fhyd-cb").unwrap()
  let ssr_rng = box.query_selector("#fhyd-rng").unwrap()

  let root = @hydration.hydrate_root(
    rt,
    box,
    view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )
  r.check_eq_int("Form Hydrate: zero mismatches", mismatches.length(), 0)
  r.check(
    "Form Hydrate: preserves SSR DOM element identity",
    ssr_sel.same_element(box.query_selector("#fhyd-sel").unwrap()) &&
    ssr_cb.same_element(box.query_selector("#fhyd-cb").unwrap()) &&
    ssr_rng.same_element(box.query_selector("#fhyd-rng").unwrap()),
  )
  r.check_eq_str(
    "Form Hydrate: select value inside optgroup",
    ssr_sel.get_input_value(),
    "b",
  )
  r.check("Form Hydrate: checkbox checked", ssr_cb.get_checked())
  r.check_eq_str(
    "Form Hydrate: range value 150",
    ssr_rng.get_input_value(),
    "150",
  )

  opts_opt.unwrap().push("c")
  r.check_eq_str(
    "Form Hydrate: select stays 'b' after optgroup push",
    ssr_sel.get_input_value(),
    "b",
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "Form Hydrate: container empty",
    box.as_node().child_count(),
    0,
  )
  box.as_node().remove()
  r.check_clean("Form Hydrate: dual-layer clean", rt)
}

// ---------------------------------------------------------------------------
// Category 4: Synchronous Reentrant Mutations, Self-Destroy & BUG 1a/1b/5
// ---------------------------------------------------------------------------

///|
fn test_reentrant_function_host_and_self_destroy(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // 4.1: FunctionHost child component use_effect & on_cleanup reentrantly mutate driving Atom
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut step_opt : @delta.Atom[Int32]? = None
    let mut branch0_cleanups : Int32 = 0
    let mut branch1_cleanups : Int32 = 0
    let mut branch2_cleanups : Int32 = 0

    scope.with_scope(fn() {
      let step = @delta.atom(rt, 0)
      step_opt = Some(step)
      root.render(
        @core.div()
        ..id("re-fn-wrap")
        ..dynamic(fn() {
          let s = step.get()
          if s == 0 {
            @core.component(name="Step0", fn(c) {
              c.on_cleanup(fn() { branch0_cleanups = branch0_cleanups + 1 })
              // Reentrantly advance 0 -> 1 during initial mount!
              c.use_effect(fn() {
                step.set(1)
                None
              })
              @core.span()..id("s0")..text("step0").to_view()
            })
          } else if s == 1 {
            @core.component(name="Step1", fn(c) {
              c.on_cleanup(fn() {
                branch1_cleanups = branch1_cleanups + 1
                // Reentrantly advance 1 -> 3 while tearing down for step 2!
                if step.peek() == 2 {
                  step.set(3)
                }
              })
              @core.span()..id("s1")..text("step1").to_view()
            })
          } else if s == 2 {
            @core.component(name="Step2", fn(c) {
              c.on_cleanup(fn() { branch2_cleanups = branch2_cleanups + 1 })
              @core.span()..id("s2")..text("step2").to_view()
            })
          } else {
            @core.span()..id("s3")..text("step3").to_view()
          }
        })
        .to_view(),
      )
    })

    let wrap = box.query_selector("#re-fn-wrap").unwrap()
    r.check_eq_str(
      "Reentrant FunctionHost(init use_effect 0->1): settles on step1 with no stale s0",
      collect_selector_texts(wrap, "span"),
      "step1",
    )
    r.check_eq_int(
      "Reentrant FunctionHost: branch0 cleaned up once", branch0_cleanups, 1,
    )

    // Now set step=2 -> Step1's on_cleanup reentrantly sets step=3!
    step_opt.unwrap().set(2)
    r.check_eq_str(
      "Reentrant FunctionHost(on_cleanup 2->3): settles on step3 with no stale s1/s2",
      collect_selector_texts(wrap, "span"),
      "step3",
    )
    r.check_eq_int(
      "Reentrant FunctionHost: branch1 cleaned up once", branch1_cleanups, 1,
    )
    r.check_eq_int("Reentrant FunctionHost: zero errors", errors.length(), 0)

    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Reentrant FunctionHost: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("Reentrant FunctionHost: dual-layer clean", rt)
  }

  // 4.2: Self-destroy inside FunctionHost recompute & ComponentHost mount use_effect/use_layout_effect
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let mut trigger_opt : @delta.Atom[Bool]? = None
    let mut stale_runs : Int32 = 0
    let mut eff1_cleanups : Int32 = 0

    scope.with_scope(fn() {
      let trigger = @delta.atom(rt, false)
      trigger_opt = Some(trigger)
      root.render(
        @core.div()
        ..dynamic(fn() {
          if !trigger.get() {
            @core.component(name="SelfKillArm", fn(c) {
              c.use_effect(fn() {
                Some(fn() { eff1_cleanups = eff1_cleanups + 1 })
              })
              @core.span()..text("armed").to_view()
            })
          } else {
            @core.component(name="SelfKillBoom", fn(c) {
              c.use_effect(fn() {
                Some(fn() { eff1_cleanups = eff1_cleanups + 10 })
              })
              c.use_effect(fn() {
                root.destroy()
                None
              })
              c.use_layout_effect(fn() {
                stale_runs = stale_runs + 1
                None
              })
              @core.span()..text("never").to_view()
            })
          }
        })
        .to_view(),
      )
    })

    trigger_opt.unwrap().set(true)
    // After self-destroy, subsequent writes must not fire stale subscriptions
    trigger_opt.unwrap().set(false)
    r.check_eq_int(
      "Self-destroy FunctionHost: earlier & mounted cleanups both ran", eff1_cleanups,
      11,
    )
    r.check_eq_int(
      "Self-destroy FunctionHost: layout effect skipped after destroy", stale_runs,
      0,
    )
    r.check_eq_int(
      "Self-destroy FunctionHost: container empty",
      box.as_node().child_count(),
      0,
    )

    scope.dispose()
    box.as_node().remove()
    r.check_clean("Self-destroy FunctionHost: dual-layer clean", rt)
  }

  // 4.3: Root component self-destroy during initial mount (2nd use_effect destroys root)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_diag_box(app)
  let root = @core.create_root(rt, box)
  let mut c1_cleanups : Int32 = 0
  let mut layout_ran = false

  scope.with_scope(fn() {
    root.render(
      @core.component(name="RootSelfKill", fn(c) {
        c.use_effect(fn() { Some(fn() { c1_cleanups = c1_cleanups + 1 }) })
        c.use_effect(fn() {
          root.destroy()
          None
        })
        c.use_layout_effect(fn() {
          layout_ran = true
          None
        })
        @core.div()..text("root-self-kill").to_view()
      }),
    )
  })

  r.check_eq_int(
    "Root self-destroy on mount: 1st effect cleanup ran", c1_cleanups, 1,
  )
  r.check("Root self-destroy on mount: layout effect skipped", !layout_ran)
  r.check_eq_int(
    "Root self-destroy on mount: container empty",
    box.as_node().child_count(),
    0,
  )

  scope.dispose()
  box.as_node().remove()
  r.check_clean("Root self-destroy on mount: dual-layer clean", rt)
}

///|
fn test_reentrant_rx_list_events_and_detached_attach(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // 4.4: RxList row use_effect AND use_layout_effect reentrantly pushing to SAME RxList!
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[String]? = None
    let mut pushed_from_effect = false
    let mut pushed_from_layout = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("re-list-wrap")
        ..rx_list(list, fn(item) {
          @core.component(name="Row-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !pushed_from_effect {
                  pushed_from_effect = true
                  list.push("b")
                }
                None
              })
              c.use_layout_effect(fn() {
                if !pushed_from_layout {
                  pushed_from_layout = true
                  list.push("c")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let list = list_opt.unwrap()
    let wrap = box.query_selector("#re-list-wrap").unwrap()
    r.check_eq_str(
      "Reentrant RxList(initial row use_effect + use_layout_effect push): DOM matches list",
      collect_selector_texts(wrap, "span"),
      "a,b,c",
    )
    // Follow-up list op must pass dev_diagnostics length & DOM order check with 0 errors
    list.push("d")
    r.check_eq_str(
      "Reentrant RxList(follow-up push): DOM aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,c,d",
    )
    r.check_eq_int("Reentrant RxList: zero dev_errors", errors.length(), 0)

    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Reentrant RxList: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("Reentrant RxList: dual-layer clean", rt)
  }

  // 4.4b: Hydrate RxList row use_effect reentrantly pushing to SAME RxList!
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let errors : Array[String] = []
    let mut list_opt : @delta.RxList[String]? = None
    let mut view_opt : @core.ViewNode? = None
    let mut pushed = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      view_opt = Some(
        @core.div()
        ..id("re-list-hyd-wrap")
        ..rx_list(list, fn(item) {
          @core.component(name="HydRow-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !pushed {
                  pushed = true
                  list.push("b")
                }
                None
              })
            }
            @core.span()..id("hr-" + item)..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let view = view_opt.unwrap()
    let ssr_res = try! @ssr.render_to_string(rt, view)
    box.set_inner_html(ssr_res.html)
    let ssr_a = box.query_selector("#hr-a").unwrap()

    let root = @hydration.hydrate_root(
      rt,
      box,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let wrap = box.query_selector("#re-list-hyd-wrap").unwrap()
    r.check_eq_int(
      "Reentrant RxList Hydrate: zero mismatches",
      mismatches.length(),
      0,
    )
    r.check(
      "Reentrant RxList Hydrate: SSR node 'a' preserved",
      ssr_a.same_element(box.query_selector("#hr-a").unwrap()),
    )
    r.check_eq_str(
      "Reentrant RxList Hydrate: DOM matches list after use_effect push",
      collect_selector_texts(wrap, "span"),
      "a,b",
    )
    list_opt.unwrap().push("c")
    r.check_eq_str(
      "Reentrant RxList Hydrate: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,c",
    )
    r.check_eq_int(
      "Reentrant RxList Hydrate: zero dev_errors",
      errors.length(),
      0,
    )

    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Reentrant RxList Hydrate: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("Reentrant RxList Hydrate: dual-layer clean", rt)
  }

  // 4.4c: RxList initial row use_effect calling clear() & set(0, ...) + uncaught abort in drained patch
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[String]? = None
    let mut cleared = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["x", "y"])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("re-list-clr-wrap")
        ..rx_list(list, fn(item) {
          @core.component(name="ClrRow-" + item, fn(c) {
            if item == "x" {
              c.use_effect(fn() {
                if !cleared {
                  cleared = true
                  list.clear()
                  list.push("z")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let wrap = box.query_selector("#re-list-clr-wrap").unwrap()
    r.check_eq_str(
      "Reentrant RxList(initial clear+push): DOM settles on 'z'",
      collect_selector_texts(wrap, "span"),
      "z",
    )
    list_opt.unwrap().set(0, "Z")
    r.check_eq_str(
      "Reentrant RxList(initial clear+push -> set 0): DOM aligned",
      collect_selector_texts(wrap, "span"),
      "Z",
    )
    r.check_eq_int(
      "Reentrant RxList(initial clear+push): zero dev_errors",
      errors.length(),
      0,
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Reentrant RxList(initial clear+push): container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("Reentrant RxList(initial clear+push): dual-layer clean", rt)
  }
  // Uncaught abort while draining buffered initial-mount patch must leak zero hosts/subscriptions
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let mut pushed = false
    let err = @dom.run_catching_abort(fn() {
      scope.with_scope(fn() {
        let list = @delta.rx_list(rt, ["ok"])
        root.render(
          @core.div()
          ..rx_list(list, fn(item) {
            if item == "boom" {
              abort("reentrant-buffered-boom")
            }
            @core.component(name="DrainAbortRow", fn(c) {
              c.use_effect(fn() {
                if !pushed {
                  pushed = true
                  list.push("boom")
                }
                None
              })
              @core.span()..text(item).to_view()
            })
          })
          .to_view(),
        )
      })
    })
    r.check(
      "Reentrant RxList(buffered drain uncaught abort): propagated cleanly",
      match err {
        Some(m) => m.contains("reentrant-buffered-boom")
        None => false
      },
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Reentrant RxList(buffered drain abort): container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean(
      "Reentrant RxList(buffered drain abort): dual-layer clean", rt,
    )
  }

  // 4.5: RxList row self-destroy during Splice/SetAt/Clear & Event handler self-unmount + re-render
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let mut list_opt : @delta.RxList[String]? = None
    let mut post_destroy_renders : Int32 = 0

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["ok"])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..rx_list(list, fn(item) {
          if item == "kill" {
            root.destroy()
            return @core.span()..text("dead").to_view()
          }
          if item == "after" {
            post_destroy_renders = post_destroy_renders + 1
          }
          @core.span()..text(item).to_view()
        })
        .to_view(),
      )
    })

    let list = list_opt.unwrap()
    list.push("kill")
    list.push("after")
    r.check_eq_int(
      "Self-destroy RxList: container empty",
      box.as_node().child_count(),
      0,
    )
    r.check_eq_int(
      "Self-destroy RxList: post-destroy row never rendered", post_destroy_renders,
      0,
    )
    scope.dispose()
    box.as_node().remove()
    r.check_clean("Self-destroy RxList: dual-layer clean", rt)
  }

  // 4.6: Event handler self-unmount, self-destroy + re-render, and BUG 5 (on_change + on_input)
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let mut show_opt : @delta.Atom[Bool]? = None
    let mut clicks : Int32 = 0
    let mut rerendered_clicks : Int32 = 0
    let ev_calls : Array[String] = []

    scope.with_scope(fn() {
      let show = @delta.atom(rt, true)
      show_opt = Some(show)
      root.render(
        @core.div()
        ..children([
          @core.dynamic(fn() {
            if show.get() {
              @core.button()
              ..id("self-unmount-btn")
              ..on_click(fn(_e) {
                clicks = clicks + 1
                show.set(false)
              })
              ..text("unmount-me")
              .to_view()
            } else {
              @core.button()
              ..id("rerender-btn")
              ..on_click(fn(_e) {
                root.destroy()
                root.render(
                  @core.button()
                  ..id("fresh-btn")
                  ..on_click(fn(_e2) {
                    rerendered_clicks = rerendered_clicks + 1
                  })
                  ..text("fresh")
                  .to_view(),
                )
              })
              ..text("rerender")
              .to_view()
            }
          }),
          @core.input()
          ..id("bug5-input")
          ..on_change(fn(_e) { ev_calls.push("change") })
          ..on_input(fn(_e) { ev_calls.push("input") })
          .to_view(),
        ])
        .to_view(),
      )
    })

    // BUG 5: both on_change (aliased to input) and on_input fire without colliding
    let bug5_inp = box.query_selector("#bug5-input").unwrap()
    ignore(bug5_inp.dispatch_simple_event("input"))
    r.check_eq_str(
      "BUG5: both on_change and on_input fired",
      ev_calls.join(","),
      "change,input",
    )

    // Event self-unmount
    let btn1 = box.query_selector("#self-unmount-btn").unwrap()
    btn1.click()
    // Clicking detached button again must NOT fire handler (listener removed on destroy)
    btn1.click()
    r.check_eq_int(
      "Event self-unmount: clicked once, listener detached", clicks, 1,
    )
    r.check(
      "Event self-unmount: replaced with rerender-btn",
      box.query_selector("#rerender-btn") is Some(_),
    )

    // Event self-destroy + synchronous Root::render on same Root
    box.query_selector("#rerender-btn").unwrap().click()
    let fresh = box.query_selector("#fresh-btn").unwrap()
    fresh.click()
    r.check_eq_int(
      "Event self-destroy + re-render: fresh button live", rerendered_clicks, 1,
    )

    ignore(show_opt)
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "Event re-render: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("Event re-render: dual-layer clean", rt)
  }

  // 4.7: BUG 1a/1b — Detached mount, branch unmount BEFORE notify_attach
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  // Intentionally NOT appended to `app` yet (detached!)
  let detached = @dom.create_element("div")
  let root = @core.create_root(rt, detached)
  let mut show_opt : @delta.Atom[Bool]? = None
  let mut destroyed_layout_runs : Int32 = 0
  let mut alive_layout_runs : Int32 = 0
  let dead_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let alive_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

  scope.with_scope(fn() {
    let show = @delta.atom(rt, true)
    show_opt = Some(show)
    root.render(
      @core.div()
      ..children([
        @core.dynamic(fn() {
          if show.get() {
            @core.component(name="Bug1Dead", fn(c) {
              c.use_layout_effect(fn() {
                destroyed_layout_runs = destroyed_layout_runs + 1
                None
              })
              @core.span()..ref_el(dead_ref)..text("dead").to_view()
            })
          } else {
            @core.empty()
          }
        }),
        @core.component(name="Bug1Alive", fn(c) {
          c.use_layout_effect(fn() {
            alive_layout_runs = alive_layout_runs + 1
            None
          })
          @core.span()..ref_el(alive_ref)..text("alive").to_view()
        }),
      ])
      .to_view(),
    )
  })

  r.check(
    "BUG 1a/1b: before attach, neither layoutEffect nor ref attached",
    destroyed_layout_runs == 0 &&
    alive_layout_runs == 0 &&
    dead_ref.get() is None &&
    alive_ref.get() is None,
  )

  // Unmount Bug1Dead BEFORE root attaches
  show_opt.unwrap().set(false)
  app.as_node().append_child(detached.as_node())
  root.notify_attach()

  r.check_eq_int(
    "BUG 1a: destroyed component layoutEffect must NOT run", destroyed_layout_runs,
    0,
  )
  r.check_eq_int(
    "BUG 1a: alive component layoutEffect ran once", alive_layout_runs, 1,
  )
  r.check(
    "BUG 1b: destroyed element ref stays None after attach",
    dead_ref.get() is None,
  )
  r.check(
    "BUG 1b: alive element ref attached & connected",
    match alive_ref.get() {
      Some(el) => el.as_node().is_connected()
      None => false
    },
  )

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "BUG 1a/1b: container empty",
    detached.as_node().child_count(),
    0,
  )
  detached.as_node().remove()
  r.check_clean("BUG 1a/1b: dual-layer clean", rt)
}

///|
fn run_fatal_bugs_regression_suite(r : Runner, app : @dom.DomElement) -> Unit {
  run_guarded_subtest(r, "test_f52_reusable_fragment_branch_switch", fn() {
    test_f52_reusable_fragment_branch_switch(r, app)
  })
  run_guarded_subtest(r, "test_f52_reusable_rx_list_and_fragment_teardown", fn() {
    test_f52_reusable_rx_list_and_fragment_teardown(r, app)
  })
  run_guarded_subtest(r, "test_bug4_rx_list_with_static_siblings_and_bounds", fn() {
    test_bug4_rx_list_with_static_siblings_and_bounds(r, app)
  })
  run_guarded_subtest(r, "test_form_select_optgroup_and_multi", fn() {
    test_form_select_optgroup_and_multi(r, app)
  })
  run_guarded_subtest(r, "test_form_checkbox_range_and_null_boundaries", fn() {
    test_form_checkbox_range_and_null_boundaries(r, app)
  })
  run_guarded_subtest(r, "test_form_ssr_hydrate_parity", fn() {
    test_form_ssr_hydrate_parity(r, app)
  })
  run_guarded_subtest(r, "test_reentrant_function_host_and_self_destroy", fn() {
    test_reentrant_function_host_and_self_destroy(r, app)
  })
  run_guarded_subtest(r, "test_reentrant_rx_list_events_and_detached_attach", fn() {
    test_reentrant_rx_list_events_and_detached_attach(r, app)
  })
  run_guarded_subtest(r, "test_def04_initial_mount_chained_reentrant_rx_list", fn() {
    test_def04_initial_mount_chained_reentrant_rx_list(r, app)
  })
  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}

// ---------------------------------------------------------------------------
// DEF-04 Regression: Multi-level Chained Synchronous Reentrant RxList Mount
// (CSR & Hydrate: single chain, interleaved multi-patch, mixed clear/replace/
// splice, chained self-destroy & uncaught abort — strict FIFO & zero leaks)
// ---------------------------------------------------------------------------

///|
fn test_def04_initial_mount_chained_reentrant_rx_list(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)

  // 1. CSR single chain: a -> push("b") -> push("c")
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[String]? = None
    let mut fired_a = false
    let mut fired_b = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("def04-csr-chain")
        ..rx_list(list, fn(item) {
          @core.component(name="D4Csr-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  list.push("c")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let wrap = box.query_selector("#def04-csr-chain").unwrap()
    r.check_eq_str(
      "DEF-04 CSR single chain(a->b->c): DOM matches",
      collect_selector_texts(wrap, "span"),
      "a,b,c",
    )
    list_opt.unwrap().push("d")
    r.check_eq_str(
      "DEF-04 CSR single chain: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,c,d",
    )
    r.check_eq_str(
      "DEF-04 CSR single chain: zero errors",
      errors.join(" | "),
      "",
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "DEF-04 CSR single chain: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("DEF-04 CSR single chain: dual-layer clean", rt)
  }

  // 2. Hydrate single chain: a -> push("b") -> push("c")
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let errors : Array[String] = []
    let mut list_opt : @delta.RxList[String]? = None
    let mut view_opt : @core.ViewNode? = None
    let mut fired_a = false
    let mut fired_b = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      view_opt = Some(
        @core.div()
        ..id("def04-hyd-chain")
        ..rx_list(list, fn(item) {
          @core.component(name="D4Hyd-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  list.push("c")
                }
                None
              })
            }
            @core.span()..id("d4hc-" + item)..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let view = view_opt.unwrap()
    let ssr_res = try! @ssr.render_to_string(rt, view)
    box.set_inner_html(ssr_res.html)
    let ssr_a = box.query_selector("#d4hc-a").unwrap()

    let root = @hydration.hydrate_root(
      rt,
      box,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let wrap = box.query_selector("#def04-hyd-chain").unwrap()
    r.check_eq_int(
      "DEF-04 Hydrate single chain: zero mismatches",
      mismatches.length(),
      0,
    )
    r.check(
      "DEF-04 Hydrate single chain: SSR 'a' preserved",
      ssr_a.same_element(box.query_selector("#d4hc-a").unwrap()),
    )
    r.check_eq_str(
      "DEF-04 Hydrate single chain(a->b->c): DOM matches",
      collect_selector_texts(wrap, "span"),
      "a,b,c",
    )
    list_opt.unwrap().push("d")
    r.check_eq_str(
      "DEF-04 Hydrate single chain: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,c,d",
    )
    r.check_eq_str(
      "DEF-04 Hydrate single chain: zero errors",
      errors.join(" | "),
      "",
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "DEF-04 Hydrate single chain: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("DEF-04 Hydrate single chain: dual-layer clean", rt)
  }

  // 3. CSR multi-patch interleaved: a -> push("b"), push("c"); b -> push("d"), set(2, "C")
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let root = @core.create_root(rt, box)
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let mut list_opt : @delta.RxList[String]? = None
    let mut fired_a = false
    let mut fired_b = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      root.render(
        @core.div()
        ..id("def04-csr-multi")
        ..rx_list(list, fn(item) {
          @core.component(name="D4CsrM-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                  list.push("c")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  list.push("d")
                  list.set(2, "C")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let wrap = box.query_selector("#def04-csr-multi").unwrap()
    r.check_eq_str(
      "DEF-04 CSR multi-patch interleaved: exact FIFO DOM a,b,C,d",
      collect_selector_texts(wrap, "span"),
      "a,b,C,d",
    )
    list_opt.unwrap().push("e")
    r.check_eq_str(
      "DEF-04 CSR multi-patch interleaved: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,C,d,e",
    )
    r.check_eq_str(
      "DEF-04 CSR multi-patch interleaved: zero errors",
      errors.join(" | "),
      "",
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "DEF-04 CSR multi-patch interleaved: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("DEF-04 CSR multi-patch interleaved: dual-layer clean", rt)
  }

  // 4. Hydrate multi-patch interleaved: a -> push("b"), push("c"); b -> push("d"), set(2, "C")
  {
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let errors : Array[String] = []
    let mut list_opt : @delta.RxList[String]? = None
    let mut view_opt : @core.ViewNode? = None
    let mut fired_a = false
    let mut fired_b = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      view_opt = Some(
        @core.div()
        ..id("def04-hyd-multi")
        ..rx_list(list, fn(item) {
          @core.component(name="D4HydM-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                  list.push("c")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  list.push("d")
                  list.set(2, "C")
                }
                None
              })
            }
            @core.span()..id("d4hm-" + item)..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let view = view_opt.unwrap()
    let ssr_res = try! @ssr.render_to_string(rt, view)
    box.set_inner_html(ssr_res.html)
    let ssr_a = box.query_selector("#d4hm-a").unwrap()

    let root = @hydration.hydrate_root(
      rt,
      box,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    ignore(root.on_error(fn(msg) { errors.push(msg) }))
    let wrap = box.query_selector("#def04-hyd-multi").unwrap()
    r.check_eq_int(
      "DEF-04 Hydrate multi-patch interleaved: zero mismatches",
      mismatches.length(),
      0,
    )
    r.check(
      "DEF-04 Hydrate multi-patch interleaved: SSR 'a' preserved",
      ssr_a.same_element(box.query_selector("#d4hm-a").unwrap()),
    )
    r.check_eq_str(
      "DEF-04 Hydrate multi-patch interleaved: exact FIFO DOM a,b,C,d",
      collect_selector_texts(wrap, "span"),
      "a,b,C,d",
    )
    list_opt.unwrap().push("e")
    r.check_eq_str(
      "DEF-04 Hydrate multi-patch interleaved: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "a,b,C,d,e",
    )
    r.check_eq_str(
      "DEF-04 Hydrate multi-patch interleaved: zero errors",
      errors.join(" | "),
      "",
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "DEF-04 Hydrate multi-patch interleaved: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean(
      "DEF-04 Hydrate multi-patch interleaved: dual-layer clean", rt,
    )
  }

  // 5. CSR & Hydrate mixed clear / splice / replace_data multi-level chain
  for is_hyd in [false, true] {
    let tag = if is_hyd { "Hydrate" } else { "CSR" }
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let errors : Array[String] = []
    let mut list_opt : @delta.RxList[String]? = None
    let mut view_opt : @core.ViewNode? = None
    let mut fired_a = false
    let mut fired_b = false
    let mut fired_m1 = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      list_opt = Some(list)
      view_opt = Some(
        @core.div()
        ..id("def04-mix-" + tag)
        ..rx_list(list, fn(item) {
          @core.component(name="D4Mix-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                  list.push("c")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  ignore(list.splice(0, 1))
                  list.clear()
                  list.replace_data(["m1", "m2"])
                }
                None
              })
            } else if item == "m1" {
              c.use_effect(fn() {
                if !fired_m1 {
                  fired_m1 = true
                  list.push("m3")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let view = view_opt.unwrap()
    let root = if is_hyd {
      let ssr_res = try! @ssr.render_to_string(rt, view)
      box.set_inner_html(ssr_res.html)
      @hydration.hydrate_root(rt, box, view)
    } else {
      let r0 = @core.create_root(rt, box)
      ignore(r0.on_error(fn(msg) { errors.push(msg) }))
      r0.render(view)
      r0
    }
    if is_hyd {
      ignore(root.on_error(fn(msg) { errors.push(msg) }))
    }
    let wrap = box.query_selector("#def04-mix-" + tag).unwrap()
    r.check_eq_str(
      "DEF-04 " + tag + " mixed splice+clear+replace_data chain: DOM m1,m2,m3",
      collect_selector_texts(wrap, "span"),
      "m1,m2,m3",
    )
    list_opt.unwrap().push("m4")
    r.check_eq_str(
      "DEF-04 " + tag + " mixed chain: follow-up push aligned",
      collect_selector_texts(wrap, "span"),
      "m1,m2,m3,m4",
    )
    r.check_eq_str(
      "DEF-04 " + tag + " mixed chain: zero errors",
      errors.join(" | "),
      "",
    )
    root.destroy()
    scope.dispose()
    r.check_eq_int(
      "DEF-04 " + tag + " mixed chain: container empty",
      box.as_node().child_count(),
      0,
    )
    box.as_node().remove()
    r.check_clean("DEF-04 " + tag + " mixed chain: dual-layer clean", rt)
  }

  // 6. CSR & Hydrate chained reentrant self-destroy & uncaught abort release all buffered patches/subs
  for is_hyd in [false, true] {
    let tag = if is_hyd { "Hydrate" } else { "CSR" }
    // 6a. Self-destroy during level-2 chain (CSR: root.render, Hydrate: hydrate_into_root)
    {
      let rt = @delta.Runtime::new()
      let scope = rt.create_scope()
      let box = make_diag_box(app)
      let r0 = @core.create_root(rt, box)
      let mut list_opt : @delta.RxList[String]? = None
      let mut view_opt : @core.ViewNode? = None
      let mut fired_a = false
      let mut fired_b = false
      let mut post_kill_renders : Int32 = 0

      scope.with_scope(fn() {
        let list = @delta.rx_list(rt, ["a"])
        list_opt = Some(list)
        view_opt = Some(
          @core.div()
          ..rx_list(list, fn(item) {
            if item == "d" || item == "after" {
              post_kill_renders = post_kill_renders + 1
            }
            @core.component(name="D4Kill-" + item, fn(c) {
              if item == "a" {
                c.use_effect(fn() {
                  if !fired_a {
                    fired_a = true
                    list.push("b")
                    list.push("c")
                  }
                  None
                })
              } else if item == "b" {
                c.use_effect(fn() {
                  if !fired_b {
                    fired_b = true
                    list.push("d")
                    r0.destroy()
                  }
                  None
                })
              }
              @core.span()..text(item).to_view()
            })
          })
          .to_view(),
        )
      })

      let view = view_opt.unwrap()
      if is_hyd {
        let ssr_res = try! @ssr.render_to_string(rt, view)
        box.set_inner_html(ssr_res.html)
        @hydration.hydrate_into_root(r0, view)
      } else {
        r0.render(view)
      }
      list_opt.unwrap().push("after")
      r.check_eq_int(
        "DEF-04 " +
        tag +
        " chained self-destroy: buffered 'd' & 'after' never rendered",
        post_kill_renders,
        0,
      )
      r.check_eq_int(
        "DEF-04 " + tag + " chained self-destroy: container empty",
        box.as_node().child_count(),
        0,
      )
      scope.dispose()
      box.as_node().remove()
      r.check_clean(
        "DEF-04 " + tag + " chained self-destroy: dual-layer clean",
        rt,
      )
    }

    // 6b. Uncaught abort during level-2 chain (no on_error) must leak zero hosts/subs
    let rt = @delta.Runtime::new()
    let scope = rt.create_scope()
    let box = make_diag_box(app)
    let mut view_opt : @core.ViewNode? = None
    let mut fired_a = false
    let mut fired_b = false

    scope.with_scope(fn() {
      let list = @delta.rx_list(rt, ["a"])
      view_opt = Some(
        @core.div()
        ..rx_list(list, fn(item) {
          if item == "boom" {
            abort("def04-level2-boom")
          }
          @core.component(name="D4Abort-" + item, fn(c) {
            if item == "a" {
              c.use_effect(fn() {
                if !fired_a {
                  fired_a = true
                  list.push("b")
                  list.push("c")
                }
                None
              })
            } else if item == "b" {
              c.use_effect(fn() {
                if !fired_b {
                  fired_b = true
                  list.push("boom")
                }
                None
              })
            }
            @core.span()..text(item).to_view()
          })
        })
        .to_view(),
      )
    })

    let view = view_opt.unwrap()
    let mut root_opt : @core.Root? = None
    let err = @dom.run_catching_abort(fn() {
      if is_hyd {
        let ssr_res = try! @ssr.render_to_string(rt, view)
        box.set_inner_html(ssr_res.html)
        root_opt = Some(@hydration.hydrate_root(rt, box, view))
      } else {
        let r0 = @core.create_root(rt, box)
        root_opt = Some(r0)
        r0.render(view)
      }
    })
    r.check(
      "DEF-04 " + tag + " chained level-2 uncaught abort: propagated",
      match err {
        Some(m) => m.contains("def04-level2-boom")
        None => false
      },
    )
    match root_opt {
      Some(r0) => r0.destroy()
      None => ()
    }
    scope.dispose()
    box.as_node().clear_children()
    box.as_node().remove()
    r.check_clean(
      "DEF-04 " + tag + " chained level-2 uncaught abort: dual-layer clean",
      rt,
    )
  }
}
