///|
/// Pure MoonBit blueprint traversal helper (runs with zero DOM in Node, native, wasm-gc).
fn collect_blueprint_tags(node : @core.ViewNode, out : Array[String]) -> Unit {
  match node {
    @core.ViewNode::Element(bp) => {
      out.push(if bp.is_svg { "svg:" + bp.tag } else { bp.tag })
      for child in bp.children {
        collect_blueprint_tags(child, out)
      }
    }
    @core.ViewNode::Fragment(children)
    | @core.ViewNode::StaticArray(children) =>
      for child in children {
        collect_blueprint_tags(child, out)
      }
    @core.ViewNode::Empty => out.push("#empty")
    @core.ViewNode::Text(s) => out.push("#text:" + s)
    @core.ViewNode::BoolText(b) =>
      out.push("#bool:" + @dom.normalize_bool_text(b))
    @core.ViewNode::AtomText(src) => out.push("#atom:" + src.peek_text())
    @core.ViewNode::Dynamic(render) => {
      out.push("#dynamic")
      collect_blueprint_tags(render(), out)
    }
    @core.ViewNode::Component(bp) => out.push("#component:" + bp.name)
    @core.ViewNode::Reusable(handle) => {
      out.push("#reusable")
      collect_blueprint_tags(handle.inner_view(), out)
    }
    @core.ViewNode::ContextProvider(cp) => {
      out.push("#context")
      (cp.push)()
      defer (cp.pop)()
      collect_blueprint_tags(cp.child, out)
    }
    @core.ViewNode::RxList(bp) => {
      out.push("#rx_list:" + bp.peek_length().to_string())
      for row in bp.peek_views() {
        collect_blueprint_tags(row, out)
      }
    }
    @core.ViewNode::Portal(bp) => {
      let key_label = match bp.resolve_export_key() {
        Some(k) => k
        None => "<none>"
      }
      out.push("#portal:" + key_label)
      collect_blueprint_tags(bp.content, out)
    }
  }
}

///|
/// Sample pure-function component demonstrating explicit named optional slots
/// and zero-overhead `.apply(modifier)` customization (zero AOP).
fn card_component(
  title : @delta.Atom[String],
  header? : @core.ViewNode,
  footer? : @core.ViewNode,
  modify? : (@core.ElementBuilder) -> Unit,
) -> @core.ViewNode {
  let b = @core.div()
    ..class("card")
    ..apply(modify)
    ..child_opt(header)
    ..child_el(@core.h2()..rx_text(title))
    ..child_opt(footer)
  b.to_view()
}

///|
test "blueprint construction is host-decoupled and traversable without DOM" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let title = @delta.atom(rt, "Hello Facet")
    let active = @delta.atom(rt, true)
    let tree = card_component(
      title,
      header=@core.view(@core.header()..class("card-hd")..text("Top")),
      footer=@core.fragment([
        @core.view(@core.span()..bool_text(false)),
        @core.empty(),
        @core.view(
          @core.svg()
          ..attr("viewBox", "0 0 10 10")
          ..child_el(@core.circle()..attr("r", "5")),
        ),
      ]),
      modify=fn(b) {
        b
        ..attr("data-role", "demo")
        ..rx_class_toggle("is-active", active)
        ..on_change(fn(_e) { () })
        .on("onDoubleClickCapture", fn(_e) { () })
      },
    )

    let tags : Array[String] = []
    collect_blueprint_tags(tree, tags)
    assert_eq(tags, [
      "div", "header", "#text:Top", "h2", "#atom:Hello Facet", "span", "#bool:",
      "#empty", "svg:svg", "svg:circle",
    ])

    // Verify blueprint structure, modifier application, and normalized event specs.
    match tree {
      @core.ViewNode::Element(bp) => {
        assert_eq(bp.tag, "div")
        assert_eq(bp.is_svg, false)
        assert_eq(bp.classes.length(), 2)
        assert_eq(bp.attrs.length(), 1)
        assert_eq(bp.events.length(), 2)
        assert_eq(bp.events[0].spec.event_name, "input")
        assert_eq(bp.events[0].spec.source_key, "change")
        assert_eq(bp.events[0].spec.capture, false)
        assert_eq(bp.events[1].spec.event_name, "dblclick")
        assert_eq(bp.events[1].spec.source_key, "doubleclick")
        assert_eq(bp.events[1].spec.capture, true)
      }
      _ => abort("expected ViewNode::Element")
    }
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "el auto-detects SVG namespace and style_int/style_num apply auto-unit rules" {
  let b_svg = @core.el("path")..attr("strokeWidth", "2")
  assert_eq(b_svg.blueprint().is_svg, true)
  let b_html = @core.el("a")..attr("once", "1")..attr("online", "true")
  assert_eq(b_html.blueprint().is_svg, false)
  let b_svg_a = @core.svg_el("a")
  assert_eq(b_svg_a.blueprint().is_svg, true)

  let styled = @core.div()
    ..style_int("width", 120)
    ..style_int("zIndex", 5)
    ..style_num("opacity", 0.5)
    ..style_num("paddingLeft", 1.5, unit="rem")
  match styled.blueprint().styles {
    [
      StaticProp("width", "120px"),
      StaticProp("zIndex", "5"),
      StaticProp("opacity", "0.5"),
      StaticProp("paddingLeft", "1.5rem"),
    ] => ()
    _ => abort("unexpected formatted static styles")
  }
}

