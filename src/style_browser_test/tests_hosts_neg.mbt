///|
fn run_test_all_six_hosts_and_api_variants(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, portal_root) = fresh_host_pair()

  let s_comp = @style.css(
    [@style.prop("color", "rgb(11, 22, 33)")],
    order_tier=0,
  )
  let s_use = @style.css([@style.prop_int("paddingLeft", 13)], order_tier=0)
  let s_fn_a = @style.css(
    [@style.prop("color", "rgb(100, 10, 10)")],
    order_tier=0,
  )
  let s_fn_b = @style.css(
    [@style.prop("color", "rgb(10, 100, 10)")],
    order_tier=0,
  )
  let s_reusable = @style.css(
    [@style.prop("backgroundColor", "rgb(200, 210, 220)")],
    order_tier=0,
  )
  let s_portal_csr = @style.css(
    [@style.prop("color", "rgb(123, 45, 67)")],
    order_tier=0,
  )
  let s_rx_1 = @style.css([@style.prop_int("marginTop", 7)], order_tier=1)
  let s_rx_2 = @style.css([@style.prop_int("marginTop", 21)], order_tier=1)
  let s_in_1 = @style.css([@style.prop_int("paddingRight", 17)], order_tier=0)
  let s_in_2 = @style.css([@style.prop_int("marginBottom", 11)], order_tier=1)

  // 11a: ComponentHost + FunctionHost (dynamic/show) + ReusableHost + CSR Portal + explicit *_in
  let branch = @delta.atom(rt, 0)
  let move_slot = @delta.atom(rt, 0)
  let show_portal = @delta.atom(rt, true)
  let rx_flag = @delta.atom(rt, false)
  let rx_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    Some(s_rx_1),
  )
  let rx_comp : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(rt, fn() {
    if rx_flag.get() {
      Some(s_rx_2)
    } else {
      None
    }
  })

  let root = @core.create_root(rt, app)
  root.render(
    @core.component(fn(ctx) {
      let scope = ctx.scope()
      let _use_h = @style_dom.use_style(rt, s_use, manager=mgr)
      let _use_in_h = @style_dom.use_style_in(scope, s_in_1, manager=mgr)

      // ReusableHost containing a styled ComponentHost moved across two branches
      let reusable_handle = ctx.reusable(
        @core.component(fn(_rctx) {
          @core.div()
          ..id("reusable-inner")
          ..apply_fn(@style_dom.apply_style(rt, s_reusable, manager=mgr))
          ..text("reusable")
          .to_view()
        }),
      )

      @core.div()
      ..id("hosts-root")
      ..class(s_use.class_name)
      ..class(s_in_1.class_name)
      ..apply_fn(@style_dom.apply_style(rt, s_comp, manager=mgr))
      ..apply_fn(@style_dom.apply_style_in(scope, s_in_2, manager=mgr))
      ..apply_fn(
        @style_dom.apply_rx_style(
          rt,
          fn() { if rx_flag.get() { Some(s_rx_2) } else { Some(s_rx_1) } },
          manager=mgr,
        ),
      )
      ..children([
        @core.div()
        ..id("explicit-in-box")
        ..apply_fn(
          @style_dom.apply_styles_in(scope, [s_comp, s_in_2], manager=mgr),
        )
        ..apply_fn(
          @style_dom.apply_rx_style_atom_in(rt, scope, rx_atom, manager=mgr),
        )
        ..apply_fn(
          @style_dom.apply_rx_style_computed_in(rt, scope, rx_comp, manager=mgr),
        )
        ..apply_fn(
          @style_dom.apply_rx_style_in(
            rt,
            scope,
            fn() { if rx_flag.get() { Some(s_rx_2) } else { None } },
            manager=mgr,
          ),
        )
        ..text("explicit-in")
        .to_view(),
        // FunctionHost (dynamic) switching between Branch A, Branch B, and Empty
        @core.dynamic(fn() {
          let b = branch.get()
          if b == 0 {
            @core.div()
            ..id("fn-branch-a")
            ..apply_fn(@style_dom.apply_style(rt, s_fn_a, manager=mgr))
            ..text("A")
            .to_view()
          } else if b == 1 {
            @core.div()
            ..id("fn-branch-b")
            ..apply_fn(@style_dom.apply_style(rt, s_fn_b, manager=mgr))
            ..text("B")
            .to_view()
          } else {
            @core.empty()
          }
        }),
        // ReusableHost moving between two wrapper containers
        @core.dynamic(fn() {
          if move_slot.get() == 0 {
            @core.div()
            ..id("slot-0")
            ..child(@core.reusable(reusable_handle))
            .to_view()
          } else {
            @core.div()
            ..id("slot-1")
            ..child(@core.reusable(reusable_handle))
            .to_view()
          }
        }),
        // CSR Portal toggled via show()
        @core.show(fn() { show_portal.get() }, fn() {
          @core.portal_to_element(
            portal_root,
            @core.component(fn(_pctx) {
              @core.div()
              ..id("csr-portal-box")
              ..apply_fn(@style_dom.apply_style(rt, s_portal_csr, manager=mgr))
              ..text("csr-portal")
              .to_view()
            }),
          )
        }),
      ])
      .to_view()
    }),
  )

  let hosts_root = app.query_selector("#hosts-root").unwrap()
  let explicit_in = app.query_selector("#explicit-in-box").unwrap()
  r.check_eq_str(
    "hosts: ComponentHost use_style padding-left",
    js_computed_style(hosts_root, "padding-left"),
    "13px",
  )
  r.check_eq_str(
    "hosts: ComponentHost use_style_in padding-right",
    js_computed_style(hosts_root, "padding-right"),
    "17px",
  )
  r.check_eq_str(
    "hosts: ComponentHost apply_rx_style initial margin-top",
    js_computed_style(hosts_root, "margin-top"),
    "7px",
  )
  r.check_eq_str(
    "hosts: explicit *_in initial margin-bottom",
    js_computed_style(explicit_in, "margin-bottom"),
    "11px",
  )

  // Reactive switch on apply_rx_style + apply_rx_style_computed_in + apply_rx_style_in
  rx_flag.set(true)
  rx_atom.set(Some(s_rx_2))
  r.check_eq_str(
    "hosts: apply_rx_style switched margin-top -> 21px",
    js_computed_style(hosts_root, "margin-top"),
    "21px",
  )
  r.check_eq_str(
    "hosts: explicit *_in switched margin-top -> 21px",
    js_computed_style(explicit_in, "margin-top"),
    "21px",
  )
  r.check_eq_int(
    "hosts: old s_rx_1 released to 0",
    mgr.ref_count(s_rx_1.class_name),
    0,
  )

  // FunctionHost branch switching A -> B -> Empty
  let fn_a = app.query_selector("#fn-branch-a").unwrap()
  r.check_eq_str(
    "hosts: FunctionHost branch A color",
    js_computed_style(fn_a, "color"),
    "rgb(100, 10, 10)",
  )
  r.check_eq_int(
    "hosts: s_fn_a ref_count == 1",
    mgr.ref_count(s_fn_a.class_name),
    1,
  )
  branch.set(1)
  let fn_b = app.query_selector("#fn-branch-b").unwrap()
  r.check_eq_str(
    "hosts: FunctionHost branch B color",
    js_computed_style(fn_b, "color"),
    "rgb(10, 100, 10)",
  )
  r.check_eq_int(
    "hosts: s_fn_a released on branch switch",
    mgr.ref_count(s_fn_a.class_name),
    0,
  )
  r.check_eq_int(
    "hosts: s_fn_b ref_count == 1",
    mgr.ref_count(s_fn_b.class_name),
    1,
  )
  branch.set(2)
  r.check_eq_int(
    "hosts: s_fn_b released on empty branch",
    mgr.ref_count(s_fn_b.class_name),
    0,
  )

  // ReusableHost move across slots without destroying DOM element or leaking style
  let pre_reuse = app.query_selector("#reusable-inner").unwrap()
  r.check_eq_str(
    "hosts: ReusableHost slot-0 background",
    js_computed_style(pre_reuse, "background-color"),
    "rgb(200, 210, 220)",
  )
  r.check_eq_int(
    "hosts: s_reusable ref_count == 1",
    mgr.ref_count(s_reusable.class_name),
    1,
  )
  move_slot.set(1)
  let post_reuse = app.query_selector("#reusable-inner").unwrap()
  r.check(
    "hosts: ReusableHost preserved same DOM element across move",
    pre_reuse.same_element(post_reuse),
  )
  r.check(
    "hosts: ReusableHost moved into #slot-1",
    app.query_selector("#slot-1 #reusable-inner") is Some(_),
  )
  r.check_eq_int(
    "hosts: s_reusable ref_count still 1 after move",
    mgr.ref_count(s_reusable.class_name),
    1,
  )
  r.check_eq_str(
    "hosts: ReusableHost slot-1 background intact",
    js_computed_style(post_reuse, "background-color"),
    "rgb(200, 210, 220)",
  )

  // CSR Portal mount & unmount cleanup
  let csr_p = portal_root.query_selector("#csr-portal-box").unwrap()
  r.check_eq_str(
    "hosts: CSR Portal color",
    js_computed_style(csr_p, "color"),
    "rgb(123, 45, 67)",
  )
  r.check_eq_int(
    "hosts: s_portal_csr ref_count == 1",
    mgr.ref_count(s_portal_csr.class_name),
    1,
  )
  show_portal.set(false)
  r.check_eq_int(
    "hosts: CSR Portal unmounted -> s_portal_csr ref_count == 0",
    mgr.ref_count(s_portal_csr.class_name),
    0,
  )

  root.destroy()
  rx_comp.dispose()
  rx_atom.dispose()
  rx_flag.dispose()
  show_portal.dispose()
  move_slot.dispose()
  branch.dispose()
  r.check_all_clean("hosts-11a: full zero-residual cleanup", rt, mgr)

  // 11b: Top-level pre-built ViewNode reused across render_to_string -> hydrate_root_with_styles
  // -> reactive update -> destroy -> create_root remount -> destroy
  let (app2, _) = fresh_host_pair()
  let pre_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    Some(s_rx_1),
  )
  let pre_flag = @delta.atom(rt, false)
  let pre_comp : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(rt, fn() {
    if pre_flag.get() {
      Some(s_fn_b)
    } else {
      Some(s_fn_a)
    }
  })

  // Built OUTSIDE any OwnerScope and OUTSIDE SSR mode
  let prebuilt = @core.div()
    ..id("prebuilt-reuse-el")
    ..apply_fn(@style_dom.apply_style(rt, s_comp, manager=mgr))
    ..apply_fn(@style_dom.apply_rx_style_atom(rt, pre_atom, manager=mgr))
    ..apply_fn(@style_dom.apply_rx_style_computed(rt, pre_comp, manager=mgr))
    ..text("prebuilt")
    .to_view()

  r.check(
    "hosts-11b: pre-build touched zero StyleManager state",
    mgr.diagnostics().is_clean(),
  )
  let res_pre = ssr_render_or_fail(r, "hosts-11b-ssr", rt, prebuilt)
  r.check(
    "hosts-11b: SSR of prebuilt kept StyleManager clean",
    mgr.diagnostics().is_clean(),
  )
  r.check(
    "hosts-11b: SSR styles contain s_comp",
    res_pre.styles.contains(s_comp.css_text),
  )
  r.check(
    "hosts-11b: SSR styles contain s_rx_1",
    res_pre.styles.contains(s_rx_1.css_text),
  )

  let _ = js_inject_ssr_style_in_head(res_pre.styles)
  app2.set_inner_html(res_pre.html)
  let pre_dom = app2.query_selector("#prebuilt-reuse-el").unwrap()

  let root_pre = @style_dom.hydrate_root_with_styles(
    rt,
    app2,
    prebuilt,
    manager=mgr,
  )
  let post_dom = app2.query_selector("#prebuilt-reuse-el").unwrap()
  r.check(
    "hosts-11b: prebuilt hydrate preserved DOM identity",
    pre_dom.same_element(post_dom),
  )
  r.check_eq_int(
    "hosts-11b: zero duplicate dynamic styles",
    js_count_dynamic_styles(),
    0,
  )
  r.check_eq_int(
    "hosts-11b: zero unscoped rejections",
    mgr.diagnostics().unscoped_mount_rejections,
    0,
  )
  r.check_eq_str(
    "hosts-11b: hydrated margin-top",
    js_computed_style(post_dom, "margin-top"),
    "7px",
  )

  // Reactive update on hydrated prebuilt (runs under attach_probed_autorun_plain / without_owner)
  pre_atom.set(Some(s_rx_2))
  pre_flag.set(true)
  r.check_eq_str(
    "hosts-11b: updated margin-top -> 21px",
    js_computed_style(post_dom, "margin-top"),
    "21px",
  )
  r.check_eq_int(
    "hosts-11b: reactive update produced 0 unscoped rejections",
    mgr.diagnostics().unscoped_mount_rejections,
    0,
  )

  root_pre.destroy()
  // Intermediate check before remount: DOM styles, StyleManager, facet hosts/bindings,
  // and delta effects are all 0 (only pre_atom/pre_flag/pre_comp remain for remount).
  let mid_facet = @core.get_retained_diagnostics(rt)
  r.check_eq_int("hosts-11b: mid dyn_dom == 0", js_count_dynamic_styles(), 0)
  r.check_eq_int("hosts-11b: mid ssr_dom == 0", js_count_ssr_styles(), 0)
  r.check("hosts-11b: mid StyleManager clean", mgr.diagnostics().is_clean())
  r.check_eq_int(
    "hosts-11b: mid facet hosts == 0",
    mid_facet.total_active_hosts,
    0,
  )
  r.check_eq_int(
    "hosts-11b: mid facet bindings == 0",
    mid_facet.total_active_light_bindings,
    0,
  )
  r.check_eq_int(
    "hosts-11b: mid delta effects == 0",
    rt.diagnostics().active_effects,
    0,
  )

  // Remount the EXACT SAME prebuilt via CSR create_root
  let (app3, _) = fresh_host_pair()
  let root_csr = @core.create_root(rt, app3)
  root_csr.render(prebuilt)
  let csr_dom = app3.query_selector("#prebuilt-reuse-el").unwrap()
  r.check_eq_str(
    "hosts-11b: remounted prebuilt margin-top",
    js_computed_style(csr_dom, "margin-top"),
    "21px",
  )
  r.check_eq_int(
    "hosts-11b: remount 0 unscoped rejections",
    mgr.diagnostics().unscoped_mount_rejections,
    0,
  )

  root_csr.destroy()
  pre_comp.dispose()
  pre_flag.dispose()
  pre_atom.dispose()
  r.check_all_clean(
    "hosts-11b: full zero-residual cleanup after remount", rt, mgr,
  )

  // 11c: Default global StyleManager + top-level get_style_diagnostics / claim_ssr_styles / finish_ssr_handoff
  let (app4, _) = fresh_host_pair()
  let def_mgr = @style_dom.default_style_manager()
  r.check(
    "hosts-11c: default manager starts clean",
    @style_dom.get_style_diagnostics().is_clean(),
  )
  let _ = js_inject_ssr_style_in_head(s_comp.css_text)
  let claimed = @style_dom.claim_ssr_styles()
  r.check_eq_int("hosts-11c: top-level claim_ssr_styles claimed 1", claimed, 1)
  let root_def = @core.create_root(rt, app4)
  root_def.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("def-mgr-box")
      ..apply_fn(@style_dom.apply_style(rt, s_comp))
      ..text("default-mgr")
      .to_view()
    }),
  )
  let idle_removed = @style_dom.finish_ssr_handoff()
  r.check_eq_int(
    "hosts-11c: active SSR style not removed as idle", idle_removed, 0,
  )
  r.check(
    "hosts-11c: default diagnostics non-clean while mounted",
    !@style_dom.get_style_diagnostics().is_clean(),
  )
  let def_el = app4.query_selector("#def-mgr-box").unwrap()
  r.check_eq_str(
    "hosts-11c: default manager styled element",
    js_computed_style(def_el, "color"),
    "rgb(11, 22, 33)",
  )
  root_def.destroy()
  r.check_all_clean(
    "hosts-11c: default manager full zero-residual cleanup", rt, def_mgr,
  )
}

