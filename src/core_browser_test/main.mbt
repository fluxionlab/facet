///|
extern "js" fn js_report_summary(
  suite : String,
  passed : Int32,
  failed : Int32,
  failures_json : String,
) -> Unit =
  #|(suite, passed, failed, failuresJson) => {
  #|  window.__FACET_BROWSER_SUMMARY__ = {
  #|    suite,
  #|    passed,
  #|    failed,
  #|    failures: JSON.parse(failuresJson),
  #|  };
  #|}

///|
extern "js" fn js_set_dirty_input_value(
  el : @dom.DomElement,
  v : String,
) -> Unit =
  #|(el, v) => { el.value = v; }

///|
extern "js" fn js_set_dirty_checked(el : @dom.DomElement, v : Bool) -> Unit =
  #|(el, v) => { el.checked = v; }

///|
extern "js" fn js_encode_json_string(s : String) -> String =
  #|(s) => JSON.stringify(s)

///|
priv struct Runner {
  mut passed : Int32
  mut failed : Int32
  failures : Array[String]
}

///|
fn Runner::new() -> Runner {
  { passed: 0, failed: 0, failures: [], }
}

///|
fn Runner::check(self : Runner, name : String, cond : Bool) -> Unit {
  if cond {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(name)
  }
}

///|
fn Runner::check_eq_str(
  self : Runner,
  name : String,
  actual : String,
  expected : String,
) -> Unit {
  if actual == expected {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name + " (actual=" + actual + ", expected=" + expected + ")",
    )
  }
}

///|
fn Runner::check_eq_int(
  self : Runner,
  name : String,
  actual : Int32,
  expected : Int32,
) -> Unit {
  if actual == expected {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name +
      " (actual=" +
      actual.to_string() +
      ", expected=" +
      expected.to_string() +
      ")",
    )
  }
}

///|
fn Runner::finish(self : Runner, suite : String) -> Unit {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < self.failures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(js_encode_json_string(self.failures[i]))
  }
  buf.write_char(']')
  js_report_summary(suite, self.passed, self.failed, buf.to_string())
}

///|
fn make_container(app : @dom.DomElement) -> @dom.DomElement {
  let box = @dom.create_html_element("div")
  app.as_node().append_child(box.as_node())
  box
}

///|
fn cleanup_container(box : @dom.DomElement) -> Unit {
  box.as_node().remove()
}

///|
fn assert_clean_after_destroy(
  r : Runner,
  label : String,
  rt : @delta.Runtime,
  box : @dom.DomElement,
  root : @core.Root,
) -> Unit {
  root.destroy()
  // Second idempotent destroy must never underflow counters or throw.
  root.destroy()
  r.check_eq_int(
    label + ": container empty after destroy",
    box.as_node().child_count(),
    0,
  )
  let snap = @core.get_retained_diagnostics(rt)
  r.check_eq_int(
    label + ": total_active_hosts == 0",
    snap.total_active_hosts,
    0,
  )
  r.check_eq_int(
    label + ": compact_hosts_active == 0",
    snap.compact_hosts_active,
    0,
  )
  r.check_eq_int(
    label + ": total_active_light_bindings == 0",
    snap.total_active_light_bindings,
    0,
  )
  r.check_eq_int(
    label + ": dom_listeners_active == 0",
    snap.dom_listeners_active,
    0,
  )
  r.check(label + ": delta clean", snap.delta.is_clean())
  r.check(label + ": snapshot is_clean", snap.is_clean())
}

///|
/// Pure-function component with explicit named optional slots & zero-overhead Modifier.
fn test_card(
  title : @delta.Atom[String],
  header? : @core.ViewNode,
  footer? : @core.ViewNode,
  modify? : (@core.ElementBuilder) -> Unit,
) -> @core.ViewNode {
  let b = @core.div()
    ..class("card")
    ..apply(modify)
    ..child_opt(header)
    ..child_el(@core.h2()..class("card-title")..rx_text(title))
    ..child_opt(footer)
  b.to_view()
}

