///|
test "scan_ssr_style_classes extracts valid axs-* selectors and skips strings, comments, escapes, and url()" {
  let css =
    #|.axs-1uw2kmyhrffF0{color:red;content:".axs-fake1F0 \" .axs-fake2F0"}
    #|/* .axs-fake3F0 " still comment .axs-fake4F0 */
    #|.axs-abc123F_1:hover{content:'.axs-fake5F0 \' .axs-fake6F0';background:url(https://x.test/foo.axs-fake7F0.png)}
    #|div.axs-dupF0 > span.axs-otherF2{background:url(".axs-fake8F0");font-family:axs-mono}
    #|@media (min-width: 600px){.axs-dupF0{display:flex}\.axs-fake9F0{color:blue}}
    #|#axs-notclassF0{margin:0} .axs- { padding: 0 }
  let found = @style_dom.scan_ssr_style_classes(css)
  assert_eq(found, [
    "axs-1uw2kmyhrffF0", "axs-abc123F_1", "axs-dupF0", "axs-otherF2",
  ])
  // Verify real @style.css outputs round-trip through scanner cleanly
  let real_entry = @style.css([
    @style.prop("color", "crimson"),
    @style.prop("content", "\".axs-in-contentF0\""),
    @style.nest("&:hover", [@style.prop("color", "navy")]),
    @style.media("(min-width: 720px)", [@style.prop_int("padding", 16)]),
  ])
  assert_eq(@style_dom.scan_ssr_style_classes(real_entry.css_text), [
    real_entry.class_name,
  ])
}

