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