///|
fn test_static_svg_fragment_and_zero_effect(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  let fixed = @delta.fixed_atom("fixed-ok")
  let view = @core.fragment([
    @core.view(
      @core.div()
      ..id("static-root")
      ..class("alpha beta")
      ..attr("once", "keep-once")
      ..attr("online", "keep-online")
      ..style_int("width", 120)
      ..style_int("zIndex", 3)
      ..rx_attr("data-fixed", fixed)
      ..rx_text(fixed)
      ..rx_text_fn(fn() { "-pure" })
      ..bool_text(false)
      ..bool_text(true),
    ),
    @core.view(
      @core.svg()
      ..id("svg-root")
      ..class("icon")
      ..attr("viewBox", "0 0 24 24")
      ..child_el(
        @core.path()
        ..attr("strokeWidth", "2")
        ..attr("xlink:href", "#shape")
        ..attr("d", "M0 0"),
      )
      ..child_el(@core.svg_el("a")..attr("xlinkHref", "#link")),
    ),
  ])
  root.render(view)

  // Static & fixed_atom & pure-fn bindings must allocate ZERO LightBindingEffect and ZERO @delta effects.
  let snap = @core.get_retained_diagnostics(rt)
  r.check(
    "static/svg/frag: hosts_active > 0 while mounted",
    snap.total_active_hosts > 0,
  )
  r.check_eq_int(
    "static/svg/frag: zero light bindings",
    snap.light_bindings_created,
    0,
  )
  r.check_eq_int(
    "static/svg/frag: zero delta effects",
    snap.delta.active_effects,
    0,
  )
  r.check("static/svg/frag: not clean while mounted", !snap.is_clean())

  // HTML static assertions + non-event once/online + boolean text normalized to "".
  let static_el = box.query_selector("#static-root").unwrap()
  r.check_eq_str("static html class", static_el.get_class_name(), "alpha beta")
  r.check_eq_str(
    "static once attr preserved",
    static_el.get_attribute("once").unwrap_or(""),
    "keep-once",
  )
  r.check_eq_str(
    "static online attr preserved",
    static_el.get_attribute("online").unwrap_or(""),
    "keep-online",
  )
  r.check_eq_str(
    "static fixed_atom attr",
    static_el.get_attribute("data-fixed").unwrap_or(""),
    "fixed-ok",
  )
  r.check_eq_str(
    "static style_int auto px",
    static_el.get_style_property("width"),
    "120px",
  )
  r.check_eq_str(
    "static style_int unitless z-index",
    static_el.get_style_property("z-index"),
    "3",
  )
  r.check_eq_str(
    "static text + fixed_atom + pure fn + bool('')",
    static_el.as_node().text_content(),
    "fixed-ok-pure",
  )
  // Optimistic DomText placeholder for AtomHost inside element: zero comment nodes inside static_el!
  let mut comment_count = 0
  for n in static_el.as_node().child_nodes() {
    if n.node_type() == 8 {
      comment_count = comment_count + 1
    }
  }
  r.check_eq_int(
    "AtomHost inside element uses optimistic Text (0 comment nodes)", comment_count,
    0,
  )

  // SVG namespace & attribute normalization assertions.
  let svg_root = box.query_selector("#svg-root").unwrap()
  r.check("svg namespace", svg_root.is_svg())
  r.check_eq_str(
    "svg namespace URI",
    svg_root.namespace_uri(),
    @dom.SVG_NAMESPACE,
  )
  r.check_eq_str("svg class", svg_root.get_class_name(), "icon")
  let path_el = svg_root.query_selector("path").unwrap()
  r.check("svg path namespace", path_el.is_svg())
  r.check_eq_str(
    "svg strokeWidth -> stroke-width",
    path_el.get_attribute("stroke-width").unwrap_or(""),
    "2",
  )
  r.check(
    "svg xlink:href set",
    path_el.get_attribute("xlink:href") == Some("#shape") ||
    path_el.get_attribute("href") == Some("#shape"),
  )
  let svg_a = svg_root.query_selector("a").unwrap()
  r.check("explicit svg_el('a') uses SVG namespace", svg_a.is_svg())

  assert_clean_after_destroy(r, "static_svg_frag", rt, box, root)
  cleanup_container(box)
}

