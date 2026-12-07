///|
fn run_test_rx_list_120_dedup_and_switching(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let s_static = @style.css([@style.prop_int("paddingLeft", 6)], order_tier=0)
  let s_theme_a = @style.css(
    [@style.prop("color", "rgb(10, 20, 30)")],
    order_tier=1,
  )
  let s_theme_b = @style.css(
    [@style.prop("color", "rgb(200, 50, 10)")],
    order_tier=1,
  )
  let s_highlight = @style.css(
    [@style.prop("backgroundColor", "rgb(255, 250, 200)")],
    order_tier=2,
  )

  let seed : Array[Int32] = []
  for i = 0; i < 120; i = i + 1 {
    seed.push(i)
  }
  let items = @delta.rx_list(rt, seed)
  let theme_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    Some(s_theme_a),
  )
  let hi_flag = @delta.atom(rt, false)
  let hi_comp : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(rt, fn() {
    if hi_flag.get() {
      Some(s_highlight)
    } else {
      None
    }
  })

  let root = @core.create_root(rt, app)
  root.render(
    @core.ul()
    ..id("row-list")
    ..rx_list(items, fn(id) {
      @core.li()
      ..attr("data-row", id.to_string())
      ..apply_fn(@style_dom.apply_style(rt, s_static, manager=mgr))
      ..apply_fn(@style_dom.apply_rx_style_atom(rt, theme_atom, manager=mgr))
      ..apply_fn(@style_dom.apply_rx_style_computed(rt, hi_comp, manager=mgr))
      ..text("row-" + id.to_string())
      .to_view()
    })
    .to_view(),
  )

  let rows = app.query_selector_all("li[data-row]")
  r.check_eq_int("rxlist-120: 120 rows rendered", rows.length(), 120)
  // 120 rows share 2 unique styles => exactly 2 <style> nodes in DOM
  r.check_eq_int(
    "rxlist-120: 120 rows deduplicate to 2 <style> nodes (static + theme_a)",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_int(
    "rxlist-120: s_static ref_count == 120",
    mgr.ref_count(s_static.class_name),
    120,
  )
  r.check_eq_int(
    "rxlist-120: s_theme_a ref_count == 120",
    mgr.ref_count(s_theme_a.class_name),
    120,
  )
  r.check_eq_str(
    "rxlist-120: row 0 padding-left",
    js_computed_style(rows[0], "padding-left"),
    "6px",
  )
  r.check_eq_str(
    "rxlist-120: row 0 initial theme_a color",
    js_computed_style(rows[0], "color"),
    "rgb(10, 20, 30)",
  )
  r.check_eq_str(
    "rxlist-120: row 119 initial theme_a color",
    js_computed_style(rows[119], "color"),
    "rgb(10, 20, 30)",
  )

  // Same-class reactive update (structurally identical fresh css() entry): zero DOM churn
  let head_el = @dom.document_body()
    .unwrap()
    .as_node()
    .parent_element()
    .unwrap()
    .query_selector("head")
    .unwrap()
  let pre_theme_style_el = head_el
    .query_selector("style[data-facet-style='" + s_theme_a.class_name + "']")
    .unwrap()
  let s_theme_a_clone = @style.css(
    [@style.prop("color", "rgb(10, 20, 30)")],
    order_tier=1,
  )
  theme_atom.set(Some(s_theme_a_clone))
  let post_theme_style_el = head_el
    .query_selector("style[data-facet-style='" + s_theme_a.class_name + "']")
    .unwrap()
  r.check(
    "rxlist-120: same-class update preserves exact <style> DOM element (zero churn)",
    pre_theme_style_el.same_element(post_theme_style_el),
  )

  // Reorder/swap rows: preserves 120 refs and 2 <style> nodes
  items.swap(0, 119)
  r.check_eq_int(
    "rxlist-120: after swap still 2 <style> nodes",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_int(
    "rxlist-120: after swap s_static ref_count == 120",
    mgr.ref_count(s_static.class_name),
    120,
  )

  // Switch shared reactive Atom across all 120 rows: still 2 <style> nodes!
  theme_atom.set(Some(s_theme_b))
  r.check_eq_int(
    "rxlist-120: after theme switch still 2 <style> nodes",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_int(
    "rxlist-120: old s_theme_a ref_count == 0",
    mgr.ref_count(s_theme_a.class_name),
    0,
  )
  r.check_eq_int(
    "rxlist-120: new s_theme_b ref_count == 120",
    mgr.ref_count(s_theme_b.class_name),
    120,
  )
  r.check_eq_str(
    "rxlist-120: row 0 updated theme_b color",
    js_computed_style(rows[0], "color"),
    "rgb(200, 50, 10)",
  )
  r.check_eq_str(
    "rxlist-120: row 60 updated theme_b color",
    js_computed_style(rows[60], "color"),
    "rgb(200, 50, 10)",
  )

  // Enable Computed highlight across all 120 rows -> 3 <style> nodes
  hi_flag.set(true)
  r.check_eq_int(
    "rxlist-120: highlight enabled -> 3 <style> nodes",
    js_count_dynamic_styles(),
    3,
  )
  r.check_eq_int(
    "rxlist-120: s_highlight ref_count == 120",
    mgr.ref_count(s_highlight.class_name),
    120,
  )
  r.check_eq_str(
    "rxlist-120: row 119 highlight bg",
    js_computed_style(rows[119], "background-color"),
    "rgb(255, 250, 200)",
  )

  // Partial delete: splice 70 rows -> 50 remain, all 3 <style> nodes stay active
  ignore(items.splice(0, 70))
  let rows_50 = app.query_selector_all("li[data-row]")
  r.check_eq_int(
    "rxlist-120: 50 rows remain after splice",
    rows_50.length(),
    50,
  )
  r.check_eq_int(
    "rxlist-120: partial delete keeps 3 <style> nodes active",
    js_count_dynamic_styles(),
    3,
  )
  r.check_eq_int(
    "rxlist-120: s_static ref_count == 50",
    mgr.ref_count(s_static.class_name),
    50,
  )
  r.check_eq_int(
    "rxlist-120: s_theme_b ref_count == 50",
    mgr.ref_count(s_theme_b.class_name),
    50,
  )
  r.check_eq_int(
    "rxlist-120: s_highlight ref_count == 50",
    mgr.ref_count(s_highlight.class_name),
    50,
  )
  r.check_eq_str(
    "rxlist-120: surviving row keeps theme_b color",
    js_computed_style(rows_50[0], "color"),
    "rgb(200, 50, 10)",
  )

  // Disable Computed highlight -> drops to 2 <style> nodes
  hi_flag.set(false)
  r.check_eq_int(
    "rxlist-120: highlight disabled -> 2 <style> nodes",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_int(
    "rxlist-120: s_highlight ref_count == 0",
    mgr.ref_count(s_highlight.class_name),
    0,
  )

  // Clear entire list -> 0 <style> nodes & clean StyleRetainedDiagnostics
  items.clear()
  r.check_eq_int(
    "rxlist-120: after clear() 0 <style> nodes in DOM",
    js_count_dynamic_styles(),
    0,
  )
  r.check(
    "rxlist-120: after clear() StyleRetainedDiagnostics is clean",
    mgr.diagnostics().is_clean(),
  )

  // Re-add 5 rows -> styles re-inject cleanly
  items.push_all([200, 201, 202, 203, 204])
  r.check_eq_int(
    "rxlist-120: after re-push 2 <style> nodes restored",
    js_count_dynamic_styles(),
    2,
  )
  r.check_eq_int(
    "rxlist-120: s_theme_b ref_count == 5",
    mgr.ref_count(s_theme_b.class_name),
    5,
  )
  let row_200 = app.query_selector("li[data-row='200']").unwrap()
  r.check_eq_str(
    "rxlist-120: re-pushed row color",
    js_computed_style(row_200, "color"),
    "rgb(200, 50, 10)",
  )

  root.destroy()
  hi_comp.dispose()
  hi_flag.dispose()
  theme_atom.dispose()
  items.dispose()
  r.check_all_clean("rxlist-120: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_multi_tier_cascade_invariance(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  // Case 6a: css_layers (tier 0 blue < tier 1 green < tier 2 red)
  // Mount tier 2 FIRST, then mount tier 0 & tier 1 LATER, then toggle tier 0 off & back on
  let layers = @style.css_layers([
    [@style.prop("color", "rgb(10, 10, 200)")],
    [@style.prop("color", "rgb(20, 180, 20)")],
    [@style.prop("color", "rgb(220, 30, 30)")],
  ])
  let s_t0 = layers[0]
  let s_t1 = layers[1]
  let s_t2 = layers[2]

  let show_low_tiers = @delta.atom(rt, false)
  let t0_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(rt, None)

  let root = @core.create_root(rt, app)
  root.render(
    @core.div()
    ..children([
      @core.component(fn(_ctx) {
        @core.div()
        ..id("cascade-target")
        ..apply_fn(@style_dom.apply_style(rt, s_t2, manager=mgr))
        ..apply_fn(@style_dom.apply_rx_style_atom(rt, t0_atom, manager=mgr))
        ..text("target")
        .to_view()
      }),
      @core.show(fn() { show_low_tiers.get() }, fn() {
        @core.div()
        ..id("low-holder")
        ..apply_fn(@style_dom.apply_styles(rt, [s_t1, s_t0], manager=mgr))
        ..text("low")
        .to_view()
      }),
    ])
    .to_view(),
  )

  let target = app.query_selector("#cascade-target").unwrap()
  r.check_eq_str(
    "cascade: initially only tier 2 active -> red",
    js_computed_style(target, "color"),
    "rgb(220, 30, 30)",
  )

  // Now activate tier 1 & tier 0 AFTER tier 2 was already in <head>
  show_low_tiers.set(true)
  t0_atom.set(Some(s_t0))
  r.check_eq_str(
    "cascade: DOM <style> order in <head> is strictly [tier0, tier1, tier2]",
    js_head_dynamic_style_classes(),
    s_t0.class_name + "," + s_t1.class_name + "," + s_t2.class_name,
  )
  r.check_eq_str(
    "cascade: target still red (tier 2 overrides late-mounted tier 0)",
    js_computed_style(target, "color"),
    "rgb(220, 30, 30)",
  )
  let low_holder = app.query_selector("#low-holder").unwrap()
  r.check_eq_str(
    "cascade: low-holder is green (tier 1 overrides tier 0 even though applied as [t1, t0])",
    js_computed_style(low_holder, "color"),
    "rgb(20, 180, 20)",
  )

  // Unmount tier 0 completely (ref_count -> 0) then re-acquire tier 0 (re-evaluation/re-insertion)
  show_low_tiers.set(false)
  t0_atom.set(None)
  r.check_eq_int(
    "cascade: tier 0 released to 0",
    mgr.ref_count(s_t0.class_name),
    0,
  )
  r.check_eq_int(
    "cascade: tier 1 released to 0",
    mgr.ref_count(s_t1.class_name),
    0,
  )
  t0_atom.set(Some(s_t0))
  r.check_eq_str(
    "cascade: re-inserted tier 0 placed BEFORE tier 2 in <head>",
    js_head_dynamic_style_classes(),
    s_t0.class_name + "," + s_t2.class_name,
  )
  r.check_eq_str(
    "cascade: target STILL red after tier 0 re-evaluation",
    js_computed_style(target, "color"),
    "rgb(220, 30, 30)",
  )

  root.destroy()
  show_low_tiers.dispose()
  t0_atom.dispose()
  r.check_all_clean("cascade-6a: full zero-residual cleanup", rt, mgr)

  // Case 6b: Same declarations in opposite layer order [A, B] vs [B, A] simultaneously
  let decl_red = [@style.prop("color", "rgb(255, 0, 0)")]
  let decl_blue = [@style.prop("color", "rgb(0, 0, 255)")]
  let ab = @style.css_layers([decl_red, decl_blue])
  let ba = @style.css_layers([decl_blue, decl_red])

  let root_b = @core.create_root(rt, app)
  root_b.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..children([
        @core.div()
        ..id("ab-el")
        ..apply_fn(@style_dom.apply_styles(rt, ab, manager=mgr))
        ..text("ab")
        .to_view(),
        @core.div()
        ..id("ba-el")
        ..apply_fn(@style_dom.apply_styles(rt, ba, manager=mgr))
        ..text("ba")
        .to_view(),
      ])
      .to_view()
    }),
  )

  let ab_el = app.query_selector("#ab-el").unwrap()
  let ba_el = app.query_selector("#ba-el").unwrap()
  r.check_eq_str(
    "cascade-6b: [red, blue] -> blue wins",
    js_computed_style(ab_el, "color"),
    "rgb(0, 0, 255)",
  )
  r.check_eq_str(
    "cascade-6b: [blue, red] -> red wins simultaneously",
    js_computed_style(ba_el, "color"),
    "rgb(255, 0, 0)",
  )
  root_b.destroy()
  r.check_all_clean("cascade-6b: full zero-residual cleanup", rt, mgr)

  // Case 6c: Same order_tier=0, order_sub=0 (direct) vs order_sub=1 (pure nested)
  // Create pure-nested parent FIRST, then direct child SECOND -> direct must sort BEFORE pure-nested
  let s_parent_nested = @style.css(
    [@style.nest("& .sub-child", [@style.prop("color", "rgb(180, 0, 180)")])],
    order_tier=0,
  )
  let s_child_direct = @style.css(
    [@style.prop("color", "rgb(0, 150, 150)")],
    order_tier=0,
  )
  r.check_eq_int(
    "cascade-6c: s_child_direct order_sub == 0",
    s_child_direct.order_sub,
    0,
  )
  r.check_eq_int(
    "cascade-6c: s_parent_nested order_sub == 1",
    s_parent_nested.order_sub,
    1,
  )

  let show_child = @delta.atom(rt, false)
  let root_c = @core.create_root(rt, app)
  root_c.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("sub-parent")
      ..apply_fn(@style_dom.apply_style(rt, s_parent_nested, manager=mgr))
      ..child(
        @core.show(fn() { show_child.get() }, fn() {
          @core.span()
          ..class("sub-child")
          ..id("sub-child")
          ..apply_fn(@style_dom.apply_style(rt, s_child_direct, manager=mgr))
          ..text("child")
          .to_view()
        }),
      )
      .to_view()
    }),
  )

  show_child.set(true)
  let sub_child = app.query_selector("#sub-child").unwrap()
  r.check_eq_str(
    "cascade-6c: direct (order_sub=0) inserted BEFORE pure-nested (order_sub=1)",
    js_head_dynamic_style_classes(),
    s_child_direct.class_name + "," + s_parent_nested.class_name,
  )
  r.check_eq_str(
    "cascade-6c: parent pure-nested rule wins over child direct rule",
    js_computed_style(sub_child, "color"),
    "rgb(180, 0, 180)",
  )

  root_c.destroy()
  show_child.dispose()
  r.check_all_clean("cascade-6c: full zero-residual cleanup", rt, mgr)
}