///|
fn run_test_negative_proofs_and_isolated_target(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let s_a = @style.css([@style.prop("color", "rgb(55, 66, 77)")], order_tier=0)
  let s_b = @style.css([@style.prop("color", "rgb(88, 99, 111)")], order_tier=1)
  let rx_a : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(rt, Some(s_b))

  // 12a: Unscoped pre-built blueprints embedded inside without_owner subhosts
  // (ComponentHost, FunctionHost, RxListHost) + disposed explicit scope *_in
  // MUST be rejected (unscoped_mount_rejections > 0, is_clean() == false) with ZERO leaks!
  let bad_static = @core.div()
    ..id("bad-static")
    ..apply_fn(@style_dom.apply_style(rt, s_a, manager=mgr))
    ..text("bad-s")
    .to_view()
  let bad_rx = @core.div()
    ..id("bad-rx")
    ..apply_fn(@style_dom.apply_rx_style_atom(rt, rx_a, manager=mgr))
    ..text("bad-r")
    .to_view()
  let bad_fn_child = @core.div()
    ..id("bad-fn-child")
    ..apply_fn(@style_dom.apply_style(rt, s_a, manager=mgr))
    ..text("bad-fn")
    .to_view()
  let bad_list_child = @core.li()
    ..id("bad-list-child")
    ..apply_fn(@style_dom.apply_style(rt, s_a, manager=mgr))
    ..text("bad-li")
    .to_view()
  let bad_list = @delta.rx_list(rt, [1])
  let dead_scope = rt.create_detached_scope()
  dead_scope.dispose()

  let root = @core.create_root(rt, app)
  root.render(
    @core.div()
    ..children([
      @core.component(fn(_ctx) {
        @core.div()
        ..children([
          bad_static,
          bad_rx,
          @core.div()
          ..apply_fn(@style_dom.apply_style_in(dead_scope, s_a, manager=mgr))
          ..apply_fn(
            @style_dom.apply_rx_style_in(
              rt,
              dead_scope,
              fn() { Some(s_b) },
              manager=mgr,
            ),
          )
          .to_view(),
        ])
        .to_view()
      }),
      @core.dynamic(fn() { bad_fn_child }),
      @core.ul()..rx_list(bad_list, fn(_i) { bad_list_child }).to_view(),
    ])
    .to_view(),
  )

  let diag_rej = mgr.diagnostics()
  r.check_eq_int(
    "neg-12a: unscoped_mount_rejections == 6 (comp static+rx, dead_scope static+rx, fn, rxlist)",
    diag_rej.unscoped_mount_rejections,
    6,
  )
  r.check(
    "neg-12a: StyleRetainedDiagnostics::is_clean() returns false on rejection",
    !diag_rej.is_clean(),
  )
  r.check_eq_int("neg-12a: 0 active entries leaked", diag_rej.active_entries, 0)
  r.check_eq_int("neg-12a: 0 total refs leaked", diag_rej.total_refs, 0)
  r.check_eq_int(
    "neg-12a: 0 dynamic <style> DOM nodes leaked",
    js_count_dynamic_styles(),
    0,
  )

  root.destroy()
  bad_list.dispose()
  mgr.clear()
  rx_a.dispose()
  r.check_all_clean("neg-12a: clean after destroy + mgr.clear()", rt, mgr)

  // 12b: Real DOM StyleHandle::release() idempotency & negative/positive diagnostics
  let h1 = mgr.acquire(s_a)
  let h2 = mgr.acquire(s_a)
  r.check(
    "neg-12b: is_clean() == false while handles active",
    !mgr.diagnostics().is_clean(),
  )
  r.check_eq_int(
    "neg-12b: 1 dynamic <style> node in DOM",
    js_count_dynamic_styles(),
    1,
  )
  r.check_eq_int("neg-12b: ref_count == 2", mgr.ref_count(s_a.class_name), 2)
  h1.release()
  h1.release()
  h1.release()
  r.check_eq_int(
    "neg-12b: idempotent triple release keeps ref_count == 1",
    mgr.ref_count(s_a.class_name),
    1,
  )
  r.check_eq_int(
    "neg-12b: <style> node still in DOM while h2 active",
    js_count_dynamic_styles(),
    1,
  )
  h2.release()
  r.check_all_clean("neg-12b: clean after releasing h2", rt, mgr)

  // 12c: StyleManager::new(target=custom_container) injects into custom container only
  let (app2, _) = fresh_host_pair()
  let style_host = @dom.create_html_element("div")
  style_host.set_attribute("id", "custom-style-host")
  app2.as_node().append_child(style_host.as_node())
  let custom_mgr = @style_dom.StyleManager::new(target=style_host)
  let hc = custom_mgr.acquire(s_a)
  r.check_eq_int(
    "neg-12c: custom target container holds 1 dynamic <style>",
    js_count_dynamic_styles_in(style_host),
    1,
  )
  r.check_eq_int(
    "neg-12c: total document dynamic <style> == 1 (none leaked to <head>)",
    js_count_dynamic_styles(),
    1,
  )
  hc.release()
  r.check_eq_int(
    "neg-12c: custom target container cleaned to 0",
    js_count_dynamic_styles_in(style_host),
    0,
  )
  r.check_all_clean("neg-12c: isolated target manager clean", rt, custom_mgr)
}
