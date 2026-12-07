///|
#derive(Eq, Hash)
priv struct AppItem {
  id : Int32
  title : String
}

///|
fn ssr_render_checked(
  r : Runner,
  label : String,
  rt : @delta.Runtime,
  view : @facet.ViewNode,
) -> @facet.SsrResult {
  @facet.render_to_string(rt, view) catch {
    @facet.SsrError::InvalidPortalKey(k) => {
      r.check(label + ": unexpected InvalidPortalKey(" + k + ")", false)
      { html: "", styles: "", portals: Map([]), }
    }
    @facet.SsrError::DuplicatePortalKey(k) => {
      r.check(label + ": unexpected DuplicatePortalKey(" + k + ")", false)
      { html: "", styles: "", portals: Map([]), }
    }
    @facet.SsrError::RawTextTerminator(tag~, payload_preview~) => {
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
    @facet.SsrError::UnsupportedRawTextChild(tag~) => {
      r.check(
        label + ": unexpected UnsupportedRawTextChild(" + tag + ")",
        false,
      )
      { html: "", styles: "", portals: Map([]), }
    }
  }
}

///|
/// Pure function component demonstrating named optional slots (`header?`, `footer?`)
/// and zero-overhead builder `Modifier` (`modify?`), wrapped in `@facet.component`
/// to enforce Run-Once execution semantics.
fn card_shell(
  title : String,
  body : @facet.ViewNode,
  card_style : @facet.StyleSheetEntry,
  header? : @facet.ViewNode,
  footer? : @facet.ViewNode,
  modify? : (@facet.ElementBuilder) -> Unit,
  render_count : Ref[Int32],
) -> @facet.ViewNode {
  @facet.component(name="CardShell", fn(ctx) {
    render_count.val = render_count.val + 1
    @facet.section()
    ..id("iso-card")
    ..class("card-base")
    ..apply_fn(@facet.apply_style(ctx.runtime(), card_style))
    ..apply(modify)
    ..child(@facet.span()..id("card-title")..text(title).to_view())
    ..child_opt(header)
    ..child(@facet.div()..id("card-body")..child(body).to_view())
    ..child_opt(footer)
    .to_view()
  })
}

///|
/// Full 7-module isomorphic integration test (`FullIsomorphicApp`):
/// 1. Pure function component with named optional slots + Modifier (strict Run-Once)
/// 2. Content-addressed `css(...)` styles (`&:hover`, `& > span`, `@media`) + zero-flicker SSR style claim
/// 3. `Portal` (SSR bucket export + Hydrate claim + interactive updates)
/// 4. `Context` (propagated to deep child component AND Portal subtree)
/// 5. Native `<input>` & `<select>` strong-typed `@delta.Atom[String]` two-way bindings
/// 6. `RxDOMSize` (zero SSR leak, Hydrate initial read, real ResizeObserver update)
/// 7. `@delta.create_single_selection` (O(1) strictly 2-row update on highlight switch)
fn test_full_isomorphic_app(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_app_and_portal()

  // Shared reactive model owned by the test root
  let username = @delta.atom(rt, "alice")
  let role = @delta.atom(rt, "engineer")
  let form_summary = @delta.computed(rt, fn() {
    username.get() + "@" + role.get()
  })
  let portal_clicks = @delta.atom(rt, 0)

  let initial_items : Array[AppItem] = [
    { id: 1, title: "Alpha", },
    { id: 2, title: "Beta", },
    { id: 3, title: "Gamma", },
    { id: 4, title: "Delta", },
    { id: 5, title: "Epsilon", },
  ]
  let items = @delta.rx_list(rt, initial_items)
  let selected : @delta.Atom[AppItem?] = @delta.atom(rt, Some(initial_items[0]))
  let item_pairs = @delta.create_single_selection(items, selected)

  let theme_ctx : @facet.Context[String] = @facet.create_context("light")

  // Content-addressed styles with pseudo-class, nested child selector, and @media query
  let card_style = @facet.css([
    @facet.prop("color", "rgb(18, 52, 86)"),
    @facet.prop_int("padding", 12),
    @facet.nest("&:hover", [@facet.prop("color", "rgb(200, 40, 20)")]),
    @facet.nest("& > span", [@facet.prop("letter-spacing", "2px")]),
    @facet.media("(min-width: 600px)", [
      @facet.prop_int("border-radius", 14),
      @facet.prop("background-color", "rgb(240, 248, 255)"),
    ]),
  ])
  let portal_style = @facet.css([
    @facet.prop("color", "rgb(110, 20, 140)"),
    @facet.nest("&:hover", [@facet.prop("color", "rgb(180, 30, 180)")]),
  ])

  let card_renders : Ref[Int32] = Ref(0)
  let deep_ctx_renders : Ref[Int32] = Ref(0)
  let portal_comp_renders : Ref[Int32] = Ref(0)
  let selection_eval_count : Ref[Int32] = Ref(0)
  let mut active_box_size : @facet.RxDOMSize? = None

  let make_app_view = fn() -> @facet.ViewNode {
    let deep_context_badge = @facet.component(name="DeepContextBadge", fn(ctx) {
      deep_ctx_renders.val = deep_ctx_renders.val + 1
      let theme = ctx.use_context(theme_ctx)
      @facet.span()..id("ctx-deep-theme")..text(theme).to_view()
    })

    let measured_panel = @facet.component(name="MeasuredPanel", fn(_ctx) {
      let box_size = @facet.RxDOMSize::new(rt)
      active_box_size = Some(box_size)
      @facet.div()
      ..id("measured-wrap")
      ..children([
        @facet.span()
        ..id("size-readout")
        ..rx_text_fn(fn() {
          match box_size.get() {
            Some(sz) =>
              sz.width.to_int().to_string() +
              "x" +
              sz.height.to_int().to_string()
            None => "pending"
          }
        })
        .to_view(),
        @facet.div()
        ..id("measured-box")
        ..style("width", "140px")
        ..style("height", "60px")
        ..style("box-sizing", "border-box")
        ..apply_fn(box_size.bind_el())
        ..text("resizable")
        .to_view(),
      ])
      .to_view()
    })

    let form_panel = @facet.div()
      ..id("form-panel")
      ..children([
        @facet.input()
        ..id("user-input")
        ..input_type("text")
        ..rx_value(username)
        ..on_input(fn(ev) { username.set(ev.target_value()) })
        .to_view(),
        @facet.select()
        ..id("role-select")
        ..rx_value(role)
        ..on_change(fn(ev) { role.set(ev.target_value()) })
        ..children([
          @facet.option()..value("engineer")..text("Engineer").to_view(),
          @facet.option()..value("designer")..text("Designer").to_view(),
          @facet.option()..value("architect")..text("Architect").to_view(),
        ])
        .to_view(),
        @facet.span()
        ..id("form-summary")
        ..rx_text_computed(form_summary)
        .to_view(),
      ])
      .to_view()

    let selection_panel = @facet.ul()
      ..id("selection-list")
      ..rx_list(item_pairs, fn(pair) {
        let (item, is_sel) = pair
        @facet.li()
        ..id("sel-row-" + item.id.to_string())
        ..rx_class_fn(fn() {
          selection_eval_count.val = selection_eval_count.val + 1
          if is_sel.get() {
            "row-item row-selected"
          } else {
            "row-item"
          }
        })
        ..on_click(fn(_) { selected.set(Some(item)) })
        ..text(item.title)
        .to_view()
      })
      .to_view()

    let portal_node = @facet.portal_to_id(
      "portal-root",
      @facet.component(name="PortalPanel", fn(ctx) {
        portal_comp_renders.val = portal_comp_renders.val + 1
        let portal_theme = ctx.use_context(theme_ctx)
        @facet.div()
        ..id("portal-panel")
        ..apply_fn(@facet.apply_style(ctx.runtime(), portal_style))
        ..children([
          @facet.span()..id("ctx-portal-theme")..text(portal_theme).to_view(),
          @facet.span()
          ..id("portal-count")
          ..rx_text_int(portal_clicks)
          .to_view(),
          @facet.button()
          ..id("portal-inc-btn")
          ..on_click(fn(_) { portal_clicks.set(portal_clicks.peek() + 1) })
          ..text("Inc Portal")
          .to_view(),
        ])
        .to_view()
      }),
    )

    let body = @facet.div()
      ..id("app-content")
      ..children([
        deep_context_badge, form_panel, measured_panel, selection_panel, portal_node,
      ])
      .to_view()

    theme_ctx.provide(
      "ocean-dark",
      card_shell(
        "FullIsomorphicApp",
        body,
        card_style,
        header=@facet.header()
          ..id("card-header-slot")
          ..text("Header Slot")
          .to_view(),
        footer=@facet.footer()
          ..id("card-footer-slot")
          ..rx_text_int(portal_clicks)
          .to_view(),
        modify=fn(b) {
          b..attr("data-modified", "yes")..class("card-modified") |> ignore
        },
        card_renders,
      ),
    )
  }

  // ===== Phase 1: SSR render_to_string & zero-leak check =====
  let delta_before_ssr = rt.diagnostics()
  let t_ssr_start = js_perf_now()
  let ssr_res = ssr_render_checked(r, "ssr", rt, make_app_view())
  let t_ssr_ms = js_perf_now() - t_ssr_start
  r.add_metric("full_isomorphic_ssr=" + js_format_ms(t_ssr_ms))
  let delta_after_ssr = rt.diagnostics()
  r.check_eq_int("ssr_card_rendered_once", card_renders.val, 1)
  r.check_eq_int("ssr_deep_ctx_rendered_once", deep_ctx_renders.val, 1)
  r.check_eq_int("ssr_portal_comp_rendered_once", portal_comp_renders.val, 1)

  // SSR created & auto-disposed RxDOMSize + temporary component scopes with zero @delta/dom_state leak
  r.check_eq_int(
    "ssr_delta_atoms_unchanged",
    delta_after_ssr.active_atoms,
    delta_before_ssr.active_atoms,
  )
  r.check_eq_int(
    "ssr_delta_effects_unchanged",
    delta_after_ssr.active_effects,
    delta_before_ssr.active_effects,
  )
  r.check_eq_int(
    "ssr_delta_scopes_unchanged",
    delta_after_ssr.active_scopes,
    delta_before_ssr.active_scopes,
  )
  r.check("ssr_dom_state_clean", @facet.get_dom_state_diagnostics().is_clean())
  r.check("ssr_style_manager_clean", @facet.get_style_diagnostics().is_clean())
  r.check("ssr_html_has_slots", ssr_res.html.contains("card-header-slot"))
  r.check(
    "ssr_html_has_modifier_attr",
    ssr_res.html.contains("data-modified=\"yes\""),
  )
  r.check("ssr_html_has_context", ssr_res.html.contains("ocean-dark"))
  r.check("ssr_html_has_form_summary", ssr_res.html.contains("alice@engineer"))
  r.check("ssr_html_has_pending_size", ssr_res.html.contains("pending"))
  r.check(
    "ssr_styles_has_card_rule",
    ssr_res.styles.contains(card_style.css_text),
  )
  r.check("ssr_styles_has_hover", ssr_res.styles.contains(":hover"))
  r.check(
    "ssr_styles_has_media",
    ssr_res.styles.contains("@media (min-width: 600px)"),
  )

  let portal_payload = ssr_res.portals.get("portal-root").unwrap()
  r.check("ssr_portal_has_context", portal_payload.html.contains("ocean-dark"))
  r.check(
    "ssr_portal_has_style",
    portal_payload.styles.contains(portal_style.css_text),
  )

  // ===== Phase 2: Inject SSR HTML & <style data-facet-ssr>, capture pre-hydrate DOM refs =====
  js_inject_ssr_style_in_head(ssr_res.styles)
  app.set_inner_html(ssr_res.html)
  portal_root.set_inner_html(portal_payload.html)
  js_prepend_ssr_style_in_id("portal-root", portal_payload.styles)

  let pre_card = app.query_selector("#iso-card").unwrap()
  let pre_title = app.query_selector("#card-title").unwrap()
  let pre_header = app.query_selector("#card-header-slot").unwrap()
  let pre_footer = app.query_selector("#card-footer-slot").unwrap()
  let pre_deep_ctx = app.query_selector("#ctx-deep-theme").unwrap()
  let pre_input = app.query_selector("#user-input").unwrap()
  let pre_select = app.query_selector("#role-select").unwrap()
  let pre_summary = app.query_selector("#form-summary").unwrap()
  let pre_readout = app.query_selector("#size-readout").unwrap()
  let pre_measured_box = app.query_selector("#measured-box").unwrap()
  let pre_rows : Array[@facet.DomElement] = [
    app.query_selector("#sel-row-1").unwrap(),
    app.query_selector("#sel-row-2").unwrap(),
    app.query_selector("#sel-row-3").unwrap(),
    app.query_selector("#sel-row-4").unwrap(),
    app.query_selector("#sel-row-5").unwrap(),
  ]
  let pre_portal_panel = portal_root.query_selector("#portal-panel").unwrap()
  let pre_portal_ctx = portal_root.query_selector("#ctx-portal-theme").unwrap()
  let pre_portal_count = portal_root.query_selector("#portal-count").unwrap()
  let pre_portal_btn = portal_root.query_selector("#portal-inc-btn").unwrap()

  // Reset counters before client hydration
  card_renders.val = 0
  deep_ctx_renders.val = 0
  portal_comp_renders.val = 0
  selection_eval_count.val = 0
  active_box_size = None

  // ===== Phase 3: hydrate_root_with_styles & verify 0 mismatch + 100% node identity =====
  let mut mismatches : Int32 = 0
  let mismatch_details : Array[String] = []
  let opts = @facet.HydrateOptions::new(
    portals=Map([("portal-root", portal_root)]),
    on_mismatch=fn(m) {
      mismatches = mismatches + 1
      mismatch_details.push(m.kind.name() + ":" + m.expected + "!=" + m.actual)
    },
  )
  let t_hydrate_start = js_perf_now()
  let root = @facet.hydrate_root_with_styles(
    rt,
    app,
    make_app_view(),
    options=opts,
  )
  let t_hydrate_ms = js_perf_now() - t_hydrate_start
  r.add_metric("full_isomorphic_hydrate=" + js_format_ms(t_hydrate_ms))

  // Verify live retained diagnostics are actively tracking mounted resources
  let live_facet_diag = @facet.get_retained_diagnostics(rt)
  r.check("live_facet_hosts_nonzero", live_facet_diag.total_active_hosts > 0)
  r.check(
    "live_facet_listeners_nonzero",
    live_facet_diag.dom_listeners_active > 0,
  )
  let live_dom_state_diag = @facet.get_dom_state_diagnostics()
  r.check_eq_int(
    "live_dom_state_instances",
    live_dom_state_diag.active_instances,
    1,
  )
  r.check_eq_int(
    "live_dom_state_resize_targets",
    live_dom_state_diag.active_resize_targets,
    1,
  )
  r.check_eq_int(
    "live_dom_state_resize_observers",
    live_dom_state_diag.active_resize_observers,
    1,
  )

  r.check_eq_int("hydrate_zero_mismatches", mismatches, 0)
  if mismatches > 0 {
    r.check("hydrate_mismatch_details:" + mismatch_details.join(";"), false)
  }
  r.check_eq_int("hydrate_card_rendered_once", card_renders.val, 1)
  r.check_eq_int("hydrate_deep_ctx_rendered_once", deep_ctx_renders.val, 1)
  r.check_eq_int(
    "hydrate_portal_comp_rendered_once",
    portal_comp_renders.val,
    1,
  )

  // 100% DOM element reference identity across every key node in main tree + Portal
  let post_card = app.query_selector("#iso-card").unwrap()
  let post_title = app.query_selector("#card-title").unwrap()
  let post_header = app.query_selector("#card-header-slot").unwrap()
  let post_footer = app.query_selector("#card-footer-slot").unwrap()
  let post_deep_ctx = app.query_selector("#ctx-deep-theme").unwrap()
  let post_input = app.query_selector("#user-input").unwrap()
  let post_select = app.query_selector("#role-select").unwrap()
  let post_summary = app.query_selector("#form-summary").unwrap()
  let post_readout = app.query_selector("#size-readout").unwrap()
  let post_measured_box = app.query_selector("#measured-box").unwrap()
  let post_portal_panel = portal_root.query_selector("#portal-panel").unwrap()
  let post_portal_ctx = portal_root.query_selector("#ctx-portal-theme").unwrap()
  let post_portal_count = portal_root.query_selector("#portal-count").unwrap()
  let post_portal_btn = portal_root.query_selector("#portal-inc-btn").unwrap()

  r.check("id_card", pre_card.same_element(post_card))
  r.check("id_title", pre_title.same_element(post_title))
  r.check("id_header", pre_header.same_element(post_header))
  r.check("id_footer", pre_footer.same_element(post_footer))
  r.check("id_deep_ctx", pre_deep_ctx.same_element(post_deep_ctx))
  r.check("id_input", pre_input.same_element(post_input))
  r.check("id_select", pre_select.same_element(post_select))
  r.check("id_summary", pre_summary.same_element(post_summary))
  r.check("id_readout", pre_readout.same_element(post_readout))
  r.check("id_measured_box", pre_measured_box.same_element(post_measured_box))
  r.check("id_portal_panel", pre_portal_panel.same_element(post_portal_panel))
  r.check("id_portal_ctx", pre_portal_ctx.same_element(post_portal_ctx))
  r.check("id_portal_count", pre_portal_count.same_element(post_portal_count))
  r.check("id_portal_btn", pre_portal_btn.same_element(post_portal_btn))
  for i = 0; i < 5; i = i + 1 {
    let post_row = app
      .query_selector("#sel-row-" + (i + 1).to_string())
      .unwrap()
    r.check(
      "id_sel_row_" + (i + 1).to_string(),
      pre_rows[i].same_element(post_row),
    )
  }

  // ===== Phase 4: Verify SSR style claim (zero duplicate dynamic <style>) & computed CSS =====
  r.check_eq_int("style_zero_duplicate_dynamic", js_count_dynamic_styles(), 0)
  r.check_eq_int("style_two_claimed_ssr_nodes", js_count_ssr_styles(), 2)
  let live_style_diag = @facet.get_style_diagnostics()
  r.check_eq_int(
    "style_diag_zero_dynamic_nodes",
    live_style_diag.active_dynamic_style_nodes,
    0,
  )
  r.check_eq_int(
    "style_diag_two_ssr_nodes",
    live_style_diag.active_ssr_style_nodes,
    2,
  )
  r.check_eq_str(
    "computed_card_color",
    js_computed_style(post_card, "color"),
    "rgb(18, 52, 86)",
  )
  r.check_eq_str(
    "computed_card_padding",
    js_computed_style(post_card, "padding-top"),
    "12px",
  )
  r.check_eq_str(
    "computed_card_media_radius",
    js_computed_style(post_card, "border-top-left-radius"),
    "14px",
  )
  r.check_eq_str(
    "computed_card_media_bg",
    js_computed_style(post_card, "background-color"),
    "rgb(240, 248, 255)",
  )
  r.check_eq_str(
    "computed_nested_span_letter_spacing",
    js_computed_style(post_title, "letter-spacing"),
    "2px",
  )
  r.check_eq_str(
    "computed_portal_color",
    js_computed_style(post_portal_panel, "color"),
    "rgb(110, 20, 140)",
  )
  r.check(
    "cssom_card_hover_rule_present",
    js_has_claimed_cssom_rule(
      card_style.class_name,
      ":hover",
      "color",
      "rgb(200, 40, 20)",
    ),
  )
  r.check(
    "cssom_portal_hover_rule_present",
    js_has_claimed_cssom_rule(
      portal_style.class_name,
      ":hover",
      "color",
      "rgb(180, 30, 180)",
    ),
  )

  // Verify slots, Modifier, and Context values in hydrated DOM
  r.check_eq_str(
    "modifier_attr_present",
    post_card.get_attribute("data-modified").unwrap_or(""),
    "yes",
  )
  r.check(
    "modifier_class_present",
    post_card.get_class_name().contains("card-modified"),
  )
  r.check_eq_str(
    "header_slot_text",
    post_header.as_node().text_content(),
    "Header Slot",
  )
  r.check_eq_str(
    "ctx_deep_text",
    post_deep_ctx.as_node().text_content(),
    "ocean-dark",
  )
  r.check_eq_str(
    "ctx_portal_text",
    post_portal_ctx.as_node().text_content(),
    "ocean-dark",
  )

  // ===== Phase 5: Interactive updates (Portal, Form two-way, SingleSelection O(1)) =====
  // 5a. Portal button click updates both Portal text and main card footer slot
  post_portal_btn.click()
  r.check_eq_int("portal_click_atom_1", portal_clicks.peek(), 1)
  r.check_eq_str(
    "portal_click_dom_1",
    post_portal_count.as_node().text_content(),
    "1",
  )
  r.check_eq_str(
    "main_footer_sync_1",
    post_footer.as_node().text_content(),
    "1",
  )
  post_portal_btn.click()
  r.check_eq_int("portal_click_atom_2", portal_clicks.peek(), 2)
  r.check_eq_str(
    "portal_click_dom_2",
    post_portal_count.as_node().text_content(),
    "2",
  )

  // 5b. Native <input> and <select> two-way @delta.Atom binding
  r.check_eq_str("input_init_val", post_input.get_input_value(), "alice")
  r.check_eq_str("select_init_val", post_select.get_input_value(), "engineer")

  post_input.set_input_value(Some("bob"))
  ignore(post_input.dispatch_simple_event("input", bubbles=true))
  r.check_eq_str("input_dom_to_atom", username.peek(), "bob")
  r.check_eq_str(
    "form_summary_after_input",
    post_summary.as_node().text_content(),
    "bob@engineer",
  )

  post_select.set_input_value(Some("architect"))
  // Framework event alias maps `on_change` -> DOM `input` event (matching browser `<select>` input/change sequence)
  ignore(post_select.dispatch_simple_event("input", bubbles=true))
  r.check_eq_str("select_dom_to_atom", role.peek(), "architect")
  r.check_eq_str(
    "form_summary_after_select",
    post_summary.as_node().text_content(),
    "bob@architect",
  )

  username.set("carol")
  role.set("designer")
  r.check_eq_str("input_atom_to_dom", post_input.get_input_value(), "carol")
  r.check_eq_str(
    "select_atom_to_dom",
    post_select.get_input_value(),
    "designer",
  )
  r.check_eq_str(
    "form_summary_after_atom",
    post_summary.as_node().text_content(),
    "carol@designer",
  )

  // 5c. @delta.create_single_selection O(1) strictly 2-row update verification
  r.check_eq_str(
    "sel_init_row1_selected",
    pre_rows[0].get_class_name(),
    "row-item row-selected",
  )
  r.check_eq_str(
    "sel_init_row3_unselected",
    pre_rows[2].get_class_name(),
    "row-item",
  )

  selection_eval_count.val = 0
  pre_rows[2].click()
  r.check_eq_int("sel_switch_1_strictly_2_rows", selection_eval_count.val, 2)
  r.check_eq_str("sel_after_1_row1", pre_rows[0].get_class_name(), "row-item")
  r.check_eq_str(
    "sel_after_1_row3",
    pre_rows[2].get_class_name(),
    "row-item row-selected",
  )

  selection_eval_count.val = 0
  pre_rows[4].click()
  r.check_eq_int("sel_switch_2_strictly_2_rows", selection_eval_count.val, 2)
  r.check_eq_str("sel_after_2_row3", pre_rows[2].get_class_name(), "row-item")
  r.check_eq_str(
    "sel_after_2_row5",
    pre_rows[4].get_class_name(),
    "row-item row-selected",
  )

  // ===== Phase 6: RxDOMSize initial measurement + real ResizeObserver update =====
  let box_size = active_box_size.unwrap()
  let init_sz = box_size.peek().unwrap()
  r.check_near("size_init_w", init_sz.width, 140.0, 1.0)
  r.check_near("size_init_h", init_sz.height, 60.0, 1.0)
  r.check_eq_str(
    "size_readout_init",
    post_readout.as_node().text_content(),
    "140x60",
  )

  // Resize the hydrated element and wait for real browser ResizeObserver delivery
  post_measured_box.set_style_property("width", "260px")
  post_measured_box.set_style_property("height", "95px")
  r.after_raf(2, fn() {
    let resized = box_size.peek().unwrap()
    r.check_near("size_resized_w", resized.width, 260.0, 1.0)
    r.check_near("size_resized_h", resized.height, 95.0, 1.0)
    r.check_eq_str(
      "size_readout_resized",
      post_readout.as_node().text_content(),
      "260x95",
    )

    // Component bodies must STILL have executed strictly ONCE across all interactions!
    r.check_eq_int("run_once_card_after_all", card_renders.val, 1)
    r.check_eq_int("run_once_deep_ctx_after_all", deep_ctx_renders.val, 1)
    r.check_eq_int("run_once_portal_comp_after_all", portal_comp_renders.val, 1)

    // ===== Phase 7: Teardown & strict 4-layer zero-residual assertion =====
    root.destroy()
    item_pairs.dispose()
    items.dispose()
    selected.dispose()
    form_summary.dispose()
    username.dispose()
    role.dispose()
    portal_clicks.dispose()

    r.check("rx_dom_size_destroyed_on_unmount", box_size.is_destroyed())
    r.check_four_layers_clean("after_full_isomorphic_destroy", rt)
    done()
  })
}

///|
/// Minimal direct `@facet.hydrate_root` entry-point verification (no styles),
/// confirming 0 mismatch, 100% node identity, interactive event update, and 4-layer clean teardown.
fn test_direct_hydrate_root_entry(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_app_and_portal()
  let count = @delta.atom(rt, 10)
  let comp_runs : Ref[Int32] = Ref(0)

  let make_view = fn() {
    @facet.component(name="DirectHydrateCounter", fn(_ctx) {
      comp_runs.val = comp_runs.val + 1
      @facet.div()
      ..id("direct-wrap")
      ..children([
        @facet.span()..id("direct-count")..rx_text_int(count).to_view(),
        @facet.button()
        ..id("direct-btn")
        ..on_click(fn(_) { count.set(count.peek() + 5) })
        ..text("+5")
        .to_view(),
      ])
      .to_view()
    })
  }

  let res = ssr_render_checked(r, "direct-ssr", rt, make_view())
  r.check_eq_int("direct_ssr_runs", comp_runs.val, 1)
  app.set_inner_html(res.html)

  let pre_wrap = app.query_selector("#direct-wrap").unwrap()
  let pre_count = app.query_selector("#direct-count").unwrap()
  let pre_btn = app.query_selector("#direct-btn").unwrap()

  comp_runs.val = 0
  let mut mismatches : Int32 = 0
  let opts = @facet.HydrateOptions::new(on_mismatch=fn(_m) {
    mismatches = mismatches + 1
  })
  let root = @facet.hydrate_root(rt, app, make_view(), options=opts)

  let post_wrap = app.query_selector("#direct-wrap").unwrap()
  let post_count = app.query_selector("#direct-count").unwrap()
  let post_btn = app.query_selector("#direct-btn").unwrap()

  r.check_eq_int("direct_zero_mismatches", mismatches, 0)
  r.check_eq_int("direct_hydrate_runs", comp_runs.val, 1)
  r.check("direct_id_wrap", pre_wrap.same_element(post_wrap))
  r.check("direct_id_count", pre_count.same_element(post_count))
  r.check("direct_id_btn", pre_btn.same_element(post_btn))

  post_btn.click()
  r.check_eq_int("direct_count_atom_15", count.peek(), 15)
  r.check_eq_str(
    "direct_count_dom_15",
    post_count.as_node().text_content(),
    "15",
  )
  r.check_eq_int("direct_still_run_once", comp_runs.val, 1)

  root.destroy()
  count.dispose()
  r.check_four_layers_clean("after_direct_hydrate_destroy", rt)
  done()
}
