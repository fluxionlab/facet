///|
test "SSR serializes HTML/SVG/void elements, escaping, text boundaries, and root anchor" {
  let rt = @delta.Runtime::new()
  let view = @core.div()
    ..id("app-root")
    ..attr("data-quote", "a\"b<c>&d")
    ..child_el(@core.span()..text("1 < 2 & 3 > 0"))
    ..child(@core.text("next"))
    ..child(@core.text(""))
    ..child(@core.bool_text(false))
    ..child(@core.bool_text(true))
    ..child_el(@core.br())
    ..child_el(@core.img()..attr("src", "/logo.png")..attr("alt", "A&B"))
    ..child_el(
      @core.svg()
      ..attr("viewBox", "0 0 24 24")
      ..child_el(
        @core.circle()
        ..attr("r", "10")
        ..attr("strokeWidth", "2")
        ..attr("xlink:href", "#dot"),
      ),
    )
    ..child(@core.empty())
    .to_view()

  let res = @ssr.render_to_string(rt, view)
  assert_eq(
    res.html,
    "<div id=\"app-root\" data-quote=\"a&quot;b&lt;c&gt;&amp;d\"><span><!--facet:t-->1 &lt; 2 &amp; 3 &gt; 0<!--facet:/t--></span><!--facet:t-->next<!--facet:/t--><!--facet:0--><!--facet:0--><!--facet:0--><br><img src=\"/logo.png\" alt=\"A&amp;B\"><svg viewBox=\"0 0 24 24\"><circle r=\"10\" stroke-width=\"2\" xlink:href=\"#dot\"></circle></svg><!--empty--></div><!--root-->",
  )
  assert_eq(res.styles, "")
  assert_eq(res.portals.length(), 0)
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR serializes static/reactive attrs, bool attrs, composed classes, and inline styles" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut html = ""
  scope.with_scope(() => {
    let title = @delta.atom(rt, "init")
    let derived_title = @delta.computed(rt, fn() { title.get() + "!" })
    // Mutate title so derived_title is dirty before SSR (must read fresh via rt.untrack(c.get())).
    title.set("fresh")

    let active = @delta.atom(rt, true)
    let hidden = @delta.atom(rt, false)
    let extra_cls = @delta.atom(rt, "dyn-cls")
    let bg = @delta.atom(rt, "blue")

    let builder = @core.div()
      ..class("base")
      ..rx_class(extra_cls)
      ..rx_class_toggle("is-on", active)
      ..rx_class_toggle("is-off", hidden)
      ..attr("class", "from-attr")
      ..rx_attr_computed("title", derived_title)
      ..bool_attr("disabled", true)
      ..bool_attr("aria-hidden", false)
      ..bool_attr("data-flag", false)
      ..bool_attr("contenteditable", false)
      ..bool_attr("hidden", false)
      ..style("backgroundColor", "red")
      ..rx_style_prop("backgroundColor", bg)
      ..style_int("marginTop", 12)
      ..style("--accent", "#09f")
      ..rx_text_computed(derived_title)

    let res = @ssr.render_to_string_el(rt, builder)
    html = res.html
  })
  assert_eq(
    html, "<div class=\"base from-attr dyn-cls is-on\" title=\"fresh!\" disabled=\"true\" aria-hidden=\"false\" data-flag=\"false\" contenteditable=\"false\" style=\"background-color:blue;margin-top:12px;--accent:#09f\"><!--facet:t-->fresh!<!--facet:/t--></div><!--root-->",
  )
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR runs Component once without lifecycle hooks, propagates Context, and leaves delta clean" {
  let rt = @delta.Runtime::new()
  let theme : @core.Context[String] = @core.create_context("light")
  let render_count = Ref(0)
  let effect_count = Ref(0)
  let layout_count = Ref(0)
  let cleanup_count = Ref(0)

  let view = theme.provide(
    "dark",
    @core.component(name="Card", fn(ctx) {
      render_count.val = render_count.val + 1
      let local_atom = @delta.atom(ctx.runtime(), 7)
      let local_comp = @delta.computed(ctx.runtime(), fn() {
        "n=" + local_atom.get().to_string()
      })
      ctx.use_effect(fn() {
        effect_count.val = effect_count.val + 1
        Some(fn() { cleanup_count.val = cleanup_count.val + 1 })
      })
      ctx.use_layout_effect(fn() {
        layout_count.val = layout_count.val + 1
        None
      })
      ctx.on_cleanup(fn() { cleanup_count.val = cleanup_count.val + 1 })
      let cur_theme = ctx.use_context(theme)
      @core.div()
      ..attr("data-theme", cur_theme)
      ..rx_text_computed(local_comp)
      .to_view()
    }),
  )

  let res = @ssr.render_to_string(rt, view)
  assert_eq(
    res.html,
    "<div data-theme=\"dark\"><!--facet:t-->n=7<!--facet:/t--></div><!--root-->",
  )
  assert_eq(render_count.val, 1)
  assert_eq(effect_count.val, 0)
  assert_eq(layout_count.val, 0)
  assert_eq(cleanup_count.val, 0)
  assert_eq(theme.stack_depth(), 0)
  assert_eq(@core.is_ssr_mode(), false)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR Portal buckets, Context propagation, isolated styles, and invalid/duplicate key errors" {
  let rt = @delta.Runtime::new()
  let theme : @core.Context[String] = @core.create_context("default")

  let main_sheet = @core.StyleSheetEntry::new(
    "axs-main",
    ".axs-main{color:black}",
    order_tier=0,
  )
  let modal_sheet = @core.StyleSheetEntry::new(
    "axs-modal",
    ".axs-modal{z-index:99}",
    order_tier=1,
  )

  let view = theme.provide(
    "ocean",
    @core.div()
    ..style_sheet(main_sheet)
    ..text("shell")
    ..child(
      @core.portal_to_id(
        "modal-host",
        @core.component(name="Modal", fn(ctx) {
          @core.emit_ssr_style(
            @core.StyleSheetEntry::new(
              "axs-modal-extra",
              ".axs-modal-extra{padding:8px}",
              order_tier=0,
            ),
          )
          @core.div()
          ..style_sheet(modal_sheet)
          ..attr("data-theme", ctx.use_context(theme))
          ..text("dialog")
          .to_view()
        }),
      ),
    )
    ..child(
      @core.portal_to_selector(
        "#toast-host",
        @core.span()..text("ok").to_view(),
      ),
    )
    .to_view(),
  )

  let res = @ssr.render_to_string(rt, view)
  assert_eq(
    res.html,
    "<div class=\"axs-main\"><!--facet:t-->shell<!--facet:/t--><!--empty--><!--empty--></div><!--root-->",
  )
  assert_eq(res.styles, ".axs-main{color:black}")
  assert_eq(res.portals.length(), 2)
  let modal_payload = res.portals.get("modal-host").unwrap()
  assert_eq(
    modal_payload.html,
    "<div class=\"axs-modal\" data-theme=\"ocean\"><!--facet:t-->dialog<!--facet:/t--></div><!--root-->",
  )
  assert_eq(
    modal_payload.styles,
    ".axs-modal-extra{padding:8px}\n.axs-modal{z-index:99}",
  )
  let toast_payload = res.portals.get("toast-host").unwrap()
  assert_eq(
    toast_payload.html,
    "<span><!--facet:t-->ok<!--facet:/t--></span><!--root-->",
  )
  assert_eq(toast_payload.styles, "")
  assert_eq(theme.stack_depth(), 0)
  assert_true(rt.diagnostics().is_clean())

  // Error 1: invalid/empty portal key raises InvalidPortalKey and cleans up completely.
  let invalid_caught = Ref(false)
  let invalid_view = theme.provide(
    "err-ctx",
    @core.component(name="AllocBeforeErr", fn(ctx) {
      let _ = @delta.atom(ctx.runtime(), 1)
      @core.portal_to_selector(".no-id", @core.text("x"))
    }),
  )
  ignore(
    @ssr.render_to_string(rt, invalid_view) catch {
      @ssr.SsrError::InvalidPortalKey(_) => {
        invalid_caught.val = true
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected InvalidPortalKey")
    },
  )
  assert_eq(invalid_caught.val, true)
  assert_eq(theme.stack_depth(), 0)
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())

  // Error 2: duplicate portal key raises DuplicatePortalKey and cleans up completely.
  let dup_caught = Ref("")
  let dup_view = @core.div()
    ..child(@core.portal_to_id("same-key", @core.text("a")))
    ..child(@core.portal_to_id("same-key", @core.text("b")))
    .to_view()
  ignore(
    @ssr.render_to_string(rt, dup_view) catch {
      @ssr.SsrError::DuplicatePortalKey(k) => {
        dup_caught.val = k
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected DuplicatePortalKey")
    },
  )
  assert_eq(dup_caught.val, "same-key")
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR StyleSheetEntry dedupe, deterministic ordering, and RAWTEXT terminator guard" {
  let rt = @delta.Runtime::new()
  let s_tier2 = @core.StyleSheetEntry::new(
    "axs-c",
    ".axs-c{z:3}",
    order_tier=2,
    order_sub=0,
    order_key="k",
  )
  let s_tier0_b = @core.StyleSheetEntry::new(
    "axs-b",
    ".axs-b{z:2}",
    order_tier=0,
    order_sub=1,
    order_key="b",
  )
  let s_tier0_a = @core.StyleSheetEntry::new(
    "axs-a",
    ".axs-a{z:1}",
    order_tier=0,
    order_sub=1,
    order_key="a",
  )
  let s_dup = @core.StyleSheetEntry::new("axs-a", ".axs-a{z:999}", order_tier=9)

  let view = @core.div()
    ..style_sheet(s_tier2)
    ..style_sheet(s_tier0_b)
    ..style_sheet(s_tier0_a)
    ..style_sheet(s_dup)
    .to_view()
  let res = @ssr.render_to_string(rt, view)
  assert_eq(res.styles, ".axs-a{z:1}\n.axs-b{z:2}\n.axs-c{z:3}")
  assert_true(rt.diagnostics().is_clean())

  // Safe non-terminating sequence inside style payload passes.
  @ssr.assert_no_raw_text_terminator(".a{content:'</stylesheet>'}", "style")

  // Malicious </STYLE> / </style > / </style/ / </style (EOF) raises RawTextTerminator.
  let bad_payloads = [
    ".a{content:'</style>'}", ".a{content:'</STYLE >'}", ".a{content:'</style\n'}",
    ".a{content:'</style/'}", ".a{content:'</style",
  ]
  for bad in bad_payloads {
    let caught = Ref(false)
    let bad_entry = @core.StyleSheetEntry::new("axs-bad", bad)
    let bad_view = @core.component(name="BadStyleComp", fn(ctx) {
      let _ = @delta.atom(ctx.runtime(), "temp")
      @core.div()..style_sheet(bad_entry).to_view()
    })
    ignore(
      @ssr.render_to_string(rt, bad_view) catch {
        @ssr.SsrError::RawTextTerminator(tag~, payload_preview=_) => {
          assert_eq(tag, "style")
          caught.val = true
          { html: "", styles: "", portals: Map([]), }
        }
        _ => abort("expected RawTextTerminator")
      },
    )
    assert_eq(caught.val, true)
    assert_eq(@core.is_ssr_mode(), false)
    assert_eq(@core.has_active_ssr_style_sink(), false)
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "SSR stateless helper, LazyComponent sync fallback, RxList compact vs item, and table tbody" {
  let rt = @delta.Runtime::new()
  let loader_calls = Ref(0)
  let lazy_c = @core.lazy_component(
    name="LazyDemo",
    fn(resolve, _reject) {
      loader_calls.val = loader_calls.val + 1
      resolve(fn(_ctx) { @core.div()..text("loaded").to_view() })
    },
    fallback=fn(_) { @core.span()..text("loading").to_view() },
  )
  let lazy_res = @ssr.render_to_string(rt, lazy_c.view())
  assert_eq(loader_calls.val, 0)
  assert_eq(lazy_c.is_started(), false)
  assert_eq(
    lazy_res.html,
    "<span><!--facet:t-->loading<!--facet:/t--></span><!--computed node--><!--root-->",
  )
  assert_true(rt.diagnostics().is_clean())

  // Stateless helper
  let stateless_res = @ssr.render_to_string_stateless(
    @core.table()
    ..child_el(@core.tr()..child_el(@core.td()..text("cell")))
    .to_view(),
  )
  assert_eq(
    stateless_res.html,
    "<table><tbody><tr><td><!--facet:t-->cell<!--facet:/t--></td></tr></tbody></table><!--root-->",
  )

  // RxList compact single-element rows (zero row comments) vs non-element rows
  let scope = rt.create_scope()
  let mut list_html = ""
  scope.with_scope(() => {
    let xs = @delta.rx_list(rt, ["a", "b"])
    let view = @core.ul()
      ..rx_list(xs, fn(item) { @core.li()..text(item).to_view() })
      .to_view()
    list_html = @ssr.render_to_string(rt, view).html
  })
  assert_eq(
    list_html, "<ul><li><!--facet:t-->a<!--facet:/t--></li><li><!--facet:t-->b<!--facet:/t--></li><!--rx list--></ul><!--root-->",
  )
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR reactive StyleSheetBinding slots, Portal RAWTEXT & nested duplicate cleanup, and RAWTEXT elements" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let theme : @core.Context[String] = @core.create_context("def")

  // 1. Reactive style_sheet atom / dirty computed / fn all merge class + emit styles.
  let e_atom = @core.StyleSheetEntry::new(
    "axs-atom",
    ".axs-atom{color:blue}",
    order_tier=1,
  )
  let e_comp = @core.StyleSheetEntry::new(
    "axs-comp",
    ".axs-comp{color:green}",
    order_tier=0,
  )
  let e_fn = @core.StyleSheetEntry::new(
    "axs-fn",
    ".axs-fn{display:grid}",
    order_tier=2,
  )
  let mut rx_html = ""
  let mut rx_styles = ""
  scope.with_scope(() => {
    let flag = @delta.atom(rt, false)
    let a_sheet : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
      rt,
      Some(e_atom),
    )
    let c_sheet : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(
      rt,
      fn() { if flag.get() { Some(e_comp) } else { None } },
    )
    // Flip flag so c_sheet is dirty before SSR!
    flag.set(true)
    let view = @core.div()
      ..class("box")
      ..rx_style_sheet_atom(a_sheet)
      ..rx_style_sheet_computed(c_sheet)
      ..rx_style_sheet(fn() { Some(e_fn) })
      .to_view()
    let res = @ssr.render_to_string(rt, view)
    rx_html = res.html
    rx_styles = res.styles
  })
  assert_eq(
    rx_html, "<div class=\"box axs-atom axs-comp axs-fn\"></div><!--root-->",
  )
  assert_eq(
    rx_styles, ".axs-comp{color:green}\n.axs-atom{color:blue}\n.axs-fn{display:grid}",
  )
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())

  // 2. Portal with malicious </style> raises RawTextTerminator and unwinds Context + delta cleanly.
  let portal_raw_err = Ref(false)
  let bad_portal_view = theme.provide(
    "outer",
    @core.portal_to_id(
      "bad-p",
      theme.provide(
        "inner",
        @core.component(name="BadPortalComp", fn(ctx) {
          let _ = @delta.atom(ctx.runtime(), 99)
          @core.emit_ssr_style(
            @core.StyleSheetEntry::new("axs-x", ".x{content:'</STYLE>'}"),
          )
          @core.div().to_view()
        }),
      ),
    ),
  )
  ignore(
    @ssr.render_to_string(rt, bad_portal_view) catch {
      @ssr.SsrError::RawTextTerminator(tag~, payload_preview=_) => {
        assert_eq(tag, "style")
        portal_raw_err.val = true
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected RawTextTerminator from portal")
    },
  )
  assert_eq(portal_raw_err.val, true)
  assert_eq(theme.stack_depth(), 0)
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())

  // 3. Nested portal with same key raises DuplicatePortalKey and unwinds cleanly.
  let nested_dup = Ref("")
  let nested_dup_view = @core.portal_to_id(
    "nest-k",
    @core.div()
    ..child(@core.portal_to_id("nest-k", @core.text("inner")))
    .to_view(),
  )
  ignore(
    @ssr.render_to_string(rt, nested_dup_view) catch {
      @ssr.SsrError::DuplicatePortalKey(k) => {
        nested_dup.val = k
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected DuplicatePortalKey for nested portal")
    },
  )
  assert_eq(nested_dup.val, "nest-k")
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())

  // 4. RAWTEXT <script> rejects </script> and non-text Element child.
  let raw_script_ok = @ssr.render_to_string(
    rt,
    @core.html_el("script")..text("const x = 1 < 2 && 3 > 0;").to_view(),
  )
  assert_eq(
    raw_script_ok.html,
    "<script>const x = 1 < 2 && 3 > 0;</script><!--root-->",
  )
  let raw_child_err = Ref("")
  ignore(
    @ssr.render_to_string(
      rt,
      @core.html_el("script")..child_el(@core.span()..text("no")).to_view(),
    ) catch {
      @ssr.SsrError::UnsupportedRawTextChild(tag~) => {
        raw_child_err.val = tag
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected UnsupportedRawTextChild")
    },
  )
  assert_eq(raw_child_err.val, "script")
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR DEF-02 & DEF-03: dangerouslySetInnerHTML, textarea attr(value), attr(style)+style() overlay & cssText reset, htmlFor/for & xlinkHref/xlink:href dedupe" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut html_static_inner = ""
  let mut html_rx_inner = ""
  let mut html_ta = ""
  let mut html_style_overlay = ""
  let mut html_style_reset = ""
  let mut html_style_clear = ""
  let mut html_label = ""
  let mut html_svg = ""
  scope.with_scope(() => {
    // DEF-02: static & reactive dangerouslySetInnerHTML
    html_static_inner = @ssr.render_to_string(
        rt,
        @core.div()
        ..attr("dangerouslySetInnerHTML", "<b>bold</b><i>ital</i>")
        .to_view(),
      ).html
    let rx_html = @delta.atom(rt, "<em>v1</em>")
    html_rx_inner = @ssr.render_to_string(
        rt,
        @core.div()..rx_attr("dangerouslySetInnerHTML", rx_html).to_view(),
      ).html

    // DEF-02: textarea attr("value", ...) and rx_attr("value", ...)
    let ta_a = @delta.atom(rt, "hello <world>")
    html_ta = @ssr.render_to_string(
        rt,
        @core.textarea()..rx_attr("value", ta_a).to_view(),
      ).html

    // DEF-03: attr("style", ...) preserved as baseline and overlaid by style(...),
    // and reset only by style_text(...) / rx_style_text(...)
    html_style_overlay = @ssr.render_to_string(
        rt,
        @core.div()
        ..attr("style", "background:blue")
        ..style("color", "red")
        .to_view(),
      ).html
    html_style_reset = @ssr.render_to_string(
        rt,
        @core.div()
        ..attr("style", "background:blue")
        ..style_text("padding:4px")
        ..style("color", "green")
        .to_view(),
      ).html
    html_style_clear = @ssr.render_to_string(
        rt,
        @core.div()..attr("style", "background:blue")..style_text("").to_view(),
      ).html

    // DEF-03: htmlFor <-> for and SVG xlinkHref <-> xlink:href canonical dedupe
    html_label = @ssr.render_to_string(
        rt,
        @core.label()..attr("htmlFor", "a")..attr("for", "b").to_view(),
      ).html
    html_svg = @ssr.render_to_string(
        rt,
        @core.svg()
        ..child_el(
          @core.svg_el("use")..attr("xlinkHref", "#a")..attr("xlink:href", "#b"),
        )
        .to_view(),
      ).html
  })
  assert_eq(html_static_inner, "<div><b>bold</b><i>ital</i></div><!--root-->")
  assert_eq(html_rx_inner, "<div><em>v1</em></div><!--root-->")
  assert_eq(html_ta, "<textarea>hello &lt;world&gt;</textarea><!--root-->")
  assert_eq(
    html_style_overlay, "<div style=\"background:blue;color:red\"></div><!--root-->",
  )
  assert_eq(
    html_style_reset, "<div style=\"padding:4px;color:green\"></div><!--root-->",
  )
  assert_eq(html_style_clear, "<div></div><!--root-->")
  assert_eq(html_label, "<label for=\"b\"></label><!--root-->")
  assert_eq(html_svg, "<svg><use xlink:href=\"#b\"></use></svg><!--root-->")
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
