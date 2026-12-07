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
    "<!--facet:d--><span><!--facet:t-->loading<!--facet:/t--></span><!--computed node--><!--root-->",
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

///|
test "SSR M-02 matrix: all 13 ViewNode variants in element-child vs host-slot positions" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let theme : @core.Context[String] = @core.create_context("base")

  // 1. Non-BMP emoji + special char escaping across tri-backend
  let emoji_res = @ssr.render_to_string(
    rt,
    @core.div()
    ..attr("title", "🚀 \"a\" & <b >")
    ..text("🎉 1 < 2 & 3 > 0 🌊")
    .to_view(),
  )
  assert_eq(
    emoji_res.html,
    "<div title=\"🚀 &quot;a&quot; &amp; &lt;b &gt;\"><!--facet:t-->🎉 1 &lt; 2 &amp; 3 &gt; 0 🌊<!--facet:/t--></div><!--root-->",
  )

  // 2. Host-slot positions for Empty, Text, BoolText, Fragment (with nested Fragment/Empty/AtomText/Dynamic/Portal), StaticArray, Reusable
  assert_eq(
    @ssr.render_to_string(rt, @core.empty()).html,
    "<!--empty--><!--root-->",
  )
  assert_eq(
    @ssr.render_to_string(rt, @core.text("solo")).html,
    "<!--facet:t-->solo<!--facet:/t--><!--root-->",
  )
  assert_eq(
    @ssr.render_to_string(rt, @core.text("")).html,
    "<!--facet:0--><!--root-->",
  )
  assert_eq(
    @ssr.render_to_string(rt, @core.bool_text(true)).html,
    "<!--facet:0--><!--root-->",
  )

  let mut frag_host_html = ""
  let mut frag_el_html = ""
  let mut arr_el_html = ""
  let mut arr_host_html = ""
  let mut atom_el_html = ""
  let mut atom_host_html = ""
  let mut dyn_el_html = ""
  let mut dyn_host_html = ""
  let mut comp_el_html = ""
  let mut reuse_el_html = ""
  let mut reuse_host_html = ""
  let mut reuse_destroyed_html = ""

  scope.with_scope(() => {
    let a_str = @delta.atom(rt, "s")
    let a_opt_some : @delta.Atom[String?] = @delta.atom(rt, Some("os"))
    let a_opt_none : @delta.Atom[String?] = @delta.atom(rt, None)
    let base_n = @delta.atom(rt, 1)
    let c_str = @delta.computed(rt, fn() { "c" + base_n.get().to_string() })
    let c_opt : @delta.Computed[String?] = @delta.computed(rt, fn() {
      if base_n.get() > 1 {
        Some("co")
      } else {
        None
      }
    })
    let a_int = @delta.atom(rt, 42)
    let c_int = @delta.computed(rt, fn() { base_n.get() * 10 })
    let a_bool = @delta.atom(rt, true)
    let c_bool = @delta.computed(rt, fn() { base_n.get() > 0 })
    // Mutate base_n so all computeds are dirty before SSR.
    base_n.set(3)

    // Fragment at host slot: emits <!--fragment start-->, and non-element children emit <!--unhandledChild-->
    let frag_host_res = @ssr.render_to_string(
      rt,
      @core.fragment([
        @core.text("a"),
        @core.fragment([@core.empty(), @core.atom_text(a_str)]),
        @core.dynamic(fn() { @core.text("dt") }),
        @core.dynamic(fn() { @core.span()..text("ds").to_view() }),
        @core.portal_to_id("fp-1", @core.text("in-p")),
      ]),
    )
    frag_host_html = frag_host_res.html
    assert_eq(
      frag_host_res.portals.get("fp-1").unwrap().html,
      "<!--facet:t-->in-p<!--facet:/t--><!--root-->",
    )

    // Fragment inside Element: flattened with zero <!--fragment start-->
    frag_el_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(
          @core.fragment([
            @core.text("x"),
            @core.fragment([@core.span()..text("y").to_view()]),
            @core.empty(),
          ]),
        )
        .to_view(),
      ).html

    // StaticArray inside Element vs at Host Slot
    arr_el_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(
          @core.static_array([
            @core.text("t"),
            @core.bool_text(false),
            @core.span()..text("el").to_view(),
            @core.empty(),
          ]),
        )
        ..child(@core.static_array([]))
        .to_view(),
      ).html
    arr_host_html = @ssr.render_to_string(
        rt,
        @core.static_array([
          @core.text("h"),
          @core.component(name="ArrComp", fn(_) { @core.text("ac") }),
        ]),
      ).html

    // All 10 AtomTextSource variants inside Element and at Host Slot
    atom_el_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(@core.atom_text(a_str))
        ..child(@core.atom_text_opt(a_opt_some))
        ..child(@core.atom_text_opt(a_opt_none))
        ..child(@core.computed_text(c_str))
        ..child(@core.computed_text_opt(c_opt))
        ..child(@core.atom_int_text(a_int))
        ..child(@core.computed_int_text(c_int))
        ..child(@core.atom_bool_text(a_bool))
        ..child(@core.computed_bool_text(c_bool))
        ..child(@core.fn_text(fn() { "fs" }))
        ..child(@core.fn_text_opt(fn() { None }))
        .to_view(),
      ).html
    atom_host_html = @ssr.render_to_string(rt, @core.computed_text(c_str)).html

    // Dynamic (FunctionHost) element-child text/bool/struct vs host-slot text/struct + show()
    dyn_el_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(@core.dynamic(fn() { @core.text("fast") }))
        ..child(@core.dynamic(fn() { @core.text("") }))
        ..child(@core.dynamic(fn() { @core.bool_text(true) }))
        ..child(@core.dynamic(fn() { @core.span()..text("box").to_view() }))
        ..child(@core.show(fn() { false }, fn() { @core.text("no") }))
        .to_view(),
      ).html
    let dyn_host_text = @ssr.render_to_string(
        rt,
        @core.dynamic(fn() { @core.text("root-t") }),
      ).html
    let dyn_host_struct = @ssr.render_to_string(
        rt,
        @core.dynamic(fn() { @core.span()..text("root-s").to_view() }),
      ).html
    dyn_host_html = dyn_host_text + "|" + dyn_host_struct

    // Component inside Element vs Host Slot (with Context)
    comp_el_html = @ssr.render_to_string(
        rt,
        theme.provide(
          "pro",
          @core.div()
          ..child(
            @core.component(name="ChildComp", fn(ctx) {
              @core.span()..text(ctx.use_context(theme)).to_view()
            }),
          )
          .to_view(),
        ),
      ).html

    // Reusable alive (inside Element & Host Slot) & destroyed; SSR never mutates handle.is_mounted()
    let handle = @core.create_reusable(@core.span()..text("keep").to_view())
    reuse_el_html = @ssr.render_to_string(
        rt,
        @core.div()..child(handle.view()).to_view(),
      ).html
    reuse_host_html = @ssr.render_to_string(rt, handle.view()).html
    assert_eq(handle.is_mounted(), false)
    assert_eq(handle.is_destroyed(), false)
    handle.destroy()
    reuse_destroyed_html = @ssr.render_to_string(
        rt,
        @core.div()..child(handle.view()).to_view(),
      ).html +
      "|" +
      @ssr.render_to_string(rt, handle.view()).html
  })

  assert_eq(
    frag_host_html, "<!--fragment start--><!--facet:t-->a<!--facet:/t--><!--facet:c--><!--empty--><!--unhandledChild--><!--facet:c--><!--facet:t-->s<!--facet:/t--><!--unhandledChild--><!--facet:c--><!--facet:t-->dt<!--facet:/t--><!--unhandledChild--><!--facet:c--><!--facet:d--><span><!--facet:t-->ds<!--facet:/t--></span><!--computed node--><!--unhandledChild--><!--facet:c--><!--empty--><!--unhandledChild--><!--root-->",
  )
  assert_eq(
    frag_el_html, "<div><!--facet:t-->x<!--facet:/t--><span><!--facet:t-->y<!--facet:/t--></span><!--empty--></div><!--root-->",
  )
  assert_eq(
    arr_el_html, "<div><!--facet:c--><!--facet:t-->t<!--facet:/t--><!--facet:0--><!--facet:a--><span><!--facet:t-->el<!--facet:/t--></span><!--array item--><!--facet:a--><!--empty--><!--array item--><!--unhandledChild--><!--facet:c--><!--unhandledChild--></div><!--root-->",
  )
  assert_eq(
    arr_host_html, "<!--facet:t-->h<!--facet:/t--><!--facet:a--><!--facet:t-->ac<!--facet:/t--><!--array item--><!--root-->",
  )
  assert_eq(
    atom_el_html, "<div><!--facet:t-->s<!--facet:/t--><!--facet:t-->os<!--facet:/t--><!--facet:0--><!--facet:t-->c3<!--facet:/t--><!--facet:t-->co<!--facet:/t--><!--facet:t-->42<!--facet:/t--><!--facet:t-->30<!--facet:/t--><!--facet:0--><!--facet:0--><!--facet:t-->fs<!--facet:/t--><!--facet:0--></div><!--root-->",
  )
  assert_eq(atom_host_html, "<!--facet:t-->c3<!--facet:/t--><!--root-->")
  assert_eq(
    dyn_el_html, "<div><!--facet:t-->fast<!--facet:/t--><!--facet:0--><!--facet:0--><!--facet:d--><span><!--facet:t-->box<!--facet:/t--></span><!--computed node--><!--facet:0--><!--facet:d--><!--empty--><!--computed node--><!--facet:0--></div><!--root-->",
  )
  assert_eq(
    dyn_host_html, "<!--facet:t-->root-t<!--facet:/t--><!--root-->|<!--facet:d--><span><!--facet:t-->root-s<!--facet:/t--></span><!--computed node--><!--root-->",
  )
  assert_eq(
    comp_el_html, "<div><!--facet:c--><span><!--facet:t-->pro<!--facet:/t--></span><!--unhandledChild--></div><!--root-->",
  )
  assert_eq(
    reuse_el_html, "<div><!--facet:c--><!--facet:u--><span><!--facet:t-->keep<!--facet:/t--></span><!--reusable--><!--unhandledChild--></div><!--root-->",
  )
  assert_eq(
    reuse_host_html, "<!--facet:u--><span><!--facet:t-->keep<!--facet:/t--></span><!--reusable--><!--root-->",
  )
  assert_eq(
    reuse_destroyed_html, "<div><!--facet:c--><!--empty--><!--unhandledChild--></div><!--root-->|<!--empty--><!--root-->",
  )

  assert_eq(theme.stack_depth(), 0)
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: controlled <input>, <textarea> (value vs RCDATA children), and <title> RCDATA" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let ctx_title : @core.Context[String] = @core.create_context("Site")
  let mut input_html = ""
  let mut textarea_html = ""
  let mut title_html = ""

  scope.with_scope(() => {
    let text_v = @delta.atom(rt, "init")
    let text_c = @delta.computed(rt, fn() { text_v.get() + " <\"&>" })
    text_v.set("hi")
    let opt_none : @delta.Atom[String?] = @delta.atom(rt, None)
    let chk = @delta.atom(rt, false)
    let chk_c = @delta.computed(rt, fn() { !chk.get() })
    chk.set(true)
    let rng = @delta.atom(rt, "75")

    input_html = @ssr.render_to_string(
        rt,
        @core.form()
        ..child_el(@core.input()..input_type("text")..rx_value_computed(text_c))
        ..child_el(@core.input()..input_type("text")..rx_value_opt(opt_none))
        ..child_el(
          @core.input()
          ..input_type("text")
          ..rx_value_fn(fn() { Some("fn-val") }),
        )
        ..child_el(@core.input()..input_type("checkbox")..rx_checked(chk))
        ..child_el(
          @core.input()..input_type("checkbox")..rx_checked_computed(chk_c),
        )
        ..child_el(
          @core.input()..input_type("checkbox")..rx_checked_fn(fn() { true }),
        )
        ..child_el(
          @core.input()
          ..input_type("radio")
          ..attr("name", "grp")
          ..value("r1")
          ..checked(true),
        )
        ..child_el(
          @core.input()
          ..input_type("range")
          ..attr("min", "0")
          ..attr("max", "100")
          ..attr("step", "5")
          ..rx_value(rng),
        )
        .to_view(),
      ).html

    // <textarea>: controlled value variants vs explicit RCDATA children (no <!--facet:*--> / <!--empty-->)
    let ta_v = @delta.atom(rt, "line1 <tag> & line2")
    let ta_c = @delta.computed(rt, fn() { ta_v.get() + "!" })
    ta_v.set("A&B</textarea>")
    textarea_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..child_el(@core.textarea()..rx_value_computed(ta_c))
        ..child_el(@core.textarea()..value_opt(None))
        ..child_el(@core.textarea()..rx_value_fn(fn() { Some("a<b") }))
        ..child_el(
          @core.textarea()
          ..text("raw ")
          ..child(@core.atom_text(ta_v))
          ..child(@core.bool_text(false))
          ..child(@core.empty())
          ..child(
            @core.fragment([@core.dynamic(fn() { @core.text(" & <end>") })]),
          ),
        )
        .to_view(),
      ).html

    // <title>: RCDATA escaping, zero boundary comments, Context propagation
    title_html = @ssr.render_to_string(
        rt,
        ctx_title.provide(
          "Docs & <API>",
          @core.html_el("title")
          ..child(
            @core.component(name="TitlePart", fn(ctx) {
              @core.text(ctx.use_context(ctx_title))
            }),
          )
          ..child(@core.empty())
          ..child(@core.dynamic(fn() { @core.text(" | v1") }))
          .to_view(),
        ),
      ).html
  })

  assert_eq(
    input_html, "<form><input type=\"text\" value=\"hi &lt;&quot;&amp;&gt;\"><input type=\"text\"><input type=\"text\" value=\"fn-val\"><input type=\"checkbox\" checked=\"true\"><input type=\"checkbox\"><input type=\"checkbox\" checked=\"true\"><input type=\"radio\" name=\"grp\" value=\"r1\" checked=\"true\"><input type=\"range\" min=\"0\" max=\"100\" step=\"5\" value=\"75\"></form><!--root-->",
  )
  assert_eq(
    textarea_html, "<div><textarea>A&amp;B&lt;/textarea&gt;!</textarea><textarea></textarea><textarea>a&lt;b</textarea><textarea>raw A&amp;B&lt;/textarea&gt; &amp; &lt;end&gt;</textarea></div><!--root-->",
  )
  assert_eq(title_html, "<title>Docs &amp; &lt;API&gt; | v1</title><!--root-->")
  assert_eq(ctx_title.stack_depth(), 0)
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: controlled <select> single/multiple, SelectContext penetration, <option> text fallback, nested <select> reset" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let label_ctx : @core.Context[String] = @core.create_context("Default")
  let comp_opt_renders = Ref(0)
  let mut single_html = ""
  let mut multi_html = ""
  let mut nested_html = ""
  let mut uncontrolled_html = ""

  scope.with_scope(() => {
    // 1. Single controlled <select> with dirty Computed, penetrating <optgroup>, Fragment,
    // StaticArray, RxList, Component, Dynamic, ContextProvider, Reusable, and <option> implicit text fallback
    let picked = @delta.atom(rt, "init")
    let picked_c = @delta.computed(rt, fn() { picked.get() })
    picked.set("A & B")
    let dyn_opts = @delta.rx_list(rt, ["rx1", "A & B"])
    let reusable_opt = @core.create_reusable(
      @core.option()..text("Reused").to_view(),
    )

    let single_view = label_ctx.provide(
      "A & B",
      @core.select()
      ..rx_value_computed(picked_c)
      ..child_el(
        // Explicit value="other" with selected(true) must have selected removed by SelectContext
        @core.option()..value("other")..selected(true)..text("A & B"),
      )
      ..child_el(
        // Explicit value="" must NOT fall back to text content
        @core.option()..value("")..text("A & B"),
      )
      ..child_el(
        // Implicit text fallback from Component (must obey Run-Once: render count == 1)
        @core.option()..child(
          @core.component(name="OptLabelComp", fn(ctx) {
            comp_opt_renders.val = comp_opt_renders.val + 1
            @core.text(ctx.use_context(label_ctx))
          }),
        ),
      )
      ..child_el(
        @core.html_el("optgroup")
        ..attr("label", "Group")
        ..child(
          @core.fragment([
            @core.option()..value("g1")..text("G1").to_view(),
            @core.static_array([
              @core.option()..value("A & B")..text("Match Static").to_view(),
            ]),
          ]),
        )
        ..rx_list(dyn_opts, fn(item) {
          @core.option()..value(item)..text(item).to_view()
        })
        ..child(
          @core.dynamic(fn() {
            @core.option()
            ..value_opt(None)
            ..child(@core.fragment([@core.text("A & "), @core.text("B")]))
            .to_view()
          }),
        )
        ..child(reusable_opt.view()),
      )
      .to_view(),
    )
    single_html = @ssr.render_to_string(rt, single_view).html
    assert_eq(comp_opt_renders.val, 1)

    // 2. Multiple controlled <select> via rx_select_values and rx_select_values_fn
    let multi_vals = @delta.atom(rt, ["apple", "Cherry"])
    let multi_view = @core.select()
      ..multiple(true)
      ..rx_select_values(multi_vals)
      ..child_el(@core.option()..value("apple")..text("Apple"))
      ..child_el(
        @core.option()..value("banana")..selected(true)..text("Banana"),
      )
      ..child_el(@core.option()..text("Cherry"))
      .to_view()
    multi_html = @ssr.render_to_string(rt, multi_view).html

    // 3. Nested <select> resets outer SelectContext (both uncontrolled inner & controlled inner);
    // Portal inside <select> also resets SelectContext to None.
    let nested_res = @ssr.render_to_string(
      rt,
      @core.select()
      ..attr("value", "outer")
      ..child_el(@core.option()..value("outer")..text("O"))
      ..child_el(
        @core.select()
        ..child_el(@core.option()..value("outer")..text("InnerUncontrolled"))
        ..child_el(@core.option()..value("keep")..selected(true)..text("Keep")),
      )
      ..child_el(
        @core.select()
        ..rx_select_values_fn(fn() { ["inner"] })
        ..child_el(@core.option()..value("outer")..text("NotOuter"))
        ..child_el(@core.option()..value("inner")..text("InnerMatch")),
      )
      ..child(
        @core.portal_to_id(
          "sel-portal",
          @core.option()..value("outer")..text("InPortal").to_view(),
        ),
      )
      .to_view(),
    )
    nested_html = nested_res.html
    assert_eq(
      nested_res.portals.get("sel-portal").unwrap().html,
      "<option value=\"outer\"><!--facet:t-->InPortal<!--facet:/t--></option><!--root-->",
    )

    // 4. Uncontrolled <select> preserves explicit <option selected>
    uncontrolled_html = @ssr.render_to_string(
        rt,
        @core.select()
        ..child_el(@core.option()..value("x")..selected(true)..text("X"))
        ..child_el(@core.option()..value("y")..selected(false)..text("Y"))
        .to_view(),
      ).html
  })

  // Assert <select> never emits value="..." attribute and matching options get selected="true"
  assert_true(!single_html.contains("<select value="))
  assert_true(
    single_html.contains(
      "<option value=\"other\"><!--facet:t-->A &amp; B<!--facet:/t--></option>",
    ),
  )
  assert_true(
    single_html.contains(
      "<option value=\"\"><!--facet:t-->A &amp; B<!--facet:/t--></option>",
    ),
  )
  assert_true(
    single_html.contains(
      "<option selected=\"true\"><!--facet:c--><!--facet:t-->A &amp; B<!--facet:/t--><!--unhandledChild--></option>",
    ),
  )
  assert_true(
    single_html.contains(
      "<!--facet:c--><!--facet:a--><option value=\"A &amp; B\" selected=\"true\"><!--facet:t-->Match Static<!--facet:/t--></option><!--array item--><!--unhandledChild-->",
    ),
  )
  assert_true(
    single_html.contains(
      "<option value=\"rx1\"><!--facet:t-->rx1<!--facet:/t--></option><option value=\"A &amp; B\" selected=\"true\"><!--facet:t-->A &amp; B<!--facet:/t--></option><!--rx list-->",
    ),
  )
  assert_true(
    single_html.contains(
      "<!--facet:d--><option selected=\"true\"><!--facet:t-->A &amp; <!--facet:/t--><!--facet:t-->B<!--facet:/t--></option><!--computed node--><!--facet:0-->",
    ),
  )
  assert_true(
    single_html.contains(
      "<!--facet:c--><!--facet:u--><option><!--facet:t-->Reused<!--facet:/t--></option><!--reusable--><!--unhandledChild-->",
    ),
  )

  assert_eq(
    multi_html, "<select multiple=\"true\"><option value=\"apple\" selected=\"true\"><!--facet:t-->Apple<!--facet:/t--></option><option value=\"banana\"><!--facet:t-->Banana<!--facet:/t--></option><option selected=\"true\"><!--facet:t-->Cherry<!--facet:/t--></option></select><!--root-->",
  )

  assert_true(
    nested_html.contains(
      "<option value=\"outer\" selected=\"true\"><!--facet:t-->O<!--facet:/t--></option>",
    ),
  )
  assert_true(
    nested_html.contains(
      "<select><option value=\"outer\"><!--facet:t-->InnerUncontrolled<!--facet:/t--></option><option value=\"keep\" selected=\"true\"><!--facet:t-->Keep<!--facet:/t--></option></select>",
    ),
  )
  assert_true(
    nested_html.contains(
      "<select><option value=\"outer\"><!--facet:t-->NotOuter<!--facet:/t--></option><option value=\"inner\" selected=\"true\"><!--facet:t-->InnerMatch<!--facet:/t--></option></select>",
    ),
  )

  assert_eq(
    uncontrolled_html, "<select><option value=\"x\" selected=\"true\"><!--facet:t-->X<!--facet:/t--></option><option value=\"y\"><!--facet:t-->Y<!--facet:/t--></option></select><!--root-->",
  )

  assert_eq(label_ctx.stack_depth(), 0)
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: RAWTEXT all 7 tags, split-child & dangerouslySetInnerHTML terminators, UnsupportedRawTextChild, SVG exemption" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let ctx_raw : @core.Context[String] = @core.create_context("ok")
  let raw_tags = [
    "style", "script", "xmp", "iframe", "noembed", "noframes", "noscript",
  ]

  // 1. All 7 RAWTEXT tags: unescaped < > & ", zero <!--facet:*-->, safe non-terminating closing tag prefix
  for tag in raw_tags {
    let payload = "a < b && c > d \"q\" </" + tag + "extra>"
    let res = @ssr.render_to_string(
      rt,
      @core.html_el(tag)
      ..text(payload)
      ..child(@core.bool_text(true))
      ..child(@core.empty())
      .to_view(),
    )
    assert_eq(res.html, "<" + tag + ">" + payload + "</" + tag + "><!--root-->")
  }

  // 2. All 7 RAWTEXT tags reject mixed-case </TAG followed by >, /, space, \t, \n, \r, \f, or EOF
  let suffixes = [">", "/", " ", "\t", "\n", "\r", "\f", ""]
  for tag in raw_tags {
    for suf in suffixes {
      let caught = Ref(false)
      let bad_view = @core.html_el(tag)
        ..text("prefix </" + tag.to_upper() + suf)
        .to_view()
      ignore(
        @ssr.render_to_string(rt, bad_view) catch {
          @ssr.SsrError::RawTextTerminator(tag=err_tag, payload_preview=_) => {
            assert_eq(err_tag, tag)
            caught.val = true
            { html: "", styles: "", portals: Map([]), }
          }
          _ => abort("expected RawTextTerminator for " + tag)
        },
      )
      assert_eq(caught.val, true)
    }
  }

  // 3. Split-child RAWTEXT terminator bypass must be caught across Text / AtomText / Fragment / Dynamic / ContextProvider
  scope.with_scope(() => {
    let part2 = @delta.atom(rt, "IPT>")
    let split_caught = Ref(false)
    let split_view = ctx_raw.provide(
      "</SCR",
      @core.html_el("script")
      ..child(
        @core.fragment([
          @core.dynamic(fn() { @core.text(ctx_raw.get()) }),
          @core.atom_text(part2),
        ]),
      )
      .to_view(),
    )
    ignore(
      @ssr.render_to_string(rt, split_view) catch {
        @ssr.SsrError::RawTextTerminator(tag=err_tag, payload_preview=_) => {
          assert_eq(err_tag, "script")
          split_caught.val = true
          { html: "", styles: "", portals: Map([]), }
        }
        _ => abort("expected split-child RawTextTerminator")
      },
    )
    assert_eq(split_caught.val, true)
    assert_eq(ctx_raw.stack_depth(), 0)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())

  // 4. dangerouslySetInnerHTML on RAWTEXT (<style> / <script>) also guarded against terminators
  let inner_raw_caught = Ref(false)
  ignore(
    @ssr.render_to_string(
      rt,
      @core.html_el("style")
      ..attr("dangerouslySetInnerHTML", ".x{content:'</Style>'}")
      .to_view(),
    ) catch {
      @ssr.SsrError::RawTextTerminator(tag=err_tag, payload_preview=_) => {
        assert_eq(err_tag, "style")
        inner_raw_caught.val = true
        { html: "", styles: "", portals: Map([]), }
      }
      _ => abort("expected RawTextTerminator on style dangerouslySetInnerHTML")
    },
  )
  assert_eq(inner_raw_caught.val, true)

  // 5. Structural children inside RAWTEXT raise UnsupportedRawTextChild and unwind cleanly
  let bad_children : Array[@core.ViewNode] = [
    @core.span()..text("no").to_view(),
    @core.static_array([@core.text("a")]),
    @core.component(name="C", fn(_) { @core.text("c") }),
    @core.dynamic(fn() { @core.div().to_view() }),
    @core.dynamic(fn() { @core.empty() }),
    @core.portal_to_id("p-raw", @core.text("x")),
  ]
  for bad_child in bad_children {
    let caught = Ref("")
    ignore(
      @ssr.render_to_string(
        rt,
        ctx_raw.provide(
          "deep",
          @core.html_el("noscript")..child(bad_child).to_view(),
        ),
      ) catch {
        @ssr.SsrError::UnsupportedRawTextChild(tag~) => {
          caught.val = tag
          { html: "", styles: "", portals: Map([]), }
        }
        _ => abort("expected UnsupportedRawTextChild")
      },
    )
    assert_eq(caught.val, "noscript")
    assert_eq(ctx_raw.stack_depth(), 0)
    assert_eq(@core.is_ssr_mode(), false)
    assert_eq(@core.has_active_ssr_style_sink(), false)
    assert_true(rt.diagnostics().is_clean())
  }

  // 6. SVG <style>, <script>, <title> stay Normal mode (escaped with <!--facet:t-->)
  let svg_res = @ssr.render_to_string(
    rt,
    @core.svg()
    ..child_el(@core.svg_el("title")..text("A & B"))
    ..child_el(@core.svg_el("style")..text(".a > .b{}"))
    .to_view(),
  )
  assert_eq(
    svg_res.html,
    "<svg><title><!--facet:t-->A &amp; B<!--facet:/t--></title><style><!--facet:t-->.a &gt; .b{}<!--facet:/t--></style></svg><!--root-->",
  )
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: RxList compact vs non-element rows, indexed, nested RxList, host-slot RxList, and local row scope cleanup" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut empty_el_html = ""
  let mut empty_root_html = ""
  let mut indexed_html = ""
  let mut non_el_rows_html = ""
  let mut nested_el_list_html = ""
  let mut nested_direct_list_html = ""
  let mut host_slot_list_html = ""

  scope.with_scope(() => {
    let empty_xs : @delta.RxList[String] = @delta.rx_list(rt, [])
    empty_el_html = @ssr.render_to_string(
        rt,
        @core.ul()
        ..rx_list(empty_xs, fn(x) { @core.li()..text(x).to_view() })
        .to_view(),
      ).html
    empty_root_html = @ssr.render_to_string(
        rt,
        @core.rx_list(empty_xs, fn(x) { @core.li()..text(x).to_view() }),
      ).html

    // Compact single-element indexed rows (zero <!--rx list item-->) + local row atom/computed cleanup
    let items = @delta.rx_list(rt, ["x", "y"])
    indexed_html = @ssr.render_to_string(
        rt,
        @core.ul()
        ..rx_list_indexed(items, fn(item, idx) {
          let row_local = @delta.atom(rt, item)
          let row_comp = @delta.computed(rt, fn() {
            idx.get().to_string() + ":" + row_local.get()
          })
          @core.li()..rx_text_computed(row_comp).to_view()
        })
        .to_view(),
      ).html

    // Non-element rows (Fragment, Text, Empty, Component, Dynamic) each end with <!--rx list item-->
    let kind_list = @delta.rx_list(rt, [0, 1, 2, 3, 4])
    non_el_rows_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..rx_list(kind_list, fn(k) {
          if k == 0 {
            @core.fragment([
              @core.text("f1"),
              @core.span()..text("f2").to_view(),
            ])
          } else if k == 1 {
            @core.text("txt")
          } else if k == 2 {
            @core.empty()
          } else if k == 3 {
            @core.component(name="RowComp", fn(_) { @core.text("rc") })
          } else {
            @core.dynamic(fn() { @core.span()..text("rd").to_view() })
          }
        })
        .to_view(),
      ).html

    // Nested RxList case 1: RxList inside Element row (both compact -> zero <!--rx list item-->)
    let g1 = @delta.rx_list(rt, ["a1", "a2"])
    let g2 = @delta.rx_list(rt, ["b1"])
    let groups = @delta.rx_list(rt, [g1, g2])
    nested_el_list_html = @ssr.render_to_string(
        rt,
        @core.ul()
        ..rx_list(groups, fn(sub) {
          @core.li()
          ..rx_list(sub, fn(cell) { @core.span()..text(cell).to_view() })
          .to_view()
        })
        .to_view(),
      ).html

    // Nested RxList case 2: outer RxList directly returns inner RxList (non-element row -> <!--rx list item-->)
    nested_direct_list_html = @ssr.render_to_string(
        rt,
        @core.div()
        ..rx_list(groups, fn(sub) {
          @core.rx_list(sub, fn(cell) { @core.span()..text(cell).to_view() })
        })
        .to_view(),
      ).html

    // Host-slot RxList (root) via rx_list_views
    let vlist = @delta.rx_list(rt, [
      @core.span()..text("v1").to_view(),
      @core.text("v2"),
    ])
    host_slot_list_html = @ssr.render_to_string(rt, @core.rx_list_views(vlist)).html
  })

  assert_eq(empty_el_html, "<ul><!--rx list--></ul><!--root-->")
  assert_eq(empty_root_html, "<!--root-->")
  assert_eq(
    indexed_html, "<ul><li><!--facet:t-->0:x<!--facet:/t--></li><li><!--facet:t-->1:y<!--facet:/t--></li><!--rx list--></ul><!--root-->",
  )
  assert_true(!indexed_html.contains("<!--rx list item-->"))
  assert_true(!indexed_html.contains("<!--facet:r-->"))
  assert_eq(
    non_el_rows_html, "<div><!--facet:r--><!--fragment start--><!--facet:t-->f1<!--facet:/t--><span><!--facet:t-->f2<!--facet:/t--></span><!--rx list item--><!--facet:r--><!--facet:t-->txt<!--facet:/t--><!--rx list item--><!--facet:r--><!--empty--><!--rx list item--><!--facet:r--><!--facet:t-->rc<!--facet:/t--><!--rx list item--><!--facet:r--><!--facet:d--><span><!--facet:t-->rd<!--facet:/t--></span><!--computed node--><!--rx list item--><!--rx list--></div><!--root-->",
  )
  assert_eq(
    nested_el_list_html, "<ul><li><span><!--facet:t-->a1<!--facet:/t--></span><span><!--facet:t-->a2<!--facet:/t--></span><!--rx list--></li><li><span><!--facet:t-->b1<!--facet:/t--></span><!--rx list--></li><!--rx list--></ul><!--root-->",
  )
  assert_true(!nested_el_list_html.contains("<!--rx list item-->"))
  assert_true(!nested_el_list_html.contains("<!--facet:r-->"))
  assert_eq(
    nested_direct_list_html, "<div><!--facet:r--><span><!--facet:t-->a1<!--facet:/t--></span><span><!--facet:t-->a2<!--facet:/t--></span><!--rx list item--><!--facet:r--><span><!--facet:t-->b1<!--facet:/t--></span><!--rx list item--><!--rx list--></div><!--root-->",
  )
  assert_eq(
    host_slot_list_html, "<span><!--facet:t-->v1<!--facet:/t--></span><!--facet:r--><!--facet:t-->v2<!--facet:/t--><!--rx list item--><!--root-->",
  )

  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: <table> implicit <tbody> wrapping full branch coverage" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let ctx_tbl : @core.Context[String] = @core.create_context("c")

  // 1. Bare <tr>, uppercase <TABLE>/<TR>, Fragment([tr]), ContextProvider(tr), StaticArray([tr]), Dynamic(tr), RxList(tr), nested ContextProvider(Fragment(RxList))
  let t_upper = @ssr.render_to_string(
      rt,
      @core.html_el("TABLE")
      ..child_el(@core.html_el("TR")..child_el(@core.td()..text("u")))
      .to_view(),
    ).html
  assert_eq(
    t_upper, "<TABLE><tbody><TR><td><!--facet:t-->u<!--facet:/t--></td></TR></tbody></TABLE><!--root-->",
  )

  let t_frag_ctx = @ssr.render_to_string(
      rt,
      @core.table()
      ..child(
        ctx_tbl.provide(
          "ok",
          @core.fragment([@core.tr()..child_el(@core.td()..text("f")).to_view()]),
        ),
      )
      .to_view(),
    ).html
  assert_eq(
    t_frag_ctx, "<table><tbody><tr><td><!--facet:t-->f<!--facet:/t--></td></tr></tbody></table><!--root-->",
  )

  let t_dyn = @ssr.render_to_string(
      rt,
      @core.table()
      ..child(
        @core.dynamic(fn() {
          @core.tr()..child_el(@core.td()..text("d")).to_view()
        }),
      )
      .to_view(),
    ).html
  assert_eq(
    t_dyn, "<table><tbody><!--facet:d--><tr><td><!--facet:t-->d<!--facet:/t--></td></tr><!--computed node--><!--facet:0--></tbody></table><!--root-->",
  )

  let t_arr = @ssr.render_to_string(
      rt,
      @core.table()
      ..child(
        @core.static_array([
          @core.tr()..child_el(@core.td()..text("a")).to_view(),
        ]),
      )
      .to_view(),
    ).html
  assert_eq(
    t_arr, "<table><tbody><!--facet:c--><!--facet:a--><tr><td><!--facet:t-->a<!--facet:/t--></td></tr><!--array item--><!--unhandledChild--></tbody></table><!--root-->",
  )

  let mut t_rx = ""
  scope.with_scope(() => {
    let rows = @delta.rx_list(rt, ["r1", "r2"])
    t_rx = @ssr.render_to_string(
        rt,
        @core.table()
        ..child(
          ctx_tbl.provide(
            "rx",
            @core.fragment([
              @core.rx_list(rows, fn(r) {
                @core.tr()..child_el(@core.td()..text(r)).to_view()
              }),
            ]),
          ),
        )
        .to_view(),
      ).html
  })
  assert_eq(
    t_rx, "<table><tbody><tr><td><!--facet:t-->r1<!--facet:/t--></td></tr><tr><td><!--facet:t-->r2<!--facet:/t--></td></tr><!--rx list--></tbody></table><!--root-->",
  )

  // 2. Explicit sections (tbody, thead, tfoot, caption, colgroup — including inside Fragment/ContextProvider) must NOT wrap in extra <tbody>
  for sec in ["tbody", "thead", "tfoot", "caption", "colgroup"] {
    let html = @ssr.render_to_string(
        rt,
        @core.table()
        ..child(
          ctx_tbl.provide("s", @core.fragment([@core.html_el(sec).to_view()])),
        )
        ..child_el(@core.tr())
        .to_view(),
      ).html
    assert_eq(
      html,
      "<table><" + sec + "></" + sec + "><tr></tr></table><!--root-->",
    )
  }

  // 3. Empty <table>, Empty-only <table>, and SVG <table/> do NOT wrap in <tbody>
  assert_eq(
    @ssr.render_to_string(rt, @core.table().to_view()).html,
    "<table></table><!--root-->",
  )
  assert_eq(
    @ssr.render_to_string(rt, @core.table()..child(@core.empty()).to_view()).html,
    "<table><!--empty--></table><!--root-->",
  )
  assert_eq(
    @ssr.render_to_string(
      rt,
      @core.svg_el("table")..child_el(@core.tr()).to_view(),
    ).html,
    "<table><tr></tr></table><!--root-->",
  )

  assert_eq(ctx_tbl.stack_depth(), 0)
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR M-02 matrix: LazyComponent / LazyComponentWith zero loader trigger in all nests & deep SsrError unwinding" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let c1 : @core.Context[String] = @core.create_context("c1-def")
  let c2 : @core.Context[Int32] = @core.create_context(0)

  let loader_no_fb = Ref(0)
  let lazy_no_fb = @core.lazy_component(name="LazyEmpty", fn(resolve, _) {
    loader_no_fb.val = loader_no_fb.val + 1
    resolve(fn(_) { @core.text("never") })
  })

  let loader_text_fb = Ref(0)
  let lazy_text_fb = @core.lazy_component(
    name="LazyText",
    fn(resolve, _) {
      loader_text_fb.val = loader_text_fb.val + 1
      resolve(fn(_) { @core.text("never") })
    },
    fallback=fn(_) { @core.text("wait...") },
  )

  let loader_with = Ref(0)
  let lazy_with : @core.LazyComponentWith[String] = @core.lazy_component_with(
    name="LazyWith",
    fn(resolve, _) {
      loader_with.val = loader_with.val + 1
      resolve(fn(p, _) { @core.span()..text(p).to_view() })
    },
    fallback=fn(_) {
      @core.component(name="FbCtx", fn(ctx) {
        @core.em()..text("fb:" + ctx.use_context(c1)).to_view()
      })
    },
  )

  let mut combined_html = ""
  let mut portal_lazy_html = ""
  scope.with_scope(() => {
    let rows = @delta.rx_list(rt, ["p1", "p2"])
    let view = c1.provide(
      "ctx-ok",
      @core.div()
      ..child(lazy_no_fb.view())
      ..child(lazy_text_fb.view())
      ..child(@core.dynamic(fn() { lazy_with.view("arg") }))
      ..rx_list(rows, fn(p) { lazy_with.view(p) })
      ..child(@core.portal_to_id("lazy-p", lazy_with.view("in-portal")))
      .to_view(),
    )
    let res = @ssr.render_to_string(rt, view)
    combined_html = res.html
    portal_lazy_html = res.portals.get("lazy-p").unwrap().html
  })

  assert_eq(loader_no_fb.val, 0)
  assert_eq(loader_text_fb.val, 0)
  assert_eq(loader_with.val, 0)
  assert_eq(lazy_no_fb.is_started(), false)
  assert_eq(lazy_text_fb.is_started(), false)
  assert_eq(lazy_with.is_started(), false)
  assert_eq(lazy_with.is_resolved(), false)
  assert_eq(lazy_with.error(), None)
  assert_eq(
    combined_html, "<div><!--facet:c--><!--facet:d--><!--empty--><!--computed node--><!--unhandledChild--><!--facet:c--><!--facet:t-->wait...<!--facet:/t--><!--unhandledChild--><!--facet:d--><!--facet:d--><em><!--facet:t-->fb:ctx-ok<!--facet:/t--></em><!--computed node--><!--computed node--><!--facet:0--><!--facet:r--><!--facet:d--><em><!--facet:t-->fb:ctx-ok<!--facet:/t--></em><!--computed node--><!--rx list item--><!--facet:r--><!--facet:d--><em><!--facet:t-->fb:ctx-ok<!--facet:/t--></em><!--computed node--><!--rx list item--><!--rx list--><!--empty--></div><!--root-->",
  )
  assert_eq(
    portal_lazy_html, "<!--facet:d--><em><!--facet:t-->fb:ctx-ok<!--facet:/t--></em><!--computed node--><!--root-->",
  )

  // Deep nested SsrError unwinding across ContextProvider -> Component -> Dynamic -> RxList -> Portal -> inner ContextProvider
  let deep_err_tags : Array[String] = []
  scope.with_scope(() => {
    let list_a = @delta.rx_list(rt, ["row"])
    let build_deep = fn(leaf : @core.ViewNode) -> @core.ViewNode {
      c1.provide(
        "outer-1",
        @core.component(name="DeepComp", fn(ctx) {
          let local_a = @delta.atom(ctx.runtime(), 10)
          let _local_c = @delta.computed(ctx.runtime(), fn() {
            local_a.get() + 1
          })
          @core.dynamic(fn() {
            let dyn_a = @delta.atom(rt, "dyn")
            let _ = dyn_a.peek()
            @core.rx_list(list_a, fn(_r) {
              let row_a = @delta.atom(rt, 7)
              let _ = row_a.peek()
              @core.portal_to_id(
                "deep-p",
                c2.provide(
                  99,
                  @core.div()..child(lazy_with.view("x"))..child(leaf).to_view(),
                ),
              )
            })
          })
        }),
      )
    }

    let cases : Array[(@core.ViewNode, String)] = [
      (@core.portal_to_selector(".bad", @core.text("x")), "InvalidPortalKey"),
      (@core.portal_to_id("deep-p", @core.text("dup")), "DuplicatePortalKey"),
      (
        @core.html_el("script")..text("</scr")..text("ipt>").to_view(),
        "RawTextTerminator",
      ),
      (
        @core.html_el("style")..child_el(@core.span()).to_view(),
        "UnsupportedRawTextChild",
      ),
    ]
    for item in cases {
      let (leaf, expected_kind) = item
      ignore(
        @ssr.render_to_string(rt, build_deep(leaf)) catch {
          @ssr.SsrError::InvalidPortalKey(_) => {
            deep_err_tags.push("InvalidPortalKey")
            { html: "", styles: "", portals: Map([]), }
          }
          @ssr.SsrError::DuplicatePortalKey(_) => {
            deep_err_tags.push("DuplicatePortalKey")
            { html: "", styles: "", portals: Map([]), }
          }
          @ssr.SsrError::RawTextTerminator(..) => {
            deep_err_tags.push("RawTextTerminator")
            { html: "", styles: "", portals: Map([]), }
          }
          @ssr.SsrError::UnsupportedRawTextChild(..) => {
            deep_err_tags.push("UnsupportedRawTextChild")
            { html: "", styles: "", portals: Map([]), }
          }
        },
      )
      assert_eq(deep_err_tags[deep_err_tags.length() - 1], expected_kind)
      assert_eq(c1.stack_depth(), 0)
      assert_eq(c2.stack_depth(), 0)
      assert_eq(@core.is_ssr_mode(), false)
      assert_eq(@core.has_active_ssr_style_sink(), false)
    }
  })

  assert_eq(deep_err_tags.length(), 4)
  assert_eq(loader_with.val, 0)
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR DEF-04 and DEF-06: nested RxList LL(1) facet:r markers & <textarea> leading LF" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut nested_3lvl_html = ""
  let mut ta_val_nl_html = ""
  let mut ta_val_2nl_html = ""
  let mut ta_val_only_nl_html = ""
  let mut ta_val_plain_html = ""
  let mut ta_kid_nl_html = ""
  let mut ta_empty_prefix_nl_html = ""
  let mut ta_raw_inner_nl_html = ""
  let mut title_nl_html = ""
  let mut style_nl_html = ""
  let mut script_nl_html = ""

  scope.with_scope(() => {
    // DEF-04: 3-level nested RxList with empty leaf list + CompactElementHost sibling
    let l3 = @delta.rx_list(rt, ([] : Array[String]))
    let l2 = @delta.rx_list(rt, [0, 1])
    let l1 = @delta.rx_list(rt, [0])
    let nested_view = @core.div()
      ..rx_list(l1, fn(_) {
        @core.rx_list(l2, fn(k) {
          if k == 0 {
            @core.rx_list(l3, fn(s) { @core.span()..text(s).to_view() })
          } else {
            @core.strong()..text("ok").to_view()
          }
        })
      })
      .to_view()
    nested_3lvl_html = @ssr.render_to_string(rt, nested_view).html

    // DEF-06: <textarea> leading '\n' across controlled value, RCDATA children & dangerouslySetInnerHTML
    ta_val_nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..value("\nhello"),
      ).html
    ta_val_2nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..value("\n\nhello"),
      ).html
    ta_val_only_nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..attr("value", "\n"),
      ).html
    ta_val_plain_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..value("hello"),
      ).html
    ta_kid_nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..text("\nworld"),
      ).html
    let empty_a = @delta.atom(rt, "")
    ta_empty_prefix_nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..text("")..rx_text(empty_a)..text("\nsecond"),
      ).html
    ta_raw_inner_nl_html = @ssr.render_to_string_el(
        rt,
        @core.textarea()..attr("dangerouslySetInnerHTML", "\nraw"),
      ).html
    title_nl_html = @ssr.render_to_string_el(
        rt,
        @core.html_el("title")..text("\nTitle"),
      ).html
    style_nl_html = @ssr.render_to_string_el(
        rt,
        @core.html_el("style")..text("\n.a{color:red}"),
      ).html
    script_nl_html = @ssr.render_to_string_el(
        rt,
        @core.html_el("script")..text("\nvar x=1;"),
      ).html
  })

  // DEF-04: every non-element row begins with <!--facet:r--> while CompactElementHost <strong> has 0 row comments
  assert_eq(
    nested_3lvl_html, "<div><!--facet:r--><!--facet:r--><!--rx list item--><strong><!--facet:t-->ok<!--facet:/t--></strong><!--rx list item--><!--rx list--></div><!--root-->",
  )

  // DEF-06: <textarea> prepends exactly one extra '\n' iff body begins with '\n'
  assert_eq(ta_val_nl_html, "<textarea>\n\nhello</textarea><!--root-->")
  assert_eq(ta_val_2nl_html, "<textarea>\n\n\nhello</textarea><!--root-->")
  assert_eq(ta_val_only_nl_html, "<textarea>\n\n</textarea><!--root-->")
  assert_eq(ta_val_plain_html, "<textarea>hello</textarea><!--root-->")
  assert_eq(ta_kid_nl_html, "<textarea>\n\nworld</textarea><!--root-->")
  assert_eq(
    ta_empty_prefix_nl_html, "<textarea>\n\nsecond</textarea><!--root-->",
  )
  assert_eq(ta_raw_inner_nl_html, "<textarea>\n\nraw</textarea><!--root-->")
  // Non-textarea RCDATA/RAWTEXT must NOT double leading '\n'
  assert_eq(title_nl_html, "<title>\nTitle</title><!--root-->")
  assert_eq(style_nl_html, "<style>\n.a{color:red}</style><!--root-->")
  assert_eq(script_nl_html, "<script>\nvar x=1;</script><!--root-->")

  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR DEF-07: balanced <!--facet:d--> .. <!--computed node--> bracket for Dynamic structure branches only" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut html_nested = ""
  let mut html_text_only = ""
  let mut html_rcdata_rawtext = ""
  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["a", "b"])
    html_nested = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(
          @core.dynamic(fn() {
            @core.fragment([
              @core.dynamic(fn() {
                @core.rx_list(items, fn(x) { @core.li()..text(x).to_view() })
              }),
              @core.em()..text("tail").to_view(),
            ])
          }),
        )
        .to_view(),
      ).html
    html_text_only = @ssr.render_to_string(
        rt,
        @core.div()
        ..child(@core.dynamic(fn() { @core.text("plain") }))
        ..child(@core.dynamic(fn() { @core.bool_text(false) }))
        .to_view(),
      ).html
    html_rcdata_rawtext = @ssr.render_to_string(
        rt,
        @core.div()
        ..child_el(
          @core.textarea()..child(@core.dynamic(fn() { @core.text("ta") })),
        )
        ..child_el(
          @core.el("style")..child(@core.dynamic(fn() { @core.text(".x{}") })),
        )
        .to_view(),
      ).html
  })
  // Nested Dynamic structure branches emit balanced <!--facet:d--> .. <!--computed node--> pairs,
  // while CompactElementHost <li> rows retain zero row comments.
  assert_eq(
    html_nested, "<div><!--facet:d--><!--fragment start--><!--facet:c--><!--facet:d--><li><!--facet:t-->a<!--facet:/t--></li><li><!--facet:t-->b<!--facet:/t--></li><!--computed node--><!--unhandledChild--><em><!--facet:t-->tail<!--facet:/t--></em><!--computed node--><!--facet:0--></div><!--root-->",
  )
  assert_true(!html_nested.contains("<!--rx list item-->"))
  assert_true(!html_nested.contains("<!--facet:r-->"))
  // Text/BoolText Dynamic branches and RCDATA/RAWTEXT never emit <!--facet:d-->
  assert_true(!html_text_only.contains("<!--facet:d-->"))
  assert_true(!html_rcdata_rawtext.contains("<!--facet:d-->"))
  assert_eq(
    html_rcdata_rawtext, "<div><textarea>ta</textarea><style>.x{}</style></div><!--root-->",
  )
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "SSR DEF-09: all 5 non-root host slots emit 1:1 balanced brackets while CompactElementHost & RCDATA/RAWTEXT stay zero-bracket" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut all5_html = ""
  let mut rc_html = ""
  scope.with_scope(() => {
    let rows = @delta.rx_list(rt, ["compact", "non-el"])
    let ru = @core.create_reusable(@core.em()..text("U").to_view())
    let view = @core.div()
      ..child(
        @core.static_array([
          @core.component(fn(_) {
            @core.dynamic(fn() { @core.span()..text("D").to_view() })
          }),
          ru.view(),
        ]),
      )
      ..rx_list(rows, fn(k) {
        if k == "compact" {
          @core.p()..text("C").to_view()
        } else {
          @core.fragment([@core.span()..text("R").to_view()])
        }
      })
      .to_view()
    all5_html = @ssr.render_to_string(rt, view).html

    // RCDATA <textarea> with Component / StaticArray / Reusable / RxList emits zero facet:* comments
    rc_html = @ssr.render_to_string(
        rt,
        @core.textarea()
        ..child(@core.component(fn(_) { @core.text("A") }))
        ..child(@core.static_array([@core.text("B")]))
        ..child(ru.view())
        .to_view(),
      ).html
  })
  assert_eq(
    all5_html, "<div><!--facet:c--><!--facet:a--><!--facet:d--><span><!--facet:t-->D<!--facet:/t--></span><!--computed node--><!--array item--><!--facet:a--><!--facet:u--><em><!--facet:t-->U<!--facet:/t--></em><!--reusable--><!--array item--><!--unhandledChild--><p><!--facet:t-->C<!--facet:/t--></p><!--facet:r--><!--fragment start--><span><!--facet:t-->R<!--facet:/t--></span><!--rx list item--><!--rx list--></div><!--root-->",
  )
  assert_eq(rc_html, "<textarea>AB</textarea><!--root-->")
  assert_true(!rc_html.contains("<!--facet:"))
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