///|
test "LightBindingEffect zero-allocation for fixed_atom and pure closures, reactive for mutable Atom/Computed/lazy_atom" {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let log : Array[String] = []

  // 1. fixed_atom -> applies once, allocates ZERO LightBindingEffect and ZERO @delta effects.
  let fixed = @delta.fixed_atom("const")
  let b_fixed = @core.LightBindingEffect::bind_atom(rt, fixed, fn(v) {
    log.push("fixed:" + v)
  })
  assert_true(b_fixed is None)
  assert_eq(log, ["fixed:const"])
  let snap0 = @core.get_retained_diagnostics(rt)
  assert_eq(snap0.light_bindings_created, 0)
  assert_eq(snap0.total_active_light_bindings, 0)
  assert_eq(snap0.delta.active_effects, 0)

  // 2. Pure 0-dep closure -> applies once, allocates ZERO effects.
  let b_pure = @core.LightBindingEffect::bind_fn(rt, fn() { "pure" }, fn(v) {
    log.push("fn:" + v)
  })
  assert_true(b_pure is None)
  assert_eq(log, ["fixed:const", "fn:pure"])
  assert_eq(@core.get_retained_diagnostics(rt).light_bindings_created, 0)

  // 3. Mutable Atom, Computed, lazy_atom, and reactive closure.
  let mut bindings : Array[@core.LightBindingEffect] = []
  scope.with_scope(() => {
    let name = @delta.atom(rt, "Alice")
    let upper = @delta.computed(rt, fn() { name.get() + "!" })
    let lazy_a = @delta.lazy_atom(fn() { "[" + name.get() + "]" })

    match
      @core.LightBindingEffect::bind_atom(rt, name, fn(v) {
        log.push("atom:" + v)
      }) {
      Some(b) => bindings.push(b)
      None => abort("mutable atom must create binding")
    }
    bindings.push(
      @core.LightBindingEffect::bind_computed(rt, upper, fn(v) {
        log.push("comp:" + v)
      }),
    )
    match
      @core.LightBindingEffect::bind_atom(rt, lazy_a, fn(v) {
        log.push("lazy:" + v)
      }) {
      Some(b) => bindings.push(b)
      None => abort("reactive lazy_atom must create binding")
    }
    match
      @core.LightBindingEffect::bind_fn(
        rt,
        fn() { "len=" + name.get().length().to_string() },
        fn(v) { log.push("rx:" + v) },
      ) {
      Some(b) => bindings.push(b)
      None => abort("reactive fn must create binding")
    }

    let snap_active = @core.get_retained_diagnostics(rt)
    assert_eq(snap_active.total_active_light_bindings, 4)
    assert_eq(snap_active.delta.active_effects, 4)
    assert_eq(snap_active.is_clean(), false)

    name.set("Bob")
    assert_eq(log, [
      "fixed:const", "fn:pure", "atom:Alice", "comp:Alice!", "lazy:[Alice]", "rx:len=5",
      "atom:Bob", "comp:Bob!", "lazy:[Bob]", "rx:len=3",
    ])

    // Dispose all bindings (and test idempotent double-dispose never underflows).
    for b in bindings {
      b.dispose()
      b.dispose()
    }
    bindings = []

    // Mutations after disposal must not invoke callbacks.
    name.set("Charlie")
    assert_eq(log.length(), 10)
  })
  scope.dispose()
  let snap_final = @core.get_retained_diagnostics(rt)
  assert_eq(snap_final.light_bindings_created, 4)
  assert_eq(snap_final.light_bindings_destroyed, 4)
  assert_eq(snap_final.total_active_light_bindings, 0)
  assert_true(snap_final.is_clean())
  @core.disable_retained_diagnostics()
}