///|
fn test_slots_modifier_and_local_updates(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  let clicks : Array[String] = []
  scope.with_scope(fn() {
    let title = @delta.atom(rt, "Initial")
    let count = @delta.atom(rt, 1)
    let badge = @delta.computed(rt, fn() { "Count:" + count.get().to_string() })
    let theme = @delta.atom(rt, "dark")
    let active = @delta.atom(rt, true)
    let loading = @delta.atom(rt, false)
    let opt_attr : @delta.Atom[String?] = @delta.atom(rt, Some("v1"))
    let aria_open = @delta.atom(rt, false)
    let hidden_flag = @delta.atom(rt, true)
    let styles_atom = @delta.atom(rt, [
      ("color", "rgb(255, 0, 0)"),
      ("backgroundColor", "rgb(0, 0, 255)"),
      ("--accent", "10px"),
    ])
    let prop_margin = @delta.atom(rt, Some("8px"))

    let view = test_card(
      title,
      header=@core.view(@core.header()..class("hd")..rx_text_computed(badge)),
      footer=@core.view(@core.footer()..class("ft")..rx_text_int(count)),
      modify=fn(b) {
        b
        ..id("card-1")
        ..class("panel")
        ..rx_class(theme)
        ..rx_class_toggle("is-active", active)
        ..rx_class_toggle("is-loading", loading)
        ..rx_attr_opt("data-state", opt_attr)
        ..rx_bool_attr("aria-expanded", aria_open)
        ..rx_bool_attr("data-open", aria_open)
        ..rx_bool_attr("contenteditable", aria_open)
        ..rx_bool_attr("hidden", hidden_flag)
        ..style("display", "block")
        ..rx_style(styles_atom)
        ..rx_style_prop_opt("marginTop", prop_margin)
        .on_click(fn(_e) { clicks.push("card") })
      },
    )
    root.render(view)

    let snap_mid = @core.get_retained_diagnostics(rt)
    r.check("slots/local: hosts_active > 0", snap_mid.total_active_hosts > 0)
    r.check(
      "slots/local: light_bindings > 0",
      snap_mid.total_active_light_bindings > 0,
    )
    r.check_eq_int(
      "slots/local: dom_listeners == 1",
      snap_mid.dom_listeners_active,
      1,
    )

    let card_before = box.query_selector("#card-1").unwrap()
    let hd_before = box.query_selector(".hd").unwrap()
    let h2_before = box.query_selector(".card-title").unwrap()
    let ft_before = box.query_selector(".ft").unwrap()

    r.check_eq_str(
      "initial card class",
      card_before.get_class_name(),
      "card panel dark is-active",
    )
    r.check_eq_str(
      "initial header computed text",
      hd_before.as_node().text_content(),
      "Count:1",
    )
    r.check_eq_str(
      "initial title atom text",
      h2_before.as_node().text_content(),
      "Initial",
    )
    r.check_eq_str(
      "initial footer int text",
      ft_before.as_node().text_content(),
      "1",
    )
    r.check_eq_str(
      "initial data-state",
      card_before.get_attribute("data-state").unwrap_or(""),
      "v1",
    )
    r.check_eq_str(
      "aria-expanded=false literal",
      card_before.get_attribute("aria-expanded").unwrap_or(""),
      "false",
    )
    r.check_eq_str(
      "data-open=false literal",
      card_before.get_attribute("data-open").unwrap_or(""),
      "false",
    )
    r.check_eq_str(
      "contenteditable=false literal",
      card_before.get_attribute("contenteditable").unwrap_or(""),
      "false",
    )
    r.check("hidden=true present", card_before.has_attribute("hidden"))
    r.check_eq_str(
      "initial style color",
      card_before.get_style_property("color"),
      "rgb(255, 0, 0)",
    )
    r.check_eq_str(
      "initial style bg",
      card_before.get_style_property("background-color"),
      "rgb(0, 0, 255)",
    )
    r.check_eq_str(
      "initial style custom prop",
      card_before.get_style_property("--accent"),
      "10px",
    )
    r.check_eq_str(
      "initial style margin-top",
      card_before.get_style_property("margin-top"),
      "8px",
    )

    // Mutate reactive atoms and verify strictly in-place updates (parent ===).
    title.set("Updated")
    count.set(42)
    theme.set("light")
    active.set(false)
    loading.set(true)
    opt_attr.set(None)
    aria_open.set(true)
    hidden_flag.set(false)
    styles_atom.set([("color", "rgb(0, 128, 0)")])
    prop_margin.set(None)

    let card_after = box.query_selector("#card-1").unwrap()
    let hd_after = box.query_selector(".hd").unwrap()
    let h2_after = box.query_selector(".card-title").unwrap()
    let ft_after = box.query_selector(".ft").unwrap()

    r.check(
      "parent card element identity === preserved",
      card_before.same_element(card_after),
    )
    r.check(
      "header element identity === preserved",
      hd_before.same_element(hd_after),
    )
    r.check(
      "h2 element identity === preserved",
      h2_before.same_element(h2_after),
    )
    r.check(
      "footer element identity === preserved",
      ft_before.same_element(ft_after),
    )

    r.check_eq_str(
      "updated title",
      h2_after.as_node().text_content(),
      "Updated",
    )
    r.check_eq_str(
      "updated computed badge",
      hd_after.as_node().text_content(),
      "Count:42",
    )
    r.check_eq_str(
      "updated footer int",
      ft_after.as_node().text_content(),
      "42",
    )
    r.check_eq_str(
      "updated class composition preserves static + updates theme & toggles",
      card_after.get_class_name(),
      "card panel light is-loading",
    )
    r.check(
      "opt_attr None removes attribute",
      !card_after.has_attribute("data-state"),
    )
    r.check_eq_str(
      "aria-expanded=true",
      card_after.get_attribute("aria-expanded").unwrap_or(""),
      "true",
    )
    r.check(
      "hidden=false removes attribute",
      !card_after.has_attribute("hidden"),
    )
    r.check_eq_str(
      "static display preserved",
      card_after.get_style_property("display"),
      "block",
    )
    r.check_eq_str(
      "updated style color",
      card_after.get_style_property("color"),
      "rgb(0, 128, 0)",
    )
    r.check_eq_str(
      "omitted background-color cleared",
      card_after.get_style_property("background-color"),
      "",
    )
    r.check_eq_str(
      "omitted --accent cleared",
      card_after.get_style_property("--accent"),
      "",
    )
    r.check_eq_str(
      "rx_style_prop_opt None cleared margin-top",
      card_after.get_style_property("margin-top"),
      "",
    )

    // Clear theme and loading to verify static base classes remain intact.
    theme.set("")
    loading.set(false)
    r.check_eq_str(
      "clearing dynamic classes leaves static base intact",
      card_after.get_class_name(),
      "card panel",
    )

    // Modifier event listener fires.
    card_after.click()
    r.check_eq_int("modifier click handler fired", clicks.length(), 1)
  })

  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "slots_modifier_local", rt, box, root)

  // Also test card_component with omitted optional slots & modifier (None).
  let rt2 = @delta.Runtime::new()
  let scope2 = rt2.create_scope()
  let root2 = @core.create_root(rt2, box)
  scope2.with_scope(fn() {
    let t = @delta.atom(rt2, "Minimal")
    root2.render(test_card(t))
    r.check(
      "omitted header slot not rendered",
      box.query_selector(".hd") is None,
    )
    r.check(
      "omitted footer slot not rendered",
      box.query_selector(".ft") is None,
    )
    r.check_eq_str(
      "minimal card title",
      box.query_selector(".card-title").unwrap().as_node().text_content(),
      "Minimal",
    )
  })
  root2.destroy()
  scope2.dispose()
  assert_clean_after_destroy(r, "minimal_card", rt2, box, root2)
  cleanup_container(box)
}