///|
test "StyleManager ref counting, ordering, diagnostics negative/positive, and idempotent release" {
  let mgr = @style_dom.StyleManager::new()
  assert_true(mgr.diagnostics().is_clean())
  // Empty entry is a harmless no-op
  let noop = mgr.acquire(@core.StyleSheetEntry::new("", ""))
  assert_true(noop.is_released())
  assert_true(mgr.diagnostics().is_clean())

  let s_tier2 = @style.css([@style.prop("color", "green")], order_tier=2)
  let s_tier0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s_tier1 = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s_nested = @style.css(
    [@style.nest("&:hover", [@style.prop("color", "gold")])],
    order_tier=0,
  )

  let h2 = mgr.acquire(s_tier2)
  let h0_a = mgr.acquire(s_tier0)
  let h0_b = mgr.acquire(s_tier0)
  let h1 = mgr.acquire(s_tier1)
  let h_nest = mgr.acquire(s_nested)

  assert_eq(h0_a.class_name(), s_tier0.class_name)
  assert_false(h0_a.is_released())
  assert_eq(mgr.ref_count(s_tier0.class_name), 2)
  assert_true(mgr.has_class(s_tier0.class_name))

  // Negative diagnostics check: non-clean while handles remain active
  let diag_active = mgr.diagnostics()
  assert_false(diag_active.is_clean())
  assert_eq(diag_active.active_entries, 4)
  assert_eq(diag_active.total_refs, 5)

  // Deterministic StyleSheetOrder: tier0(sub=0) < tier0(sub=1) < tier1 < tier2
  assert_eq(mgr.ordered_classes(), [
    s_tier0.class_name,
    s_nested.class_name,
    s_tier1.class_name,
    s_tier2.class_name,
  ])

  // Idempotent release: releasing h0_a multiple times only decrements once
  h0_a.release()
  assert_true(h0_a.is_released())
  assert_eq(mgr.ref_count(s_tier0.class_name), 1)
  h0_a.release()
  h0_a.release()
  assert_eq(mgr.ref_count(s_tier0.class_name), 1)

  // Release remaining handles -> diagnostics return strictly clean
  h0_b.release()
  assert_eq(mgr.ref_count(s_tier0.class_name), 0)
  assert_false(mgr.has_class(s_tier0.class_name))
  h1.release()
  h2.release()
  h_nest.release()
  assert_true(mgr.diagnostics().is_clean())

  // Generation guard: clear() invalidates prior handles so stale releases cannot corrupt new acquires
  let stale = mgr.acquire(s_tier0)
  mgr.clear()
  assert_true(mgr.diagnostics().is_clean())
  let fresh = mgr.acquire(s_tier0)
  stale.release()
  assert_eq(mgr.ref_count(s_tier0.class_name), 1)
  fresh.release()
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "SSR double guard and @ssr.render_to_string integration (main tree + Portal + pre-built views)" {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()

  let s_base = @style.css([@style.prop("color", "red")], order_tier=0)
  let s_accent = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s_atom_val = @style.css([@style.prop_int("margin", 8)], order_tier=0)
  let s_comp_val = @style.css([@style.prop("display", "grid")], order_tier=0)
  let s_portal = @style.css([@style.prop_int("zIndex", 999)], order_tier=2)
  let s_use = @style.css([@style.prop("opacity", "0.5")], order_tier=0)

  let style_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.Atom::new(
    rt,
    Some(s_atom_val),
  )
  let flag = @delta.Atom::new(rt, true)
  let style_comp : @delta.Computed[@core.StyleSheetEntry?] = @delta.Computed::new(
    rt,
    fn() { if flag.get() { Some(s_comp_val) } else { None } },
  )

  // Pre-build a static & reactive view OUTSIDE SSR mode and OUTSIDE any OwnerScope
  let prebuilt = @core.div()
    ..apply_fn(@style_dom.apply_style(rt, s_base, manager=mgr))
    ..apply_fn(@style_dom.apply_rx_style_atom(rt, style_atom, manager=mgr))
    ..apply_fn(@style_dom.apply_rx_style_computed(rt, style_comp, manager=mgr))
    ..child(
      @core.component(fn(_ctx) {
        let _h = @style_dom.use_style(rt, s_use, manager=mgr)
        @core.span()
        ..apply_fn(@style_dom.apply_styles(rt, [s_base, s_accent], manager=mgr))
        ..text("comp")
        .to_view()
      }),
    )
    ..child(
      @core.portal_to_id(
        "modal-slot",
        @core.div()
        ..apply_fn(
          @style_dom.apply_rx_style(rt, fn() { Some(s_portal) }, manager=mgr),
        )
        ..text("modal")
        .to_view(),
      ),
    )
    .to_view()

  // Build time outside scope touched ZERO StyleManager state
  assert_true(mgr.diagnostics().is_clean())

  // Render via @ssr.render_to_string: SSR double guard must keep StyleManager 100% clean
  let res = @ssr.render_to_string(rt, prebuilt)
  assert_true(mgr.diagnostics().is_clean())

  // HTML includes emitted class names
  assert_true(res.html.contains(s_base.class_name))
  assert_true(res.html.contains(s_accent.class_name))
  assert_true(res.html.contains(s_atom_val.class_name))
  assert_true(res.html.contains(s_comp_val.class_name))

  // Main styles bucket contains all main-tree styles deduplicated & ordered (tier 0 before tier 1)
  assert_true(res.styles.contains(s_base.css_text))
  assert_true(res.styles.contains(s_accent.css_text))
  assert_true(res.styles.contains(s_atom_val.css_text))
  assert_true(res.styles.contains(s_comp_val.css_text))
  assert_true(res.styles.contains(s_use.css_text))
  assert_false(res.styles.contains(s_portal.css_text))
  let base_pos = res.styles.find(s_base.css_text).unwrap()
  let accent_pos = res.styles.find(s_accent.css_text).unwrap()
  assert_true(base_pos < accent_pos)

  // Portal bucket contains portal style only
  match res.portals.get("modal-slot") {
    Some(p) => {
      assert_true(p.html.contains(s_portal.class_name))
      assert_true(p.styles.contains(s_portal.css_text))
      assert_false(p.styles.contains(s_base.css_text))
    }
    None => fail("expected modal-slot portal payload")
  }

  style_comp.dispose()
  style_atom.dispose()
  flag.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "OwnerScope bindings: use_style / use_style_in / apply_style / apply_rx_style and unscoped rejection" {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let s_a = @style.css([@style.prop("color", "red")])
  let s_b = @style.css([@style.prop("color", "blue")])

  // 1. Explicit scope use_style_in + apply_style_in
  let scope1 = rt.create_detached_scope()
  let h1 = @style_dom.use_style_in(scope1, s_a, manager=mgr)
  assert_false(h1.is_released())
  let b1 = @core.div()
  @style_dom.apply_style_in(scope1, s_b, manager=mgr)(b1)
  assert_eq(mgr.ref_count(s_a.class_name), 1)
  assert_eq(mgr.ref_count(s_b.class_name), 1)
  scope1.dispose()
  assert_true(h1.is_released())
  assert_true(mgr.diagnostics().is_clean())

  // 2. Disposed explicit scope records unscoped_mount_rejections and leaks zero entries
  let dead_h = @style_dom.use_style_in(scope1, s_a, manager=mgr)
  assert_true(dead_h.is_released())
  let diag_dead = mgr.diagnostics()
  assert_false(diag_dead.is_clean())
  assert_eq(diag_dead.active_entries, 0)
  assert_eq(diag_dead.total_refs, 0)
  assert_eq(diag_dead.unscoped_mount_rejections, 1)
  mgr.clear()
  assert_true(mgr.diagnostics().is_clean())

  // 3. Unscoped use_style returns caller-managed handle
  let manual = @style_dom.use_style(rt, s_a, manager=mgr)
  assert_eq(mgr.ref_count(s_a.class_name), 1)
  assert_false(mgr.diagnostics().is_clean())
  manual.release()
  assert_true(mgr.diagnostics().is_clean())

  // 4. Current-scope apply_style registers cleanup in active OwnerScope
  let scope2 = rt.create_detached_scope()
  scope2.with_scope(() => {
    let b = @core.div()
    @style_dom.apply_style(rt, s_a, manager=mgr)(b)
    assert_eq(mgr.ref_count(s_a.class_name), 1)
    assert_eq(b.blueprint().style_sheets.length(), 1)
  })
  scope2.dispose()
  assert_true(mgr.diagnostics().is_clean())

  // 5. Pre-built apply_rx_style: mount under root_scope, subsequent updates under
  // without_owner (N-04), dispose, then remount under a second root_scope; and
  // verify unscoped mount under without_owner records rejection without leaking.
  let choice = @delta.Atom::new(rt, Some(s_a))
  let prebuilt_builder = @core.div()
  @style_dom.apply_rx_style_atom(rt, choice, manager=mgr)(prebuilt_builder)
  assert_true(mgr.diagnostics().is_clean())
  let rx_fn = match prebuilt_builder.blueprint().style_sheets[0] {
    @core.StyleSheetBinding::RxFn(f) => f
    _ => fail("expected RxFn binding")
  }

  // First mount inside root_scope_a
  let root_scope_a = rt.create_detached_scope()
  root_scope_a.with_scope(() => assert_eq(rx_fn(), Some(s_a)))
  assert_eq(mgr.ref_count(s_a.class_name), 1)
  assert_eq(mgr.diagnostics().unscoped_mount_rejections, 0)

  // Subsequent reactive update runs inside rt.without_owner (per attach_probed_autorun_plain)
  choice.set(Some(s_b))
  rt.without_owner(() => assert_eq(rx_fn(), Some(s_b)))
  assert_eq(mgr.ref_count(s_a.class_name), 0)
  assert_eq(mgr.ref_count(s_b.class_name), 1)
  assert_eq(mgr.diagnostics().unscoped_mount_rejections, 0)

  // Switching to None releases s_b
  choice.set(None)
  rt.without_owner(() => assert_eq(rx_fn(), None))
  assert_eq(mgr.ref_count(s_b.class_name), 0)
  assert_true(mgr.diagnostics().is_clean())

  // Re-acquiring and disposing root_scope_a cleans up and resets cleanup_registered
  choice.set(Some(s_a))
  rt.without_owner(() => assert_eq(rx_fn(), Some(s_a)))
  assert_eq(mgr.ref_count(s_a.class_name), 1)
  root_scope_a.dispose()
  assert_true(mgr.diagnostics().is_clean())

  // Remounting the SAME pre-built blueprint under root_scope_b works cleanly
  let root_scope_b = rt.create_detached_scope()
  root_scope_b.with_scope(() => assert_eq(rx_fn(), Some(s_a)))
  assert_eq(mgr.ref_count(s_a.class_name), 1)
  root_scope_b.dispose()
  assert_true(mgr.diagnostics().is_clean())

  // Mounting the pre-built blueprint under rt.without_owner records rejection & leaks 0 handles
  rt.without_owner(() => assert_eq(rx_fn(), Some(s_a)))
  let diag_rej = mgr.diagnostics()
  assert_false(diag_rej.is_clean())
  assert_eq(diag_rej.active_entries, 0)
  assert_eq(diag_rej.total_refs, 0)
  assert_eq(diag_rej.unscoped_mount_rejections, 1)

  mgr.clear()
  choice.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(mgr.diagnostics().is_clean())
}
