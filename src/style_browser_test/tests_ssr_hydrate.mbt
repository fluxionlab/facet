///|
fn ssr_render_or_fail(
  r : Runner,
  label : String,
  rt : @delta.Runtime,
  view : @core.ViewNode,
) -> @ssr.SsrResult {
  @ssr.render_to_string(rt, view) catch {
    @ssr.SsrError::InvalidPortalKey(k) => {
      r.check(label + ": unexpected InvalidPortalKey(" + k + ")", false)
      { html: "", styles: "", portals: Map([]), }
    }
    @ssr.SsrError::DuplicatePortalKey(k) => {
      r.check(label + ": unexpected DuplicatePortalKey(" + k + ")", false)
      { html: "", styles: "", portals: Map([]), }
    }
    @ssr.SsrError::RawTextTerminator(tag~, payload_preview~) => {
      r.check(
        label +
        ": unexpected RawTextTerminator(" +
        tag +
        ", " +
        payload_preview +
        ")",
        false,
      )
      { html: "", styles: "", portals: Map([]), }
    }
    @ssr.SsrError::UnsupportedRawTextChild(tag~) => {
      r.check(
        label + ": unexpected UnsupportedRawTextChild(" + tag + ")",
        false,
      )
      { html: "", styles: "", portals: Map([]), }
    }
  }
}