///|
test "Ref and RxRef lifecycle and diagnostics cleanup" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let r : @core.Ref[Int32] = @core.create_ref()
  assert_eq(r.get(), None)
  r.set(Some(42))
  assert_eq(r.get(), Some(42))
  r.set(None)
  assert_eq(r.get(), None)

  scope.with_scope(() => {
    let rx : @core.RxRef[Int32] = @core.create_rx_ref(rt)
    let seen : Array[Int32?] = []
    let h = @delta.autorun(rt, fn() { seen.push(rx.get()) })
    rx.set(Some(7))
    rx.set(None)
    assert_eq(seen, [None, Some(7), None])
    h.dispose()
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "diagnostics disabled by default and epoch-safe on reset" {
  @core.disable_retained_diagnostics()
  assert_eq(@core.is_diagnostics_enabled(), false)
  let rt = @delta.Runtime::new()
  let a = @delta.atom(rt, "x")
  let b = @core.LightBindingEffect::bind_atom(rt, a, fn(_) { () }).unwrap()
  assert_eq(@core.get_retained_diagnostics(rt).total_active_light_bindings, 0)

  // Enabling and resetting while an untracked binding exists must not underflow when disposed.
  @core.enable_retained_diagnostics(reset=true)
  b.dispose()
  a.dispose()
  let snap = @core.get_retained_diagnostics(rt)
  assert_eq(snap.total_active_light_bindings, 0)
  assert_true(snap.is_clean())
  @core.disable_retained_diagnostics()
}

///|
priv struct SampleCounterHandle {
  label : String
  get_count : () -> Int32
}

///|
test "Context[T] tri-backend stack semantics: default, nesting, sibling isolation, blueprint push/pop" {
  let theme : @core.Context[String] = @core.create_context("light")
  let level : @core.Context[Int32] = @core.create_context(0)

  assert_eq(theme.default_value(), "light")
  assert_eq(theme.get(), "light")
  assert_eq(@core.use_context(level), 0)
  assert_eq(theme.stack_depth(), 0)
  assert_eq(level.stack_depth(), 0)

  let observed : Array[String] = []
  theme.with_value("dark", () => {
    observed.push("outer:" + theme.get() + ":" + level.get().to_string())
    assert_eq(theme.stack_depth(), 1)
    level.with_value(2, () => {
      observed.push("mid:" + theme.get() + ":" + level.get().to_string())
      theme.with_value("neon", () => {
        observed.push("inner:" + theme.get() + ":" + level.get().to_string())
        assert_eq(theme.stack_depth(), 2)
      })
      observed.push(
        "after_inner:" + theme.get() + ":" + level.get().to_string(),
      )
      assert_eq(theme.stack_depth(), 1)
    })
    observed.push("sibling:" + theme.get() + ":" + level.get().to_string())
    assert_eq(level.stack_depth(), 0)
  })
  assert_eq(theme.stack_depth(), 0)
  assert_eq(level.stack_depth(), 0)
  assert_eq(theme.get(), "light")
  assert_eq(observed, [
    "outer:dark:0", "mid:dark:2", "inner:neon:2", "after_inner:dark:2", "sibling:dark:0",
  ])

  // Verify host-decoupled blueprint traversal of ContextProvider + Dynamic + Component without DOM.
  let bp = theme.provide(
    "ocean",
    @core.div()
    ..dynamic(fn() { @core.text("theme=" + theme.get()) })
    ..child(
      @core.component(name="Badge", fn(ctx) {
        @core.view(@core.span()..text(ctx.use_context(theme)))
      }),
    )
    .to_view(),
  )
  let tags : Array[String] = []
  collect_blueprint_tags(bp, tags)
  assert_eq(tags, [
    "#context", "div", "#dynamic", "#text:theme=ocean", "#component:Badge",
  ])
  assert_eq(theme.stack_depth(), 0)
}

///|
test "ComponentCtx lazy allocation and strongly-typed expose_to / expose_to_rx without DOM" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_detached_scope()
  let empty_ctx = @core.ComponentCtx::new(rt, scope)
  assert_eq(empty_ctx.has_allocated_hooks(), false)
  // Optional expose_to_opt(None, ...) must NOT allocate any hook arrays.
  let no_ref : @core.Ref[SampleCounterHandle]? = None
  let no_rx : @core.RxRef[SampleCounterHandle]? = None
  empty_ctx.expose_to_opt(no_ref, { label: "none", get_count: fn() { 0 }, })
  empty_ctx.expose_to_rx_opt(no_rx, { label: "none", get_count: fn() { 0 }, })
  assert_eq(empty_ctx.has_allocated_hooks(), false)

  // Using expose_to / expose_to_rx / hooks allocates lazily.
  let href : @core.Ref[SampleCounterHandle] = @core.create_ref()
  let rx_href : @core.RxRef[SampleCounterHandle] = rt.with_scope(scope, fn() {
    @core.create_rx_ref(rt)
  })
  let mut captured_handle : SampleCounterHandle? = None
  let comp_view = @core.component(name="TypedComp", fn(ctx) {
    let count = @delta.atom(ctx.runtime(), 7)
    let handle : SampleCounterHandle = {
      label: "ok",
      get_count: fn() { count.peek() },
    }
    captured_handle = Some(handle)
    ctx.expose_to(href, handle)
    ctx.expose_to_rx(rx_href, handle)
    ctx.on_cleanup(fn() { () })
    @core.view(@core.span()..rx_text_int(count))
  })
  match comp_view {
    @core.ViewNode::Component(bp) => {
      assert_eq(bp.name, "TypedComp")
      let c2 = @core.ComponentCtx::new(rt, scope)
      let inner = rt.with_scope(scope, fn() { (bp.render)(c2) })
      assert_eq(c2.has_allocated_hooks(), true)
      let h = captured_handle.unwrap()
      assert_eq(h.label, "ok")
      assert_eq((h.get_count)(), 7)
      let tags : Array[String] = []
      collect_blueprint_tags(inner, tags)
      assert_eq(tags, ["span", "#atom:7"])
    }
    _ => abort("expected ViewNode::Component")
  }
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "show helper constructs host-decoupled ViewNode::Dynamic" {
  let flag = Ref(true)
  let node = @core.show(fn() { flag.val }, fn() { @core.text("yes") }, fallback=fn() {
    @core.text("no")
  })
  let tags1 : Array[String] = []
  collect_blueprint_tags(node, tags1)
  assert_eq(tags1, ["#dynamic", "#text:yes"])
  flag.val = false
  let tags2 : Array[String] = []
  collect_blueprint_tags(node, tags2)
  assert_eq(tags2, ["#dynamic", "#text:no"])
}

///|
test "ReusableHandle is host-decoupled without DOM and ComponentCtx::reusable allocates lazily" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_detached_scope()
  let ctx = @core.ComponentCtx::new(rt, scope)
  assert_eq(ctx.has_allocated_hooks(), false)

  // Standalone create_reusable performs zero DOM calls and is traversable in Node/native/wasm-gc.
  let standalone = @core.create_reusable(
    @core.div()..class("box")..child_el(@core.input()..value("init")).to_view(),
  )
  assert_eq(standalone.is_mounted(), false)
  assert_eq(standalone.is_destroyed(), false)

  let tags : Array[String] = []
  collect_blueprint_tags(standalone.view(), tags)
  assert_eq(tags, ["#reusable", "div", "input"])

  // Idempotent destroy on unmounted handle leaves diagnostics clean.
  standalone.destroy()
  standalone.destroy()
  assert_eq(standalone.is_destroyed(), true)
  assert_eq(standalone.is_mounted(), false)

  // ComponentCtx::reusable allocates container lazily only when used.
  let comp_reusable = ctx.reusable(
    @core.span()..text("owned-by-comp").to_view(),
  )
  assert_eq(ctx.has_allocated_hooks(), true)
  let tags2 : Array[String] = []
  collect_blueprint_tags(@core.reusable(comp_reusable), tags2)
  assert_eq(tags2, ["#reusable", "span", "#text:owned-by-comp"])

  comp_reusable.destroy()
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "lazy_component and lazy_component_with defer loader until mount without DOM" {
  let rt = @delta.Runtime::new()
  let loader_calls = Ref(0)
  let lazy_c = @core.lazy_component(
    name="AsyncCard",
    fn(resolve, _reject) {
      loader_calls.val = loader_calls.val + 1
      resolve(fn(_ctx) { @core.div()..text("loaded").to_view() })
    },
    fallback=fn(err) {
      match err {
        None => @core.span()..text("loading").to_view()
        Some(msg) => @core.span()..text("err:" + msg).to_view()
      }
    },
  )

  // Creating blueprint & traversing it MUST NOT trigger loader or allocate @delta atoms.
  assert_eq(loader_calls.val, 0)
  assert_eq(lazy_c.is_started(), false)
  assert_eq(lazy_c.is_resolved(), false)
  assert_eq(lazy_c.error(), None)

  let v = lazy_c.view()
  let tags : Array[String] = []
  collect_blueprint_tags(v, tags)
  assert_eq(tags, ["#component:AsyncCard"])
  assert_eq(loader_calls.val, 0)
  assert_eq(lazy_c.is_started(), false)

  // fallback_view inspects fallback synchronously without starting loader.
  let fb_tags : Array[String] = []
  collect_blueprint_tags(lazy_c.fallback_view(), fb_tags)
  assert_eq(fb_tags, ["span", "#text:loading"])
  let err_tags : Array[String] = []
  collect_blueprint_tags(lazy_c.fallback_view(err=Some("net")), err_tags)
  assert_eq(err_tags, ["span", "#text:err:net"])
  assert_eq(loader_calls.val, 0)

  // Parameterized lazy_component_with without fallback defaults fallback_view to Empty.
  let prop_calls = Ref(0)
  let lazy_p : @core.LazyComponentWith[String] = @core.lazy_component_with(
    name="AsyncBadge",
    fn(_resolve, _reject) { prop_calls.val = prop_calls.val + 1 },
  )
  let pv = lazy_p.view("hello")
  let ptags : Array[String] = []
  collect_blueprint_tags(pv, ptags)
  assert_eq(ptags, ["#component:AsyncBadge"])
  let pfb_tags : Array[String] = []
  collect_blueprint_tags(lazy_p.fallback_view(), pfb_tags)
  assert_eq(pfb_tags, ["#empty"])
  assert_eq(prop_calls.val, 0)
  assert_eq(lazy_p.is_started(), false)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "rx_list, rx_list_indexed, and rx_list_views are host-decoupled with zero intermediate RxList" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["alpha", "beta"])
    let before = rt.diagnostics()

    // Constructing blueprints allocates ZERO intermediate RxLists, atoms, effects, or subscriptions.
    let v_plain = @core.rx_list(items, fn(item) {
      @core.li()..text(item).to_view()
    })
    let v_indexed = @core.rx_list_indexed(items, fn(item, idx) {
      @core.li()..rx_text_int(idx)..text(":" + item).to_view()
    })
    let ul_node = @core.ul()
      ..rx_list(items, fn(item) { @core.li()..text(item).to_view() })
      .to_view()

    let after_build = rt.diagnostics()
    assert_eq(after_build.total_active_signals(), before.total_active_signals())
    assert_eq(after_build.active_custom_signals, before.active_custom_signals)
    assert_eq(after_build.active_atoms, before.active_atoms)
    assert_eq(after_build.active_effects, before.active_effects)
    assert_eq(after_build.active_scopes, before.active_scopes)

    // Traverse all blueprints in Node / native / wasm-gc without DOM.
    let tags_plain : Array[String] = []
    collect_blueprint_tags(v_plain, tags_plain)
    assert_eq(tags_plain, [
      "#rx_list:2", "li", "#text:alpha", "li", "#text:beta",
    ])

    let tags_indexed : Array[String] = []
    collect_blueprint_tags(v_indexed, tags_indexed)
    assert_eq(tags_indexed, [
      "#rx_list:2", "li", "#atom:0", "#text::alpha", "li", "#atom:1", "#text::beta",
    ])

    let tags_ul : Array[String] = []
    collect_blueprint_tags(ul_node, tags_ul)
    assert_eq(tags_ul, [
      "ul", "#rx_list:2", "li", "#text:alpha", "li", "#text:beta",
    ])

    // Mutate source list and confirm blueprint peek reflects latest items with zero extra allocations.
    items.push("gamma")
    let tags_after : Array[String] = []
    collect_blueprint_tags(v_indexed, tags_after)
    assert_eq(tags_after, [
      "#rx_list:3", "li", "#atom:0", "#text::alpha", "li", "#atom:1", "#text::beta",
      "li", "#atom:2", "#text::gamma",
    ])
    let after_traverse = rt.diagnostics()
    assert_eq(
      after_traverse.total_active_signals(),
      before.total_active_signals(),
    )
    assert_eq(
      after_traverse.active_custom_signals,
      before.active_custom_signals,
    )
    assert_eq(after_traverse.active_atoms, before.active_atoms)
    assert_eq(after_traverse.active_effects, before.active_effects)

    // rx_list_views blueprint traversal with heterogeneous ViewNodes.
    let view_items = @delta.rx_list(rt, [
      @core.view(@core.span()..text("v0")),
      @core.empty(),
      @core.text("v2"),
    ])
    let v_views = @core.rx_list_views(view_items)
    let tags_views : Array[String] = []
    collect_blueprint_tags(v_views, tags_views)
    assert_eq(tags_views, [
      "#rx_list:3", "span", "#text:v0", "#empty", "#text:v2",
    ])
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
priv suberror TestSentinelErr {
  Boom(String)
}

///|
test "Portal blueprint construction and resolve_export_key priority without DOM" {
  // 1. portal_key wins over ElementId and Selector.
  let p1 = @core.portal_to_id(
    "modal-root",
    @core.div()..text("hi").to_view(),
    portal_key="custom-key",
  )
  match p1 {
    @core.ViewNode::Portal(bp) => {
      assert_eq(bp.resolve_export_key(), Some("custom-key"))
      assert_eq(bp.destroy_on_unmount, true)
    }
    _ => abort("expected ViewNode::Portal")
  }

  // 2. Empty portal_key falls through to non-empty ElementId.
  let p2 = @core.portal_to_id(
    "drawer-root",
    @core.empty(),
    portal_key="",
    destroy_on_unmount=false,
  )
  match p2 {
    @core.ViewNode::Portal(bp) => {
      assert_eq(bp.resolve_export_key(), Some("drawer-root"))
      assert_eq(bp.destroy_on_unmount, false)
    }
    _ => abort("expected ViewNode::Portal")
  }

  // 3. Empty ElementId with no portal_key yields None (invalid/empty key).
  let p3 = @core.portal_to_id("", @core.empty())
  match p3 {
    @core.ViewNode::Portal(bp) => assert_eq(bp.resolve_export_key(), None)
    _ => abort("expected ViewNode::Portal")
  }

  // 4. Bare #id selector yields id; complex or empty selectors yield None unless portal_key set.
  let p4 = @core.portal_to_selector("#toast_1-a", @core.empty())
  match p4 {
    @core.ViewNode::Portal(bp) =>
      assert_eq(bp.resolve_export_key(), Some("toast_1-a"))
    _ => abort("expected ViewNode::Portal")
  }
  let invalid_selectors = [
    "", "#", ".modal", "div#modal", "#a .b", "#a.b", "#a:first-child", "#a[data-x]",
    "#a>b", "#a+b", "#a~b", "#a,b",
  ]
  for sel in invalid_selectors {
    match @core.portal_to_selector(sel, @core.empty()) {
      @core.ViewNode::Portal(bp) => assert_eq(bp.resolve_export_key(), None)
      _ => abort("expected ViewNode::Portal")
    }
  }
  match @core.portal_to_selector(".modal", @core.empty(), portal_key="k") {
    @core.ViewNode::Portal(bp) => assert_eq(bp.resolve_export_key(), Some("k"))
    _ => abort("expected ViewNode::Portal")
  }

  // 5. Blueprint traversal descends cleanly without DOM.
  let tags : Array[String] = []
  collect_blueprint_tags(p1, tags)
  assert_eq(tags, ["#portal:custom-key", "div", "#text:hi"])
}

///|
test "StyleSheetEntry slot bindings and with_ssr_style_sink nesting & raise defer cleanup" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let e1 = @core.StyleSheetEntry::new(
    "axs-1",
    ".axs-1{color:red}",
    order_tier=1,
    order_sub=2,
    order_key="k1",
  )
  let e2 = @core.StyleSheetEntry::new("axs-2", ".axs-2{display:flex}")

  // Blueprint recording for static and reactive style_sheet bindings.
  scope.with_scope(() => {
    let sheet_atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
      rt,
      Some(e2),
    )
    let sheet_comp : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(
      rt,
      fn() { sheet_atom.get() },
    )
    let b = @core.div()
      ..class("base")
      ..style_sheet(e1)
      ..rx_style_sheet_atom(sheet_atom)
      ..rx_style_sheet_computed(sheet_comp)
      ..rx_style_sheet(fn() { None })
    assert_eq(b.blueprint().style_sheets.length(), 4)
    assert_eq(b.blueprint().classes.length(), 1)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())

  // Outside SSR, emit_ssr_style is a safe no-op.
  assert_eq(@core.has_active_ssr_style_sink(), false)
  @core.emit_ssr_style(e1)
  assert_eq(@core.has_active_ssr_style_sink(), false)

  // Nested sinks isolate Portal bucket from main bucket.
  let outer_entries : Array[@core.StyleSheetEntry] = []
  let inner_entries : Array[@core.StyleSheetEntry] = []
  @core.with_ssr_style_sink(fn(e) { outer_entries.push(e) }, () => {
    assert_eq(@core.has_active_ssr_style_sink(), true)
    @core.emit_ssr_style(e1)
    @core.with_ssr_style_sink(fn(e) { inner_entries.push(e) }, () => {
      @core.emit_ssr_style(e2)
    })
    @core.emit_ssr_style(e1)
  })
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_eq(outer_entries, [e1, e1])
  assert_eq(inner_entries, [e2])

  // Checked error propagation MUST still pop sink via defer.
  let saw_active = Ref(false)
  let caught = Ref(false)
  @core.with_ssr_style_sink(fn(e) { outer_entries.push(e) }, fn() raise TestSentinelErr {
    saw_active.val = @core.has_active_ssr_style_sink()
    raise TestSentinelErr::Boom("style-fail")
  }) catch {
    TestSentinelErr::Boom(msg) => {
      assert_eq(msg, "style-fail")
      caught.val = true
    }
  }
  assert_eq(saw_active.val, true)
  assert_eq(caught.val, true)
  assert_eq(@core.has_active_ssr_style_sink(), false)
}

///|
test "with_ssr_mode nesting, raise defer cleanup, and LazyComponent SSR sync fallback" {
  assert_eq(@core.is_ssr_mode(), false)
  let observed : Array[Bool] = []
  @core.with_ssr_mode(fn() {
    observed.push(@core.is_ssr_mode())
    @core.with_ssr_mode(fn() { observed.push(@core.is_ssr_mode()) })
    observed.push(@core.is_ssr_mode())
  })
  observed.push(@core.is_ssr_mode())
  assert_eq(observed, [true, true, true, false])

  // Checked error unwind MUST restore is_ssr_mode() == false.
  let saw_ssr = Ref(false)
  let caught = Ref(false)
  @core.with_ssr_mode(fn() raise TestSentinelErr {
    saw_ssr.val = @core.is_ssr_mode()
    raise TestSentinelErr::Boom("ssr-fail")
  }) catch {
    TestSentinelErr::Boom(msg) => {
      assert_eq(msg, "ssr-fail")
      caught.val = true
    }
  }
  assert_eq(saw_ssr.val, true)
  assert_eq(caught.val, true)
  assert_eq(@core.is_ssr_mode(), false)

  // LazyComponent & LazyComponentWith executed inside with_ssr_mode MUST NOT
  // start loader or allocate @delta Atoms/listeners, and must return Dynamic(fallback).
  let rt = @delta.Runtime::new()
  let loader_calls = Ref(0)
  let lazy_c = @core.lazy_component(
    name="SsrLazy",
    fn(resolve, _reject) {
      loader_calls.val = loader_calls.val + 1
      resolve(fn(_ctx) { @core.div()..text("loaded").to_view() })
    },
    fallback=fn(err) {
      match err {
        None => @core.span()..text("ssr-loading").to_view()
        Some(e) => @core.span()..text("err:" + e).to_view()
      }
    },
  )
  let scope = rt.create_detached_scope()
  @core.with_ssr_mode(() => {
    match lazy_c.view() {
      @core.ViewNode::Component(bp) => {
        let comp_ctx = @core.ComponentCtx::new(rt, scope)
        let body = rt.with_scope(scope, fn() { (bp.render)(comp_ctx) })
        assert_eq(loader_calls.val, 0)
        assert_eq(lazy_c.is_started(), false)
        assert_eq(comp_ctx.has_allocated_hooks(), false)
        let tags : Array[String] = []
        collect_blueprint_tags(body, tags)
        assert_eq(tags, ["#dynamic", "span", "#text:ssr-loading"])
      }
      _ => abort("expected ViewNode::Component")
    }
  })
  scope.dispose()
  assert_eq(loader_calls.val, 0)
  assert_eq(lazy_c.is_started(), false)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "table_needs_tbody_wrap single source of truth predicate" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let theme : @core.Context[String] = @core.create_context("light")

  // Empty table -> false
  assert_eq(@core.table_needs_tbody_wrap([]), false)
  // Bare HTML <tr> -> true
  assert_eq(@core.table_needs_tbody_wrap([@core.tr().to_view()]), true)
  // Uppercase bare <TR> -> true
  assert_eq(@core.table_needs_tbody_wrap([@core.html_el("TR").to_view()]), true)
  // SVG <tr/> -> false
  assert_eq(@core.table_needs_tbody_wrap([@core.svg_el("tr").to_view()]), false)
  // Explicit tbody / thead / tfoot / caption / colgroup -> false (even alongside tr)
  assert_eq(
    @core.table_needs_tbody_wrap([@core.thead().to_view(), @core.tr().to_view()]),
    false,
  )
  assert_eq(@core.table_needs_tbody_wrap([@core.tbody().to_view()]), false)
  assert_eq(
    @core.table_needs_tbody_wrap([@core.html_el("tfoot").to_view()]),
    false,
  )
  assert_eq(
    @core.table_needs_tbody_wrap([@core.html_el("caption").to_view()]),
    false,
  )
  assert_eq(
    @core.table_needs_tbody_wrap([@core.html_el("colgroup").to_view()]),
    false,
  )
  // Explicit tbody inside Fragment / ContextProvider -> false
  assert_eq(
    @core.table_needs_tbody_wrap([
      theme.provide("dark", @core.fragment([@core.tbody().to_view()])),
    ]),
    false,
  )
  // Bare <tr> inside Fragment / ContextProvider -> true
  assert_eq(
    @core.table_needs_tbody_wrap([
      theme.provide("dark", @core.fragment([@core.tr().to_view()])),
    ]),
    true,
  )
  // Dynamic / StaticArray / RxList -> true (also penetrating Fragment/ContextProvider)
  assert_eq(
    @core.table_needs_tbody_wrap([@core.dynamic(fn() { @core.tr().to_view() })]),
    true,
  )
  assert_eq(
    @core.table_needs_tbody_wrap([@core.static_array([@core.tr().to_view()])]),
    true,
  )
  scope.with_scope(() => {
    let rows = @delta.rx_list(rt, ["a", "b"])
    let list_view = @core.rx_list(rows, fn(x) {
      @core.tr()..child_el(@core.td()..text(x)).to_view()
    })
    assert_eq(@core.table_needs_tbody_wrap([list_view]), true)
    assert_eq(
      @core.table_needs_tbody_wrap([theme.provide("x", list_view)]),
      true,
    )
    assert_eq(
      @core.table_needs_tbody_wrap([@core.tbody().to_view(), list_view]),
      false,
    )
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "extract_static_id resolves effective static id and respects reactive overrides" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let b1 = @core.div()..id("hero")
  assert_eq(@core.extract_static_id(b1.blueprint().attrs), Some("hero"))
  let b2 = @core.div()..id("first")..id("second")
  assert_eq(@core.extract_static_id(b2.blueprint().attrs), Some("second"))
  let b3 = @core.div()..id("first")..attr_opt("id", None)
  assert_eq(@core.extract_static_id(b3.blueprint().attrs), None)
  let b4 = @core.div()..id("")
  assert_eq(@core.extract_static_id(b4.blueprint().attrs), None)
  scope.with_scope(() => {
    let rx_id = @delta.atom(rt, "dyn")
    let b5 = @core.div()..id("static")..rx_attr("id", rx_id)
    assert_eq(@core.extract_static_id(b5.blueprint().attrs), None)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "ElementBlueprint::children_mode, canonical_attr_key, and is_static_attr_shadowed single sources of truth" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()

  // 1. children_mode: Void, InnerHtmlControlled, TextareaValueControlled, NormalChildren
  assert_eq(
    @core.br().blueprint().children_mode(),
    @core.ElementChildrenMode::Void,
  )
  assert_eq(
    @core.svg_el("input").blueprint().children_mode(),
    @core.ElementChildrenMode::NormalChildren,
  )
  assert_eq(
    @core.div()
    ..attr("dangerouslySetInnerHTML", "<b>x</b>")
    .blueprint()
    .children_mode(),
    @core.ElementChildrenMode::InnerHtmlControlled,
  )
  assert_eq(
    @core.svg_el("g")
    ..attr("dangerouslySetInnerHTML", "x")
    .blueprint()
    .children_mode(),
    @core.ElementChildrenMode::NormalChildren,
  )
  assert_eq(
    @core.textarea()..value("a").blueprint().children_mode(),
    @core.ElementChildrenMode::TextareaValueControlled,
  )
  assert_eq(
    @core.textarea()..attr("value", "a").blueprint().children_mode(),
    @core.ElementChildrenMode::TextareaValueControlled,
  )
  assert_eq(
    @core.textarea()
    ..attr("value", "a")
    ..text("child")
    .blueprint()
    .children_mode(),
    @core.ElementChildrenMode::NormalChildren,
  )
  assert_eq(
    @core.div()..text("normal").blueprint().children_mode(),
    @core.ElementChildrenMode::NormalChildren,
  )

  // 2. canonical_attr_key
  assert_eq(@core.canonical_attr_key("className", false), "class")
  assert_eq(@core.canonical_attr_key("class", true), "class")
  assert_eq(@core.canonical_attr_key("htmlFor", false), "for")
  assert_eq(@core.canonical_attr_key("for", false), "for")
  assert_eq(@core.canonical_attr_key("htmlFor", true), "htmlFor")
  assert_eq(@core.canonical_attr_key("xlinkHref", true), "xlink:href")
  assert_eq(@core.canonical_attr_key("xlink:href", true), "xlink:href")
  assert_eq(@core.canonical_attr_key("strokeWidth", true), "stroke-width")
  assert_eq(@core.canonical_attr_key("data-x", false), "data-x")

  // 3. is_static_attr_shadowed across attrs / classes / styles / form_bindings
  let b_for = @core.label()..attr("htmlFor", "a")..attr("for", "b")
  assert_eq(b_for.blueprint().is_static_attr_shadowed(0), true)
  assert_eq(b_for.blueprint().is_static_attr_shadowed(1), false)

  let b_xlink = @core.svg_el("use")
    ..attr("xlinkHref", "#a")
    ..attr("xlink:href", "#b")
  assert_eq(b_xlink.blueprint().is_static_attr_shadowed(0), true)
  assert_eq(b_xlink.blueprint().is_static_attr_shadowed(1), false)

  let b_style = @core.div()
    ..attr("style", "background:blue")
    ..style("color", "red")
  assert_eq(b_style.blueprint().is_static_attr_shadowed(0), true)

  let b_style_plain = @core.div()..attr("style", "background:blue")
  assert_eq(b_style_plain.blueprint().is_static_attr_shadowed(0), false)

  let b_val = @core.input()..attr("value", "init")..value("override")
  assert_eq(b_val.blueprint().is_static_attr_shadowed(0), true)

  let b_chk = @core.input()..bool_attr("checked", true)..checked(false)
  assert_eq(b_chk.blueprint().is_static_attr_shadowed(0), true)

  let b_sel = @core.option()..bool_attr("selected", true)..selected(false)
  assert_eq(b_sel.blueprint().is_static_attr_shadowed(0), true)

  scope.with_scope(() => {
    let a = @delta.atom(rt, "<em>x</em>")
    assert_eq(
      @core.div()
      ..rx_attr("dangerouslySetInnerHTML", a)
      .blueprint()
      .children_mode(),
      @core.ElementChildrenMode::InnerHtmlControlled,
    )
    let ta_a = @delta.atom(rt, "hi")
    assert_eq(
      @core.textarea()..rx_attr("value", ta_a).blueprint().children_mode(),
      @core.ElementChildrenMode::TextareaValueControlled,
    )
  })

  // 4. element_text_mode single source of truth (HTML Normal/Rcdata/Rawtext vs SVG Normal)
  assert_eq(
    @core.element_text_mode("div", false),
    @core.ElementTextMode::Normal,
  )
  assert_eq(
    @core.element_text_mode("textarea", false),
    @core.ElementTextMode::Rcdata,
  )
  assert_eq(
    @core.element_text_mode("TITLE", false),
    @core.ElementTextMode::Rcdata,
  )
  for
    raw_tag in [
      "style", "SCRIPT", "xmp", "Iframe", "noembed", "noframes", "noscript",
    ] {
    assert_eq(
      @core.element_text_mode(raw_tag, false),
      @core.ElementTextMode::Rawtext,
    )
    assert_eq(
      @core.element_text_mode(raw_tag, true),
      @core.ElementTextMode::Normal,
    )
  }
  assert_eq(
    @core.element_text_mode("title", true),
    @core.ElementTextMode::Normal,
  )

  // 5. is_controlled_select single source of truth
  assert_eq(@core.select().blueprint().is_controlled_select(), false)
  assert_eq(@core.select()..value("a").blueprint().is_controlled_select(), true)
  assert_eq(
    @core.select()..select_values(["a", "b"]).blueprint().is_controlled_select(),
    true,
  )
  assert_eq(
    @core.select()..attr("value", "a").blueprint().is_controlled_select(),
    true,
  )
  assert_eq(
    @core.html_el("SELECT")..value("x").blueprint().is_controlled_select(),
    true,
  )
  assert_eq(
    @core.svg_el("select")..value("x").blueprint().is_controlled_select(),
    false,
  )
  assert_eq(@core.div()..value("x").blueprint().is_controlled_select(), false)

  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "ssr_slot_open_marker and ssr_slot_close_anchor form a 1:1 bijection over all 5 non-root host slots" {
  let pairs : Array[(String, String)] = [
    ("computed node", "facet:d"),
    ("rx list item", "facet:r"),
    ("array item", "facet:a"),
    ("reusable", "facet:u"),
    ("unhandledChild", "facet:c"),
  ]
  for pair in pairs {
    let (close_anchor, open_marker) = pair
    assert_eq(@core.ssr_slot_open_marker(close_anchor), Some(open_marker))
    assert_eq(@core.ssr_slot_close_anchor(open_marker), Some(close_anchor))
    // Non-overlapping domains
    assert_eq(@core.ssr_slot_open_marker(open_marker), None)
    assert_eq(@core.ssr_slot_close_anchor(close_anchor), None)
  }
  for
    non_slot in [
      "root", "rx list", "empty", "fragment start", "facet:t", "facet:/t", "facet:0",
      "",
    ] {
    assert_eq(@core.ssr_slot_open_marker(non_slot), None)
    assert_eq(@core.ssr_slot_close_anchor(non_slot), None)
  }
}
