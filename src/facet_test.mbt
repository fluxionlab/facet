///|
fn test_card(
  body : @facet.ViewNode,
  header? : @facet.ViewNode,
  footer? : @facet.ViewNode,
  modify? : (@facet.ElementBuilder) -> Unit,
) -> @facet.ViewNode {
  @facet.component(name="TestCard", fn(_ctx) {
    @facet.article()
    ..class("test-card")
    ..apply(modify)
    ..child_opt(header)
    ..child(body)
    ..child_opt(footer)
    |> @facet.view
  })
}

///|
test "facade version and delta runtime linkage" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let title = @delta.atom(rt, "facet")
    assert_eq(title.get(), "facet")
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_eq(@facet.version(), "0.1.0")
  assert_eq(@facet.delta_version(), "0.1.0")
}

///|
test "facade single-import core builders, svg, control flow, context, ref, reusable, and lazy" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let theme_ctx = @facet.create_context("light")
  let div_ref : @facet.Ref[@facet.DomElement] = @facet.create_ref()
  let rx_ref : @facet.RxRef[@facet.DomElement] = @facet.create_rx_ref(rt)
  let lazy_panel = @facet.lazy_component(
    name="LazyPanel",
    fn(_resolve, _reject) { () },
    fallback=fn(_err) { @facet.span()..text("Loading...") |> @facet.view },
  )
  let lazy_with = @facet.lazy_component_with(
    name="LazyWith",
    fn(_resolve, _reject) { () },
    fallback=fn(_err) { @facet.span()..text("Pending") |> @facet.view },
  )
  scope.with_scope(() => {
    let label = @delta.atom(rt, "hello")
    let opt_label : @delta.Atom[String?] = @delta.atom(rt, Some("opt"))
    let count = @delta.atom(rt, 3)
    let flag = @delta.atom(rt, true)
    let c_str = @delta.computed(rt, () => label.get() + "!")
    let c_opt : @delta.Computed[String?] = @delta.computed(rt, () => {
      opt_label.get()
    })
    let c_int = @delta.computed(rt, () => count.get() * 2)
    let c_bool = @delta.computed(rt, () => flag.get())
    let items = @delta.rx_list(rt, ["a", "b"])
    let views = @delta.rx_list(rt, [@facet.text("v1")])
    let reusable_badge = @facet.create_reusable(
      @facet.strong()..text("badge") |> @facet.view,
    )
    let tree = theme_ctx.provide(
      "midnight",
      test_card(
        @facet.div()
        ..ref_el(div_ref)
        ..rx_ref_el(rx_ref)
        ..children([
          @facet.fragment([
            @facet.atom_text(label),
            @facet.atom_text_opt(opt_label),
            @facet.atom_int_text(count),
            @facet.atom_bool_text(flag),
            @facet.computed_text(c_str),
            @facet.computed_text_opt(c_opt),
            @facet.computed_int_text(c_int),
            @facet.computed_bool_text(c_bool),
            @facet.fn_text(() => "fn-ok"),
            @facet.fn_text_opt(() => Some("fn-opt")),
            @facet.bool_text(false),
            @facet.empty(),
          ]),
          @facet.static_array([
            @facet.show(() => flag.get(), () => {
              @facet.em()..text("shown") |> @facet.view
            }),
            @facet.dynamic(() => {
              @facet.code()..text(@facet.use_context(theme_ctx)) |> @facet.view
            }),
          ]),
          @facet.ul()..rx_list_indexed(items, fn(item, idx) {
            @facet.li()..text("\{idx.peek()}:\{item}") |> @facet.view
          })
          |> @facet.view,
          @facet.rx_list_views(views),
          @facet.reusable(reusable_badge),
          lazy_panel.view(),
          lazy_with.view(42),
          @facet.svg()
          ..attr("viewBox", "0 0 10 10")
          ..children([
            @facet.g()..children([
              @facet.path()..attr("d", "M0 0") |> @facet.view,
              @facet.circle()..attr("r", "2") |> @facet.view,
              @facet.rect()..attr("width", "4") |> @facet.view,
              @facet.line()..attr("x1", "0") |> @facet.view,
              @facet.polyline()..attr("points", "0,0 1,1") |> @facet.view,
              @facet.polygon()..attr("points", "0,0 1,0 0,1") |> @facet.view,
              @facet.svg_text()..text("s") |> @facet.view,
            ])
            |> @facet.view,
          ])
          |> @facet.view,
        ])
        |> @facet.view,
        header=@facet.h2()..text("Top") |> @facet.view,
        footer=@facet.aside()..text("Bottom") |> @facet.view,
        modify=fn(el) { el.attr("data-kind", "facade-test") },
      ),
    )
    let res = @facet.render_to_string(rt, tree)
    assert_true(res.html.contains("data-kind=\"facade-test\""))
    assert_true(res.html.contains("midnight"))
    assert_true(res.html.contains("0:a"))
    assert_true(res.html.contains("1:b"))
    assert_true(res.html.contains("badge"))
    assert_true(res.html.contains("Loading..."))
    assert_true(res.html.contains("Pending"))
    assert_true(res.html.contains("<svg viewBox=\"0 0 10 10\">"))
    assert_true(res.html.contains("hello!"))
    assert_true(res.html.contains("6"))
    assert_false(res.html.contains("false"))
    assert_eq(div_ref.get() is None, true)
    assert_eq(rx_ref.peek() is None, true)
    reusable_badge.destroy()
  })
  rx_ref.dispose()
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "facade single-import ssr entry points, portals, and SsrError handling" {
  let rt = @delta.Runtime::new()
  let stateless : @facet.SsrResult = @facet.render_to_string_stateless(
    @facet.p()..text("stateless") |> @facet.view,
  )
  assert_true(stateless.html.contains("stateless"))

  let el_res : @facet.SsrResult = @facet.render_to_string_el(
    rt,
    @facet.div()
    ..child(
      @facet.portal(
        @facet.PortalTarget::ElementId("drawer"),
        @facet.span()..text("drawer-body") |> @facet.view,
      ),
    )
    ..child(
      @facet.portal_to_selector(
        "#toast",
        @facet.span()..text("toast-body") |> @facet.view,
      ),
    ),
  )
  let drawer : @facet.PortalSsrPayload = el_res.portals.get("drawer").unwrap()
  let toast : @facet.PortalSsrPayload = el_res.portals.get("toast").unwrap()
  assert_true(drawer.html.contains("drawer-body"))
  assert_true(toast.html.contains("toast-body"))

  // Verify suberror SsrError variants are matchable through @facet alone.
  let mut dup_key = ""
  let dup_view = @facet.div()
    ..child(@facet.portal_to_id("dup", @facet.text("1")))
    ..child(@facet.portal_to_id("dup", @facet.text("2")))
    |> @facet.view
  ignore(
    @facet.render_to_string(rt, dup_view) catch {
      @facet.SsrError::DuplicatePortalKey(k) => {
        dup_key = k
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected DuplicatePortalKey")
    },
  )
  assert_eq(dup_key, "dup")

  let mut invalid_caught = false
  let invalid_view = @facet.portal_to_selector(".no-id", @facet.text("x"))
  ignore(
    @facet.render_to_string(rt, invalid_view) catch {
      @facet.SsrError::InvalidPortalKey(_) => {
        invalid_caught = true
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected InvalidPortalKey")
    },
  )
  assert_true(invalid_caught)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "facade single-import content-addressed styles and style_dom in SSR" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let entry : @facet.StyleSheetEntry = @facet.css([
    @facet.prop("display", "grid"),
    @facet.prop_int("gap", 8),
    @facet.prop_num("opacity", 0.9),
    @facet.prop_opt("cursor", Some("pointer")),
    @facet.prop_list("background", ["red", "linear-gradient(red, blue)"]),
    @facet.prop_unit("width", 50.0, "%"),
    @facet.prop_unit_int("margin", 2, "rem"),
    @facet.when(true, [@facet.prop("color", "navy")]),
    @facet.group([@facet.prop("box-sizing", "border-box")]),
    @facet.nest("&:hover", [@facet.prop("opacity", "1")]),
    @facet.media("(min-width: 640px)", [@facet.prop_int("gap", 16)]),
    @facet.at_rule("@supports (display: grid)", [@facet.prop("display", "grid")]),
    @facet.keyframes([
      ("from", [@facet.prop("opacity", "0")]),
      ("to", [@facet.prop("opacity", "1")]),
    ]),
  ])
  assert_true(entry.class_name.has_prefix(@facet.CONTENT_STYLE_ID_PREFIX))
  assert_true(
    @facet.content_style_id(entry.css_text).has_prefix(
      @facet.CONTENT_STYLE_ID_PREFIX,
    ),
  )
  assert_true(@facet.hash_style_content("color:red").length() > 0)
  let order : @facet.StyleSheetOrder = @facet.style_sheet_order(entry)
  assert_eq(order.class_name, entry.class_name)

  let layers = @facet.css_layers([
    [@facet.prop("color", "black")],
    [@facet.prop("color", "blue")],
  ])
  assert_eq(layers.length(), 2)

  scope.with_scope(() => {
    let active_style : @delta.Atom[@facet.StyleSheetEntry?] = @delta.atom(
      rt,
      Some(layers[0]),
    )
    let computed_style : @delta.Computed[@facet.StyleSheetEntry?] = @delta.computed(
      rt,
      () => Some(layers[1]),
    )
    let view = @facet.component(name="StyledHost", fn(ctx) {
      let _h = @facet.use_style(ctx.runtime(), entry)
      @facet.div()
      ..apply_fn(@facet.apply_style(ctx.runtime(), entry))
      ..apply_fn(@facet.apply_styles(ctx.runtime(), layers))
      ..apply_fn(@facet.apply_rx_style(ctx.runtime(), () => active_style.get()))
      ..apply_fn(@facet.apply_rx_style_atom(ctx.runtime(), active_style))
      ..apply_fn(@facet.apply_rx_style_computed(ctx.runtime(), computed_style))
      ..text("styled")
      |> @facet.view
    })
    let res = @facet.render_to_string(rt, view)
    assert_true(res.html.contains(entry.class_name))
    assert_true(res.styles.contains(":hover"))
    assert_true(res.styles.contains("@media (min-width: 640px)"))
    assert_true(res.styles.contains("@keyframes"))
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(@facet.get_style_diagnostics().is_clean())
}

///|
test "facade single-import dom_state lifecycle and four-layer diagnostics" {
  @facet.reset_dom_state_diagnostics()
  @facet.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let size = @facet.RxDOMSize::new(rt)
    let rect = @facet.RxDOMRect::new(rt, trigger=@facet.RectTrigger::Manual)
    let scroll = @facet.RxDOMScroll::new(rt)
    let focus = @facet.RxDOMFocus::new(rt)
    let hover = @facet.RxDOMHover::new(rt)
    let inter = @facet.RxDOMIntersection::new(
      rt,
      options=@facet.IntersectionOptions::default(),
      trigger=@facet.IntersectionTrigger::ObserverOnly,
    )
    let diag_live : @facet.DomStateDiagnostics = @facet.get_dom_state_diagnostics()
    assert_eq(diag_live.active_instances, 6)
    let view = @facet.div()
      ..apply_fn(size.bind_el())
      ..apply_fn(rect.bind_el())
      ..apply_fn(scroll.bind_el())
      ..apply_fn(focus.bind_el())
      ..apply_fn(hover.bind_el())
      ..apply_fn(inter.bind_el())
      ..text("measured")
      |> @facet.view
    let res = @facet.render_to_string(rt, view)
    assert_true(res.html.contains("measured"))
  })
  scope.dispose()
  let dom_diag = @facet.get_dom_state_diagnostics()
  let style_diag : @facet.StyleRetainedDiagnostics = @facet.get_style_diagnostics()
  let core_diag : @facet.RetainedDiagnosticsSnapshot = @facet.get_retained_diagnostics(
    rt,
  )
  assert_true(dom_diag.is_clean())
  assert_true(style_diag.is_clean())
  assert_true(core_diag.is_clean())
  assert_eq(core_diag.active_hosts_of(@facet.HostKind::CompactElementHost), 0)
  assert_true(rt.diagnostics().is_clean())
  @facet.disable_retained_diagnostics()
}

///|
test "facade single-import browser dom, hydration, and style handoff type contracts" {
  let rt = @delta.Runtime::new()
  let _browser_api_contract : (@facet.DomElement, @facet.DomElement) -> Unit = fn(
    container,
    portal_el,
  ) {
    let _body : @facet.DomElement? = @facet.document_body()
    let _by_id : @facet.DomElement? = @facet.get_element_by_id("app")
    let _node : @facet.DomNode = container.as_node()
    let _target : @facet.DomTarget = @facet.DomTarget::Element(container)
    let _ev_trigger = @facet.RectEventTrigger::new(
      @facet.RectEventTarget::Window,
      "resize",
    )
    let root = @facet.create_root(rt, container)
    let view = @facet.div()..child(
        @facet.portal_to_element(portal_el, @facet.text("p")),
      )
      |> @facet.view
    root.render(view)
    let opts = @facet.HydrateOptions::new(portals={ "p": portal_el }, on_mismatch=fn(
      m : @facet.HydrationMismatch,
    ) {
      let _is_tag = m.kind == @facet.HydrationMismatchKind::TagMismatch
      ignore(_is_tag)
    })
    let _h1 = @facet.hydrate_root(rt, container, view, options=opts)
    let _h2 = @facet.hydrate_root_el(rt, container, @facet.div(), options=opts)
    @facet.hydrate_into_root(root, view, options=opts)
    let mgr : @facet.StyleManager = @facet.default_style_manager()
    let _claimed = @facet.claim_ssr_styles(containers=[portal_el], manager=mgr)
    let _handed = @facet.finish_ssr_handoff(manager=mgr)
    let _hs1 = @facet.hydrate_root_with_styles(
      rt,
      container,
      view,
      options=opts,
      extra_containers=[portal_el],
      manager=mgr,
    )
    let _hs2 = @facet.hydrate_root_el_with_styles(
      rt,
      container,
      @facet.div(),
      options=opts,
      extra_containers=[portal_el],
      manager=mgr,
    )
    @facet.hydrate_into_root_with_styles(
      root,
      view,
      options=opts,
      extra_containers=[portal_el],
      manager=mgr,
    )
    root.destroy()
  }
  ignore(_browser_api_contract)
  // Verify diagnostics toggles are exposed and restorable
  let prev_diag = @facet.is_diagnostics_enabled()
  let prev_dev = @facet.is_dev_diagnostics_enabled()
  @facet.set_diagnostics_enabled(false)
  @facet.set_dev_diagnostics_enabled(false)
  assert_false(@facet.is_diagnostics_enabled())
  assert_false(@facet.is_dev_diagnostics_enabled())
  @facet.set_diagnostics_enabled(prev_diag)
  @facet.set_dev_diagnostics_enabled(prev_dev)
  assert_true(rt.diagnostics().is_clean())
}