///|
fn run_test_ssr_head_claim_and_cond_b_promotion(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let s_t0 = @style.css([@style.prop("color", "rgb(10, 20, 30)")], order_tier=0)
  let s_t1 = @style.css([@style.prop("color", "rgb(0, 140, 40)")], order_tier=1)
  let s_t2 = @style.css(
    [@style.prop("backgroundColor", "rgb(230, 235, 240)")],
    order_tier=2,
  )
  let s_t2_color = @style.css(
    [@style.prop("color", "rgb(180, 40, 20)")],
    order_tier=2,
  )

  // Subtest 7a: Pure no-promotion <head> SSR round-trip + idle unclaimed SSR cleanup
  let make_pure_view = fn() {
    @core.component(fn(_ctx) {
      @core.div()
      ..id("ssr-head-pure")
      ..apply_fn(@style_dom.apply_styles(rt, [s_t0, s_t2], manager=mgr))
      ..text("pure-head")
      .to_view()
    })
  }

  let res_pure = ssr_render_or_fail(r, "ssr-head-7a", rt, make_pure_view())
  r.check("ssr-head-7a: SSR styles non-empty", res_pure.styles != "")
  r.check(
    "ssr-head-7a: StyleManager clean during SSR",
    mgr.diagnostics().is_clean(),
  )

  // Inject actual SSR style + an extra idle unclaimed SSR style into <head>
  let _head_ssr = js_inject_ssr_style_in_head(res_pure.styles)
  let _idle_ssr = js_inject_ssr_style_in_head(".axs-idleunusedF0{color:pink}")
  app.set_inner_html(res_pure.html)
  let pre_el = app.query_selector("#ssr-head-pure").unwrap()
  r.check_eq_str(
    "ssr-head-7a: pre-hydrate computed color",
    js_computed_style(pre_el, "color"),
    "rgb(10, 20, 30)",
  )
  r.check_eq_int(
    "ssr-head-7a: 2 SSR style tags before hydrate",
    js_count_ssr_styles(),
    2,
  )

  let mut mismatches : Int32 = 0
  let opts = @hydration.HydrateOptions::new(on_mismatch=fn(_m) {
    mismatches = mismatches + 1
  })
  let root_pure = @style_dom.hydrate_root_with_styles(
    rt,
    app,
    make_pure_view(),
    options=opts,
    manager=mgr,
  )

  let post_el = app.query_selector("#ssr-head-pure").unwrap()
  r.check_eq_int("ssr-head-7a: 0 hydration mismatches", mismatches, 0)
  r.check(
    "ssr-head-7a: 100% DOM node identity preserved",
    pre_el.same_element(post_el),
  )
  // Idle SSR <style> removed on handoff; active SSR <style> retained with 0 duplicate dynamic <style>
  r.check_eq_int(
    "ssr-head-7a: idle SSR <style> cleaned, 1 active SSR <style> kept",
    js_count_ssr_styles(),
    1,
  )
  r.check_eq_int(
    "ssr-head-7a: 0 duplicate dynamic <style> injected",
    js_count_dynamic_styles(),
    0,
  )
  let d7a = mgr.diagnostics()
  r.check_eq_int(
    "ssr-head-7a: diag active_ssr_style_nodes == 1",
    d7a.active_ssr_style_nodes,
    1,
  )
  r.check_eq_int(
    "ssr-head-7a: diag active_dynamic_style_nodes == 0",
    d7a.active_dynamic_style_nodes,
    0,
  )
  r.check_eq_str(
    "ssr-head-7a: post-hydrate color intact",
    js_computed_style(post_el, "color"),
    "rgb(10, 20, 30)",
  )
  r.check_eq_str(
    "ssr-head-7a: post-hydrate background intact",
    js_computed_style(post_el, "background-color"),
    "rgb(230, 235, 240)",
  )

  // Unmount: active SSR <style data-facet-ssr> automatically removed when ref count reaches 0
  root_pure.destroy()
  r.check_all_clean("ssr-head-7a: full zero-residual cleanup", rt, mgr)

  // Subtest 7b: Condition (b) promotion — monolithic <head> SSR [tier0, tier2] interrupted by dynamic tier1
  let (app2, _) = fresh_host_pair()
  let mid_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(rt, None)
  let make_cond_b_view = fn() {
    @core.component(fn(_ctx) {
      @core.div()
      ..children([
        @core.div()
        ..id("cond-b-t01")
        ..apply_fn(@style_dom.apply_style(rt, s_t0, manager=mgr))
        ..apply_fn(@style_dom.apply_rx_style_atom(rt, mid_atom, manager=mgr))
        ..text("t01")
        .to_view(),
        @core.div()
        ..id("cond-b-t12")
        ..apply_fn(@style_dom.apply_rx_style_atom(rt, mid_atom, manager=mgr))
        ..apply_fn(@style_dom.apply_style(rt, s_t2_color, manager=mgr))
        ..text("t12")
        .to_view(),
      ])
      .to_view()
    })
  }

  let res_b = ssr_render_or_fail(r, "ssr-head-7b", rt, make_cond_b_view())
  let _ = js_inject_ssr_style_in_head(res_b.styles)
  app2.set_inner_html(res_b.html)
  let pre_t01 = app2.query_selector("#cond-b-t01").unwrap()
  let pre_t12 = app2.query_selector("#cond-b-t12").unwrap()

  let root_b = @style_dom.hydrate_root_with_styles(
    rt,
    app2,
    make_cond_b_view(),
    manager=mgr,
  )
  let post_t01 = app2.query_selector("#cond-b-t01").unwrap()
  let post_t12 = app2.query_selector("#cond-b-t12").unwrap()
  r.check(
    "ssr-head-7b: t01 node identity preserved",
    pre_t01.same_element(post_t01),
  )
  r.check(
    "ssr-head-7b: t12 node identity preserved",
    pre_t12.same_element(post_t12),
  )
  r.check_eq_int(
    "ssr-head-7b: pre-promotion 1 SSR style",
    js_count_ssr_styles(),
    1,
  )
  r.check_eq_int(
    "ssr-head-7b: pre-promotion 0 dynamic styles",
    js_count_dynamic_styles(),
    0,
  )

  // Insert dynamic s_t1 (order_tier=1) strictly between s_t0 (tier 0) and s_t2_color (tier 2)
  // Without Condition (b) promotion, s_t1 appended after monolithic SSR <style> would override s_t2_color!
  mid_atom.set(Some(s_t1))
  r.check_eq_int(
    "ssr-head-7b: Condition (b) promoted & removed monolithic SSR <style>",
    js_count_ssr_styles(),
    0,
  )
  r.check_eq_int(
    "ssr-head-7b: 3 ordered dynamic <style> nodes in <head>",
    js_count_dynamic_styles(),
    3,
  )
  r.check_eq_str(
    "ssr-head-7b: <head> order is strictly [s_t0, s_t1, s_t2_color]",
    js_head_dynamic_style_classes(),
    s_t0.class_name + "," + s_t1.class_name + "," + s_t2_color.class_name,
  )
  r.check_eq_str(
    "ssr-head-7b: t01 color is s_t1 (tier 1 > tier 0)",
    js_computed_style(post_t01, "color"),
    "rgb(0, 140, 40)",
  )
  r.check_eq_str(
    "ssr-head-7b: t12 color is s_t2_color (tier 2 > tier 1)",
    js_computed_style(post_t12, "color"),
    "rgb(180, 40, 20)",
  )

  root_b.destroy()
  mid_atom.dispose()
  r.check_all_clean("ssr-head-7b: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_ssr_body_container_claim_and_cond_a_promotion(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let s_base = @style.css(
    [@style.prop("color", "rgb(30, 40, 50)")],
    order_tier=0,
  )
  let s_high = @style.css(
    [@style.prop("color", "rgb(220, 20, 60)")],
    order_tier=1,
  )
  let override_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    None,
  )

  let make_view = fn() {
    @core.component(fn(_ctx) {
      @core.div()
      ..id("body-ssr-box")
      ..apply_fn(@style_dom.apply_style(rt, s_base, manager=mgr))
      ..apply_fn(@style_dom.apply_rx_style_atom(rt, override_atom, manager=mgr))
      ..text("in-body")
      .to_view()
    })
  }

  let res = ssr_render_or_fail(r, "ssr-body-8", rt, make_view())
  // Place <style data-facet-ssr> directly inside #app (which is in <body>, outside <head>!)
  app.set_inner_html(res.html)
  let _ = js_prepend_ssr_style_in(app, res.styles)

  let pre_el = app.query_selector("#body-ssr-box").unwrap()
  r.check_eq_int(
    "ssr-body-8: 1 SSR style in #app",
    js_count_ssr_styles_in(app),
    1,
  )
  r.check_eq_str(
    "ssr-body-8: pre-hydrate color",
    js_computed_style(pre_el, "color"),
    "rgb(30, 40, 50)",
  )

  let mut mismatches : Int32 = 0
  let opts = @hydration.HydrateOptions::new(on_mismatch=fn(_m) {
    mismatches = mismatches + 1
  })
  let root = @style_dom.hydrate_root_with_styles(
    rt,
    app,
    make_view(),
    options=opts,
    manager=mgr,
  )

  let post_el = app.query_selector("#body-ssr-box").unwrap()
  r.check_eq_int("ssr-body-8: 0 hydration mismatches", mismatches, 0)
  r.check(
    "ssr-body-8: 100% DOM node identity preserved",
    pre_el.same_element(post_el),
  )
  r.check_eq_int(
    "ssr-body-8: zero duplicate dynamic styles",
    js_count_dynamic_styles(),
    0,
  )
  r.check_eq_int(
    "ssr-body-8: SSR style still in #app",
    js_count_ssr_styles_in(app),
    1,
  )
  r.check_eq_str(
    "ssr-body-8: post-hydrate base color",
    js_computed_style(post_el, "color"),
    "rgb(30, 40, 50)",
  )

  // Activate s_high (tier 1) -> must trigger Condition (a) promotion so <body> SSR style
  // does NOT override <head> dynamic s_high!
  override_atom.set(Some(s_high))
  r.check_eq_int(
    "ssr-body-8: Condition (a) removed <body> SSR <style>",
    js_count_ssr_styles(),
    0,
  )
  r.check_eq_int(
    "ssr-body-8: both styles now dynamic in <head>",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_str(
    "ssr-body-8: <head> order is [s_base, s_high]",
    js_head_dynamic_style_classes(),
    s_base.class_name + "," + s_high.class_name,
  )
  r.check_eq_str(
    "ssr-body-8: s_high (tier 1) wins computed color",
    js_computed_style(post_el, "color"),
    "rgb(220, 20, 60)",
  )

  root.destroy()
  override_atom.dispose()
  r.check_all_clean("ssr-body-8: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_ssr_portal_claim_and_variants(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, portal_root) = fresh_host_pair()

  let s_main = @style.css(
    [@style.prop("color", "rgb(15, 25, 35)")],
    order_tier=0,
  )
  let s_portal = @style.css(
    [@style.prop("color", "rgb(150, 25, 150)")],
    order_tier=0,
  )
  let s_portal_hi = @style.css(
    [@style.prop("color", "rgb(255, 100, 0)")],
    order_tier=2,
  )
  let portal_override : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    None,
  )

  // Subtest 9a: Main <head> SSR + Portal #portal-root SSR via options.portals + Condition (a) promotion
  let make_portal_view = fn() {
    @core.div()
    ..id("portal-host-wrap")
    ..apply_fn(@style_dom.apply_style(rt, s_main, manager=mgr))
    ..child(
      @core.portal_to_id(
        "portal-root",
        @core.component(fn(_ctx) {
          @core.div()
          ..id("portal-styled-box")
          ..apply_fn(@style_dom.apply_style(rt, s_portal, manager=mgr))
          ..apply_fn(
            @style_dom.apply_rx_style_atom(rt, portal_override, manager=mgr),
          )
          ..text("portal-content")
          .to_view()
        }),
      ),
    )
    .to_view()
  }

  let res = ssr_render_or_fail(r, "ssr-portal-9a", rt, make_portal_view())
  let portal_payload = res.portals.get("portal-root").unwrap()
  r.check(
    "ssr-portal-9a: main styles contain s_main",
    res.styles.contains(s_main.css_text),
  )
  r.check(
    "ssr-portal-9a: portal styles contain s_portal",
    portal_payload.styles.contains(s_portal.css_text),
  )

  let _ = js_inject_ssr_style_in_head(res.styles)
  app.set_inner_html(res.html)
  portal_root.set_inner_html(portal_payload.html)
  let _ = js_prepend_ssr_style_in(portal_root, portal_payload.styles)

  let pre_main = app.query_selector("#portal-host-wrap").unwrap()
  let pre_portal = portal_root.query_selector("#portal-styled-box").unwrap()

  let mut mismatches : Int32 = 0
  let pmap : Map[String, @dom.DomElement] = Map([("portal-root", portal_root)])
  let opts = @hydration.HydrateOptions::new(portals=pmap, on_mismatch=fn(_m) {
    mismatches = mismatches + 1
  })
  let root = @style_dom.hydrate_root_with_styles(
    rt,
    app,
    make_portal_view(),
    options=opts,
    manager=mgr,
  )

  let post_main = app.query_selector("#portal-host-wrap").unwrap()
  let post_portal = portal_root.query_selector("#portal-styled-box").unwrap()
  r.check_eq_int("ssr-portal-9a: 0 hydration mismatches", mismatches, 0)
  r.check(
    "ssr-portal-9a: main node identity preserved",
    pre_main.same_element(post_main),
  )
  r.check(
    "ssr-portal-9a: portal node identity preserved",
    pre_portal.same_element(post_portal),
  )
  r.check_eq_int(
    "ssr-portal-9a: 2 SSR styles (head + portal-root)",
    js_count_ssr_styles(),
    2,
  )
  r.check_eq_int(
    "ssr-portal-9a: 0 duplicate dynamic styles",
    js_count_dynamic_styles(),
    0,
  )
  r.check_eq_str(
    "ssr-portal-9a: main color intact",
    js_computed_style(post_main, "color"),
    "rgb(15, 25, 35)",
  )
  r.check_eq_str(
    "ssr-portal-9a: portal color intact",
    js_computed_style(post_portal, "color"),
    "rgb(150, 25, 150)",
  )

  // Activate s_portal_hi (tier 2) inside Portal -> promotes Portal's <body> SSR <style> to <head>,
  // while keeping <head> SSR <style> for s_main (tier 0 < tier 2) unpromoted!
  portal_override.set(Some(s_portal_hi))
  r.check_eq_int(
    "ssr-portal-9a: Portal <body> SSR <style> promoted & removed",
    js_count_ssr_styles_in(portal_root),
    0,
  )
  r.check_eq_int(
    "ssr-portal-9a: <head> SSR <style> for s_main still unpromoted (tier 0 < tier 2)",
    js_count_ssr_styles(),
    1,
  )
  r.check_eq_str(
    "ssr-portal-9a: portal computed color updated to s_portal_hi",
    js_computed_style(post_portal, "color"),
    "rgb(255, 100, 0)",
  )
  r.check_eq_str(
    "ssr-portal-9a: main computed color still intact",
    js_computed_style(post_main, "color"),
    "rgb(15, 25, 35)",
  )

  root.destroy()
  portal_override.dispose()
  r.check_all_clean("ssr-portal-9a: full zero-residual cleanup", rt, mgr)

  // Subtest 9b: Static portal_to_id auto-discovery (NO options.portals / NO extra_containers)
  // via hydrate_root_el_with_styles
  let (app2, portal_root2) = fresh_host_pair()
  let make_auto_portal_el = fn() {
    @core.div()
    ..id("auto-main")
    ..apply_fn(@style_dom.apply_style(rt, s_main, manager=mgr))
    ..child(
      @core.portal_to_id(
        "portal-root",
        @core.div()
        ..id("auto-portal-el")
        ..apply_fn(@style_dom.apply_style(rt, s_portal, manager=mgr))
        ..text("auto")
        .to_view(),
      ),
    )
  }
  let res2 = ssr_render_or_fail(
    r,
    "ssr-portal-9b",
    rt,
    make_auto_portal_el().to_view(),
  )
  let p2 = res2.portals.get("portal-root").unwrap()
  let _ = js_inject_ssr_style_in_head(res2.styles)
  app2.set_inner_html(res2.html)
  portal_root2.set_inner_html(p2.html)
  let _ = js_prepend_ssr_style_in(portal_root2, p2.styles)
  let pre_auto_p = portal_root2.query_selector("#auto-portal-el").unwrap()

  let root2 = @style_dom.hydrate_root_el_with_styles(
    rt,
    app2,
    make_auto_portal_el(),
    manager=mgr,
  )
  let post_auto_p = portal_root2.query_selector("#auto-portal-el").unwrap()
  r.check(
    "ssr-portal-9b: auto-discovered portal node identity",
    pre_auto_p.same_element(post_auto_p),
  )
  r.check_eq_int(
    "ssr-portal-9b: 2 SSR styles claimed without options.portals",
    js_count_ssr_styles(),
    2,
  )
  r.check_eq_int(
    "ssr-portal-9b: 0 dynamic styles injected",
    js_count_dynamic_styles(),
    0,
  )
  r.check_eq_str(
    "ssr-portal-9b: auto portal color",
    js_computed_style(post_auto_p, "color"),
    "rgb(150, 25, 150)",
  )
  root2.destroy()
  r.check_all_clean("ssr-portal-9b: full zero-residual cleanup", rt, mgr)

  // Subtest 9c: Portal inside Component using extra_containers + hydrate_into_root_with_styles
  let (app3, portal_root3) = fresh_host_pair()
  let make_comp_portal = fn() {
    @core.component(fn(_ctx) {
      @core.div()
      ..id("comp-p-main")
      ..apply_fn(@style_dom.apply_style(rt, s_main, manager=mgr))
      ..child(
        @core.portal_to_id(
          "portal-root",
          @core.div()
          ..id("comp-p-inner")
          ..apply_fn(@style_dom.apply_style(rt, s_portal, manager=mgr))
          ..text("extra-c")
          .to_view(),
        ),
      )
      .to_view()
    })
  }
  let res3 = ssr_render_or_fail(r, "ssr-portal-9c", rt, make_comp_portal())
  let p3 = res3.portals.get("portal-root").unwrap()
  let _ = js_inject_ssr_style_in_head(res3.styles)
  app3.set_inner_html(res3.html)
  portal_root3.set_inner_html(p3.html)
  let _ = js_prepend_ssr_style_in(portal_root3, p3.styles)
  let pre_p3 = portal_root3.query_selector("#comp-p-inner").unwrap()

  let root3 = @core.create_root(rt, app3)
  @style_dom.hydrate_into_root_with_styles(
    root3,
    make_comp_portal(),
    extra_containers=[portal_root3],
    manager=mgr,
  )
  let post_p3 = portal_root3.query_selector("#comp-p-inner").unwrap()
  r.check(
    "ssr-portal-9c: extra_containers portal identity",
    pre_p3.same_element(post_p3),
  )
  r.check_eq_int(
    "ssr-portal-9c: 2 SSR styles claimed via extra_containers",
    js_count_ssr_styles(),
    2,
  )
  r.check_eq_int(
    "ssr-portal-9c: 0 duplicate dynamic styles",
    js_count_dynamic_styles(),
    0,
  )
  root3.destroy()
  r.check_all_clean("ssr-portal-9c: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_ssr_case_b_and_multi_root_sharing(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  // Subtest 10a: Case B late-appended <head> SSR <style> promotion
  // Dynamic tier 2 already in <head>; late SSR <style> containing tier 0 appended AFTER it.
  // Hydrating tier 0 must detect inversion and promote tier 0 BEFORE tier 2.
  let s_low = @style.css([@style.prop("color", "rgb(0, 0, 200)")], order_tier=0)
  let s_high = @style.css(
    [@style.prop("color", "rgb(200, 0, 0)")],
    order_tier=2,
  )

  let c1 = @dom.create_html_element("div")
  c1.set_attribute("id", "case-b-root1")
  let c2 = @dom.create_html_element("div")
  c2.set_attribute("id", "case-b-root2")
  app.as_node().append_child(c1.as_node())
  app.as_node().append_child(c2.as_node())

  let root1 = @core.create_root(rt, c1)
  root1.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("case-b-r1-el")
      ..apply_fn(@style_dom.apply_style(rt, s_high, manager=mgr))
      ..text("r1")
      .to_view()
    }),
  )
  r.check_eq_int(
    "case-b: 1 dynamic style (s_high) in <head>",
    js_count_dynamic_styles(),
    1,
  )

  let make_r2_view = fn() {
    @core.component(fn(_ctx) {
      @core.div()
      ..id("case-b-r2-el")
      ..apply_fn(@style_dom.apply_styles(rt, [s_low, s_high], manager=mgr))
      ..text("r2")
      .to_view()
    })
  }
  let res_r2 = ssr_render_or_fail(r, "case-b", rt, make_r2_view())
  // Late-append SSR style containing s_low ONLY into <head> AFTER s_high dynamic <style>
  let _ = js_inject_ssr_style_in_head(s_low.css_text)
  c2.set_inner_html(res_r2.html)
  let pre_r2 = c2.query_selector("#case-b-r2-el").unwrap()

  let root2 = @style_dom.hydrate_root_with_styles(
    rt,
    c2,
    make_r2_view(),
    manager=mgr,
  )
  let post_r2 = c2.query_selector("#case-b-r2-el").unwrap()
  r.check("case-b: r2 node identity preserved", pre_r2.same_element(post_r2))
  r.check_eq_int(
    "case-b: late inverted <head> SSR <style> promoted & removed",
    js_count_ssr_styles(),
    0,
  )
  r.check_eq_int(
    "case-b: 2 ordered dynamic <style> nodes",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_str(
    "case-b: <head> order is strictly [s_low, s_high]",
    js_head_dynamic_style_classes(),
    s_low.class_name + "," + s_high.class_name,
  )
  r.check_eq_str(
    "case-b: s_high (tier 2) wins computed color over late s_low (tier 0)",
    js_computed_style(post_r2, "color"),
    "rgb(200, 0, 0)",
  )

  root1.destroy()
  root2.destroy()
  r.check_all_clean("case-b: full zero-residual cleanup", rt, mgr)

  // Subtest 10b: Multi-root shared <style data-facet-ssr>
  let (app2, _) = fresh_host_pair()
  let s_shared = @style.css(
    [@style.prop("color", "rgb(77, 88, 99)")],
    order_tier=0,
  )

  let ra_box = @dom.create_html_element("div")
  let rb_box = @dom.create_html_element("div")
  app2.as_node().append_child(ra_box.as_node())
  app2.as_node().append_child(rb_box.as_node())

  let make_shared = fn(el_id : String) {
    @core.component(fn(_ctx) {
      @core.div()
      ..id(el_id)
      ..apply_fn(@style_dom.apply_style(rt, s_shared, manager=mgr))
      ..text(el_id)
      .to_view()
    })
  }
  let res_a = ssr_render_or_fail(r, "multi-root-a", rt, make_shared("mr-a"))
  let res_b = ssr_render_or_fail(r, "multi-root-b", rt, make_shared("mr-b"))
  let _ = js_inject_ssr_style_in_head(res_a.styles)
  ra_box.set_inner_html(res_a.html)
  rb_box.set_inner_html(res_b.html)

  let root_a = @style_dom.hydrate_root_with_styles(
    rt,
    ra_box,
    make_shared("mr-a"),
    manager=mgr,
  )
  let root_b = @style_dom.hydrate_root_with_styles(
    rt,
    rb_box,
    make_shared("mr-b"),
    manager=mgr,
  )
  r.check_eq_int("multi-root: 1 shared SSR style", js_count_ssr_styles(), 1)
  r.check_eq_int(
    "multi-root: 0 duplicate dynamic styles",
    js_count_dynamic_styles(),
    0,
  )
  r.check_eq_int(
    "multi-root: ref_count == 2",
    mgr.ref_count(s_shared.class_name),
    2,
  )

  // Destroy Root A -> SSR <style> MUST stay alive for Root B!
  root_a.destroy()
  r.check_eq_int(
    "multi-root: after destroying A, SSR style still alive",
    js_count_ssr_styles(),
    1,
  )
  r.check_eq_int(
    "multi-root: ref_count == 1",
    mgr.ref_count(s_shared.class_name),
    1,
  )
  let el_b = rb_box.query_selector("#mr-b").unwrap()
  r.check_eq_str(
    "multi-root: Root B color remains styled after Root A destroyed",
    js_computed_style(el_b, "color"),
    "rgb(77, 88, 99)",
  )

  // Destroy Root B -> SSR <style> removed & all layers clean!
  root_b.destroy()
  r.check_all_clean("multi-root: full zero-residual cleanup", rt, mgr)

  // Subtest 10c: Hydration drift (tag mismatch) triggers local CSR rebuild with new style;
  // idle SSR <style> is cleaned on handoff and dynamic rebuilt style cleans up on destroy.
  let (app3, _) = fresh_host_pair()
  let s_old_ssr = @style.css(
    [@style.prop("color", "rgb(1, 2, 3)")],
    order_tier=0,
  )
  let s_new_csr = @style.css(
    [@style.prop("color", "rgb(44, 155, 66)")],
    order_tier=0,
  )
  let _ = js_inject_ssr_style_in_head(s_old_ssr.css_text)
  app3.set_inner_html(
    "<span id=\"drift-el\" class=\"" + s_old_ssr.class_name + "\">old</span>",
  )
  let mut drift_count : Int32 = 0
  let drift_opts = @hydration.HydrateOptions::new(on_mismatch=fn(_m) {
    drift_count = drift_count + 1
  })
  let root_drift = @style_dom.hydrate_root_with_styles(
    rt,
    app3,
    @core.component(fn(_ctx) {
      @core.div()
      ..id("drift-el")
      ..apply_fn(@style_dom.apply_style(rt, s_new_csr, manager=mgr))
      ..text("rebuilt")
      .to_view()
    }),
    options=drift_opts,
    manager=mgr,
  )
  r.check("drift-10c: hydration recorded tag mismatch", drift_count > 0)
  r.check_eq_int(
    "drift-10c: unused SSR <style> removed on handoff",
    js_count_ssr_styles(),
    0,
  )
  r.check_eq_int(
    "drift-10c: rebuilt CSR dynamic <style> injected",
    js_count_dynamic_styles(),
    1,
  )
  let rebuilt_el = app3.query_selector("#drift-el").unwrap()
  r.check_eq_str(
    "drift-10c: rebuilt element has new CSR computed color",
    js_computed_style(rebuilt_el, "color"),
    "rgb(44, 155, 66)",
  )
  root_drift.destroy()
  r.check_all_clean("drift-10c: full zero-residual cleanup", rt, mgr)
}