///|
fn test_controlled_forms(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(fn() {
    let text_val : @delta.Atom[String?] = @delta.atom(rt, Some("hello"))
    let area_val : @delta.Atom[String?] = @delta.atom(rt, Some("line1"))
    let checked_val = @delta.atom(rt, true)
    let sel_single = @delta.atom(rt, "b")
    let dyn_opt_label = @delta.atom(rt, "pending")
    let sel_multi = @delta.atom(rt, ["x", "z"])

    let view = @core.view(
      @core.form()
      ..child_el(
        @core.input()..id("f-text")..input_type("text")..rx_value_opt(text_val),
      )
      ..child_el(@core.textarea()..id("f-area")..rx_value_opt(area_val))
      ..child_el(
        @core.input()
        ..id("f-check")
        ..input_type("checkbox")
        ..rx_checked(checked_val),
      )
      ..child_el(
        @core.select()
        ..id("f-select")
        ..rx_value(sel_single)
        ..children([
          @core.view(@core.option()..value("a")..text("A")),
          @core.view(@core.option()..value("b")..text("B")),
          @core.view(@core.option()..rx_text(dyn_opt_label)),
        ]),
      )
      ..child_el(
        @core.select()
        ..id("f-multi")
        ..multiple(true)
        ..rx_select_values(sel_multi)
        ..children([
          @core.view(@core.option()..id("m-x")..value("x")..text("X")),
          @core.view(@core.option()..id("m-y")..value("y")..text("Y")),
          @core.view(@core.option()..id("m-z")..value("z")..text("Z")),
        ]),
      ),
    )
    root.render(view)

    // 1. Controlled <input> & <textarea> with dirty user edit + None clearing to "".
    let inp = box.query_selector("#f-text").unwrap()
    let area = box.query_selector("#f-area").unwrap()
    r.check_eq_str("input initial value", inp.get_input_value(), "hello")
    js_set_dirty_input_value(inp, "user-typed")
    text_val.set(Some("synced"))
    r.check_eq_str(
      "input synced after dirty edit",
      inp.get_input_value(),
      "synced",
    )
    text_val.set(None)
    r.check_eq_str("input None clears to ''", inp.get_input_value(), "")

    r.check_eq_str("textarea initial value", area.get_input_value(), "line1")
    js_set_dirty_input_value(area, "dirty-area")
    area_val.set(Some("line2"))
    r.check_eq_str(
      "textarea synced after dirty edit",
      area.get_input_value(),
      "line2",
    )
    area_val.set(None)
    r.check_eq_str("textarea None clears to ''", area.get_input_value(), "")

    // 2. Controlled checkbox surviving dirty user toggle.
    let chk = box.query_selector("#f-check").unwrap()
    r.check("checkbox initial checked", chk.get_checked())
    js_set_dirty_checked(chk, false)
    checked_val.set(false)
    checked_val.set(true)
    r.check("checkbox re-synced true after dirty edit", chk.get_checked())
    r.check("checkbox checked attribute set", chk.has_attribute("checked"))
    checked_val.set(false)
    r.check("checkbox synced false", !chk.get_checked())
    r.check("checkbox checked attribute removed", !chk.has_attribute("checked"))

    // 3. Controlled single <select> + AtomHost option text replay.
    let sel = box.query_selector("#f-select").unwrap()
    r.check_eq_str("select initial value", sel.get_input_value(), "b")
    sel_single.set("dynamic-match")
    // Option text updates later via AtomHost -> DomText::set_data replays owner <select> value!
    dyn_opt_label.set("dynamic-match")
    r.check_eq_str(
      "select replays value when AtomHost option text matches",
      sel.get_input_value(),
      "dynamic-match",
    )

    // 4. Controlled <select multiple>.
    let mx = box.query_selector("#m-x").unwrap()
    let my = box.query_selector("#m-y").unwrap()
    let mz = box.query_selector("#m-z").unwrap()
    r.check("multi initial x selected", mx.get_selected())
    r.check("multi initial y not selected", !my.get_selected())
    r.check("multi initial z selected", mz.get_selected())

    sel_multi.set(["y"])
    r.check("multi updated x not selected", !mx.get_selected())
    r.check("multi updated y selected", my.get_selected())
    r.check("multi updated z not selected", !mz.get_selected())
  })

  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "controlled_forms", rt, box, root)
  cleanup_container(box)
}

