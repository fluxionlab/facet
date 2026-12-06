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
