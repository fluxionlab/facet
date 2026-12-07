///|
/// Verifies non-browser safe module import and construction/destruction in Node
/// without touching `window`, `document`, `ResizeObserver`, or `IntersectionObserver`.
test "node-safe construction and destruction of RxDOMRect and RxDOMSize" {
  @dom_state.reset_dom_state_diagnostics()
  let rt = @delta.Runtime::new()
  let rect = @dom_state.RxDOMRect::new(rt, trigger=Manual)
  let size = @dom_state.RxDOMSize::new(rt)
  assert_false(@dom_state.get_dom_state_diagnostics().is_clean())
  assert_eq(@dom_state.get_dom_state_diagnostics().active_instances, 2)
  assert_eq(rect.peek(), None)
  assert_eq(size.peek(), None)
  // Refresh on detached target is safe no-op
  rect.refresh()
  size.refresh()
  rect.destroy()
  size.destroy()
  // Idempotent destroy
  rect.destroy()
  size.destroy()
  assert_true(rect.is_destroyed())
  assert_true(size.is_destroyed())
  assert_true(@dom_state.get_dom_state_diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
/// Verifies positive and negative leak qualification of `DomStateBase` with
/// both internal owned atom and external non-owned atom under `@delta.OwnerScope`.
test "DomStateBase OwnerScope auto-cleanup and external atom preservation" {
  @dom_state.reset_dom_state_diagnostics()
  let rt = @delta.Runtime::new()
  let ext_atom : @delta.Atom[Int32?] = @delta.atom(rt, None)
  let mut listen_count = 0
  let mut unlisten_count = 0
  let mut refresh_count = 0

  let scope = rt.create_scope()
  let mut owned_ref : @dom_state.DomStateBase[Int32]? = None
  let mut external_ref : @dom_state.DomStateBase[Int32]? = None

  scope.with_scope(fn() {
    let s1 : @dom_state.DomStateBase[Int32] = @dom_state.DomStateBase::new(
      rt,
      fn(_t, a) {
        listen_count = listen_count + 1
        a.set(Some(42))
        Some(fn() { unlisten_count = unlisten_count + 1 })
      },
      fn(_t, a) {
        refresh_count = refresh_count + 1
        a.set(Some(99))
      },
    )
    let s2 : @dom_state.DomStateBase[Int32] = @dom_state.DomStateBase::new(
      rt,
      value=ext_atom,
      fn(_t, a) {
        listen_count = listen_count + 1
        a.set(Some(7))
        Some(fn() { unlisten_count = unlisten_count + 1 })
      },
      fn(_t, _a) { refresh_count = refresh_count + 1 },
    )
    s1.set_target(Window)
    // Idempotent same-target set does not re-listen or double-unlisten
    s1.set_target(Window)
    s2.set_target(Window)
    owned_ref = Some(s1)
    external_ref = Some(s2)
  })

  // Negative qualification probe: while mounted, diagnostics MUST report non-clean
  let live_diag = @dom_state.get_dom_state_diagnostics()
  assert_false(live_diag.is_clean())
  assert_eq(live_diag.active_instances, 2)
  assert_eq(listen_count, 2)
  assert_eq(unlisten_count, 0)
  assert_eq(owned_ref.unwrap().peek(), Some(42))
  assert_eq(ext_atom.peek(), Some(7))

  owned_ref.unwrap().refresh()
  assert_eq(refresh_count, 1)
  assert_eq(owned_ref.unwrap().peek(), Some(99))

  // Disposing OwnerScope automatically destroys both states
  scope.dispose()
  assert_eq(unlisten_count, 2)
  assert_true(owned_ref.unwrap().is_destroyed())
  assert_true(external_ref.unwrap().is_destroyed())
  assert_eq(owned_ref.unwrap().peek(), None)
  // Internal atom was disposed; external atom was reset to None but remains alive!
  assert_false(owned_ref.unwrap().value().is_alive())
  assert_true(ext_atom.is_alive())
  assert_eq(ext_atom.peek(), None)

  // Post-destroy calls are safe no-ops
  owned_ref.unwrap().set_target(Window)
  owned_ref.unwrap().refresh()
  assert_eq(listen_count, 2)
  assert_eq(refresh_count, 1)

  // Positive qualification probe: clean after disposing external test atom
  assert_true(@dom_state.get_dom_state_diagnostics().is_clean())
  ext_atom.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
/// Verifies `rt.without_owner` isolation when `rx_ref()` is lazily created
/// inside an ephemeral child scope (simulating `FunctionHost::eval_scope`).
test "DomStateBase lazy rx_ref survives ephemeral scope disposal" {
  @dom_state.reset_dom_state_diagnostics()
  let rt = @delta.Runtime::new()
  let comp_scope = rt.create_scope()
  let mut base_opt : @dom_state.DomStateBase[Int32]? = None

  comp_scope.with_scope(fn() {
    let b : @dom_state.DomStateBase[Int32] = @dom_state.DomStateBase::new(
      rt,
      fn(_t, a) {
        a.set(Some(1))
        None
      },
      fn(_t, _a) { () },
    )
    base_opt = Some(b)
  })
  let base = base_opt.unwrap()

  // Simulate FunctionHost branch calling `bind_el()` / `rx_ref()` inside eval_scope
  let eval_scope = rt.create_detached_scope()
  let rx = rt.with_scope(eval_scope, fn() { base.rx_ref() })
  assert_true(rx.atom.is_alive())

  // Disposing eval_scope MUST NOT dispose rx_ref or its on_change effect
  eval_scope.dispose()
  assert_true(rx.atom.is_alive())
  assert_true(rt.has_subscribers(rx.atom.id().unwrap()))
  assert_eq(base.is_destroyed(), false)

  // Disposing comp_scope cleans up everything cleanly
  comp_scope.dispose()
  assert_true(base.is_destroyed())
  assert_false(rx.atom.is_alive())
  assert_true(@dom_state.get_dom_state_diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
/// Verifies `RectObject` and `SizeObject` value equality for deduplication.
test "RectObject and SizeObject Eq semantics" {
  let r1 : @dom_state.RectObject = {
    top: 10.0,
    left: 20.0,
    right: 120.0,
    bottom: 70.0,
    width: 100.0,
    height: 50.0,
    x: 20.0,
    y: 10.0,
  }
  let r2 : @dom_state.RectObject = {
    top: 10.0,
    left: 20.0,
    right: 120.0,
    bottom: 70.0,
    width: 100.0,
    height: 50.0,
    x: 20.0,
    y: 10.0,
  }
  let r3 : @dom_state.RectObject = { ..r1, top: 11.0, }
  assert_eq(r1, r2)
  assert_not_eq(r1, r3)

  let s1 : @dom_state.SizeObject = {
    width: 100.0,
    height: 50.0,
    border_box_width: 120.0,
    border_box_height: 70.0,
    content_box_width: 100.0,
    content_box_height: 50.0,
  }
  let s2 : @dom_state.SizeObject = {
    width: 100.0,
    height: 50.0,
    border_box_width: 120.0,
    border_box_height: 70.0,
    content_box_width: 100.0,
    content_box_height: 50.0,
  }
  let s3 : @dom_state.SizeObject = { ..s1, border_box_width: 124.0, }
  assert_eq(s1, s2)
  assert_not_eq(s1, s3)
}

///|
/// Verifies non-browser safe construction, OwnerScope auto-cleanup, external atom
/// preservation, and idempotent destruction for ALL 6 reactive DOM state classes
/// in Node without touching `window`, `document`, `ResizeObserver`, or `IntersectionObserver`.
test "node-safe lifecycle of all 6 reactive DOM state classes" {
  @dom_state.reset_dom_state_diagnostics()
  let rt = @delta.Runtime::new()
  let ext_scroll : @delta.Atom[@dom_state.ScrollPosition?] = @delta.atom(
    rt,
    None,
  )
  let ext_focus : @delta.Atom[Bool?] = @delta.atom(rt, None)
  let ext_hover : @delta.Atom[Bool?] = @delta.atom(rt, None)
  let ext_inter : @delta.Atom[@dom_state.IntersectionState?] = @delta.atom(
    rt,
    None,
  )
  let sig = @delta.atom(rt, false)

  let scope = rt.create_scope()
  let mut rect_ref : @dom_state.RxDOMRect? = None
  let mut size_ref : @dom_state.RxDOMSize? = None
  let mut scroll_ref : @dom_state.RxDOMScroll? = None
  let mut focus_ref : @dom_state.RxDOMFocus? = None
  let mut hover_ref : @dom_state.RxDOMHover? = None
  let mut inter_ref : @dom_state.RxDOMIntersection? = None
  let mut inter_ext_ref : @dom_state.RxDOMIntersection? = None

  scope.with_scope(fn() {
    let r = @dom_state.RxDOMRect::new(rt, trigger=Manual)
    let sz = @dom_state.RxDOMSize::new(rt)
    let sc = @dom_state.RxDOMScroll::new(rt, value=ext_scroll)
    let fc = @dom_state.RxDOMFocus::new(rt, value=ext_focus)
    let hv = @dom_state.RxDOMHover::new(rt, value=ext_hover)
    let opts = @dom_state.IntersectionOptions::new(root_margin="10px 20px", thresholds=[
      0.0, 0.5, 1.0,
    ])
    let inter = @dom_state.RxDOMIntersection::new(
      rt,
      options=opts,
      trigger=Signal(sig),
    )
    let inter_ext = @dom_state.RxDOMIntersection::new(rt, value=ext_inter)

    // Refresh & detach on detached targets are safe no-ops in Node
    sc.refresh()
    fc.refresh()
    hv.refresh()
    inter.refresh()
    sc.detach()
    fc.detach()
    hv.detach()
    inter.detach()

    rect_ref = Some(r)
    size_ref = Some(sz)
    scroll_ref = Some(sc)
    focus_ref = Some(fc)
    hover_ref = Some(hv)
    inter_ref = Some(inter)
    inter_ext_ref = Some(inter_ext)
  })

  assert_eq(rect_ref.unwrap().peek(), None)
  assert_eq(size_ref.unwrap().peek(), None)
  assert_eq(scroll_ref.unwrap().peek(), None)
  assert_eq(focus_ref.unwrap().peek(), None)
  assert_eq(hover_ref.unwrap().peek(), None)
  assert_eq(inter_ref.unwrap().peek(), None)
  assert_eq(inter_ref.unwrap().options().root_margin, "10px 20px")
  assert_eq(inter_ref.unwrap().options().thresholds, [0.0, 0.5, 1.0])
  assert_eq(inter_ext_ref.unwrap().options().root_margin, "0px")
  assert_eq(inter_ext_ref.unwrap().options().thresholds, [0.0])

  assert_false(@dom_state.get_dom_state_diagnostics().is_clean())
  assert_eq(@dom_state.get_dom_state_diagnostics().active_instances, 7)

  scope.dispose()
  assert_true(scroll_ref.unwrap().is_destroyed())
  assert_true(focus_ref.unwrap().is_destroyed())
  assert_true(hover_ref.unwrap().is_destroyed())
  assert_true(inter_ref.unwrap().is_destroyed())
  assert_true(inter_ext_ref.unwrap().is_destroyed())

  // Idempotent destroy after scope disposal
  scroll_ref.unwrap().destroy()
  focus_ref.unwrap().destroy()
  hover_ref.unwrap().destroy()
  inter_ref.unwrap().destroy()
  inter_ext_ref.unwrap().destroy()

  // Internal owned atom disposed; external atoms preserved at None
  assert_false(inter_ref.unwrap().value().is_alive())
  assert_true(ext_scroll.is_alive())
  assert_true(ext_focus.is_alive())
  assert_true(ext_hover.is_alive())
  assert_true(ext_inter.is_alive())
  assert_eq(ext_scroll.peek(), None)
  assert_eq(ext_focus.peek(), None)
  assert_eq(ext_hover.peek(), None)
  assert_eq(ext_inter.peek(), None)

  assert_true(@dom_state.get_dom_state_diagnostics().is_clean())
  ext_scroll.dispose()
  ext_focus.dispose()
  ext_hover.dispose()
  ext_inter.dispose()
  sig.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
/// Verifies `ScrollPosition` and `IntersectionState` value equality for deduplication.
test "ScrollPosition and IntersectionState Eq semantics" {
  let sp1 : @dom_state.ScrollPosition = {
    scroll_top: 25.0,
    scroll_left: 10.0,
    scroll_width: 400.0,
    scroll_height: 800.0,
  }
  let sp2 : @dom_state.ScrollPosition = {
    scroll_top: 25.0,
    scroll_left: 10.0,
    scroll_width: 400.0,
    scroll_height: 800.0,
  }
  let sp3 : @dom_state.ScrollPosition = { ..sp1, scroll_top: 26.0, }
  assert_eq(sp1, sp2)
  assert_not_eq(sp1, sp3)

  let bcr : @dom_state.RectObject = {
    top: 0.0,
    left: 0.0,
    right: 100.0,
    bottom: 50.0,
    width: 100.0,
    height: 50.0,
    x: 0.0,
    y: 0.0,
  }
  let rb : @dom_state.RectObject = {
    top: 0.0,
    left: 0.0,
    right: 200.0,
    bottom: 100.0,
    width: 200.0,
    height: 100.0,
    x: 0.0,
    y: 0.0,
  }
  let is1 : @dom_state.IntersectionState = {
    is_intersecting: true,
    intersection_ratio: 1.0,
    bounding_client_rect: bcr,
    intersection_rect: bcr,
    root_bounds: Some(rb),
  }
  let is2 : @dom_state.IntersectionState = {
    is_intersecting: true,
    intersection_ratio: 1.0,
    bounding_client_rect: bcr,
    intersection_rect: bcr,
    root_bounds: Some(rb),
  }
  let is3 : @dom_state.IntersectionState = { ..is1, intersection_ratio: 0.5, }
  let is4 : @dom_state.IntersectionState = { ..is1, root_bounds: None, }
  assert_eq(is1, is2)
  assert_not_eq(is1, is3)
  assert_not_eq(is1, is4)
}