///|
fn test_events_aliases_capture_and_removal(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  let trace : Array[String] = []
  let view = @core.view(
    @core.div()
    ..id("ev-outer")
    ..on("onClickCapture", fn(_e) { trace.push("outer-capture") })
    ..on_click(fn(_e) { trace.push("outer-bubble") })
    ..child_el(
      @core.button()
      ..id("ev-btn")
      ..on_click(fn(_e) { trace.push("btn-1") })
      ..apply_fn(fn(b) { b.on_click(fn(_e) { trace.push("btn-2") }) })
      ..on("onDoubleClick", fn(_e) { trace.push("btn-dbl") }),
    )
    ..child_el(
      @core.input()
      ..id("ev-input")
      ..on_change(fn(_e) { trace.push("change-alias") })
      ..on_input(fn(_e) { trace.push("input-direct") }),
    ),
  )
  root.render(view)

  let snap = @core.get_retained_diagnostics(rt)
  r.check_eq_int("events: 7 listeners active", snap.dom_listeners_active, 7)

  let btn = box.query_selector("#ev-btn").unwrap()
  let inp = box.query_selector("#ev-input").unwrap()

  btn.click()
  r.check(
    "capture fires before multi-listener target before bubble",
    trace == ["outer-capture", "btn-1", "btn-2", "outer-bubble"],
  )

  trace.clear()
  ignore(btn.dispatch_simple_event("dblclick"))
  r.check("onDoubleClick alias receives dblclick", trace == ["btn-dbl"])

  trace.clear()
  ignore(inp.dispatch_simple_event("input"))
  r.check(
    "on_change alias + on_input both fire on input in order",
    trace == ["change-alias", "input-direct"],
  )

  // Destroy root -> all listeners must be removed from DOM elements!
  assert_clean_after_destroy(r, "events", rt, box, root)

  trace.clear()
  btn.click()
  ignore(inp.dispatch_simple_event("input"))
  r.check_eq_int("zero handlers fire after destroy", trace.length(), 0)
  cleanup_container(box)
}

///|
fn test_hosts_refs_and_attach_queue(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)

  // 1. Root EmptyHost (<!--empty--><!--root-->).
  let rt1 = @delta.Runtime::new()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  root1.render(@core.empty())
  let nodes1 = box1.as_node().child_nodes()
  r.check_eq_int("root EmptyHost produces 2 comment nodes", nodes1.length(), 2)
  r.check_eq_str(
    "root EmptyHost first comment is empty",
    nodes1[0].node_value(),
    "empty",
  )
  r.check_eq_str(
    "root EmptyHost second comment is root",
    nodes1[1].node_value(),
    "root",
  )
  r.check_eq_int(
    "root EmptyHost active count == 1",
    @core.get_retained_diagnostics(rt1).active_hosts_of(
      @core.HostKind::EmptyHost,
    ),
    1,
  )
  assert_clean_after_destroy(r, "root_empty_host", rt1, box1, root1)
  cleanup_container(box1)

  // 2. Root PrimitiveHost (boolean false -> "").
  let rt2 = @delta.Runtime::new()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  root2.render(@core.bool_text(false))
  r.check_eq_str(
    "root PrimitiveHost bool renders ''",
    box2.as_node().text_content(),
    "",
  )
  r.check_eq_int(
    "root PrimitiveHost active count == 1",
    @core.get_retained_diagnostics(rt2).active_hosts_of(
      @core.HostKind::PrimitiveHost,
    ),
    1,
  )
  assert_clean_after_destroy(r, "root_primitive_host", rt2, box2, root2)
  cleanup_container(box2)

  // 3. Root AtomHost (Comment placeholder preserved while Text updates).
  let rt3 = @delta.Runtime::new()
  let scope3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  scope3.with_scope(fn() {
    let msg = @delta.atom(rt3, "one")
    root3.render(@core.atom_text(msg))
    r.check_eq_str(
      "root AtomHost initial",
      box3.as_node().text_content(),
      "one",
    )
    let children_before = box3.as_node().child_nodes()
    r.check_eq_int(
      "root AtomHost has text + <!--root-->",
      children_before.length(),
      2,
    )
    r.check_eq_str(
      "root AtomHost keeps <!--root-->",
      children_before[1].node_value(),
      "root",
    )
    msg.set("two")
    r.check_eq_str(
      "root AtomHost updated",
      box3.as_node().text_content(),
      "two",
    )
    let children_after = box3.as_node().child_nodes()
    r.check(
      "root AtomHost text node identity preserved",
      children_before[0].same_node(children_after[0]),
    )
    r.check(
      "root AtomHost comment anchor preserved",
      children_before[1].same_node(children_after[1]),
    )
  })
  root3.destroy()
  scope3.dispose()
  assert_clean_after_destroy(r, "root_atom_host", rt3, box3, root3)
  cleanup_container(box3)

  // 4. StaticArrayHost with mixed items + element-child EmptyHost + Ref/RxRef + attach_queue.
  let rt4 = @delta.Runtime::new()
  let scope4 = rt4.create_scope()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let rx_ref_seen : Array[Bool] = []
  scope4.with_scope(fn() {
    let rx_ref : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt4)
    let mid_text = @delta.atom(rt4, "mid")
    let _watch = @delta.autorun(rt4, fn() {
      rx_ref_seen.push(rx_ref.get() is Some(_))
    })

    let arr_view = @core.static_array([
      @core.text("["),
      @core.bool_text(true),
      @core.atom_text(mid_text),
      @core.view(
        @core.span()
        ..id("arr-span")
        ..ref_el(el_ref)
        ..rx_ref_el(rx_ref)
        ..child(@core.empty())
        ..text("!"),
      ),
      @core.empty(),
      @core.text("]"),
    ])
    root4.render(arr_view)

    r.check_eq_str(
      "StaticArrayHost initial text",
      box4.as_node().text_content(),
      "[mid!]",
    )
    mid_text.set("MID2")
    r.check_eq_str(
      "StaticArrayHost updated atom text",
      box4.as_node().text_content(),
      "[MID2!]",
    )
    r.check(
      "Ref attached and connected",
      match el_ref.get() {
        Some(e) =>
          e.as_node().is_connected() &&
          e.get_attribute("id") == Some("arr-span")
        None => false
      },
    )
    r.check("RxRef received attach notification", rx_ref_seen == [false, true])

    let snap4 = @core.get_retained_diagnostics(rt4)
    r.check_eq_int(
      "StaticArrayHost active == 1",
      snap4.active_hosts_of(@core.HostKind::StaticArrayHost),
      1,
    )
    r.check_eq_int(
      "EmptyHost active == 2 (element child + array item)",
      snap4.active_hosts_of(@core.HostKind::EmptyHost),
      2,
    )
  })
  root4.destroy()
  r.check("Ref detached to None on destroy", el_ref.get() is None)
  r.check(
    "RxRef received detach notification",
    rx_ref_seen == [false, true, false],
  )
  scope4.dispose()
  assert_clean_after_destroy(r, "static_array_and_refs", rt4, box4, root4)
  cleanup_container(box4)

  // 5. Detached container defers ref attach until connected + notify_attach().
  let rt5 = @delta.Runtime::new()
  let detached_box = @dom.create_html_element("div")
  let root5 = @core.create_root(rt5, detached_box)
  let deferred_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let errs : Array[String] = []
  let unsub_err = root5.on_error(fn(msg) { errs.push(msg) })
  root5.render_el(
    @core.div()..id("deferred")..ref_el(deferred_ref)..text("later"),
  )
  r.check("detached container defers ref attach", deferred_ref.get() is None)
  r.check("detached root.is_attached() == false", !root5.is_attached())

  app.as_node().append_child(detached_box.as_node())
  root5.notify_attach()
  r.check("notify_attach attaches deferred ref", deferred_ref.get() is Some(_))
  r.check("root.is_attached() == true after notify_attach", root5.is_attached())

  // Root::on_error dispatch & unsubscribe.
  r.check(
    "dispatch_error returns true when handled",
    root5.dispatch_error("boom"),
  )
  r.check("error received", errs == ["boom"])
  unsub_err()
  r.check(
    "dispatch_error returns false after unsubscribe",
    !root5.dispatch_error("ignored"),
  )

  assert_clean_after_destroy(
    r, "detached_attach_queue", rt5, detached_box, root5,
  )
  cleanup_container(detached_box)
}

///|
fn test_adversarial_edge_cases(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(fn() {
    let svg_cls : @delta.Atom[String?] = @delta.atom(rt, Some("svg-a"))
    let svg_toggle = @delta.atom(rt, true)
    let opt_text : @delta.Atom[String?] = @delta.atom(rt, Some("opt-1"))
    let bool_atom = @delta.atom(rt, true)
    let num_atom = @delta.atom(rt, 10)
    let num_comp = @delta.computed(rt, fn() { num_atom.get() * 2 })
    let style_toggle = @delta.atom(rt, true)
    let select_group_val = @delta.atom(rt, "g2")

    let view = @core.fragment([
      // SVG reactive className Some -> None removal + SVG rx_class_toggle
      @core.view(
        @core.svg()
        ..id("adv-svg")
        ..child_el(
          @core.rect()..id("adv-rect-attr")..rx_attr_opt("className", svg_cls),
        )
        ..child_el(
          @core.circle()
          ..id("adv-circle-cls")
          ..class("dot")
          ..rx_class_toggle("glow", svg_toggle),
        ),
      ),
      // <input type="range"> with max="200" and value="150" (must not clamp to default 100!)
      @core.view(
        @core.input()
        ..id("adv-range")
        ..value("150")
        ..input_type("range")
        ..attr("min", "0")
        ..attr("max", "200"),
      ),
      // <select> with <optgroup> controlled value
      @core.view(
        @core.select()
        ..id("adv-optgroup-select")
        ..rx_value(select_group_val)
        ..child_el(
          @core.optgroup()
          ..attr("label", "Group")
          ..children([
            @core.view(@core.option()..value("g1")..text("G1")),
            @core.view(@core.option()..value("g2")..text("G2")),
          ]),
        ),
      ),
      // AtomHost variants: OptStrAtom, BoolAtom, IntComputed, FnOptStr
      @core.view(
        @core.div()
        ..id("adv-texts")
        ..rx_text_opt(opt_text)
        ..rx_text_bool(bool_atom)
        ..rx_text_int_computed(num_comp)
        ..rx_text_opt_fn(fn() {
          if style_toggle.get() {
            Some("-on")
          } else {
            None
          }
        })
        ..rx_style_fn(fn() {
          if style_toggle.get() {
            [("borderRadius", "4px"), ("opacity", "0.5")]
          } else {
            []
          }
        }),
      ),
    ])
    root.render(view)

    let rect_el = box.query_selector("#adv-rect-attr").unwrap()
    r.check_eq_str(
      "SVG rx_attr_opt className initial",
      rect_el.get_class_name(),
      "svg-a",
    )
    r.check(
      "SVG no literal className attr",
      !rect_el.has_attribute("className"),
    )
    svg_cls.set(None)
    r.check(
      "SVG rx_attr_opt className None removes class attr",
      !rect_el.has_attribute("class"),
    )

    let circle_el = box.query_selector("#adv-circle-cls").unwrap()
    r.check_eq_str(
      "SVG class + toggle initial",
      circle_el.get_class_name(),
      "dot glow",
    )
    svg_toggle.set(false)
    r.check_eq_str("SVG class + toggle off", circle_el.get_class_name(), "dot")

    let range_el = box.query_selector("#adv-range").unwrap()
    r.check_eq_str(
      "range input respects max=200 for value=150",
      range_el.get_input_value(),
      "150",
    )

    let og_sel = box.query_selector("#adv-optgroup-select").unwrap()
    r.check_eq_str(
      "select with optgroup initial value",
      og_sel.get_input_value(),
      "g2",
    )
    select_group_val.set("g1")
    r.check_eq_str(
      "select with optgroup updated value",
      og_sel.get_input_value(),
      "g1",
    )

    let texts_el = box.query_selector("#adv-texts").unwrap()
    r.check_eq_str(
      "AtomHost variants initial",
      texts_el.as_node().text_content(),
      "opt-120-on",
    )
    r.check_eq_str(
      "rx_style_fn initial border-radius",
      texts_el.get_style_property("border-radius"),
      "4px",
    )
    r.check_eq_str(
      "rx_style_fn initial opacity",
      texts_el.get_style_property("opacity"),
      "0.5",
    )

    opt_text.set(None)
    bool_atom.set(false)
    num_atom.set(25)
    style_toggle.set(false)
    r.check_eq_str(
      "AtomHost variants updated (Opt None & Bool false -> '')",
      texts_el.as_node().text_content(),
      "50",
    )
    r.check_eq_str(
      "rx_style_fn empty clears border-radius",
      texts_el.get_style_property("border-radius"),
      "",
    )
    r.check_eq_str(
      "rx_style_fn empty clears opacity",
      texts_el.get_style_property("opacity"),
      "",
    )
  })

  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "adversarial_edge_cases", rt, box, root)
  cleanup_container(box)

  // Detached container destroyed BEFORE notify_attach must NEVER populate Ref.
  let rt_early = @delta.Runtime::new()
  let detached = @dom.create_html_element("div")
  let root_early = @core.create_root(rt_early, detached)
  let early_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  root_early.render_el(@core.div()..ref_el(early_ref)..text("never-attached"))
  root_early.destroy()
  app.as_node().append_child(detached.as_node())
  root_early.notify_attach()
  r.check("ref never attaches after early destroy", early_ref.get() is None)
  assert_clean_after_destroy(
    r, "early_destroy_detached", rt_early, detached, root_early,
  )
  cleanup_container(detached)
}

///|
fn main {
  let r = Runner::new()
  let app = @dom.get_element_by_id("app").unwrap()
  test_static_svg_fragment_and_zero_effect(r, app)
  test_slots_modifier_and_local_updates(r, app)
  test_controlled_forms(r, app)
  test_events_aliases_capture_and_removal(r, app)
  test_hosts_refs_and_attach_queue(r, app)
  test_adversarial_edge_cases(r, app)
  @core.disable_retained_diagnostics()
  r.finish("core_browser_test")
}
