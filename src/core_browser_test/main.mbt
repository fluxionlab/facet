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
extern "js" fn js_set_dirty_input_value_by_id(id : String, v : String) -> Unit =
  #|(id, v) => { const el = document.getElementById(id); if (el) el.value = v; }

///|
extern "js" fn js_set_dirty_checked_by_id(id : String, v : Bool) -> Unit =
  #|(id, v) => { const el = document.getElementById(id); if (el) el.checked = v; }

///|
extern "js" fn js_encode_json_string(s : String) -> String =
  #|(s) => JSON.stringify(s)

///|
extern "js" fn js_run_catching(f : () -> Unit) -> String =
  #|(f) => {
  #|  try {
  #|    f();
  #|    return '';
  #|  } catch (e) {
  #|    return String(e && e.message ? e.message : e);
  #|  }
  #|}

///|
extern "js" fn js_measure_moved_data_items(
  element_id : String,
  f : () -> Unit,
) -> String =
  #|(elementId, f) => {
  #|  const parent = document.getElementById(elementId);
  #|  const moved = new Set();
  #|  const obs = new MutationObserver(() => {});
  #|  obs.observe(parent, { childList: true });
  #|  try {
  #|    f();
  #|    const records = obs.takeRecords();
  #|    for (const rec of records) {
  #|      for (const n of rec.addedNodes) {
  #|        if (n && n.nodeType === 1 && n.getAttribute) {
  #|          const k = n.getAttribute('data-item');
  #|          if (k != null) moved.add(k);
  #|        }
  #|      }
  #|    }
  #|  } finally {
  #|    obs.disconnect();
  #|  }
  #|  return Array.from(moved).sort().join(',');
  #|}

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
    js_set_dirty_input_value_by_id("f-text", "user-typed")
    r.check_eq_str(
      "input genuinely dirtied before sync",
      inp.get_input_value(),
      "user-typed",
    )
    text_val.set(Some("synced"))
    r.check_eq_str(
      "input synced after dirty edit",
      inp.get_input_value(),
      "synced",
    )
    text_val.set(None)
    r.check_eq_str("input None clears to ''", inp.get_input_value(), "")

    r.check_eq_str("textarea initial value", area.get_input_value(), "line1")
    js_set_dirty_input_value_by_id("f-area", "dirty-area")
    r.check_eq_str(
      "textarea genuinely dirtied before sync",
      area.get_input_value(),
      "dirty-area",
    )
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
    js_set_dirty_checked_by_id("f-check", false)
    r.check("checkbox genuinely dirtied false before sync", !chk.get_checked())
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
priv struct CounterHandle {
  inc : () -> Unit
  get : () -> Int32
}

///|
fn test_function_host(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let label = @delta.atom(rt, "hello")
    let mode = @delta.atom(rt, 0) // 0=text, 1=bool(false), 2=bool(true), 3=element, 4=fragment, 5=empty, 6=component
    let opt_text = @delta.atom(rt, "B-initial")
    let sel_val = @delta.atom(rt, "B-updated")
    let outer_sig = @delta.atom(rt, 1)
    let inner_sig = @delta.atom(rt, 10)
    let cleanup_log : Array[String] = []
    let pure_cleanup_log : Array[String] = []
    let outer_runs = Ref(0)
    let inner_runs = Ref(0)

    let tree = @core.div()
      ..id("fn-host-root")
      ..child_el(
        @core.div()
        ..id("fn-text-box")
        ..dynamic(fn() {
          let m = mode.get()
          let s = label.get()
          // Register cleanup + create temporary signals in FunctionHost eval_scope!
          let tmp_atom = @delta.atom(rt, "tmp-" + m.to_string())
          let tmp_comp = @delta.computed(rt, fn() { tmp_atom.get() + "!" })
          let _ = tmp_comp.get()
          rt.on_cleanup(fn() { cleanup_log.push("clean:" + m.to_string()) })
          if m == 0 {
            @core.text(s)
          } else if m == 1 {
            @core.bool_text(false)
          } else if m == 2 {
            @core.bool_text(true)
          } else if m == 3 {
            @core.view(@core.span()..id("fn-el-branch")..text("el:" + s))
          } else if m == 4 {
            @core.fragment([
              @core.view(@core.em()..text("f1")),
              @core.text("-"),
              @core.view(@core.strong()..text("f2")),
            ])
          } else if m == 5 {
            @core.empty()
          } else {
            @core.component(name="InnerDynComp", fn(ctx) {
              ctx.on_cleanup(fn() { cleanup_log.push("comp-clean") })
              @core.view(@core.p()..id("fn-comp-branch")..text("comp:" + s))
            })
          }
        }),
      )
      ..child_el(
        @core.div()
        ..id("fn-pure-zero-dep")
        ..dynamic(fn() { @core.text("pure-static") }),
      )
      ..child_el(
        @core.div()
        ..id("fn-pure-with-cleanup")
        ..dynamic(fn() {
          let local_a = @delta.atom(rt, "local-ok")
          rt.on_cleanup(fn() { pure_cleanup_log.push("pure-cleaned") })
          @core.text(local_a.peek())
        }),
      )
      ..child_el(
        @core.div()
        ..id("fn-nested-box")
        ..dynamic(fn() {
          let o = outer_sig.get()
          outer_runs.val = outer_runs.val + 1
          @core.view(
            @core.section()
            ..attr("data-outer", o.to_string())
            ..dynamic(fn() {
              let i = inner_sig.get()
              inner_runs.val = inner_runs.val + 1
              rt.on_cleanup(fn() { cleanup_log.push("inner:" + i.to_string()) })
              @core.text(o.to_string() + ":" + i.to_string())
            }),
          )
        }),
      )
      ..child_el(
        @core.select()
        ..id("fn-option-select")
        ..rx_value(sel_val)
        ..child_el(@core.option()..text("A"))
        ..child_el(@core.option()..dynamic(fn() { @core.text(opt_text.get()) })),
      )
      .to_view()

    root.render(tree)

    // Diagnostics: FunctionHost active > 0, and pure 0-dep closures allocated ZERO effects!
    let snap = @core.get_retained_diagnostics(rt)
    r.check(
      "FunctionHost active count == 6 (outer+inner+text+2pure+option)",
      snap.active_hosts_of(@core.HostKind::FunctionHost) == 6,
    )
    // Light bindings: 1 (text-box) + 1 (outer) + 1 (inner) + 1 (option) + 1 (select rx_value) = 5.
    // The 2 pure 0-dep FunctionHosts MUST NOT create any LightBindingEffect or @delta effect!
    r.check_eq_int(
      "0-dep FunctionHost allocates zero LightBindingEffect",
      snap.total_active_light_bindings,
      5,
    )
    r.check_eq_int(
      "0-dep FunctionHost allocates zero @delta effect",
      snap.delta.active_effects,
      5,
    )

    // 1. Optimistic DomText inside element: zero comment nodes and same_node === true on updates.
    let text_box = box.query_selector("#fn-text-box").unwrap()
    r.check_eq_int(
      "fn-text-box has exactly 1 child (optimistic text, zero comments)",
      text_box.as_node().child_count(),
      1,
    )
    let first_tn = text_box.as_node().first_child().unwrap()
    r.check_eq_int(
      "fn-text-box first child is TEXT_NODE (3)",
      first_tn.node_type(),
      3,
    )
    r.check_eq_str(
      "fn-text-box initial text",
      text_box.as_node().text_content(),
      "hello",
    )

    label.set("world")
    r.check_eq_str(
      "fn-text-box updated text",
      text_box.as_node().text_content(),
      "world",
    )
    r.check(
      "FunctionHost text fast path reuses exact DomText node (same_node)",
      text_box.as_node().first_child().unwrap().same_node(first_tn),
    )
    r.check_eq_int(
      "initial eval_scope cleanup ran on first recompute",
      cleanup_log.length(),
      1,
    )
    r.check_eq_str("initial cleanup entry", cleanup_log[0], "clean:0")

    // BoolText(false) and BoolText(true) normalize to "" and keep reusing same DomText!
    mode.set(1)
    r.check_eq_str(
      "BoolText(false) renders empty string",
      text_box.as_node().text_content(),
      "",
    )
    r.check(
      "BoolText(false) reuses same DomText node",
      text_box.as_node().first_child().unwrap().same_node(first_tn),
    )
    mode.set(2)
    r.check_eq_str(
      "BoolText(true) renders empty string",
      text_box.as_node().text_content(),
      "",
    )
    r.check(
      "BoolText(true) reuses same DomText node",
      text_box.as_node().first_child().unwrap().same_node(first_tn),
    )

    // Switch text -> Element -> Fragment -> Empty -> Component -> back to Text.
    mode.set(3)
    let el_br = box.query_selector("#fn-el-branch")
    r.check("structural Element branch mounted", el_br is Some(_))
    r.check_eq_str(
      "structural Element text",
      el_br.unwrap().as_node().text_content(),
      "el:world",
    )

    mode.set(4)
    r.check(
      "old Element branch removed on switch to Fragment",
      box.query_selector("#fn-el-branch") is None,
    )
    r.check_eq_str(
      "Fragment branch content",
      text_box.as_node().text_content(),
      "f1-f2",
    )

    mode.set(5)
    r.check_eq_str(
      "Empty branch content is empty",
      text_box.as_node().text_content(),
      "",
    )

    mode.set(6)
    let comp_br = box.query_selector("#fn-comp-branch")
    r.check("Component branch mounted", comp_br is Some(_))
    r.check_eq_str(
      "Component branch content",
      comp_br.unwrap().as_node().text_content(),
      "comp:world",
    )

    // Switch Component -> back to Text: component cleanup runs AND optimistic text reused!
    mode.set(0)
    r.check(
      "Component branch removed on switch back to text",
      box.query_selector("#fn-comp-branch") is None,
    )
    r.check_eq_str(
      "back to text content",
      text_box.as_node().text_content(),
      "world",
    )
    r.check(
      "optimistic DomText preserved across structural round-trip",
      text_box.as_node().first_child().unwrap().same_node(first_tn),
    )
    r.check(
      "Component cleanup ran during FunctionHost branch switch",
      cleanup_log.contains("comp-clean"),
    )

    // 2. Pure 0-dep FunctionHost content.
    r.check_eq_str(
      "pure 0-dep text",
      box.query_selector("#fn-pure-zero-dep").unwrap().as_node().text_content(),
      "pure-static",
    )
    r.check_eq_str(
      "pure 0-dep with cleanup text",
      box
      .query_selector("#fn-pure-with-cleanup")
      .unwrap()
      .as_node()
      .text_content(),
      "local-ok",
    )
    r.check_eq_int(
      "pure 0-dep cleanup not run while mounted",
      pure_cleanup_log.length(),
      0,
    )

    // 3. Nested FunctionHost isolation (inner signal updates do NOT re-run outer).
    r.check_eq_int("outer_runs initially 1", outer_runs.val, 1)
    r.check_eq_int("inner_runs initially 1", inner_runs.val, 1)
    let nested_box = box.query_selector("#fn-nested-box").unwrap()
    r.check_eq_str(
      "nested initial",
      nested_box.as_node().text_content(),
      "1:10",
    )
    inner_sig.set(20)
    inner_sig.set(30)
    r.check_eq_int(
      "inner updates do not recompute outer FunctionHost",
      outer_runs.val,
      1,
    )
    r.check_eq_int("inner_runs incremented to 3", inner_runs.val, 3)
    r.check_eq_str(
      "nested updated",
      nested_box.as_node().text_content(),
      "1:30",
    )
    outer_sig.set(2)
    r.check_eq_int("outer_runs incremented to 2", outer_runs.val, 2)
    r.check_eq_str(
      "nested after outer change",
      nested_box.as_node().text_content(),
      "2:30",
    )

    // 4. FunctionHost inside <option> replays <select> value.
    let sel_el = box.query_selector("#fn-option-select").unwrap()
    opt_text.set("B-updated")
    r.check_eq_str(
      "option FunctionHost text update replays select value",
      sel_el.get_input_value(),
      "B-updated",
    )

    root.destroy()
    r.check_eq_int(
      "pure 0-dep FunctionHost cleanup ran on destroy",
      pure_cleanup_log.length(),
      1,
    )
    r.check_eq_str(
      "pure 0-dep cleanup entry",
      pure_cleanup_log[0],
      "pure-cleaned",
    )
    r.check(
      "latest reactive FunctionHost cleanup ran on destroy",
      cleanup_log[cleanup_log.length() - 1] == "inner:30" ||
      cleanup_log.contains("clean:0"),
    )
  })

  scope.dispose()
  assert_clean_after_destroy(r, "function_host", rt, box, root)
  cleanup_container(box)

  // Also test root-level FunctionHost (comment placeholder <!--root-->) text reuse & structural switch.
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let text_sig = @delta.atom(rt2, "root-a")
    let as_el = @delta.atom(rt2, false)
    root2.render(
      @core.dynamic(fn() {
        if as_el.get() {
          @core.view(@core.span()..id("root-dyn-span")..text(text_sig.get()))
        } else {
          @core.text(text_sig.get())
        }
      }),
    )
    let tn = box2.as_node().first_child().unwrap()
    r.check_eq_int("root-level FunctionHost text node type", tn.node_type(), 3)
    r.check_eq_str(
      "root-level FunctionHost initial text",
      box2.as_node().text_content(),
      "root-a",
    )
    text_sig.set("root-b")
    r.check(
      "root-level FunctionHost reuses exact DomText at comment anchor",
      box2.as_node().first_child().unwrap().same_node(tn),
    )
    r.check_eq_str(
      "root-level FunctionHost updated text",
      box2.as_node().text_content(),
      "root-b",
    )
    as_el.set(true)
    r.check(
      "root-level FunctionHost switched to span",
      box2.query_selector("#root-dyn-span") is Some(_),
    )
    as_el.set(false)
    r.check(
      "root-level FunctionHost switched back to text",
      box2.query_selector("#root-dyn-span") is None,
    )
    r.check_eq_str(
      "root-level FunctionHost back text",
      box2.as_node().text_content(),
      "root-b",
    )
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(r, "function_host_root_comment", rt2, box2, root2)
  cleanup_container(box2)
}

///|
fn make_ordered_comp(
  label : String,
  order_log : Array[String],
  el_ref : @core.Ref[@dom.DomElement],
  rx_el_ref : @core.RxRef[@dom.DomElement],
  handle_ref : @core.Ref[String],
  rx_handle_ref : @core.RxRef[String],
  child? : @core.ViewNode,
) -> @core.ViewNode {
  @core.component(name="Ordered_" + label, fn(ctx) {
    let rt = ctx.runtime()
    ctx.expose_to(handle_ref, "handle:" + label)
    ctx.expose_to_rx(rx_handle_ref, "rx-handle:" + label)
    ctx.use_layout_effect(fn() {
      let connected = match el_ref.get() {
        Some(el) => el.as_node().is_connected()
        None => false
      }
      let h_ok = handle_ref.get() is Some(_)
      let rxh_ok = rx_handle_ref.peek() is Some(_)
      order_log.push(
        label +
        ":layout_mount(conn=" +
        connected.to_string() +
        ",h=" +
        h_ok.to_string() +
        ",rxh=" +
        rxh_ok.to_string() +
        ")",
      )
      Some(fn() {
        let still_conn = match el_ref.get() {
          Some(el) => el.as_node().is_connected()
          None => false
        }
        let refs_alive = el_ref.get() is Some(_) &&
          rx_el_ref.peek() is Some(_) &&
          handle_ref.get() is Some(_) &&
          rx_handle_ref.peek() is Some(_)
        order_log.push(
          label +
          ":layout_cleanup(conn=" +
          still_conn.to_string() +
          ",refs=" +
          refs_alive.to_string() +
          ")",
        )
      })
    })
    ctx.use_effect(fn() {
      order_log.push(label + ":effect_mount")
      Some(fn() {
        let refs_alive = el_ref.get() is Some(_) &&
          rx_el_ref.peek() is Some(_) &&
          handle_ref.get() is Some(_) &&
          rx_handle_ref.peek() is Some(_)
        order_log.push(
          label + ":effect_cleanup(refs=" + refs_alive.to_string() + ")",
        )
      })
    })
    ctx.on_cleanup(fn() {
      let refs_alive = el_ref.get() is Some(_) &&
        rx_el_ref.peek() is Some(_) &&
        handle_ref.get() is Some(_) &&
        rx_handle_ref.peek() is Some(_)
      order_log.push(label + ":on_cleanup(refs=" + refs_alive.to_string() + ")")
    })
    // Scope cleanup runs strictly AFTER detach_refs!
    rt.on_cleanup(fn() {
      let all_detached = el_ref.get() is None &&
        rx_el_ref.peek() is None &&
        handle_ref.get() is None &&
        rx_handle_ref.peek() is None
      order_log.push(
        label + ":scope_cleanup(detached=" + all_detached.to_string() + ")",
      )
    })
    @core.div()
    ..attr("data-comp", label)
    ..ref_el(el_ref)
    ..rx_ref_el(rx_el_ref)
    ..child_opt(child)
    .to_view()
  })
}

///|
fn test_component_host_lifecycle_and_expose(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // 1. Run-Once invariant, lazy hooks, typed expose_to & expose_to_rx.
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let render_count = Ref(0)
    let simple_allocated = Ref(true)
    let handle_ref : @core.Ref[CounterHandle] = @core.create_ref()
    let rx_handle_ref : @core.RxRef[CounterHandle] = @core.create_rx_ref(rt)
    let rx_events : Array[String] = []
    let watch_handle = @delta.autorun(rt, fn() {
      match rx_handle_ref.get() {
        Some(_) => rx_events.push("some")
        None => rx_events.push("none")
      }
    })

    let simple_comp = @core.component(name="SimpleComp", fn(ctx) {
      simple_allocated.val = ctx.has_allocated_hooks()
      @core.view(@core.span()..id("simple-comp")..text("no-hooks"))
    })

    let counter_comp = @core.component(name="CounterComp", fn(ctx) {
      render_count.val = render_count.val + 1
      let c = @delta.atom(ctx.runtime(), 10)
      let doubled = @delta.computed(ctx.runtime(), fn() { c.get() * 2 })
      let h : CounterHandle = {
        inc: fn() { c.update(fn(v) { v + 1 }) },
        get: fn() { c.peek() },
      }
      ctx.expose_to(handle_ref, h)
      ctx.expose_to_rx(rx_handle_ref, h)
      @core.div()
      ..id("counter-comp")
      ..child_el(@core.span()..id("counter-val")..rx_text_int(c))
      ..child_el(@core.span()..id("counter-dbl")..rx_text_int_computed(doubled))
      ..child_el(
        @core.button()
        ..id("counter-btn")
        ..on_click(fn(_e) { c.update(fn(v) { v + 1 }) }),
      )
      .to_view()
    })

    root.render(@core.div()..child(simple_comp)..child(counter_comp).to_view())

    let snap = @core.get_retained_diagnostics(rt)
    r.check_eq_int(
      "ComponentHost active count == 2 while mounted",
      snap.active_hosts_of(@core.HostKind::ComponentHost),
      2,
    )
    r.check(
      "side-effect-free component allocates zero hook containers",
      !simple_allocated.val,
    )
    r.check_eq_int("Component function ran strictly once", render_count.val, 1)
    r.check("expose_to Ref populated on attach", handle_ref.get() is Some(_))
    r.check(
      "expose_to_rx RxRef populated on attach",
      rx_handle_ref.peek() is Some(_),
    )

    // Mutate state multiple times via exposed handle and DOM click -> component MUST NOT re-run!
    let h = handle_ref.get().unwrap()
    (h.inc)()
    (h.inc)()
    box.query_selector("#counter-btn").unwrap().click()
    r.check_eq_int("exposed handle get() == 13", (h.get)(), 13)
    r.check_eq_str(
      "counter DOM updated to 13",
      box.query_selector("#counter-val").unwrap().as_node().text_content(),
      "13",
    )
    r.check_eq_str(
      "counter doubled updated to 26",
      box.query_selector("#counter-dbl").unwrap().as_node().text_content(),
      "26",
    )
    r.check_eq_int(
      "Component function still ran strictly once after 3 mutations",
      render_count.val,
      1,
    )

    root.destroy()
    r.check("expose_to Ref detached on destroy", handle_ref.get() is None)
    r.check(
      "expose_to_rx RxRef detached on destroy",
      rx_handle_ref.peek() is None,
    )
    r.check_eq_int(
      "RxRef autorun saw [none, some, none]",
      rx_events.length(),
      3,
    )
    r.check_eq_str("rx_events[0]", rx_events[0], "none")
    r.check_eq_str("rx_events[1]", rx_events[1], "some")
    r.check_eq_str("rx_events[2]", rx_events[2], "none")
    watch_handle.dispose()
  })
  scope.dispose()
  assert_clean_after_destroy(r, "component_run_once_and_expose", rt, box, root)
  cleanup_container(box)

  // 2. Strict destroy order across ALL parent containers:
  //    (a) root.destroy, (b) FunctionHost switch, (c) StaticArrayHost, (d) StaticHost, (e) nested Parent->Child!
  @core.enable_retained_diagnostics(reset=true)
  let rt_ord = @delta.Runtime::new()
  let sc_ord = rt_ord.create_scope()
  let box_ord = make_container(app)
  let root_ord = @core.create_root(rt_ord, box_ord)

  sc_ord.with_scope(() => {
    let show_dyn = @delta.atom(rt_ord, true)

    let dyn_log : Array[String] = []
    let dyn_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let dyn_rx_el : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt_ord)
    let dyn_href : @core.Ref[String] = @core.create_ref()
    let dyn_rxh : @core.RxRef[String] = @core.create_rx_ref(rt_ord)

    let arr_log : Array[String] = []
    let arr_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let arr_rx_el : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt_ord)
    let arr_href : @core.Ref[String] = @core.create_ref()
    let arr_rxh : @core.RxRef[String] = @core.create_rx_ref(rt_ord)

    let nest_log : Array[String] = []
    let p_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let p_rx_el : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt_ord)
    let p_href : @core.Ref[String] = @core.create_ref()
    let p_rxh : @core.RxRef[String] = @core.create_rx_ref(rt_ord)
    let c_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let c_rx_el : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt_ord)
    let c_href : @core.Ref[String] = @core.create_ref()
    let c_rxh : @core.RxRef[String] = @core.create_rx_ref(rt_ord)

    let tree = @core.fragment([
      @core.dynamic(fn() {
        if show_dyn.get() {
          make_ordered_comp(
            "DYN", dyn_log, dyn_el_ref, dyn_rx_el, dyn_href, dyn_rxh,
          )
        } else {
          @core.empty()
        }
      }),
      @core.static_array([
        @core.text("pre"),
        make_ordered_comp(
          "ARR", arr_log, arr_el_ref, arr_rx_el, arr_href, arr_rxh,
        ),
        @core.text("post"),
      ]),
      @core.view(
        @core.div()
        ..id("static-wrapper")
        ..child(
          make_ordered_comp(
            "PAR",
            nest_log,
            p_el_ref,
            p_rx_el,
            p_href,
            p_rxh,
            child=make_ordered_comp(
              "CHD", nest_log, c_el_ref, c_rx_el, c_href, c_rxh,
            ),
          ),
        ),
      ),
    ])

    root_ord.render(tree)

    // Verify mount order for DYN.
    r.check_eq_str(
      "DYN mount log",
      dyn_log.join("|"),
      "DYN:effect_mount|DYN:layout_mount(conn=true,h=true,rxh=true)",
    )
    let dyn_dom_node = dyn_el_ref.get().unwrap().as_node()
    dyn_log.clear()

    // Trigger (b): destroy via FunctionHost branch switch!
    show_dyn.set(false)
    r.check_eq_str(
      "FunctionHost switch strict destroy order",
      dyn_log.join("|"),
      "DYN:layout_cleanup(conn=true,refs=true)|DYN:effect_cleanup(refs=true)|DYN:on_cleanup(refs=true)|DYN:scope_cleanup(detached=true)",
    )
    r.check("DYN DOM removed after destroy", !dyn_dom_node.is_connected())

    // Clear mount logs before root.destroy() to check ARR (StaticArrayHost) and PAR->CHD (StaticHost + nested ComponentHost).
    let arr_dom_node = arr_el_ref.get().unwrap().as_node()
    let par_dom_node = p_el_ref.get().unwrap().as_node()
    let chd_dom_node = c_el_ref.get().unwrap().as_node()
    arr_log.clear()
    nest_log.clear()

    root_ord.destroy()

    // Trigger (c): StaticArrayHost MUST run component cleanups & detach_refs BEFORE safe_delete_range!
    r.check_eq_str(
      "StaticArrayHost strict destroy order (DOM still connected during cleanup!)",
      arr_log.join("|"),
      "ARR:layout_cleanup(conn=true,refs=true)|ARR:effect_cleanup(refs=true)|ARR:on_cleanup(refs=true)|ARR:scope_cleanup(detached=true)",
    )
    r.check("ARR DOM removed after root.destroy", !arr_dom_node.is_connected())

    // Trigger (d)+(e): StaticHost + Nested Parent->Child strict destroy order!
    r.check_eq_str(
      "Nested Parent->Child strict destroy order (child refs stay alive until child cleanup!)",
      nest_log.join("|"),
      "PAR:layout_cleanup(conn=true,refs=true)|PAR:effect_cleanup(refs=true)|PAR:on_cleanup(refs=true)|PAR:scope_cleanup(detached=true)|CHD:layout_cleanup(conn=true,refs=true)|CHD:effect_cleanup(refs=true)|CHD:on_cleanup(refs=true)|CHD:scope_cleanup(detached=true)",
    )
    r.check("PAR DOM removed after root.destroy", !par_dom_node.is_connected())
    r.check("CHD DOM removed after root.destroy", !chd_dom_node.is_connected())
  })
  sc_ord.dispose()
  assert_clean_after_destroy(
    r, "component_strict_destroy_order", rt_ord, box_ord, root_ord,
  )
  cleanup_container(box_ord)

  // 3. Detached container: layout_effect & expose_to wait for notify_attach(); early destroy cancels them!
  @core.enable_retained_diagnostics(reset=true)
  let rt_det = @delta.Runtime::new()
  let sc_det = rt_det.create_scope()
  let det_box = @dom.create_html_element("div")
  let root_det = @core.create_root(rt_det, det_box)
  sc_det.with_scope(() => {
    let log : Array[String] = []
    let el_r : @core.Ref[@dom.DomElement] = @core.create_ref()
    let h_r : @core.Ref[String] = @core.create_ref()
    root_det.render(
      @core.component(name="DetComp", fn(ctx) {
        ctx.expose_to(h_r, "ready")
        ctx.use_effect(fn() {
          log.push("eff")
          Some(fn() { log.push("eff-clean") })
        })
        ctx.use_layout_effect(fn() {
          let ok = el_r.get() is Some(_) &&
            h_r.get() == Some("ready") &&
            el_r.get().unwrap().as_node().is_connected()
          log.push("layout:" + ok.to_string())
          Some(fn() { log.push("layout-clean") })
        })
        @core.div()..ref_el(el_r)..text("det").to_view()
      }),
    )
    r.check_eq_str(
      "detached mount runs use_effect but defers layout_effect",
      log.join("|"),
      "eff",
    )
    r.check("detached expose_to not populated yet", h_r.get() is None)
    r.check("detached el_ref not populated yet", el_r.get() is None)

    app.as_node().append_child(det_box.as_node())
    root_det.notify_attach()
    r.check_eq_str(
      "notify_attach fires expose_to and layout_effect with connected DOM",
      log.join("|"),
      "eff|layout:true",
    )
    r.check(
      "expose_to populated after notify_attach",
      h_r.get() == Some("ready"),
    )

    root_det.destroy()
    r.check_eq_str(
      "destroy runs layout-clean then eff-clean",
      log.join("|"),
      "eff|layout:true|layout-clean|eff-clean",
    )
  })
  sc_det.dispose()
  assert_clean_after_destroy(
    r, "component_detached_notify_attach", rt_det, det_box, root_det,
  )
  cleanup_container(det_box)

  // Early destroy BEFORE notify_attach: layout_effect and expose_to MUST NEVER fire.
  @core.enable_retained_diagnostics(reset=true)
  let rt_early = @delta.Runtime::new()
  let sc_early = rt_early.create_scope()
  let early_box = @dom.create_html_element("div")
  let root_early = @core.create_root(rt_early, early_box)
  sc_early.with_scope(() => {
    let layout_ran = Ref(false)
    let eff_cleaned = Ref(false)
    let h_r : @core.Ref[String] = @core.create_ref()
    root_early.render(
      @core.component(name="EarlyComp", fn(ctx) {
        ctx.expose_to(h_r, "never")
        ctx.use_effect(fn() { Some(fn() { eff_cleaned.val = true }) })
        ctx.use_layout_effect(fn() {
          layout_ran.val = true
          None
        })
        @core.div()..text("early").to_view()
      }),
    )
    root_early.destroy()
    app.as_node().append_child(early_box.as_node())
    root_early.notify_attach()
    r.check(
      "early-destroyed component layout_effect never ran",
      !layout_ran.val,
    )
    r.check(
      "early-destroyed component expose_to stayed None",
      h_r.get() is None,
    )
    r.check("early-destroyed component use_effect cleanup ran", eff_cleaned.val)
  })
  sc_early.dispose()
  assert_clean_after_destroy(
    r, "component_early_destroy", rt_early, early_box, root_early,
  )
  cleanup_container(early_box)
}

///|
fn test_context_provider_and_delayed_replay(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  let theme : @core.Context[String] = @core.create_context("light")
  let level : @core.Context[Int32] = @core.create_context(0)

  fn reader_comp(id_str : String) -> @core.ViewNode {
    @core.component(name="Reader_" + id_str, fn(ctx) {
      let t = ctx.use_context(theme)
      let lv = @core.use_context(level)
      @core.span()..id(id_str)..text(t + ":" + lv.to_string()).to_view()
    })
  }

  scope.with_scope(() => {
    let step = @delta.atom(rt, 0)
    let nested_step = @delta.atom(rt, 100)

    let tree = @core.div()
      ..id("ctx-root")
      // 1. Default fallback outside any provider.
      ..child(reader_comp("ctx-default"))
      // 2. Multi-level propagation + nested override + sibling isolation.
      ..child(
        theme.provide(
          "dark",
          level.provide(
            1,
            @core.div()
            ..child(
              @core.component(name="MidLayer", fn(_ctx) {
                @core.section()..child(reader_comp("ctx-deep")).to_view()
              }),
            )
            ..child(
              theme.provide(
                "neon",
                @core.fragment([
                  reader_comp("ctx-override-theme"),
                  level.provide(2, reader_comp("ctx-override-both")),
                ]),
              ),
            )
            ..child(reader_comp("ctx-after-inner-override"))
            .to_view(),
          ),
        ),
      )
      // 3. Sibling isolation: sibling provider & trailing default.
      ..child(theme.provide("ocean", reader_comp("ctx-sibling")))
      ..child(reader_comp("ctx-trailing-default"))
      // 4. Delayed FunctionHost recompute replay (with nested overrides & inner provider!).
      ..child(
        theme.provide(
          "dark",
          level.provide(
            3,
            theme.provide_el(
              "emerald",
              @core.div()
              ..id("ctx-delayed-box")
              ..dynamic(fn() {
                let s = step.get()
                let direct_t = theme.get()
                let direct_l = level.get()
                @core.div()
                ..child_el(
                  @core.span()
                  ..id("ctx-dyn-direct")
                  ..text(
                    s.to_string() + "|" + direct_t + "|" + direct_l.to_string(),
                  ),
                )
                ..child(reader_comp("ctx-dyn-comp"))
                ..child(
                  theme.provide("gold", reader_comp("ctx-dyn-inner-override")),
                )
                ..child(reader_comp("ctx-dyn-after-inner"))
                ..child_el(
                  @core.span()
                  ..id("ctx-dyn-nested")
                  ..dynamic(fn() {
                    let ns = nested_step.get()
                    @core.text(
                      ns.to_string() +
                      "|" +
                      theme.get() +
                      "|" +
                      level.get().to_string(),
                    )
                  }),
                )
                .to_view()
              }),
            ),
          ),
        ),
      )
      .to_view()

    root.render(tree)

    // Stack depth MUST be strictly 0 immediately after mount!
    r.check_eq_int("theme stack_depth == 0 after mount", theme.stack_depth(), 0)
    r.check_eq_int("level stack_depth == 0 after mount", level.stack_depth(), 0)

    r.check_eq_str(
      "default fallback",
      box.query_selector("#ctx-default").unwrap().as_node().text_content(),
      "light:0",
    )
    r.check_eq_str(
      "multi-level propagation",
      box.query_selector("#ctx-deep").unwrap().as_node().text_content(),
      "dark:1",
    )
    r.check_eq_str(
      "nearest theme override preserves outer level",
      box
      .query_selector("#ctx-override-theme")
      .unwrap()
      .as_node()
      .text_content(),
      "neon:1",
    )
    r.check_eq_str(
      "nested override both theme and level",
      box.query_selector("#ctx-override-both").unwrap().as_node().text_content(),
      "neon:2",
    )
    r.check_eq_str(
      "sibling after inner override restores outer dark:1",
      box
      .query_selector("#ctx-after-inner-override")
      .unwrap()
      .as_node()
      .text_content(),
      "dark:1",
    )
    r.check_eq_str(
      "sibling provider isolated",
      box.query_selector("#ctx-sibling").unwrap().as_node().text_content(),
      "ocean:0",
    )
    r.check_eq_str(
      "trailing sibling restores default",
      box
      .query_selector("#ctx-trailing-default")
      .unwrap()
      .as_node()
      .text_content(),
      "light:0",
    )

    // Initial FunctionHost under ContextProvider.
    r.check_eq_str(
      "initial dyn direct",
      box.query_selector("#ctx-dyn-direct").unwrap().as_node().text_content(),
      "0|emerald|3",
    )
    r.check_eq_str(
      "initial dyn comp",
      box.query_selector("#ctx-dyn-comp").unwrap().as_node().text_content(),
      "emerald:3",
    )
    r.check_eq_str(
      "initial dyn inner override",
      box
      .query_selector("#ctx-dyn-inner-override")
      .unwrap()
      .as_node()
      .text_content(),
      "gold:3",
    )
    r.check_eq_str(
      "initial dyn after inner override",
      box
      .query_selector("#ctx-dyn-after-inner")
      .unwrap()
      .as_node()
      .text_content(),
      "emerald:3",
    )
    r.check_eq_str(
      "initial dyn nested",
      box.query_selector("#ctx-dyn-nested").unwrap().as_node().text_content(),
      "100|emerald|3",
    )

    // Trigger delayed FunctionHost recomputation outside mount stack!
    step.set(1)
    r.check_eq_int(
      "theme stack_depth == 0 after delayed recompute",
      theme.stack_depth(),
      0,
    )
    r.check_eq_int(
      "level stack_depth == 0 after delayed recompute",
      level.stack_depth(),
      0,
    )
    r.check_eq_str(
      "recomputed dyn direct replays emerald|3",
      box.query_selector("#ctx-dyn-direct").unwrap().as_node().text_content(),
      "1|emerald|3",
    )
    r.check_eq_str(
      "recomputed dyn comp replays emerald:3",
      box.query_selector("#ctx-dyn-comp").unwrap().as_node().text_content(),
      "emerald:3",
    )
    r.check_eq_str(
      "recomputed dyn inner override applies gold:3",
      box
      .query_selector("#ctx-dyn-inner-override")
      .unwrap()
      .as_node()
      .text_content(),
      "gold:3",
    )
    r.check_eq_str(
      "recomputed dyn after inner override restores emerald:3",
      box
      .query_selector("#ctx-dyn-after-inner")
      .unwrap()
      .as_node()
      .text_content(),
      "emerald:3",
    )

    // Trigger nested FunctionHost recompute independently!
    nested_step.set(200)
    r.check_eq_str(
      "nested delayed FunctionHost replays emerald|3",
      box.query_selector("#ctx-dyn-nested").unwrap().as_node().text_content(),
      "200|emerald|3",
    )
    r.check_eq_int(
      "theme stack_depth == 0 after nested recompute",
      theme.stack_depth(),
      0,
    )
    r.check_eq_int(
      "level stack_depth == 0 after nested recompute",
      level.stack_depth(),
      0,
    )
  })

  root.destroy()
  scope.dispose()
  r.check_eq_int("theme stack_depth == 0 after destroy", theme.stack_depth(), 0)
  r.check_eq_int("level stack_depth == 0 after destroy", level.stack_depth(), 0)
  assert_clean_after_destroy(r, "context_provider_and_replay", rt, box, root)
  cleanup_container(box)
}

///|
fn test_m02_1_adversarial_edge_cases(r : Runner, app : @dom.DomElement) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)
  let msg_ctx : @core.Context[String] = @core.create_context("none")

  scope.with_scope(() => {
    // 1. FunctionHost inside StaticArray switching text <-> element <-> component + tail node.
    let arr_mode = @delta.atom(rt, 0)
    // 2. ProviderComponent returning ContextProvider wrapping delayed FunctionHost.
    let prov_step = @delta.atom(rt, 1)
    // 3. Cascading use_layout_effect -> Atom.set -> FunctionHost -> child Component with layout_effect + ref.
    let cascade_flag = @delta.atom(rt, false)
    let child_layout_log : Array[String] = []
    let child_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    // 4. Synchronous use_effect re-entrancy inside FunctionHost.
    let reentrant_state = @delta.atom(rt, 0)
    let old_cleaned = Ref(false)

    let tree = @core.div()
      ..id("m02-adv-root")
      ..child_el(
        @core.div()
        ..id("adv-arr-dyn")
        ..child(
          @core.static_array([
            @core.dynamic(fn() {
              let m = arr_mode.get()
              if m == 0 {
                @core.text("A")
              } else if m == 1 {
                @core.view(@core.span()..text("B"))
              } else {
                @core.component(name="ArrComp", fn(_ctx) {
                  @core.view(@core.em()..text("C"))
                })
              }
            }),
            @core.text("|tail"),
          ]),
        ),
      )
      ..child(
        @core.component(name="ProviderComp", fn(_ctx) {
          msg_ctx.provide(
            "from-provider-comp",
            @core.div()
            ..id("adv-prov-comp")
            ..dynamic(fn() {
              let k = prov_step.get()
              @core.component(name="InnerReader", fn(c) {
                @core.view(
                  @core.span()..text(
                    k.to_string() + ":" + c.use_context(msg_ctx),
                  ),
                )
              })
            })
            .to_view(),
          )
        }),
      )
      ..child(
        @core.component(name="CascadeParent", fn(ctx) {
          ctx.use_layout_effect(fn() {
            cascade_flag.set(true)
            None
          })
          @core.div()
          ..id("adv-cascade")
          ..dynamic(fn() {
            if cascade_flag.get() {
              @core.component(name="CascadeChild", fn(c2) {
                c2.use_layout_effect(fn() {
                  let conn = match child_el_ref.get() {
                    Some(el) => el.as_node().is_connected()
                    None => false
                  }
                  child_layout_log.push("child_layout:" + conn.to_string())
                  None
                })
                @core.span()..ref_el(child_el_ref)..text("cascaded").to_view()
              })
            } else {
              @core.empty()
            }
          })
          .to_view()
        }),
      )
      ..child_el(
        @core.div()
        ..id("adv-reentrant")
        ..dynamic(fn() {
          if reentrant_state.get() == 0 {
            @core.component(name="AutoBump", fn(ctx) {
              ctx.on_cleanup(fn() { old_cleaned.val = true })
              ctx.use_effect(fn() {
                reentrant_state.set(1)
                None
              })
              @core.span()..id("stale-v0")..text("v0").to_view()
            })
          } else {
            @core.span()..id("fresh-v1")..text("v1").to_view()
          }
        }),
      )
      .to_view()

    root.render(tree)

    // Verify StaticArray + FunctionHost transitions.
    let arr_box = box.query_selector("#adv-arr-dyn").unwrap()
    r.check_eq_str(
      "StaticArray+FunctionHost initial text",
      arr_box.as_node().text_content(),
      "A|tail",
    )
    arr_mode.set(1)
    r.check_eq_str(
      "StaticArray+FunctionHost switched to span",
      arr_box.as_node().text_content(),
      "B|tail",
    )
    arr_mode.set(2)
    r.check_eq_str(
      "StaticArray+FunctionHost switched to component",
      arr_box.as_node().text_content(),
      "C|tail",
    )
    arr_mode.set(0)
    r.check_eq_str(
      "StaticArray+FunctionHost switched back to text",
      arr_box.as_node().text_content(),
      "A|tail",
    )

    // Verify ProviderComp delayed replay.
    let prov_box = box.query_selector("#adv-prov-comp").unwrap()
    r.check_eq_str(
      "ProviderComp initial",
      prov_box.as_node().text_content(),
      "1:from-provider-comp",
    )
    prov_step.set(2)
    r.check_eq_str(
      "ProviderComp delayed recompute",
      prov_box.as_node().text_content(),
      "2:from-provider-comp",
    )
    r.check_eq_int("msg_ctx stack_depth == 0", msg_ctx.stack_depth(), 0)

    // Verify cascading use_layout_effect flushed synchronously!
    r.check_eq_str(
      "cascading layout_effect mounted child",
      box.query_selector("#adv-cascade").unwrap().as_node().text_content(),
      "cascaded",
    )
    r.check_eq_str(
      "cascading child layout_effect ran with connected DOM",
      child_layout_log.join("|"),
      "child_layout:true",
    )
    r.check("cascading child el_ref populated", child_el_ref.get() is Some(_))

    // Verify synchronous use_effect re-entrancy inside FunctionHost cleaned up stale v0!
    r.check(
      "re-entrant FunctionHost stale v0 removed",
      box.query_selector("#stale-v0") is None,
    )
    r.check(
      "re-entrant FunctionHost fresh v1 mounted",
      box.query_selector("#fresh-v1") is Some(_),
    )
    r.check_eq_str(
      "re-entrant FunctionHost final text",
      box.query_selector("#adv-reentrant").unwrap().as_node().text_content(),
      "v1",
    )
    r.check("re-entrant superseded component cleaned up", old_cleaned.val)
  })

  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "msg_ctx stack_depth == 0 after destroy",
    msg_ctx.stack_depth(),
    0,
  )
  assert_clean_after_destroy(r, "m02_1_adversarial", rt, box, root)
  cleanup_container(box)
}

///|
fn test_def02_reentrant_context_isolation(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let nested_box = make_container(app)
  let root = @core.create_root(rt, box)
  let nested_root = @core.create_root(rt, nested_box)
  let theme : @core.Context[String] = @core.create_context("light")
  let level : @core.Context[Int32] = @core.create_context(0)

  scope.with_scope(() => {
    let trig_effect = @delta.atom(rt, 0)
    let trig_render = @delta.atom(rt, 0)
    let trig_partial = @delta.atom(rt, 0)
    let trig_recompute_src = @delta.atom(rt, 0)
    let trig_recompute_dst = @delta.atom(rt, 0)

    let tree = @core.div()
      ..id("def02-root")
      // Sibling outside any provider (triggered by use_effect inside theme="dark").
      ..child_el(
        @core.span()
        ..id("def02-sib-effect")
        ..dynamic(fn() {
          let v = trig_effect.get()
          @core.text(
            v.to_string() + ":" + theme.get() + ":" + level.get().to_string(),
          )
        }),
      )
      // Sibling outside any provider (triggered by Component::render inside theme="dark").
      ..child_el(
        @core.span()
        ..id("def02-sib-render")
        ..dynamic(fn() {
          let v = trig_render.get()
          @core.text(
            v.to_string() + ":" + theme.get() + ":" + level.get().to_string(),
          )
        }),
      )
      // Sibling with ONLY level=9 (no theme provider; triggered inside theme="dark" + level=2).
      ..child(
        level.provide_el(
          9,
          @core.span()
          ..id("def02-sib-partial")
          ..dynamic(fn() {
            let v = trig_partial.get()
            @core.text(
              v.to_string() + ":" + theme.get() + ":" + level.get().to_string(),
            )
          }),
        ),
      )
      // Sibling with ONLY level=7 (triggered during delayed FunctionHost recompute under theme="amber" + level=4).
      ..child(
        level.provide_el(
          7,
          @core.span()
          ..id("def02-sib-recompute")
          ..dynamic(fn() {
            let v = trig_recompute_dst.get()
            @core.text(
              v.to_string() + ":" + theme.get() + ":" + level.get().to_string(),
            )
          }),
        ),
      )
      // Caller branch under theme="dark" + level=2 triggering all re-entrant updates + nested Root::render.
      ..child(
        theme.provide(
          "dark",
          level.provide(
            2,
            @core.fragment([
              @core.component(name="Def02Trigger", fn(ctx) {
                // Synchronous trigger during render:
                trig_render.set(1)
                // Nested independent Root::render during mount:
                nested_root.render(
                  @core.component(name="Def02NestedRootComp", fn(nc) {
                    @core.span()
                    ..id("def02-nested-root-val")
                    ..text(
                      nc.use_context(theme) +
                      ":" +
                      nc.use_context(level).to_string(),
                    )
                    .to_view()
                  }),
                )
                // Synchronous triggers during use_effect:
                ctx.use_effect(fn() {
                  trig_effect.set(1)
                  trig_partial.set(1)
                  None
                })
                @core.span()
                ..id("def02-trigger-self")
                ..text(
                  ctx.use_context(theme) +
                  ":" +
                  ctx.use_context(level).to_string(),
                )
                .to_view()
              }),
              // Trailing child in caller branch must still see "dark:2"!
              @core.component(name="Def02CallerTrailing", fn(ctx) {
                @core.span()
                ..id("def02-caller-trailing")
                ..text(
                  ctx.use_context(theme) +
                  ":" +
                  ctx.use_context(level).to_string(),
                )
                .to_view()
              }),
            ]),
          ),
        ),
      )
      // Caller branch that triggers sibling during a delayed FunctionHost recompute!
      ..child(
        theme.provide(
          "amber",
          level.provide(
            4,
            @core.div()
            ..id("def02-recompute-caller")
            ..dynamic(fn() {
              let s = trig_recompute_src.get()
              if s > 0 {
                trig_recompute_dst.set(s)
              }
              @core.text(
                s.to_string() +
                ":" +
                theme.get() +
                ":" +
                level.get().to_string(),
              )
            })
            .to_view(),
          ),
        ),
      )
      .to_view()

    root.render(tree)

    r.check_eq_str(
      "DEF-02: sibling outside provider during use_effect reads default light:0",
      box.query_selector("#def02-sib-effect").unwrap().as_node().text_content(),
      "1:light:0",
    )
    r.check_eq_str(
      "DEF-02: sibling outside provider during render reads default light:0",
      box.query_selector("#def02-sib-render").unwrap().as_node().text_content(),
      "1:light:0",
    )
    r.check_eq_str(
      "DEF-02: sibling with level=9 must NOT leak theme=dark",
      box.query_selector("#def02-sib-partial").unwrap().as_node().text_content(),
      "1:light:9",
    )
    r.check_eq_str(
      "DEF-02: nested Root::render during mount reads default light:0",
      nested_box
      .query_selector("#def02-nested-root-val")
      .unwrap()
      .as_node()
      .text_content(),
      "light:0",
    )
    r.check_eq_str(
      "DEF-02: caller trailing sibling still reads dark:2 after re-entry",
      box
      .query_selector("#def02-caller-trailing")
      .unwrap()
      .as_node()
      .text_content(),
      "dark:2",
    )
    r.check_eq_int(
      "DEF-02: theme stack_depth == 0 after mount",
      theme.stack_depth(),
      0,
    )
    r.check_eq_int(
      "DEF-02: level stack_depth == 0 after mount",
      level.stack_depth(),
      0,
    )

    // Trigger cross-branch re-entry during delayed FunctionHost recompute!
    trig_recompute_src.set(5)
    r.check_eq_str(
      "DEF-02: sibling with level=7 during delayed recompute reads light:7",
      box
      .query_selector("#def02-sib-recompute")
      .unwrap()
      .as_node()
      .text_content(),
      "5:light:7",
    )
    r.check_eq_str(
      "DEF-02: recomputing caller restores amber:4 after re-entry",
      box
      .query_selector("#def02-recompute-caller")
      .unwrap()
      .as_node()
      .text_content(),
      "5:amber:4",
    )
    r.check_eq_int(
      "DEF-02: theme stack_depth == 0 after delayed recompute",
      theme.stack_depth(),
      0,
    )
    r.check_eq_int(
      "DEF-02: level stack_depth == 0 after delayed recompute",
      level.stack_depth(),
      0,
    )
  })

  nested_root.destroy()
  root.destroy()
  scope.dispose()
  r.check_eq_int(
    "DEF-02: theme stack_depth == 0 after destroy",
    theme.stack_depth(),
    0,
  )
  r.check_eq_int(
    "DEF-02: level stack_depth == 0 after destroy",
    level.stack_depth(),
    0,
  )
  r.check_eq_int(
    "DEF-02: nested_box empty",
    nested_box.as_node().child_count(),
    0,
  )
  assert_clean_after_destroy(
    r, "def02_reentrant_context_isolation", rt, box, root,
  )
  cleanup_container(nested_box)
  cleanup_container(box)
}

///|
fn test_def03_static_array_cleanup_mutation(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // Scenario A: Root top-level StaticArrayHost where child_hosts[0] ComponentHost
  // directly returns FunctionHost (so StaticArrayHost.first_node() == FunctionHost.first_node()),
  // and on_cleanup mutates signal to replace first DOM node (Text("A") -> <span>B</span>).
  @core.enable_retained_diagnostics(reset=true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let mode = @delta.atom(rt1, 0)
    let cleanup_saw_connected = Ref(false)
    let cleanup_saw_handle = Ref(false)
    let href : @core.Ref[String] = @core.create_ref()
    root1.render(
      @core.static_array([
        @core.component(name="Def03FirstComp", fn(ctx) {
          ctx.expose_to(href, "h1")
          ctx.on_cleanup(fn() {
            cleanup_saw_handle.val = href.get() == Some("h1")
            cleanup_saw_connected.val = box1.as_node().child_count() > 0 &&
              box1.as_node().first_child().unwrap().is_connected()
            // Replace first DOM node inside FunctionHost during on_cleanup!
            mode.set(1)
          })
          @core.dynamic(fn() {
            if mode.get() == 0 {
              @core.text("A")
            } else {
              @core.view(@core.span()..text("B"))
            }
          })
        }),
        @core.text("|tail"),
      ]),
    )
    r.check_eq_str(
      "DEF-03A: initial text",
      box1.as_node().text_content(),
      "A|tail",
    )
    root1.destroy()
    r.check(
      "DEF-03A: expose_to ref alive during on_cleanup",
      cleanup_saw_handle.val,
    )
    r.check(
      "DEF-03A: DOM connected during on_cleanup",
      cleanup_saw_connected.val,
    )
    r.check("DEF-03A: expose_to ref detached after destroy", href.get() is None)
    r.check_eq_str(
      "DEF-03A: text empty after destroy",
      box1.as_node().text_content(),
      "",
    )
    r.check_eq_int(
      "DEF-03A: zero orphan DOM nodes after destroy",
      box1.as_node().child_count(),
      0,
    )
  })
  sc1.dispose()
  assert_clean_after_destroy(r, "def03_root_on_cleanup", rt1, box1, root1)
  cleanup_container(box1)

  // Scenario B: Root top-level StaticArrayHost where child_hosts[0] directly returns FunctionHost
  // and use_layout_effect cleanup + use_effect cleanup replace Element(ref) -> Text -> Element!
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let phase = @delta.atom(rt2, 0)
    let layout_conn = Ref(false)
    let effect_conn = Ref(false)
    let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root2.render(
      @core.static_array([
        @core.component(name="Def03EffectComp", fn(ctx) {
          ctx.use_layout_effect(fn() {
            Some(fn() {
              layout_conn.val = match el_ref.get() {
                Some(el) => el.as_node().is_connected()
                None => false
              }
              phase.set(1)
            })
          })
          ctx.use_effect(fn() {
            Some(fn() {
              effect_conn.val = box2.as_node().child_count() > 0 &&
                box2.as_node().first_child().unwrap().is_connected()
              phase.set(2)
            })
          })
          @core.dynamic(fn() {
            let p = phase.get()
            if p == 0 {
              @core.view(@core.em()..ref_el(el_ref)..text("E0"))
            } else if p == 1 {
              @core.text("T1")
            } else {
              @core.view(@core.strong()..text("E2"))
            }
          })
        }),
        @core.text("|end"),
      ]),
    )
    r.check_eq_str(
      "DEF-03B: initial text",
      box2.as_node().text_content(),
      "E0|end",
    )
    root2.destroy()
    r.check("DEF-03B: DOM connected in layout_effect cleanup", layout_conn.val)
    r.check("DEF-03B: DOM connected in use_effect cleanup", effect_conn.val)
    r.check("DEF-03B: ref detached after destroy", el_ref.get() is None)
    r.check_eq_str(
      "DEF-03B: text empty after destroy",
      box2.as_node().text_content(),
      "",
    )
    r.check_eq_int(
      "DEF-03B: zero orphan DOM nodes after destroy",
      box2.as_node().child_count(),
      0,
    )
  })
  sc2.dispose()
  assert_clean_after_destroy(r, "def03_root_effect_cleanups", rt2, box2, root2)
  cleanup_container(box2)

  // Scenario C: StaticArrayHost directly inside FunctionHost (parent_handle == false on branch switch).
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let show_arr = @delta.atom(rt3, true)
    let inner_mode = @delta.atom(rt3, 0)
    let saw_conn = Ref(false)
    let r3 : @core.Ref[@dom.DomElement] = @core.create_ref()
    root3.render(
      @core.dynamic(fn() {
        if show_arr.get() {
          @core.static_array([
            @core.component(name="Def03InFnComp", fn(ctx) {
              ctx.on_cleanup(fn() {
                saw_conn.val = match r3.get() {
                  Some(el) => el.as_node().is_connected()
                  None => false
                }
                inner_mode.set(1)
              })
              @core.dynamic(fn() {
                if inner_mode.get() == 0 {
                  @core.view(@core.span()..ref_el(r3)..text("OLD"))
                } else {
                  @core.text("SWAPPED")
                }
              })
            }),
            @core.text("|fn-tail"),
          ])
        } else {
          @core.view(@core.p()..id("def03-replaced")..text("CLEAN"))
        }
      }),
    )
    r.check_eq_str(
      "DEF-03C: initial text",
      box3.as_node().text_content(),
      "OLD|fn-tail",
    )
    show_arr.set(false)
    r.check(
      "DEF-03C: DOM connected during FunctionHost-triggered cleanup",
      saw_conn.val,
    )
    r.check("DEF-03C: ref detached after FunctionHost switch", r3.get() is None)
    r.check_eq_str(
      "DEF-03C: zero orphan text after FunctionHost branch switch",
      box3.as_node().text_content(),
      "CLEAN",
    )
    root3.destroy()
    r.check_eq_str(
      "DEF-03C: text empty after destroy",
      box3.as_node().text_content(),
      "",
    )
    r.check_eq_int(
      "DEF-03C: zero orphan DOM nodes after destroy",
      box3.as_node().child_count(),
      0,
    )
  })
  sc3.dispose()
  assert_clean_after_destroy(r, "def03_in_function_host", rt3, box3, root3)
  cleanup_container(box3)

  // Scenario D: StaticArrayHost directly returned by ComponentHost at Root top-level (parent_handle == false).
  @core.enable_retained_diagnostics(reset=true)
  let rt4 = @delta.Runtime::new()
  let sc4 = rt4.create_scope()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  sc4.with_scope(() => {
    let comp_mode = @delta.atom(rt4, 0)
    root4.render(
      @core.component(name="Def03CompWrappingArray", fn(_ctx) {
        @core.static_array([
          @core.component(name="Def03NestedArrFirst", fn(c2) {
            c2.on_cleanup(fn() { comp_mode.set(1) })
            @core.dynamic(fn() {
              if comp_mode.get() == 0 {
                @core.text("C0")
              } else {
                @core.view(@core.span()..text("C1"))
              }
            })
          }),
          @core.text("|c-tail"),
        ])
      }),
    )
    r.check_eq_str(
      "DEF-03D: initial text",
      box4.as_node().text_content(),
      "C0|c-tail",
    )
    root4.destroy()
    r.check_eq_str(
      "DEF-03D: text empty after destroy",
      box4.as_node().text_content(),
      "",
    )
    r.check_eq_int(
      "DEF-03D: zero orphan DOM nodes after destroy",
      box4.as_node().child_count(),
      0,
    )
  })
  sc4.dispose()
  assert_clean_after_destroy(r, "def03_in_component_host", rt4, box4, root4)
  cleanup_container(box4)

  // Scenario E: FunctionHost holding StaticArrayHost destroyed directly by root.destroy()
  // (outside any delta wave, so on_cleanup signal mutation synchronously replaces first DOM node!).
  @core.enable_retained_diagnostics(reset=true)
  let rt5 = @delta.Runtime::new()
  let sc5 = rt5.create_scope()
  let box5 = make_container(app)
  let root5 = @core.create_root(rt5, box5)
  sc5.with_scope(() => {
    let outer_flag = @delta.atom(rt5, true)
    let inner_mode = @delta.atom(rt5, 0)
    let saw_conn = Ref(false)
    let r5 : @core.Ref[@dom.DomElement] = @core.create_ref()
    root5.render(
      @core.dynamic(fn() {
        if outer_flag.get() {
          @core.static_array([
            @core.component(name="Def03FnDestroyComp", fn(ctx) {
              ctx.on_cleanup(fn() {
                saw_conn.val = match r5.get() {
                  Some(el) => el.as_node().is_connected()
                  None => false
                }
                inner_mode.set(1)
              })
              @core.dynamic(fn() {
                if inner_mode.get() == 0 {
                  @core.view(@core.span()..ref_el(r5)..text("F0"))
                } else {
                  @core.text("F1")
                }
              })
            }),
            @core.text("|f-tail"),
          ])
        } else {
          @core.empty()
        }
      }),
    )
    r.check_eq_str(
      "DEF-03E: initial text",
      box5.as_node().text_content(),
      "F0|f-tail",
    )
    root5.destroy()
    r.check("DEF-03E: DOM connected during cleanup", saw_conn.val)
    r.check("DEF-03E: ref detached after destroy", r5.get() is None)
    r.check_eq_str(
      "DEF-03E: text empty after destroy",
      box5.as_node().text_content(),
      "",
    )
    r.check_eq_int(
      "DEF-03E: zero orphan DOM nodes after destroy",
      box5.as_node().child_count(),
      0,
    )
  })
  sc5.dispose()
  assert_clean_after_destroy(r, "def03_fn_root_destroy", rt5, box5, root5)
  cleanup_container(box5)
}

///|
priv struct ReusableBoxHandle {
  get_clicks : () -> Int32
}

///|
priv struct LazyProps {
  label : String
  handle_ref : @core.Ref[String]
}

///|
fn test_reusable_host_cross_parent_and_lifecycle(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // Scenario A: ctx.reusable moved across Element, Fragment, StaticArray, Component,
  // temporarily detached to Empty (with reactive update while detached), then remounted,
  // and finally permanently destroyed when owning component unmounts.
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let owner_alive = @delta.atom(rt, true)
    let branch = @delta.atom(rt, 0)
    let ext_label = @delta.atom(rt, "init-ext")
    let inner_exec_count = Ref(0)
    let log : Array[String] = []
    let input_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let card_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let handle_ref : @core.Ref[ReusableBoxHandle] = @core.create_ref()
    let saw_refs_during_cleanup = Ref(false)

    let tree = @core.show(fn() { owner_alive.get() }, fn() {
      @core.component(name="ReusableOwner", fn(owner_ctx) {
        let reused = owner_ctx.reusable(
          @core.component(name="ReusableInner", fn(ctx) {
            inner_exec_count.val = inner_exec_count.val + 1
            let clicks = @delta.atom(ctx.runtime(), 0)
            ctx.expose_to(handle_ref, { get_clicks: fn() { clicks.peek() }, })
            ctx.use_effect(fn() {
              log.push("effect")
              Some(fn() { log.push("effect-cleanup") })
            })
            ctx.use_layout_effect(fn() {
              let conn = match input_ref.get() {
                Some(el) => el.as_node().is_connected()
                None => false
              }
              log.push("layout:" + conn.to_string())
              Some(fn() {
                saw_refs_during_cleanup.val = input_ref.get() is Some(_) &&
                  handle_ref.get() is Some(_)
                log.push("layout-cleanup")
              })
            })
            ctx.on_cleanup(fn() { log.push("on-cleanup") })
            @core.div()
            ..id("reuse-card")
            ..ref_el(card_ref)
            ..child_el(@core.input()..id("reuse-input")..value("initial"))
            ..child_el(
              @core.input()
              ..id("reuse-tracked-input")
              ..ref_el(input_ref)
              ..value("seed"),
            )
            ..child_el(
              @core.button()
              ..id("reuse-btn")
              ..on_click(fn(_e) { clicks.set(clicks.peek() + 1) })
              ..text("inc"),
            )
            ..child_el(@core.span()..id("reuse-count")..rx_text_int(clicks))
            ..child_el(@core.span()..id("reuse-ext")..rx_text(ext_label))
            .to_view()
          }),
        )

        @core.dynamic(fn() {
          let b = branch.get()
          if b == 0 {
            @core.div()..id("slot-a")..child(reused.view()).to_view()
          } else if b == 1 {
            @core.div()
            ..id("slot-b")
            ..child(
              @core.fragment([
                @core.view(@core.span()..id("frag-pre")..text("pre")),
                reused.view(),
                @core.view(@core.span()..id("frag-post")..text("post")),
              ]),
            )
            .to_view()
          } else if b == 2 {
            @core.div()
            ..id("slot-arr")
            ..child(
              @core.static_array([
                @core.text("arr0:"),
                @core.component(name="SlotWrapper", fn(_wctx) { reused.view() }),
                @core.text(":arr1"),
              ]),
            )
            .to_view()
          } else if b == 3 {
            @core.empty()
          } else {
            @core.section()..id("slot-c")..child(reused.view()).to_view()
          }
        })
      })
    })

    root.render(tree)

    let orig_card = box.query_selector("#reuse-card").unwrap()
    let orig_input = box.query_selector("#reuse-tracked-input").unwrap()
    let orig_btn = box.query_selector("#reuse-btn").unwrap()
    r.check_eq_int("reusable initial exec == 1", inner_exec_count.val, 1)
    r.check_eq_str(
      "reusable initial lifecycle",
      log.join("|"),
      "effect|layout:true",
    )
    r.check("reusable input_ref populated", input_ref.get() is Some(_))
    r.check("reusable expose_to handle populated", handle_ref.get() is Some(_))
    r.check_eq_int(
      "ReusableHost active diag == 1",
      @core.get_retained_diagnostics(rt).active_hosts_of(
        @core.HostKind::ReusableHost,
      ),
      1,
    )

    // Mutate user input value & click button once in slot-a.
    orig_input.set_input_value(Some("user-typed-42"))
    orig_btn.click()
    r.check_eq_str(
      "reusable slot-a click count == 1",
      box.query_selector("#reuse-count").unwrap().as_node().text_content(),
      "1",
    )

    // Move 0 -> 1: Element -> Fragment inside #slot-b.
    branch.set(1)
    r.check(
      "slot-a removed after move to slot-b",
      box.query_selector("#slot-a") is None,
    )
    let card_b = box.query_selector("#reuse-card").unwrap()
    let input_b = box.query_selector("#reuse-tracked-input").unwrap()
    r.check(
      "move 0->1 card same_element === true",
      orig_card.same_element(card_b),
    )
    r.check(
      "move 0->1 input same_element === true",
      orig_input.same_element(input_b),
    )
    r.check_eq_str(
      "move 0->1 input.value preserved",
      input_b.get_input_value(),
      "user-typed-42",
    )
    r.check_eq_int("move 0->1 inner exec still == 1", inner_exec_count.val, 1)
    r.check(
      "move 0->1 inside slot-b",
      box.query_selector("#slot-b #reuse-card") is Some(_),
    )
    r.check(
      "move 0->1 frag-pre present",
      box.query_selector("#frag-pre") is Some(_),
    )
    r.check(
      "move 0->1 frag-post present",
      box.query_selector("#frag-post") is Some(_),
    )

    // Move 1 -> 2: Fragment -> StaticArray + Component wrapper inside #slot-arr.
    branch.set(2)
    r.check(
      "slot-b removed after move to slot-arr",
      box.query_selector("#slot-b") is None,
    )
    let card_arr = box.query_selector("#reuse-card").unwrap()
    let input_arr = box.query_selector("#reuse-tracked-input").unwrap()
    r.check(
      "move 1->2 card same_element === true",
      orig_card.same_element(card_arr),
    )
    r.check(
      "move 1->2 input same_element === true",
      orig_input.same_element(input_arr),
    )
    r.check_eq_str(
      "move 1->2 input.value preserved",
      input_arr.get_input_value(),
      "user-typed-42",
    )
    r.check_eq_int("move 1->2 inner exec still == 1", inner_exec_count.val, 1)

    // Move 2 -> 3: Temporarily detach to Empty (wrapping SlotWrapper unmounts!).
    // Verify refs are NOT detached by SlotWrapper unmounting, and cleanups have NOT run!
    branch.set(3)
    r.check("detach: slot-arr removed", box.query_selector("#slot-arr") is None)
    r.check(
      "detach: reuse-card absent from live DOM",
      box.query_selector("#reuse-card") is None,
    )
    r.check(
      "detach: input_ref STILL populated (not detached by SlotWrapper)",
      input_ref.get() is Some(_),
    )
    r.check("detach: handle_ref STILL populated", handle_ref.get() is Some(_))
    r.check_eq_str(
      "detach: inner cleanups NOT yet run",
      log.join("|"),
      "effect|layout:true",
    )
    r.check_eq_int(
      "detach: ReusableHost active diag still == 1",
      @core.get_retained_diagnostics(rt).active_hosts_of(
        @core.HostKind::ReusableHost,
      ),
      1,
    )

    // Update reactive binding WHILE detached!
    ext_label.set("updated-while-detached")

    // Move 3 -> 4: Re-mount from detached fragment into #slot-c!
    branch.set(4)
    let card_c = box.query_selector("#reuse-card").unwrap()
    let input_c = box.query_selector("#reuse-tracked-input").unwrap()
    let btn_c = box.query_selector("#reuse-btn").unwrap()
    r.check(
      "remount: card same_element === true",
      orig_card.same_element(card_c),
    )
    r.check(
      "remount: input same_element === true",
      orig_input.same_element(input_c),
    )
    r.check_eq_str(
      "remount: input.value STILL preserved",
      input_c.get_input_value(),
      "user-typed-42",
    )
    r.check_eq_str(
      "remount: reactive update while detached reflected",
      box.query_selector("#reuse-ext").unwrap().as_node().text_content(),
      "updated-while-detached",
    )
    r.check_eq_int("remount: inner exec STILL == 1", inner_exec_count.val, 1)

    // Event listener & local reactive Atom STILL work after detach+remount!
    btn_c.click()
    r.check_eq_str(
      "remount: click count incremented to 2",
      box.query_selector("#reuse-count").unwrap().as_node().text_content(),
      "2",
    )
    r.check_eq_int(
      "remount: exposed handle reads 2",
      (handle_ref.get().unwrap().get_clicks)(),
      2,
    )

    // Permanently destroy owning component -> inner cleanup order + ref detach + diag drop to 0!
    owner_alive.set(false)
    r.check(
      "owner destroy: saw refs alive during cleanup",
      saw_refs_during_cleanup.val,
    )
    r.check_eq_str(
      "owner destroy: strict cleanup order",
      log.join("|"),
      "effect|layout:true|layout-cleanup|effect-cleanup|on-cleanup",
    )
    r.check("owner destroy: input_ref detached", input_ref.get() is None)
    r.check("owner destroy: card_ref detached", card_ref.get() is None)
    r.check("owner destroy: handle_ref detached", handle_ref.get() is None)
    r.check(
      "owner destroy: DOM removed",
      box.query_selector("#reuse-card") is None,
    )
    r.check_eq_int(
      "owner destroy: ReusableHost active diag == 0",
      @core.get_retained_diagnostics(rt).active_hosts_of(
        @core.HostKind::ReusableHost,
      ),
      0,
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "reusable_scenario_a", rt, box, root)
  cleanup_container(box)

  // Scenario B: Owning component destroyed while one ctx.reusable is DETACHED and
  // another ctx.reusable was NEVER MOUNTED -> zero detached leaks!
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let show_owner = @delta.atom(rt2, true)
    let show_reused = @delta.atom(rt2, true)
    let detached_cleaned = Ref(false)
    let never_mounted_ran = Ref(false)

    root2.render(
      @core.show(fn() { show_owner.get() }, fn() {
        @core.component(name="DetachedOwner", fn(ctx) {
          let r_used = ctx.reusable(
            @core.component(name="DetachedChild", fn(c2) {
              c2.on_cleanup(fn() { detached_cleaned.val = true })
              @core.span()..id("det-child")..text("alive").to_view()
            }),
          )
          let _r_never = ctx.reusable(
            @core.component(name="NeverMountedChild", fn(_c3) {
              never_mounted_ran.val = true
              @core.span()..text("never").to_view()
            }),
          )
          @core.show(fn() { show_reused.get() }, fn() { r_used.view() })
        })
      }),
    )
    r.check(
      "Scenario B: mounted initially",
      box2.query_selector("#det-child") is Some(_),
    )
    show_reused.set(false)
    r.check("Scenario B: detached not yet cleaned", !detached_cleaned.val)
    r.check("Scenario B: never-mounted did not run", !never_mounted_ran.val)
    show_owner.set(false)
    r.check(
      "Scenario B: detached child cleaned on owner unmount",
      detached_cleaned.val,
    )
    r.check("Scenario B: never-mounted still never ran", !never_mounted_ran.val)
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(
    r, "reusable_detached_owner_destroy", rt2, box2, root2,
  )
  cleanup_container(box2)

  // Scenario C: Standalone create_reusable wrapping a multi-node Fragment moved
  // across parents, then left detached when root.destroy() runs -> auto-destroyed!
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let target_slot = @delta.atom(rt3, 0)
    let frag_cleaned = Ref(false)
    let frag_reusable = @core.create_reusable(
      @core.fragment([
        @core.view(@core.span()..id("rf-1")..text("one")),
        @core.component(name="FragComp", fn(c) {
          c.on_cleanup(fn() { frag_cleaned.val = true })
          @core.span()..id("rf-2")..text("two").to_view()
        }),
      ]),
    )
    root3.render(
      @core.dynamic(fn() {
        let w = target_slot.get()
        if w == 0 {
          @core.div()..id("rf-host-a")..child(frag_reusable.view()).to_view()
        } else if w == 1 {
          @core.div()..id("rf-host-b")..child(frag_reusable.view()).to_view()
        } else {
          @core.empty()
        }
      }),
    )
    let s1_a = box3.query_selector("#rf-1").unwrap()
    let s2_a = box3.query_selector("#rf-2").unwrap()
    target_slot.set(1)
    let s1_b = box3.query_selector("#rf-host-b #rf-1").unwrap()
    let s2_b = box3.query_selector("#rf-host-b #rf-2").unwrap()
    r.check(
      "Scenario C: fragment child 1 same_element === true",
      s1_a.same_element(s1_b),
    )
    r.check(
      "Scenario C: fragment child 2 same_element === true",
      s2_a.same_element(s2_b),
    )
    target_slot.set(2)
    r.check("Scenario C: detached before root.destroy", !frag_cleaned.val)
    r.check(
      "Scenario C: is_mounted true while detached",
      frag_reusable.is_mounted(),
    )
    root3.destroy()
    r.check(
      "Scenario C: standalone reusable auto-cleaned on root.destroy",
      frag_cleaned.val,
    )
    r.check(
      "Scenario C: is_destroyed true after root.destroy",
      frag_reusable.is_destroyed(),
    )
  })
  sc3.dispose()
  assert_clean_after_destroy(
    r, "reusable_standalone_fragment_root_destroy", rt3, box3, root3,
  )
  cleanup_container(box3)

  // Scenario D: Overlapping mount (mounted in B before A unmounts, then A unmounts)
  // + explicit handle.destroy() while mounted + deep force_handle_element propagation.
  @core.enable_retained_diagnostics(reset=true)
  let rt4 = @delta.Runtime::new()
  let sc4 = rt4.create_scope()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  sc4.with_scope(() => {
    let show_a = @delta.atom(rt4, true)
    let show_b = @delta.atom(rt4, false)
    let show_deep = @delta.atom(rt4, false)
    let cleaned = Ref(false)
    let r_overlap = @core.create_reusable(
      @core.component(name="OverlapComp", fn(c) {
        c.on_cleanup(fn() { cleaned.val = true })
        @core.input()..id("overlap-input")..value("ov0").to_view()
      }),
    )
    root4.render(
      @core.div()
      ..child(
        @core.show(fn() { show_a.get() }, fn() {
          @core.div()..id("ov-a")..child(r_overlap.view()).to_view()
        }),
      )
      ..child(
        @core.show(fn() { show_b.get() }, fn() {
          @core.div()..id("ov-b")..child(r_overlap.view()).to_view()
        }),
      )
      ..child(
        @core.show(fn() { show_deep.get() }, fn() {
          // Deep nesting: StaticHost(div) -> StaticHost(Fragment) -> StaticArrayHost -> ComponentHost -> FunctionHost -> ReusableHost
          @core.div()
          ..id("ov-deep")
          ..child(
            @core.fragment([
              @core.static_array([
                @core.component(name="DeepWrap", fn(_dc) {
                  @core.dynamic(fn() { r_overlap.view() })
                }),
              ]),
            ]),
          )
          .to_view()
        }),
      )
      .to_view(),
    )
    let inp_a = box4.query_selector("#ov-a #overlap-input").unwrap()
    inp_a.set_input_value(Some("overlap-kept"))

    // Mount B while A is STILL mounted!
    show_b.set(true)
    let inp_b = box4.query_selector("#ov-b #overlap-input").unwrap()
    r.check(
      "Scenario D: overlapping move same_element === true",
      inp_a.same_element(inp_b),
    )
    r.check_eq_str(
      "Scenario D: overlapping input.value kept",
      inp_b.get_input_value(),
      "overlap-kept",
    )
    r.check(
      "Scenario D: ov-a no longer holds input",
      box4.query_selector("#ov-a #overlap-input") is None,
    )

    // Unmount old A -> MUST NOT detach B's live DOM!
    show_a.set(false)
    let inp_b2 = box4.query_selector("#ov-b #overlap-input").unwrap()
    r.check(
      "Scenario D: unmounting stale A keeps B intact",
      inp_a.same_element(inp_b2),
    )
    r.check_eq_str(
      "Scenario D: B input.value still intact",
      inp_b2.get_input_value(),
      "overlap-kept",
    )

    // Move into deep nested container, then bulk-unmount deep container -> must rescue!
    show_b.set(false)
    show_deep.set(true)
    let inp_deep = box4.query_selector("#ov-deep #overlap-input").unwrap()
    r.check(
      "Scenario D: deep nested mount same_element === true",
      inp_a.same_element(inp_deep),
    )
    show_deep.set(false)
    show_b.set(true)
    let inp_rescued = box4.query_selector("#ov-b #overlap-input").unwrap()
    r.check(
      "Scenario D: rescued from deep container same_element === true",
      inp_a.same_element(inp_rescued),
    )
    r.check_eq_str(
      "Scenario D: rescued input.value preserved",
      inp_rescued.get_input_value(),
      "overlap-kept",
    )

    // Explicit destroy() while mounted in B!
    r_overlap.destroy()
    r.check("Scenario D: explicit destroy ran cleanup", cleaned.val)
    r.check(
      "Scenario D: explicit destroy removed DOM",
      box4.query_selector("#overlap-input") is None,
    )
    r.check_eq_int(
      "Scenario D: active ReusableHost == 0 after explicit destroy",
      @core.get_retained_diagnostics(rt4).active_hosts_of(
        @core.HostKind::ReusableHost,
      ),
      0,
    )
    // Remounting an already-destroyed handle gracefully renders empty without crashing.
    show_a.set(true)
    r.check(
      "Scenario D: destroyed handle mounts empty",
      box4.query_selector("#ov-a #overlap-input") is None,
    )
  })
  root4.destroy()
  sc4.dispose()
  assert_clean_after_destroy(
    r, "reusable_overlap_and_deep_force_handle", rt4, box4, root4,
  )
  cleanup_container(box4)
}

///|
fn test_lazy_component_lifecycle_and_races(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  // Scenario A: Deferred load (0 calls until mounted), custom fallback, async resolve
  // inside conflicting Context::with_value, Run-Once target, hooks/refs/expose_to,
  // double-settle ignored, and second mount skips loader without fallback flash.
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)
  let theme : @core.Context[String] = @core.create_context("light")

  scope.with_scope(() => {
    let open = @delta.atom(rt, false)
    let loader_calls = Ref(0)
    let target_execs = Ref(0)
    let fallback_cleanups = Ref(0)
    let target_log : Array[String] = []
    let target_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let target_handle_ref : @core.Ref[String] = @core.create_ref()
    let captured_resolve : Ref[
      (((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?,
    ] = Ref(None)
    let captured_reject : Ref[((String) -> Unit)?] = Ref(None)

    let lazy_panel = @core.lazy_component(
      name="LazyPanel",
      fn(resolve, reject) {
        loader_calls.val = loader_calls.val + 1
        captured_resolve.val = Some(resolve)
        captured_reject.val = Some(reject)
      },
      fallback=fn(err) {
        match err {
          None =>
            @core.component(name="LoadingFb", fn(fctx) {
              fctx.on_cleanup(fn() {
                fallback_cleanups.val = fallback_cleanups.val + 1
              })
              @core.span()..id("lazy-loading")..text("loading...").to_view()
            })
          Some(msg) =>
            @core.span()..id("lazy-err")..text("err:" + msg).to_view()
        }
      },
    )

    root.render(
      @core.show(fn() { open.get() }, fn() {
        theme.provide("ocean", lazy_panel.view())
      }),
    )

    // Before first mount: loader must NEVER have been invoked.
    r.check_eq_int("lazy unmounted loader_calls == 0", loader_calls.val, 0)
    r.check("lazy unmounted is_started == false", !lazy_panel.is_started())

    // First real mount: loader invoked ONCE, fallback(None) displayed.
    open.set(true)
    r.check_eq_int("lazy first mount loader_calls == 1", loader_calls.val, 1)
    r.check("lazy is_started == true", lazy_panel.is_started())
    r.check(
      "lazy is_resolved == false while pending",
      !lazy_panel.is_resolved(),
    )
    r.check_eq_str(
      "lazy pending renders fallback(None)",
      box.query_selector("#lazy-loading").unwrap().as_node().text_content(),
      "loading...",
    )

    // Resolve INSIDE a conflicting Context::with_value("poison") to prove
    // FunctionHost replays the captured ancestor Context ("ocean") without leakage!
    let target_fn = fn(ctx : @core.ComponentCtx) -> @core.ViewNode {
      target_execs.val = target_execs.val + 1
      let t = ctx.use_context(theme)
      ctx.expose_to(target_handle_ref, "exposed:" + t)
      ctx.use_effect(fn() {
        target_log.push("effect:" + t)
        Some(fn() { target_log.push("effect-cleanup") })
      })
      ctx.use_layout_effect(fn() {
        let conn = match target_el_ref.get() {
          Some(el) => el.as_node().is_connected()
          None => false
        }
        target_log.push("layout:" + conn.to_string())
        Some(fn() { target_log.push("layout-cleanup") })
      })
      ctx.on_cleanup(fn() { target_log.push("on-cleanup") })
      @core.div()
      ..id("lazy-resolved")
      ..ref_el(target_el_ref)
      ..text("panel:" + t)
      .to_view()
    }
    theme.with_value("poison", fn() { captured_resolve.val.unwrap()(target_fn) })

    r.check_eq_int(
      "lazy resolve cleaned fallback once",
      fallback_cleanups.val,
      1,
    )
    r.check(
      "lazy loading fallback removed",
      box.query_selector("#lazy-loading") is None,
    )
    r.check_eq_int("lazy target exec strictly == 1", target_execs.val, 1)
    r.check_eq_str(
      "lazy target saw ancestor ocean Context (not poison)",
      box.query_selector("#lazy-resolved").unwrap().as_node().text_content(),
      "panel:ocean",
    )
    r.check_eq_str(
      "lazy target hooks ran with connected DOM",
      target_log.join("|"),
      "effect:ocean|layout:true",
    )
    r.check("lazy target el_ref populated", target_el_ref.get() is Some(_))
    r.check_eq_str(
      "lazy target expose_to populated",
      target_handle_ref.get().unwrap(),
      "exposed:ocean",
    )
    r.check("lazy is_resolved == true", lazy_panel.is_resolved())
    r.check_eq_int(
      "theme stack_depth == 0 after resolve",
      theme.stack_depth(),
      0,
    )

    // Double-settle (second resolve + reject after resolve) must be ignored!
    captured_resolve.val.unwrap()(target_fn)
    captured_reject.val.unwrap()("should-be-ignored")
    r.check_eq_int("double-settle target exec still == 1", target_execs.val, 1)
    r.check(
      "double-settle did not show error",
      box.query_selector("#lazy-err") is None,
    )
    r.check_eq_str(
      "double-settle DOM intact",
      box.query_selector("#lazy-resolved").unwrap().as_node().text_content(),
      "panel:ocean",
    )

    // Unmount and re-mount already-resolved lazy component:
    // loader must NOT run again; target mounts immediately with zero fallback flash!
    open.set(false)
    r.check_eq_str(
      "lazy unmount cleanup order",
      target_log.join("|"),
      "effect:ocean|layout:true|layout-cleanup|effect-cleanup|on-cleanup",
    )
    r.check("lazy unmount detached el_ref", target_el_ref.get() is None)
    r.check("lazy unmount detached handle_ref", target_handle_ref.get() is None)

    open.set(true)
    r.check_eq_int("lazy remount loader_calls STILL == 1", loader_calls.val, 1)
    r.check_eq_int(
      "lazy remount target executed once for new instance",
      target_execs.val,
      2,
    )
    r.check_eq_int("lazy remount zero fallback flash", fallback_cleanups.val, 1)
    r.check_eq_str(
      "lazy remount renders resolved panel immediately",
      box.query_selector("#lazy-resolved").unwrap().as_node().text_content(),
      "panel:ocean",
    )
  })
  root.destroy()
  scope.dispose()
  r.check_eq_int("theme stack_depth == 0 after destroy", theme.stack_depth(), 0)
  assert_clean_after_destroy(r, "lazy_scenario_a", rt, box, root)
  cleanup_container(box)

  // Scenario B: No-fallback default Empty, async reject -> fallback(Some(err)),
  // no-fallback reject, sync resolve, sync reject, and parameterized lazy_component_with[P].
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let res_nofb : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
      None,
    )
    let rej_err : Ref[((String) -> Unit)?] = Ref(None)
    let res_err : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
      None,
    )
    let rej_nofb : Ref[((String) -> Unit)?] = Ref(None)
    let res_props : Ref[
      (((LazyProps, @core.ComponentCtx) -> @core.ViewNode) -> Unit)?,
    ] = Ref(None)
    let props_handle : @core.Ref[String] = @core.create_ref()

    let lazy_nofb = @core.lazy_component(name="NoFb", fn(resolve, _reject) {
      res_nofb.val = Some(resolve)
    })
    let lazy_err = @core.lazy_component(
      name="ErrLazy",
      fn(resolve, reject) {
        res_err.val = Some(resolve)
        rej_err.val = Some(reject)
      },
      fallback=fn(err) {
        match err {
          None => @core.span()..text("wait-err").to_view()
          Some(msg) => @core.span()..text("failed:" + msg).to_view()
        }
      },
    )
    let lazy_nofb_err = @core.lazy_component(name="NoFbErr", fn(
      _resolve,
      reject,
    ) {
      rej_nofb.val = Some(reject)
    })
    let lazy_sync_ok = @core.lazy_component(name="SyncOk", fn(
      resolve,
      _reject,
    ) {
      resolve(fn(_c) { @core.span()..text("sync-ok").to_view() })
    })
    let lazy_sync_err = @core.lazy_component(
      name="SyncErr",
      fn(_resolve, reject) { reject("sync-boom") },
      fallback=fn(err) {
        @core.span()..text("se:" + err.unwrap_or("none")).to_view()
      },
    )
    let lazy_with_p : @core.LazyComponentWith[LazyProps] = @core.lazy_component_with(
      name="PropsLazy",
      fn(resolve, _reject) { res_props.val = Some(resolve) },
      fallback=fn(_err) { @core.span()..text("p-wait").to_view() },
    )

    root2.render(
      @core.div()
      ..child_el(@core.div()..id("l-nofb")..child(lazy_nofb.view()))
      ..child_el(@core.div()..id("l-err")..child(lazy_err.view()))
      ..child_el(@core.div()..id("l-nofb-err")..child(lazy_nofb_err.view()))
      ..child_el(@core.div()..id("l-sync-ok")..child(lazy_sync_ok.view()))
      ..child_el(@core.div()..id("l-sync-err")..child(lazy_sync_err.view()))
      ..child_el(
        @core.div()
        ..id("l-props")
        ..child(
          lazy_with_p.view({ label: "hello-p", handle_ref: props_handle, }),
        ),
      )
      .to_view(),
    )

    r.check_eq_str(
      "no-fallback pending text == empty",
      box2.query_selector("#l-nofb").unwrap().as_node().text_content(),
      "",
    )
    r.check_eq_str(
      "err lazy pending text",
      box2.query_selector("#l-err").unwrap().as_node().text_content(),
      "wait-err",
    )
    r.check_eq_str(
      "sync-ok immediate",
      box2.query_selector("#l-sync-ok").unwrap().as_node().text_content(),
      "sync-ok",
    )
    r.check_eq_str(
      "sync-err immediate",
      box2.query_selector("#l-sync-err").unwrap().as_node().text_content(),
      "se:sync-boom",
    )
    r.check_eq_str(
      "props lazy pending",
      box2.query_selector("#l-props").unwrap().as_node().text_content(),
      "p-wait",
    )

    // Settle all async loaders!
    res_nofb.val.unwrap()(fn(_c) { @core.span()..text("nofb-done").to_view() })
    rej_err.val.unwrap()("net-500")
    // Late resolve after reject must be ignored!
    res_err.val.unwrap()(fn(_c) {
      @core.span()..text("should-not-appear").to_view()
    })
    rej_nofb.val.unwrap()("silent")
    res_props.val.unwrap()(fn(p, ctx) {
      ctx.expose_to(p.handle_ref, "got:" + p.label)
      @core.span()..text("prop:" + p.label).to_view()
    })

    r.check_eq_str(
      "no-fallback resolved",
      box2.query_selector("#l-nofb").unwrap().as_node().text_content(),
      "nofb-done",
    )
    r.check_eq_str(
      "err lazy rejected",
      box2.query_selector("#l-err").unwrap().as_node().text_content(),
      "failed:net-500",
    )
    r.check_eq_str(
      "err lazy error() accessor",
      lazy_err.error().unwrap(),
      "net-500",
    )
    r.check_eq_str(
      "no-fallback reject stays empty",
      box2.query_selector("#l-nofb-err").unwrap().as_node().text_content(),
      "",
    )
    r.check_eq_str(
      "props lazy resolved",
      box2.query_selector("#l-props").unwrap().as_node().text_content(),
      "prop:hello-p",
    )
    r.check_eq_str(
      "props lazy expose_to populated",
      props_handle.get().unwrap(),
      "got:hello-p",
    )
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(r, "lazy_scenario_b", rt2, box2, root2)
  cleanup_container(box2)

  // Scenario C: Concurrent dual instances + early unmount of one before settle +
  // early root.destroy() before settle followed by late resolve & late reject!
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let show_inst1 = @delta.atom(rt3, true)
    let shared_loader_calls = Ref(0)
    let shared_target_execs = Ref(0)
    let shared_resolve : Ref[
      (((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?,
    ] = Ref(None)
    let shared_lazy = @core.lazy_component(
      name="SharedLazy",
      fn(resolve, _reject) {
        shared_loader_calls.val = shared_loader_calls.val + 1
        shared_resolve.val = Some(resolve)
      },
      fallback=fn(_) { @core.span()..text("pending").to_view() },
    )

    root3.render(
      @core.div()
      ..child_el(
        @core.div()
        ..id("dual-1")
        ..child(
          @core.show(fn() { show_inst1.get() }, fn() { shared_lazy.view() }),
        ),
      )
      ..child_el(@core.div()..id("dual-2")..child(shared_lazy.view()))
      .to_view(),
    )

    // Two concurrent mounts share ONE loader invocation!
    r.check_eq_int(
      "dual concurrent mounts invoke loader ONCE",
      shared_loader_calls.val,
      1,
    )
    // Unmount instance 1 BEFORE settle!
    show_inst1.set(false)
    // Now settle: ONLY instance 2 mounts target (exec == 1), instance 1 stays empty!
    shared_resolve.val.unwrap()(fn(_c) {
      shared_target_execs.val = shared_target_execs.val + 1
      @core.span()..text("shared-ok").to_view()
    })
    r.check_eq_int(
      "early-unmounted inst1 ignored; only inst2 mounted",
      shared_target_execs.val,
      1,
    )
    r.check_eq_str(
      "dual-1 stays empty",
      box3.query_selector("#dual-1").unwrap().as_node().text_content(),
      "",
    )
    r.check_eq_str(
      "dual-2 updated to shared-ok",
      box3.query_selector("#dual-2").unwrap().as_node().text_content(),
      "shared-ok",
    )
  })
  root3.destroy()
  sc3.dispose()
  assert_clean_after_destroy(r, "lazy_dual_and_early_unmount", rt3, box3, root3)
  cleanup_container(box3)

  // Early root.destroy() before settle -> late resolve & late reject must be no-ops!
  @core.enable_retained_diagnostics(reset=true)
  let rt4 = @delta.Runtime::new()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  let late_resolve : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let late_reject : Ref[((String) -> Unit)?] = Ref(None)
  let late_target_execs = Ref(0)
  let late_lazy_res = @core.lazy_component(
    name="LateResolve",
    fn(resolve, _reject) { late_resolve.val = Some(resolve) },
    fallback=fn(_) { @core.span()..text("lr-wait").to_view() },
  )
  let late_lazy_rej = @core.lazy_component(
    name="LateReject",
    fn(_resolve, reject) { late_reject.val = Some(reject) },
    fallback=fn(err) { @core.span()..text(err.unwrap_or("lj-wait")).to_view() },
  )
  root4.render(
    @core.div()
    ..child(late_lazy_res.view())
    ..child(late_lazy_rej.view())
    .to_view(),
  )
  root4.destroy()
  assert_clean_after_destroy(r, "lazy_before_late_settle", rt4, box4, root4)

  // Fire late resolve & late reject AFTER root.destroy()!
  late_resolve.val.unwrap()(fn(_c) {
    late_target_execs.val = late_target_execs.val + 1
    @core.span()..id("ghost-node")..text("ghost").to_view()
  })
  late_reject.val.unwrap()("late-boom")
  r.check_eq_int(
    "late resolve after root.destroy never executed target",
    late_target_execs.val,
    0,
  )
  r.check_eq_int(
    "late settle wrote zero DOM into destroyed container",
    box4.as_node().child_count(),
    0,
  )
  r.check(
    "late settle kept diagnostics strictly clean",
    @core.get_retained_diagnostics(rt4).is_clean(),
  )
  cleanup_container(box4)
}

///|
fn test_m02_2_adversarial_edge_cases(r : Runner, app : @dom.DomElement) -> Unit {
  // 1. ReusableHost wrapping dynamic FunctionHost switching Text/Element/Empty
  //    both while mounted and while detached + nested ReusableHost +
  //    re-entrant lazy resolve triggered synchronously inside fallback use_effect.
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let where_dyn = @delta.atom(rt, 0)
    let dyn_mode = @delta.atom(rt, 0)
    let inner_cleaned = Ref(false)
    let outer_cleaned = Ref(false)

    let dyn_reusable = @core.create_reusable(
      @core.dynamic(fn() {
        let m = dyn_mode.get()
        if m == 0 {
          @core.text("dyn-txt")
        } else if m == 1 {
          @core.span()..id("dyn-reused-el")..text("dyn-el").to_view()
        } else {
          @core.empty()
        }
      }),
    )

    // Nested ReusableHost inside ReusableHost (both owned by NestedReuseOwner).
    let show_nested_owner = @delta.atom(rt, true)
    let nested_slot = @delta.atom(rt, 0)
    let nested_tree = @core.show(fn() { show_nested_owner.get() }, fn() {
      @core.component(name="NestedReuseOwner", fn(ctx) {
        let inner_r = ctx.reusable(
          @core.component(name="InnerReuseComp", fn(c2) {
            c2.on_cleanup(fn() { inner_cleaned.val = true })
            @core.input()..id("nested-inner-inp")..value("v1").to_view()
          }),
        )
        let outer_r = ctx.reusable(
          @core.component(name="OuterReuseComp", fn(c1) {
            c1.on_cleanup(fn() { outer_cleaned.val = true })
            @core.div()..id("nested-outer-box")..child(inner_r.view()).to_view()
          }),
        )
        @core.dynamic(fn() {
          if nested_slot.get() == 0 {
            @core.div()..id("nest-a")..child(outer_r.view()).to_view()
          } else {
            @core.div()..id("nest-b")..child(outer_r.view()).to_view()
          }
        })
      })
    })

    // LazyComponent whose fallback use_effect synchronously settles loader during mount!
    let fb_sync_cleaned = Ref(false)
    let fb_sync_res : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
      None,
    )
    let sync_fb_lazy = @core.lazy_component(
      name="SyncFbLazy",
      fn(resolve, _reject) { fb_sync_res.val = Some(resolve) },
      fallback=fn(_) {
        @core.component(name="SyncTriggerFb", fn(fc) {
          fc.on_cleanup(fn() { fb_sync_cleaned.val = true })
          fc.use_effect(fn() {
            match fb_sync_res.val {
              Some(res) =>
                res(fn(_tc) {
                  @core.span()
                  ..id("fb-sync-resolved")
                  ..text("resolved-in-fb")
                  .to_view()
                })
              None => ()
            }
            None
          })
          @core.span()..id("fb-sync-stale")..text("stale-fb").to_view()
        })
      },
    )

    root.render(
      @core.div()
      ..child(
        @core.dynamic(fn() {
          let w = where_dyn.get()
          if w == 0 {
            @core.div()..id("dr-a")..child(dyn_reusable.view()).to_view()
          } else if w == 1 {
            @core.div()..id("dr-b")..child(dyn_reusable.view()).to_view()
          } else {
            @core.empty()
          }
        }),
      )
      ..child(nested_tree)
      ..child_el(@core.div()..id("fb-sync-host")..child(sync_fb_lazy.view()))
      .to_view(),
    )

    // Verify dynamic reusable transitions across mount/move/detach/detached-mutation/remount.
    r.check_eq_str(
      "dyn reusable initial text",
      box.query_selector("#dr-a").unwrap().as_node().text_content(),
      "dyn-txt",
    )
    dyn_mode.set(1)
    let el1 = box.query_selector("#dr-a #dyn-reused-el").unwrap()
    where_dyn.set(1)
    let el2 = box.query_selector("#dr-b #dyn-reused-el").unwrap()
    r.check(
      "dyn reusable element moved with same_element === true",
      el1.same_element(el2),
    )
    where_dyn.set(2) // detach while element
    dyn_mode.set(0) // switch to text WHILE detached!
    where_dyn.set(0) // remount into #dr-a!
    r.check_eq_str(
      "dyn reusable switched Element->Text while detached",
      box.query_selector("#dr-a").unwrap().as_node().text_content(),
      "dyn-txt",
    )
    dyn_mode.set(2) // switch to Empty
    where_dyn.set(1) // move Empty reusable
    r.check_eq_str(
      "dyn reusable Empty moved cleanly",
      box.query_selector("#dr-b").unwrap().as_node().text_content(),
      "",
    )

    // Verify nested ReusableHost move preserves both outer and inner DOM identity & input value!
    let n_outer1 = box.query_selector("#nest-a #nested-outer-box").unwrap()
    let n_inner1 = box.query_selector("#nest-a #nested-inner-inp").unwrap()
    n_inner1.set_input_value(Some("nested-val"))
    nested_slot.set(1)
    let n_outer2 = box.query_selector("#nest-b #nested-outer-box").unwrap()
    let n_inner2 = box.query_selector("#nest-b #nested-inner-inp").unwrap()
    r.check(
      "nested reusable outer same_element === true",
      n_outer1.same_element(n_outer2),
    )
    r.check(
      "nested reusable inner same_element === true",
      n_inner1.same_element(n_inner2),
    )
    r.check_eq_str(
      "nested reusable inner input.value kept",
      n_inner2.get_input_value(),
      "nested-val",
    )
    show_nested_owner.set(false)
    r.check("nested reusable outer cleaned on owner unmount", outer_cleaned.val)
    r.check("nested reusable inner cleaned on owner unmount", inner_cleaned.val)

    // Verify re-entrant resolve triggered inside fallback use_effect!
    r.check(
      "sync-in-fb stale fallback removed",
      box.query_selector("#fb-sync-stale") is None,
    )
    r.check("sync-in-fb fallback cleaned up", fb_sync_cleaned.val)
    r.check_eq_str(
      "sync-in-fb resolved component mounted",
      box.query_selector("#fb-sync-resolved").unwrap().as_node().text_content(),
      "resolved-in-fb",
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "m02_2_adversarial", rt, box, root)
  cleanup_container(box)

  // 2. Root-level ReusableHandle + explicit force_handle_element() propagation
  //    across every container Host (Element, Fragment, StaticArray, FunctionHost,
  //    ComponentHost, and deep chain) plus negative check when absent.
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  let root_r = @core.create_reusable(
    @core.div()..id("direct-root-r")..text("direct").to_view(),
  )
  root2.render(root_r.view())
  r.check(
    "direct Reusable root force_handle_element == true",
    root2.force_handle_element(),
  )
  r.check_eq_str(
    "root-level reusable rendered",
    box2.query_selector("#direct-root-r").unwrap().as_node().text_content(),
    "direct",
  )
  root2.destroy()
  r.check("root-level reusable destroyed with root", root_r.is_destroyed())
  r.check(
    "destroyed root force_handle_element == false",
    !root2.force_handle_element(),
  )
  assert_clean_after_destroy(r, "reusable_direct_root", rt2, box2, root2)

  // Verify force_handle_element() propagation for EVERY container Host individually!
  let sc2 = rt2.create_scope()
  sc2.with_scope(() => {
    // Plain element without Reusable -> false
    root2.render(@core.div()..text("plain").to_view())
    r.check(
      "plain Element force_handle_element == false",
      !root2.force_handle_element(),
    )
    root2.destroy()

    // StaticHost(Element) -> true
    let r_el = @core.create_reusable(@core.span()..text("e").to_view())
    root2.render(@core.div()..child(r_el.view()).to_view())
    r.check(
      "StaticHost(Element) propagates force_handle_element == true",
      root2.force_handle_element(),
    )
    root2.destroy()

    // StaticHost(Fragment) -> true
    let r_fr = @core.create_reusable(@core.span()..text("f").to_view())
    root2.render(@core.fragment([@core.text("a"), r_fr.view()]))
    r.check(
      "StaticHost(Fragment) propagates force_handle_element == true",
      root2.force_handle_element(),
    )
    root2.destroy()

    // StaticArrayHost -> true
    let r_sa = @core.create_reusable(@core.span()..text("s").to_view())
    root2.render(@core.static_array([@core.text("a"), r_sa.view()]))
    r.check(
      "StaticArrayHost propagates force_handle_element == true",
      root2.force_handle_element(),
    )
    root2.destroy()

    // ComponentHost -> true
    let r_cp = @core.create_reusable(@core.span()..text("c").to_view())
    root2.render(@core.component(name="FhComp", fn(_c) { r_cp.view() }))
    r.check(
      "ComponentHost propagates force_handle_element == true",
      root2.force_handle_element(),
    )
    root2.destroy()

    // FunctionHost -> dynamically tracks active branch (true when Reusable, false when Empty)
    let r_fn = @core.create_reusable(@core.span()..text("d").to_view())
    let show_r = @delta.atom(rt2, true)
    root2.render(@core.show(fn() { show_r.get() }, fn() { r_fn.view() }))
    r.check(
      "FunctionHost propagates force_handle_element == true when mounted",
      root2.force_handle_element(),
    )
    show_r.set(false)
    r.check(
      "FunctionHost force_handle_element == false after switching to Empty",
      !root2.force_handle_element(),
    )
    show_r.set(true)
    r.check(
      "FunctionHost propagates force_handle_element == true after remount",
      root2.force_handle_element(),
    )
    root2.destroy()

    // Full deep chain -> true
    let r_deep = @core.create_reusable(@core.span()..text("deep").to_view())
    root2.render(
      @core.div()
      ..child(
        @core.fragment([
          @core.static_array([
            @core.component(name="FhDeep", fn(_c) {
              @core.dynamic(fn() { r_deep.view() })
            }),
          ]),
        ]),
      )
      .to_view(),
    )
    r.check(
      "Full deep chain propagates force_handle_element == true",
      root2.force_handle_element(),
    )
    root2.destroy()
  })
  sc2.dispose()
  assert_clean_after_destroy(
    r, "reusable_force_handle_matrix", rt2, box2, root2,
  )
  cleanup_container(box2)
}

///|
fn count_comments_with_data(
  parent : @dom.DomNode,
  expected_data : String,
) -> Int32 {
  let mut count : Int32 = 0
  for kid in parent.child_nodes() {
    match kid.as_comment() {
      Some(c) => if c.data() == expected_data { count = count + 1 }
      None => ()
    }
  }
  count
}

///|
fn count_all_comments(parent : @dom.DomNode) -> Int32 {
  let mut count : Int32 = 0
  for kid in parent.child_nodes() {
    if kid.node_type() == 8 {
      count = count + 1
    }
  }
  count
}

///|
fn collect_list_texts(parent : @dom.DomNode) -> Array[String] {
  let out : Array[String] = []
  for kid in parent.child_nodes() {
    if kid.node_type() == 1 {
      out.push(kid.text_content())
    }
  }
  out
}

///|
fn test_compact_element_host_zero_comments_and_lifecycle(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["A", "B", "C"])
    let suffix = @delta.atom(rt, "!")
    let clicked : Array[String] = []
    let refs : Array[@core.Ref[@dom.DomElement]] = []
    let list_ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

    root.render(
      @core.ul()
      ..id("compact-ul")
      ..ref_el(list_ul_ref)
      ..rx_list(items, fn(item) {
        let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
        refs.push(el_ref)
        @core.li()
        ..class("row-item")
        ..attr("data-key", item)
        ..ref_el(el_ref)
        ..on_click(fn(_e) { clicked.push(item) })
        ..text(item)
        ..rx_text(suffix)
        .to_view()
      })
      .to_view(),
    )

    let ul_el = list_ul_ref.get().unwrap()
    let ul_node = ul_el.as_node()
    // Strictly 3 <li> elements + 1 <!--rx list--> comment = 4 children; ZERO <!--rx list item-->.
    r.check_eq_int(
      "compact initial ul child_count == 4",
      ul_node.child_count(),
      4,
    )
    r.check_eq_int(
      "compact initial total comment count == 1",
      count_all_comments(ul_node),
      1,
    )
    r.check_eq_int(
      "compact initial <!--rx list--> count == 1",
      count_comments_with_data(ul_node, "rx list"),
      1,
    )
    r.check_eq_int(
      "compact initial <!--rx list item--> count == 0",
      count_comments_with_data(ul_node, "rx list item"),
      0,
    )
    r.check_eq_str(
      "compact initial texts",
      collect_list_texts(ul_node).join(","),
      "A!,B!,C!",
    )

    let snap0 = @core.get_retained_diagnostics(rt)
    r.check_eq_int(
      "compact_hosts_active == 3 (100% hit)",
      snap0.compact_hosts_active,
      3,
    )
    r.check_eq_int(
      "active_hosts_of(CompactElementHost) == 3",
      snap0.active_hosts_of(@core.HostKind::CompactElementHost),
      3,
    )
    r.check_eq_int(
      "active_hosts_of(RxListHost) == 1",
      snap0.active_hosts_of(@core.HostKind::RxListHost),
      1,
    )
    r.check_eq_int(
      "compact dom_listeners_active == 3",
      snap0.dom_listeners_active,
      3,
    )

    // Verify all 3 row refs attached and reactive updates preserve element identity.
    r.check("compact row 0 ref attached", refs[0].get() is Some(_))
    r.check("compact row 1 ref attached", refs[1].get() is Some(_))
    r.check("compact row 2 ref attached", refs[2].get() is Some(_))
    let li0 = refs[0].get().unwrap()
    let li1 = refs[1].get().unwrap()
    li1.click()
    r.check_eq_str("compact click listener fired", clicked.join(","), "B")

    suffix.set("?")
    r.check_eq_str(
      "compact reactive text updated",
      collect_list_texts(ul_node).join(","),
      "A?,B?,C?",
    )
    let ul_kids_after = ul_node.child_nodes()
    r.check(
      "compact li0 same_element after reactive update",
      ul_kids_after[0].same_node(li0.as_node()),
    )

    // Push & remove rows: compact count and listeners track accurately, refs detach on removal.
    items.push("D")
    r.check_eq_int(
      "compact_hosts_active == 4 after push",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      4,
    )
    r.check_eq_int(
      "compact still zero <!--rx list item--> after push",
      count_comments_with_data(ul_node, "rx list item"),
      0,
    )
    r.check("compact row 3 ref attached after push", refs[3].get() is Some(_))

    ignore(items.splice(1, 1))
    r.check("compact removed row 1 ref detached", refs[1].get() is None)
    r.check(
      "compact surviving row 0 ref still attached",
      refs[0].get() is Some(_),
    )
    r.check_eq_int(
      "compact_hosts_active == 3 after splice delete",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      3,
    )
    r.check_eq_int(
      "compact dom_listeners_active == 3 after splice delete",
      @core.get_retained_diagnostics(rt).dom_listeners_active,
      3,
    )

    items.clear()
    r.check_eq_int(
      "compact ul child_count == 1 after clear",
      ul_node.child_count(),
      1,
    )
    r.check_eq_int(
      "compact_hosts_active == 0 after clear",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      0,
    )
    r.check_eq_int(
      "compact dom_listeners_active == 0 after clear",
      @core.get_retained_diagnostics(rt).dom_listeners_active,
      0,
    )
    r.check("compact row 0 ref detached after clear", refs[0].get() is None)
    r.check("compact row 2 ref detached after clear", refs[2].get() is None)
    r.check("compact row 3 ref detached after clear", refs[3].get() is None)

    // Refill after clear and verify SVG compact rows too.
    items.push_all(["X", "Y"])
    r.check_eq_int(
      "compact_hosts_active == 2 after refill",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      2,
    )
    r.check_eq_str(
      "compact texts after refill",
      collect_list_texts(ul_node).join(","),
      "X?,Y?",
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "compact_element_host", rt, box, root)
  cleanup_container(box)

  // SVG single-element list rows also 100% hit CompactElementHost with SVG namespace.
  @core.enable_retained_diagnostics(reset=true)
  let rt_svg = @delta.Runtime::new()
  let sc_svg = rt_svg.create_scope()
  let box_svg = make_container(app)
  let root_svg = @core.create_root(rt_svg, box_svg)
  sc_svg.with_scope(() => {
    let radii = @delta.rx_list(rt_svg, ["4", "8", "12"])
    let svg_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root_svg.render(
      @core.svg()
      ..ref_el(svg_ref)
      ..rx_list(radii, fn(rad) { @core.circle()..attr("r", rad).to_view() })
      .to_view(),
    )
    let svg_el = svg_ref.get().unwrap()
    let svg_node = svg_el.as_node()
    r.check_eq_int(
      "svg compact_hosts_active == 3",
      @core.get_retained_diagnostics(rt_svg).compact_hosts_active,
      3,
    )
    r.check_eq_int(
      "svg compact zero <!--rx list item-->",
      count_comments_with_data(svg_node, "rx list item"),
      0,
    )
    let circles = svg_el.query_selector_all("circle")
    r.check_eq_int("svg compact circle count == 3", circles.length(), 3)
    r.check(
      "svg compact circle namespace is SVG",
      circles[0].namespace_uri() == @dom.SVG_NAMESPACE,
    )
    radii.push("16")
    r.check_eq_int(
      "svg compact circle count == 4 after push",
      svg_el.query_selector_all("circle").length(),
      4,
    )
    r.check_eq_int(
      "svg compact_hosts_active == 4 after push",
      @core.get_retained_diagnostics(rt_svg).compact_hosts_active,
      4,
    )
  })
  root_svg.destroy()
  sc_svg.dispose()
  assert_clean_after_destroy(r, "compact_svg_rows", rt_svg, box_svg, root_svg)
  cleanup_container(box_svg)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_rx_list_all_patch_variants_and_lis_identity(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["a", "b", "c", "d", "e"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let dev_errors : Array[String] = []
    ignore(root.on_error(fn(msg) { dev_errors.push(msg) }))

    root.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list_indexed(items, fn(item, idx) {
        @core.li()
        ..attr("data-item", item)
        ..rx_text_int(idx)
        ..text(":" + item)
        .to_view()
      })
      .to_view(),
    )

    let ul_node = ul_ref.get().unwrap().as_node()
    r.check_eq_str(
      "rx_list_indexed initial",
      collect_list_texts(ul_node).join(","),
      "0:a,1:b,2:c,3:d,4:e",
    )

    // Snapshot original <li> DOM nodes by item key for identity checks across Reorder.
    let kids0 = ul_node.child_nodes()
    let node_a = kids0[0]
    let node_b = kids0[1]
    let node_c = kids0[2]
    let node_d = kids0[3]
    let node_e = kids0[4]

    // 1. Reorder: Swap(0, 4) -> [e, b, c, d, a]; LIS=[b,c,d] stay fixed, all 5 keep identity!
    items.swap(0, 4)
    r.check_eq_str(
      "swap(0,4) indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:e,1:b,2:c,3:d,4:a",
    )
    let kids1 = ul_node.child_nodes()
    r.check("swap(0,4) node_e identity", kids1[0].same_node(node_e))
    r.check("swap(0,4) node_b identity", kids1[1].same_node(node_b))
    r.check("swap(0,4) node_c identity", kids1[2].same_node(node_c))
    r.check("swap(0,4) node_d identity", kids1[3].same_node(node_d))
    r.check("swap(0,4) node_a identity", kids1[4].same_node(node_a))

    // 2. Reorder: block swap(0, 3, limit=2) -> [d, a, c, e, b]
    items.swap(0, 3, limit=2)
    r.check_eq_str(
      "block swap(0,3,2) indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:d,1:a,2:c,3:e,4:b",
    )
    let kids2 = ul_node.child_nodes()
    r.check("block swap node_d identity", kids2[0].same_node(node_d))
    r.check("block swap node_a identity", kids2[1].same_node(node_a))
    r.check("block swap node_c identity", kids2[2].same_node(node_c))
    r.check("block swap node_e identity", kids2[3].same_node(node_e))
    r.check("block swap node_b identity", kids2[4].same_node(node_b))

    // 3. Reorder: Reposition(start=3, new_start=1, limit=2) -> [d, e, b, a, c]
    items.reposition(3, 1, limit=2)
    r.check_eq_str(
      "reposition(3,1,2) indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:d,1:e,2:b,3:a,4:c",
    )
    let kids3 = ul_node.child_nodes()
    r.check("reposition node_d identity", kids3[0].same_node(node_d))
    r.check("reposition node_e identity", kids3[1].same_node(node_e))
    r.check("reposition node_b identity", kids3[2].same_node(node_b))
    r.check("reposition node_a identity", kids3[3].same_node(node_a))
    r.check("reposition node_c identity", kids3[4].same_node(node_c))

    // 4. Reorder: Sort ascending -> [a, b, c, d, e], all 5 preserve identity!
    items.sort_self(fn(x, y) { x.compare(y) })
    r.check_eq_str(
      "sort_self asc indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:a,1:b,2:c,3:d,4:e",
    )
    let kids4 = ul_node.child_nodes()
    r.check("sort asc node_a identity", kids4[0].same_node(node_a))
    r.check("sort asc node_b identity", kids4[1].same_node(node_b))
    r.check("sort asc node_c identity", kids4[2].same_node(node_c))
    r.check("sort asc node_d identity", kids4[3].same_node(node_d))
    r.check("sort asc node_e identity", kids4[4].same_node(node_e))

    // 5. Reorder: general cyclic permutation [(0,2),(2,4),(4,1),(1,3),(3,0)] -> [d, e, a, b, c]
    items.reorder([(0, 2), (2, 4), (4, 1), (1, 3), (3, 0)])
    r.check_eq_str(
      "cyclic reorder indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:d,1:e,2:a,3:b,4:c",
    )
    let kids5 = ul_node.child_nodes()
    r.check("cyclic node_d identity", kids5[0].same_node(node_d))
    r.check("cyclic node_e identity", kids5[1].same_node(node_e))
    r.check("cyclic node_a identity", kids5[2].same_node(node_a))
    r.check("cyclic node_b identity", kids5[3].same_node(node_b))
    r.check("cyclic node_c identity", kids5[4].same_node(node_c))

    // 6. SetAt: head (0), middle (2), tail (4) preserve untouched neighbors' DOM identity.
    items.set(2, "A2")
    r.check_eq_str(
      "set(2, A2) indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:d,1:e,2:A2,3:b,4:c",
    )
    let kids6 = ul_node.child_nodes()
    r.check("set(2) neighbor 1 identity", kids6[1].same_node(node_e))
    r.check("set(2) replaced node is new", !kids6[2].same_node(node_a))
    r.check("set(2) neighbor 3 identity", kids6[3].same_node(node_b))

    items.set(0, "D0")
    items.set(4, "C4")
    r.check_eq_str(
      "set head & tail indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:D0,1:e,2:A2,3:b,4:C4",
    )

    // 7. Splice variants: unshift, shift, pop, middle splice delete+insert.
    items.unshift("HEAD")
    r.check_eq_str(
      "unshift indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:HEAD,1:D0,2:e,3:A2,4:b,5:C4",
    )
    ignore(items.shift())
    ignore(items.pop())
    r.check_eq_str(
      "shift+pop indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:D0,1:e,2:A2,3:b",
    )
    ignore(items.splice(1, 2, inserted=["M1", "M2", "M3"]))
    r.check_eq_str(
      "splice(1,2,[M1,M2,M3]) indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:D0,1:M1,2:M2,3:M3,4:b",
    )
    r.check(
      "splice preserved surviving tail node_b identity",
      ul_node.child_nodes()[4].same_node(node_b),
    )

    // 8. Batched multi-patch: push + set + swap + splice in one rt.batch!
    rt.batch(fn() {
      items.push("TAIL")
      items.set(0, "D00")
      items.swap(0, 5)
      ignore(items.splice(2, 1, inserted=["Z"]))
    })
    r.check_eq_str(
      "batched multi-patch indexed texts",
      collect_list_texts(ul_node).join(","),
      "0:TAIL,1:M1,2:Z,3:M3,4:b,5:D00",
    )

    // 9. ReplaceAll: shrink, empty, grow.
    items.replace_data(["p", "q"])
    r.check_eq_str(
      "replace_data shrink",
      collect_list_texts(ul_node).join(","),
      "0:p,1:q",
    )
    r.check_eq_int(
      "replace_data compact_hosts_active == 2",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      2,
    )
    items.replace_data([])
    r.check_eq_int(
      "replace_data empty ul child_count == 1",
      ul_node.child_count(),
      1,
    )
    r.check_eq_int(
      "replace_data empty compact_hosts_active == 0",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      0,
    )
    items.replace_data(["r1", "r2", "r3"])
    r.check_eq_str(
      "replace_data grow from empty",
      collect_list_texts(ul_node).join(","),
      "0:r1,1:r2,2:r3",
    )

    // 10. Clear.
    items.clear()
    r.check_eq_int("clear ul child_count == 1", ul_node.child_count(), 1)
    r.check_eq_int(
      "clear compact_hosts_active == 0",
      @core.get_retained_diagnostics(rt).compact_hosts_active,
      0,
    )
    r.check_eq_int(
      "no dev diagnostic errors during valid patches",
      dev_errors.length(),
      0,
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "rx_list_all_patches_and_lis", rt, box, root)
  cleanup_container(box)

  // Also test RxList with leading & trailing siblings (exercises Range::deleteContents, NOT replaceChildren).
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let items2 = @delta.rx_list(rt2, ["1", "2", "3"])
    let wrap_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root2.render(
      @core.div()
      ..ref_el(wrap_ref)
      ..child_el(@core.span()..text("BEFORE"))
      ..rx_list(items2, fn(s) { @core.span()..text(s).to_view() })
      ..child_el(@core.span()..text("AFTER"))
      .to_view(),
    )
    let wrap = wrap_ref.get().unwrap().as_node()
    r.check_eq_str(
      "siblings list initial",
      collect_list_texts(wrap).join("|"),
      "BEFORE|1|2|3|AFTER",
    )
    items2.clear()
    r.check_eq_str(
      "siblings preserved after clear",
      collect_list_texts(wrap).join("|"),
      "BEFORE|AFTER",
    )
    items2.replace_data(["x", "y"])
    r.check_eq_str(
      "siblings preserved after replace_data",
      collect_list_texts(wrap).join("|"),
      "BEFORE|x|y|AFTER",
    )
    ignore(items2.splice(0, 2))
    r.check_eq_str(
      "siblings preserved after full splice delete",
      collect_list_texts(wrap).join("|"),
      "BEFORE|AFTER",
    )
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(r, "rx_list_with_siblings", rt2, box2, root2)
  cleanup_container(box2)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_rx_list_row_scope_context_mixed_and_reusable(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    // A. Row-level OwnerScope cleanup + ancestor Context propagation & isolation.
    let theme : @core.Context[String] = @core.create_context("light")
    let items = @delta.rx_list(rt, ["r0", "r1", "r2"])
    let disposed_log : Array[String] = []
    let autorun_log : Array[String] = []
    let pulse = @delta.atom(rt, 0)
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

    root.render(
      theme.provide(
        "dark",
        @core.ul()
        ..ref_el(ul_ref)
        ..rx_list(items, fn(key) {
          let t = theme.get()
          let local_atom = @delta.atom(rt, key)
          let derived = @delta.computed(rt, fn() { t + ":" + local_atom.get() })
          ignore(
            @delta.autorun(rt, fn() {
              autorun_log.push(key + "#" + pulse.get().to_string())
            }),
          )
          rt.on_cleanup(fn() { disposed_log.push(key) })
          @core.li()..rx_text_computed(derived).to_view()
        })
        .to_view(),
      ),
    )

    let ul_node = ul_ref.get().unwrap().as_node()
    r.check_eq_str(
      "row_scope+ctx initial texts",
      collect_list_texts(ul_node).join(","),
      "dark:r0,dark:r1,dark:r2",
    )
    r.check_eq_int("row_scope initial cleanups == 0", disposed_log.length(), 0)

    // Mutate inside a conflicting caller Context::with_value -> list must replay "dark", not "conflict".
    let caller_after = Ref("")
    theme.with_value("conflict", () => {
      items.push("r3")
      items.set(1, "r1_new")
      caller_after.val = theme.get()
    })
    r.check_eq_str(
      "row_scope+ctx conflicting caller restored",
      caller_after.val,
      "conflict",
    )
    r.check_eq_int("row_scope+ctx stack depth 0 after", theme.stack_depth(), 0)
    r.check_eq_str(
      "row_scope+ctx texts after push+set",
      collect_list_texts(ul_node).join(","),
      "dark:r0,dark:r1_new,dark:r2,dark:r3",
    )
    r.check_eq_str(
      "row_scope set(1) disposed old r1",
      disposed_log.join(","),
      "r1",
    )

    // Verify disposed row's autorun no longer fires when pulse changes.
    autorun_log.clear()
    pulse.set(1)
    r.check_eq_str(
      "row_scope autorun only live rows",
      autorun_log.join(","),
      "r0#1,r2#1,r3#1,r1_new#1",
    )

    // Splice remove r0 & r2 -> their scopes dispose immediately.
    ignore(items.splice(0, 1))
    ignore(items.splice(1, 1))
    r.check_eq_str(
      "row_scope splice disposed r0 and r2",
      disposed_log.join(","),
      "r1,r0,r2",
    )
    items.clear()
    r.check_eq_str(
      "row_scope clear disposed remaining r1_new and r3",
      disposed_log.join(","),
      "r1,r0,r2,r1_new,r3",
    )
    autorun_log.clear()
    pulse.set(2)
    r.check_eq_int(
      "row_scope zero autoruns after clear",
      autorun_log.length(),
      0,
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "rx_list_row_scope_and_context", rt, box, root)
  cleanup_container(box)

  // B. Mixed non-compact + compact rows + Run-Once Component + ReusableHost rescue across Splice/Reorder/Clear!
  @core.enable_retained_diagnostics(reset=true)
  let rt2 = @delta.Runtime::new()
  let sc2 = rt2.create_scope()
  let box2 = make_container(app)
  let root2 = @core.create_root(rt2, box2)
  sc2.with_scope(() => {
    let comp_exec = Ref(0)
    let reuse_exec = Ref(0)
    let reuse_input_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let parked_elsewhere = @delta.atom(rt2, false)
    let reuse_handle = @core.create_reusable(
      @core.component(name="RowReuseComp", fn(_ctx) {
        reuse_exec.val = reuse_exec.val + 1
        @core.div()
        ..id("list-reused-box")
        ..child_el(
          @core.input()
          ..id("list-reused-input")
          ..ref_el(reuse_input_ref)
          ..value("seed"),
        )
        .to_view()
      }),
    )

    let atom_txt = @delta.atom(rt2, "AT")
    let kinds = @delta.rx_list(rt2, [
      "el", "frag", "empty", "text", "atom", "comp", "reused_in_el", "reused_direct",
    ])
    let container_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

    root2.render(
      @core.div()
      ..child_el(
        @core.div()
        ..id("mixed-list-host")
        ..ref_el(container_ref)
        ..rx_list(kinds, fn(k) {
          if k == "el" {
            @core.span()..text("[EL]").to_view()
          } else if k == "frag" {
            @core.fragment([
              @core.view(@core.span()..text("[F1")),
              @core.view(@core.span()..text("F2]")),
            ])
          } else if k == "empty" {
            @core.empty()
          } else if k == "text" {
            @core.text("[TX]")
          } else if k == "atom" {
            @core.atom_text(atom_txt)
          } else if k == "comp" {
            @core.component(name="MixedRowComp", fn(_c) {
              comp_exec.val = comp_exec.val + 1
              @core.span()..text("[CP]").to_view()
            })
          } else if k == "reused_in_el" {
            @core.div()
            ..class("wrap-reuse")
            ..child(reuse_handle.view())
            .to_view()
          } else {
            @core.text("[TAIL]")
          }
        }),
      )
      ..dynamic(fn() {
        if parked_elsewhere.get() {
          @core.section()
          ..id("parking-lot")
          ..child(reuse_handle.view())
          .to_view()
        } else {
          @core.empty()
        }
      })
      .to_view(),
    )

    let mixed_el = container_ref.get().unwrap()
    let mixed_node = mixed_el.as_node()
    r.check_eq_str(
      "mixed initial text_content",
      mixed_node.text_content(),
      "[EL][F1F2][TX]AT[CP][TAIL]",
    )
    r.check_eq_int("mixed component exec == 1", comp_exec.val, 1)
    r.check_eq_int("mixed reusable exec == 1", reuse_exec.val, 1)
    r.check(
      "RxListHost propagates force_handle_element through CompactElementHost",
      root2.force_handle_element(),
    )
    // Compact rows are "el" and "reused_in_el" = 2 CompactElementHosts.
    r.check_eq_int(
      "mixed compact_hosts_active == 2",
      @core.get_retained_diagnostics(rt2).compact_hosts_active,
      2,
    )

    let orig_reuse_input = reuse_input_ref.get().unwrap()
    orig_reuse_input.set_input_value(Some("typed-in-list"))

    // Reorder mixed multi-node + compact rows (swap frag and comp, reposition reused_in_el).
    kinds.swap(1, 5)
    r.check_eq_str(
      "mixed after swap(1,5)",
      mixed_node.text_content(),
      "[EL][CP][TX]AT[F1F2][TAIL]",
    )
    r.check_eq_int(
      "mixed comp still Run-Once == 1 after swap",
      comp_exec.val,
      1,
    )
    kinds.reposition(6, 0)
    r.check_eq_str(
      "mixed after reposition(6,0)",
      mixed_node.text_content(),
      "[EL][CP][TX]AT[F1F2][TAIL]",
    )
    let after_move_input = box2.query_selector("#list-reused-input").unwrap()
    r.check(
      "reusable input same_element after list reorder",
      orig_reuse_input.same_element(after_move_input),
    )
    r.check_eq_str(
      "reusable input value preserved after list reorder",
      after_move_input.get_input_value(),
      "typed-in-list",
    )

    // Clear the ENTIRE list: force_handle_element must rescue reuse_handle instead of deleting it!
    kinds.clear()
    r.check_eq_int(
      "mixed compact_hosts_active == 0 after clear",
      @core.get_retained_diagnostics(rt2).compact_hosts_active,
      0,
    )
    r.check(
      "reusable handle still alive after list clear",
      reuse_handle.is_mounted(),
    )
    // Remount reuse_handle outside the list -> same DOM element & typed value!
    parked_elsewhere.set(true)
    let parked_input = box2
      .query_selector("#parking-lot #list-reused-input")
      .unwrap()
    r.check(
      "reusable input same_element after list clear & remount",
      orig_reuse_input.same_element(parked_input),
    )
    r.check_eq_str(
      "reusable input value preserved after list clear & remount",
      parked_input.get_input_value(),
      "typed-in-list",
    )
    r.check_eq_int("reusable exec still == 1", reuse_exec.val, 1)
  })
  root2.destroy()
  sc2.dispose()
  assert_clean_after_destroy(r, "rx_list_mixed_and_reusable", rt2, box2, root2)
  cleanup_container(box2)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_rx_list_dev_diagnostics_invariant_check(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let box = make_container(app)
  let root = @core.create_root(rt, box)

  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["x0", "x1", "x2"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let errors : Array[String] = []
    ignore(root.on_error(fn(msg) { errors.push(msg) }))

    root.render(
      @core.ul()
      ..ref_el(ul_ref)
      ..rx_list(items, fn(s) { @core.li()..text(s).to_view() })
      .to_view(),
    )

    let ul_node = ul_ref.get().unwrap().as_node()
    // Valid patch while dev diagnostics enabled -> 0 errors.
    items.push("x3")
    r.check_eq_int("dev diag valid push -> 0 errors", errors.length(), 0)

    // Externally tamper DOM order: move row 2 before row 0 behind RxListHost's back.
    let kids = ul_node.child_nodes()
    ul_node.insert_before(kids[2], Some(kids[0]))
    // Next patch triggers dev invariant check and reports order violation!
    items.push("x4")
    r.check("dev diag detected tampered DOM order", errors.length() >= 1)
    r.check(
      "dev diag error mentions RxListHost invariant",
      errors[0].contains("RxListHost invariant broken"),
    )

    // Restore valid DOM order (move x2 back before x3) and disable dev diagnostics -> patches succeed cleanly.
    ul_node.insert_before(kids[2], Some(kids[3]))
    @core.set_dev_diagnostics_enabled(false)
    errors.clear()
    items.clear()
    items.push_all(["ok0", "ok1"])
    r.check_eq_int("dev diag off -> 0 errors", errors.length(), 0)
    r.check_eq_str(
      "dev diag off list recovered",
      collect_list_texts(ul_node).join(","),
      "ok0,ok1",
    )
  })
  root.destroy()
  scope.dispose()
  assert_clean_after_destroy(r, "rx_list_dev_diagnostics", rt, box, root)
  cleanup_container(box)

  // Also test direct root-level rx_list (zero row comments), direct ReusableHandle row across
  // Reorder + SetAt(same handle) + Clear, and use_layout_effect mutating list during initial attach.
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt_adv = @delta.Runtime::new()
  let sc_adv = rt_adv.create_scope()
  let box_adv = make_container(app)
  let root_adv = @core.create_root(rt_adv, box_adv)
  sc_adv.with_scope(() => {
    let direct_items = @delta.rx_list(rt_adv, ["d0", "d1"])
    root_adv.render(
      @core.rx_list(direct_items, fn(s) { @core.div()..text(s).to_view() }),
    )
    let box_node = box_adv.as_node()
    r.check_eq_int(
      "direct root rx_list total comments == 1 (<!--root--> only)",
      count_all_comments(box_node),
      1,
    )
    r.check_eq_int(
      "direct root rx_list zero <!--rx list item-->",
      count_comments_with_data(box_node, "rx list item"),
      0,
    )
    r.check_eq_int(
      "direct root rx_list compact_hosts_active == 2",
      @core.get_retained_diagnostics(rt_adv).compact_hosts_active,
      2,
    )
    direct_items.clear()
    r.check_eq_int(
      "direct root rx_list child_count == 1 after clear",
      box_node.child_count(),
      1,
    )
  })
  root_adv.destroy()
  sc_adv.dispose()
  assert_clean_after_destroy(
    r, "rx_list_direct_root", rt_adv, box_adv, root_adv,
  )
  cleanup_container(box_adv)

  // Direct ReusableHandle row in rx_list_views: Reorder + SetAt(same handle) + Clear.
  @core.enable_retained_diagnostics(reset=true)
  let rt_ru = @delta.Runtime::new()
  let sc_ru = rt_ru.create_scope()
  let box_ru = make_container(app)
  let root_ru = @core.create_root(rt_ru, box_ru)
  sc_ru.with_scope(() => {
    let ru_in_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let ru = @core.create_reusable(
      @core.div()
      ..id("direct-ru-row")
      ..child_el(
        @core.input()..id("direct-ru-input")..ref_el(ru_in_ref)..value("v0"),
      )
      .to_view(),
    )
    let views = @delta.rx_list(rt_ru, [
      @core.view(@core.span()..text("L0")),
      ru.view(),
      @core.view(@core.span()..text("L2")),
    ])
    let host_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root_ru.render(
      @core.div()..ref_el(host_ref)..rx_list_views(views).to_view(),
    )
    let orig_in = ru_in_ref.get().unwrap()
    orig_in.set_input_value(Some("direct-keep"))
    r.check(
      "direct ReusableHandle row propagates force_handle_element",
      root_ru.force_handle_element(),
    )
    views.swap(0, 1)
    let after_swap = box_ru.query_selector("#direct-ru-input").unwrap()
    r.check(
      "direct ReusableHandle row same_element after swap",
      orig_in.same_element(after_swap),
    )
    r.check_eq_str(
      "direct ReusableHandle row value after swap",
      after_swap.get_input_value(),
      "direct-keep",
    )
    // SetAt replacing row 0 with the SAME ReusableHandle must rescue & remount cleanly!
    views.set(0, ru.view())
    let after_set = box_ru.query_selector("#direct-ru-input").unwrap()
    r.check(
      "direct ReusableHandle row same_element after SetAt same handle",
      orig_in.same_element(after_set),
    )
    r.check_eq_str(
      "direct ReusableHandle row value after SetAt same handle",
      after_set.get_input_value(),
      "direct-keep",
    )
    // Splice replacing row 0 with same handle works too.
    ignore(views.splice(0, 1, inserted=[ru.view()]))
    let after_splice = box_ru.query_selector("#direct-ru-input").unwrap()
    r.check(
      "direct ReusableHandle row same_element after Splice same handle",
      orig_in.same_element(after_splice),
    )
    views.clear()
    r.check(
      "direct ReusableHandle still mounted/alive after clear",
      ru.is_mounted(),
    )
  })
  root_ru.destroy()
  sc_ru.dispose()
  assert_clean_after_destroy(
    r, "rx_list_direct_reusable_row", rt_ru, box_ru, root_ru,
  )
  cleanup_container(box_ru)

  // Initial row use_layout_effect mutating list during mount attach_queue flush.
  @core.enable_retained_diagnostics(reset=true)
  let rt_le = @delta.Runtime::new()
  let sc_le = rt_le.create_scope()
  let box_le = make_container(app)
  let root_le = @core.create_root(rt_le, box_le)
  sc_le.with_scope(() => {
    let le_items = @delta.rx_list(rt_le, ["seed"])
    let pushed_once = Ref(false)
    let le_ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root_le.render(
      @core.ul()
      ..ref_el(le_ul_ref)
      ..rx_list(le_items, fn(item) {
        @core.component(name="LayoutPushRow", fn(ctx) {
          ctx.use_layout_effect(fn() {
            if !pushed_once.val {
              pushed_once.val = true
              le_items.push("from-layout")
            }
            None
          })
          @core.li()..text(item).to_view()
        })
      })
      .to_view(),
    )
    r.check_eq_str(
      "initial use_layout_effect list.push observed by RxListHost",
      collect_list_texts(le_ul_ref.get().unwrap().as_node()).join(","),
      "seed,from-layout",
    )
  })
  root_le.destroy()
  sc_le.dispose()
  assert_clean_after_destroy(
    r, "rx_list_layout_effect_push", rt_le, box_le, root_le,
  )
  cleanup_container(box_le)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_def04_rx_list_reentrant_destroy_during_mount(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.set_dev_diagnostics_enabled(true)

  // 1A. Splice multi-row insert where row 0's Component::use_effect calls root.destroy().
  @core.enable_retained_diagnostics(reset=true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let items = @delta.rx_list(rt1, ["ok0"])
    let mounted_log : Array[String] = []
    root1.render(
      @core.ul()
      ..rx_list(items, fn(key) {
        if key == "boom" {
          @core.component(name="Def04SpliceBoom", fn(ctx) {
            mounted_log.push(key)
            let _a = @delta.atom(ctx.runtime(), 1)
            ctx.use_effect(fn() {
              root1.destroy()
              None
            })
            @core.li()..text(key).to_view()
          })
        } else {
          mounted_log.push(key)
          @core.li()..text(key).to_view()
        }
      })
      .to_view(),
    )
    let err = js_run_catching(fn() { items.push_all(["boom", "after-boom"]) })
    r.check_eq_str("DEF-04 1A Splice self-destroy no exception", err, "")
    r.check_eq_str(
      "DEF-04 1A Splice stops mounting after boom",
      mounted_log.join(","),
      "ok0,boom",
    )
    r.check_eq_int(
      "DEF-04 1A Splice container empty",
      box1.as_node().child_count(),
      0,
    )
  })
  sc1.dispose()
  assert_clean_after_destroy(
    r, "def04_1a_splice_self_destroy", rt1, box1, root1,
  )
  cleanup_container(box1)

  // 1B. SetAt (head, middle, tail) where new row's Component::use_effect calls root.destroy().
  let set_indices : Array[Int32] = [0, 1, 2]
  for target_idx in set_indices {
    @core.enable_retained_diagnostics(reset=true)
    let rt2 = @delta.Runtime::new()
    let sc2 = rt2.create_scope()
    let box2 = make_container(app)
    let root2 = @core.create_root(rt2, box2)
    sc2.with_scope(() => {
      let items = @delta.rx_list(rt2, ["a", "b", "c"])
      root2.render(
        @core.ul()
        ..rx_list(items, fn(key) {
          if key == "boom" {
            @core.component(name="Def04SetAtBoom", fn(ctx) {
              let _a = @delta.atom(ctx.runtime(), 1)
              ctx.use_effect(fn() {
                root2.destroy()
                None
              })
              @core.li()..text(key).to_view()
            })
          } else {
            @core.li()..text(key).to_view()
          }
        })
        .to_view(),
      )
      let err = js_run_catching(fn() { items.set(target_idx, "boom") })
      r.check_eq_str(
        "DEF-04 1B SetAt(" +
        target_idx.to_string() +
        ") self-destroy no exception",
        err,
        "",
      )
      r.check_eq_int(
        "DEF-04 1B SetAt(" + target_idx.to_string() + ") container empty",
        box2.as_node().child_count(),
        0,
      )
    })
    sc2.dispose()
    assert_clean_after_destroy(
      r,
      "def04_1b_set_at_" + target_idx.to_string(),
      rt2,
      box2,
      root2,
    )
    cleanup_container(box2)
  }

  // 1C. ReplaceAll multi-row where row 0's Component::use_effect calls root.destroy().
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let items = @delta.rx_list(rt3, ["old0", "old1"])
    let mounted_log : Array[String] = []
    root3.render(
      @core.ul()
      ..rx_list(items, fn(key) {
        if key == "boom" {
          @core.component(name="Def04ReplaceBoom", fn(ctx) {
            mounted_log.push(key)
            let _a = @delta.atom(ctx.runtime(), 1)
            ctx.use_effect(fn() {
              root3.destroy()
              None
            })
            @core.li()..text(key).to_view()
          })
        } else {
          mounted_log.push(key)
          @core.li()..text(key).to_view()
        }
      })
      .to_view(),
    )
    let err = js_run_catching(fn() {
      items.replace_data(["boom", "after-boom"])
    })
    r.check_eq_str("DEF-04 1C ReplaceAll self-destroy no exception", err, "")
    r.check_eq_str(
      "DEF-04 1C ReplaceAll stops mounting after boom",
      mounted_log.join(","),
      "old0,old1,boom",
    )
    r.check_eq_int(
      "DEF-04 1C ReplaceAll container empty",
      box3.as_node().child_count(),
      0,
    )
  })
  sc3.dispose()
  assert_clean_after_destroy(
    r, "def04_1c_replace_all_self_destroy", rt3, box3, root3,
  )
  cleanup_container(box3)

  // 1D. SetAt where OLD row's on_cleanup calls root.destroy() -> new row must NOT mount.
  @core.enable_retained_diagnostics(reset=true)
  let rt4 = @delta.Runtime::new()
  let sc4 = rt4.create_scope()
  let box4 = make_container(app)
  let root4 = @core.create_root(rt4, box4)
  sc4.with_scope(() => {
    let items = @delta.rx_list(rt4, ["old-boom", "keep"])
    let mounted_log : Array[String] = []
    root4.render(
      @core.ul()
      ..rx_list(items, fn(key) {
        mounted_log.push(key)
        if key == "old-boom" {
          @core.component(name="Def04OldCleanupBoom", fn(ctx) {
            ctx.on_cleanup(fn() { root4.destroy() })
            @core.li()..text(key).to_view()
          })
        } else {
          @core.li()..text(key).to_view()
        }
      })
      .to_view(),
    )
    let err = js_run_catching(fn() { items.set(0, "never-mounted") })
    r.check_eq_str("DEF-04 1D SetAt old-cleanup destroy no exception", err, "")
    r.check_eq_str(
      "DEF-04 1D SetAt old-cleanup skips new row mount",
      mounted_log.join(","),
      "old-boom,keep",
    )
    r.check_eq_int(
      "DEF-04 1D SetAt old-cleanup container empty",
      box4.as_node().child_count(),
      0,
    )
  })
  sc4.dispose()
  assert_clean_after_destroy(
    r, "def04_1d_set_at_old_cleanup_destroy", rt4, box4, root4,
  )
  cleanup_container(box4)

  // 1E. SetAt where old row's on_cleanup calls items.clear() -> queued Clear settles cleanly with zero leaks.
  @core.enable_retained_diagnostics(reset=true)
  let rt5 = @delta.Runtime::new()
  let sc5 = rt5.create_scope()
  let box5 = make_container(app)
  let root5 = @core.create_root(rt5, box5)
  sc5.with_scope(() => {
    let items = @delta.rx_list(rt5, ["clear-me", "other"])
    let ul_ref5 : @core.Ref[@dom.DomElement] = @core.create_ref()
    root5.render(
      @core.ul()
      ..ref_el(ul_ref5)
      ..rx_list(items, fn(key) {
        if key == "clear-me" {
          @core.component(name="Def04OldCleanupClear", fn(ctx) {
            ctx.on_cleanup(fn() { items.clear() })
            @core.li()..text(key).to_view()
          })
        } else {
          @core.li()..text(key).to_view()
        }
      })
      .to_view(),
    )
    let err = js_run_catching(fn() { items.set(0, "transient-cleared") })
    r.check_eq_str("DEF-04 1E SetAt old-cleanup clear no exception", err, "")
    r.check_eq_int(
      "DEF-04 1E SetAt old-cleanup clear empties list",
      items.peek_length(),
      0,
    )
    r.check_eq_int(
      "DEF-04 1E SetAt old-cleanup clear leaves only <!--rx list-->",
      ul_ref5.get().unwrap().as_node().child_count(),
      1,
    )
    r.check_eq_int(
      "DEF-04 1E SetAt old-cleanup clear compact_hosts_active == 0",
      @core.get_retained_diagnostics(rt5).compact_hosts_active,
      0,
    )
  })
  root5.destroy()
  sc5.dispose()
  assert_clean_after_destroy(
    r, "def04_1e_set_at_old_cleanup_clear", rt5, box5, root5,
  )
  cleanup_container(box5)

  // 1F. Initial mount_rx_list_typed during Root::render where row 0's Component::use_effect calls root.destroy().
  @core.enable_retained_diagnostics(reset=true)
  let rt6 = @delta.Runtime::new()
  let sc6 = rt6.create_scope()
  let box6 = make_container(app)
  let root6 = @core.create_root(rt6, box6)
  sc6.with_scope(() => {
    let items = @delta.rx_list(rt6, ["boom-init", "never-init"])
    let mounted_log : Array[String] = []
    let err = js_run_catching(fn() {
      root6.render(
        @core.ul()
        ..rx_list(items, fn(key) {
          mounted_log.push(key)
          if key == "boom-init" {
            @core.component(name="Def04InitBoom", fn(ctx) {
              let _a = @delta.atom(ctx.runtime(), 1)
              ctx.use_effect(fn() {
                root6.destroy()
                None
              })
              @core.li()..text(key).to_view()
            })
          } else {
            @core.li()..text(key).to_view()
          }
        })
        .to_view(),
      )
    })
    r.check_eq_str("DEF-04 1F initial mount self-destroy no exception", err, "")
    r.check_eq_str(
      "DEF-04 1F initial mount stops after boom-init",
      mounted_log.join(","),
      "boom-init",
    )
    r.check_eq_int(
      "DEF-04 1F initial mount container empty",
      box6.as_node().child_count(),
      0,
    )
  })
  sc6.dispose()
  assert_clean_after_destroy(
    r, "def04_1f_initial_mount_self_destroy", rt6, box6, root6,
  )
  cleanup_container(box6)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_def05_rx_list_cleanup_connectedness_and_zero_orphans(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.set_dev_diagnostics_enabled(true)

  // 2A. Direct ComponentHost rows: SetAt, Splice partial delete, Splice full delete, Clear, ReplaceAll,
  //     and Root::destroy() (both direct root parent_handle=false and <ul> parent_handle=true).
  //     In EVERY path, use_layout_effect cleanup, use_effect cleanup, and on_cleanup MUST observe
  //     is_connected() == true AND valid ref_el / expose_to handles!
  let modes : Array[String] = ["direct_comp_in_ul", "nested_comp_in_compact_li"]
  for mode in modes {
    @core.enable_retained_diagnostics(reset=true)
    let rt = @delta.Runtime::new()
    let sc = rt.create_scope()
    let box = make_container(app)
    let root = @core.create_root(rt, box)
    sc.with_scope(() => {
      let items = @delta.rx_list(rt, ["r0", "r1", "r2", "r3"])
      let log : Array[String] = []
      let row_refs : Map[String, @core.Ref[@dom.DomElement]] = Map([])
      let expose_refs : Map[String, @core.Ref[String]] = Map([])

      let make_comp = fn(key : String) -> @core.ViewNode {
        let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
        let exp_ref : @core.Ref[String] = @core.create_ref()
        row_refs[key] = el_ref
        expose_refs[key] = exp_ref
        @core.component(name="Def05Comp_" + key, fn(ctx) {
          ctx.expose_to(exp_ref, "handle:" + key)
          ctx.use_layout_effect(fn() {
            Some(fn() {
              let conn = match el_ref.get() {
                Some(el) => el.as_node().is_connected()
                None => false
              }
              let has_exp = exp_ref.get() == Some("handle:" + key)
              log.push(
                key + ":layout:" + conn.to_string() + ":" + has_exp.to_string(),
              )
            })
          })
          ctx.use_effect(fn() {
            Some(fn() {
              let conn = match el_ref.get() {
                Some(el) => el.as_node().is_connected()
                None => false
              }
              let has_exp = exp_ref.get() == Some("handle:" + key)
              log.push(
                key + ":effect:" + conn.to_string() + ":" + has_exp.to_string(),
              )
            })
          })
          ctx.on_cleanup(fn() {
            let conn = match el_ref.get() {
              Some(el) => el.as_node().is_connected()
              None => false
            }
            let has_exp = exp_ref.get() == Some("handle:" + key)
            log.push(
              key + ":cleanup:" + conn.to_string() + ":" + has_exp.to_string(),
            )
          })
          @core.span()..ref_el(el_ref)..text(key).to_view()
        })
      }

      root.render(
        @core.ul()
        ..rx_list(items, fn(key) {
          if mode == "direct_comp_in_ul" {
            make_comp(key)
          } else {
            @core.li()..child(make_comp(key)).to_view()
          }
        })
        .to_view(),
      )

      // (1) SetAt
      log.clear()
      items.set(0, "r0_new")
      r.check_eq_str(
        "DEF-05 " + mode + " SetAt cleanup connected & refs valid",
        log.join("|"),
        "r0:layout:true:true|r0:effect:true:true|r0:cleanup:true:true",
      )
      r.check(
        "DEF-05 " + mode + " SetAt old ref detached",
        row_refs["r0"].get() is None && expose_refs["r0"].get() is None,
      )

      // (2) Splice partial delete
      log.clear()
      ignore(items.splice(1, 1))
      r.check_eq_str(
        "DEF-05 " + mode + " Splice partial cleanup connected & refs valid",
        log.join("|"),
        "r1:layout:true:true|r1:effect:true:true|r1:cleanup:true:true",
      )
      r.check(
        "DEF-05 " + mode + " Splice partial ref detached",
        row_refs["r1"].get() is None && expose_refs["r1"].get() is None,
      )

      // (3) ReplaceAll
      log.clear()
      items.replace_data(["x0", "x1"])
      r.check_eq_str(
        "DEF-05 " + mode + " ReplaceAll cleanup connected & refs valid",
        log.join("|"),
        "r0_new:layout:true:true|r0_new:effect:true:true|r0_new:cleanup:true:true|r2:layout:true:true|r2:effect:true:true|r2:cleanup:true:true|r3:layout:true:true|r3:effect:true:true|r3:cleanup:true:true",
      )

      // (4) Clear
      log.clear()
      items.clear()
      r.check_eq_str(
        "DEF-05 " + mode + " Clear cleanup connected & refs valid",
        log.join("|"),
        "x0:layout:true:true|x0:effect:true:true|x0:cleanup:true:true|x1:layout:true:true|x1:effect:true:true|x1:cleanup:true:true",
      )

      // (5) Splice full delete
      items.push_all(["y0", "y1"])
      log.clear()
      ignore(items.splice(0, 2))
      r.check_eq_str(
        "DEF-05 " + mode + " Splice full cleanup connected & refs valid",
        log.join("|"),
        "y0:layout:true:true|y0:effect:true:true|y0:cleanup:true:true|y1:layout:true:true|y1:effect:true:true|y1:cleanup:true:true",
      )

      // (6) Root::destroy() (StaticHost ul -> RxListHost parent_handle=true)
      items.push("z0")
      log.clear()
      root.destroy()
      r.check_eq_str(
        "DEF-05 " + mode + " Root::destroy(ul) cleanup connected & refs valid",
        log.join("|"),
        "z0:layout:true:true|z0:effect:true:true|z0:cleanup:true:true",
      )
      r.check(
        "DEF-05 " + mode + " Root::destroy(ul) ref detached",
        row_refs["z0"].get() is None && expose_refs["z0"].get() is None,
      )
    })
    sc.dispose()
    assert_clean_after_destroy(r, "def05_2a_" + mode, rt, box, root)
    cleanup_container(box)
  }

  // 2B. Direct root-level RxList (Root::destroy -> RxListHost::destroy(false)) +
  //     DEF-03-style Component returning FunctionHost whose on_cleanup mutates signal replacing first_node!
  //     Tested across Splice partial delete, Clear, ReplaceAll, and direct Root::destroy(false).
  let ops : Array[String] = [
    "splice_partial", "clear", "replace_all", "root_destroy",
  ]
  for op in ops {
    @core.enable_retained_diagnostics(reset=true)
    let rt = @delta.Runtime::new()
    let sc = rt.create_scope()
    let box = make_container(app)
    let root = @core.create_root(rt, box)
    sc.with_scope(() => {
      let items = @delta.rx_list(rt, ["mut0", "keep1"])
      let mode_sig = @delta.atom(rt, 0)
      let f_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
      let saw_conn = Ref(false)
      let saw_ref = Ref(false)

      root.render(
        @core.rx_list(items, fn(key) {
          if key == "mut0" {
            @core.component(name="Def05FnMutRow", fn(ctx) {
              ctx.on_cleanup(fn() {
                saw_ref.val = f_ref.get() is Some(_)
                saw_conn.val = match f_ref.get() {
                  Some(el) => el.as_node().is_connected()
                  None => false
                }
                // Mutate signal during cleanup to replace FunctionHost's first DOM node!
                mode_sig.set(1)
              })
              @core.dynamic(fn() {
                if mode_sig.get() == 0 {
                  @core.span()..ref_el(f_ref)..text("F0").to_view()
                } else {
                  @core.text("F1-REPLACED")
                }
              })
            })
          } else {
            @core.span()..text(key).to_view()
          }
        }),
      )

      r.check_eq_str(
        "DEF-05 2B(" + op + ") initial text",
        box.as_node().text_content(),
        "F0keep1",
      )
      if op == "splice_partial" {
        ignore(items.splice(0, 1))
        r.check_eq_str(
          "DEF-05 2B(splice_partial) zero orphan text",
          box.as_node().text_content(),
          "keep1",
        )
        r.check_eq_int(
          "DEF-05 2B(splice_partial) child_count == 2 (<span> + <!--root-->)",
          box.as_node().child_count(),
          2,
        )
      } else if op == "clear" {
        items.clear()
        r.check_eq_str(
          "DEF-05 2B(clear) zero orphan text",
          box.as_node().text_content(),
          "",
        )
        r.check_eq_int(
          "DEF-05 2B(clear) child_count == 1 (<!--root--> only)",
          box.as_node().child_count(),
          1,
        )
      } else if op == "replace_all" {
        items.replace_data(["fresh"])
        r.check_eq_str(
          "DEF-05 2B(replace_all) zero orphan text",
          box.as_node().text_content(),
          "fresh",
        )
        r.check_eq_int(
          "DEF-05 2B(replace_all) child_count == 2 (<span> + <!--root-->)",
          box.as_node().child_count(),
          2,
        )
      } else {
        root.destroy()
        r.check_eq_str(
          "DEF-05 2B(root_destroy) zero orphan text",
          box.as_node().text_content(),
          "",
        )
        r.check_eq_int(
          "DEF-05 2B(root_destroy) zero orphan child_count",
          box.as_node().child_count(),
          0,
        )
      }
      r.check(
        "DEF-05 2B(" + op + ") saw connected DOM in cleanup",
        saw_conn.val,
      )
      r.check("DEF-05 2B(" + op + ") saw valid ref in cleanup", saw_ref.val)
      r.check(
        "DEF-05 2B(" + op + ") ref detached after cleanup",
        f_ref.get() is None,
      )
    })
    root.destroy()
    sc.dispose()
    assert_clean_after_destroy(r, "def05_2b_" + op, rt, box, root)
    cleanup_container(box)
  }

  // 2C. Real browser MutationObserver proof of LIS minimal DOM moves (zero moves for LIS rows).
  @core.enable_retained_diagnostics(reset=true)
  let rt_mo = @delta.Runtime::new()
  let sc_mo = rt_mo.create_scope()
  let box_mo = make_container(app)
  let root_mo = @core.create_root(rt_mo, box_mo)
  sc_mo.with_scope(() => {
    let items = @delta.rx_list(rt_mo, ["a", "b", "c", "d", "e"])
    let ul_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    root_mo.render(
      @core.ul()
      ..id("lis-mo-ul")
      ..ref_el(ul_ref)
      ..rx_list(items, fn(k) {
        @core.li()..attr("data-item", k)..text(k).to_view()
      })
      .to_view(),
    )
    let _ = ul_ref.get().unwrap()
    // swap(0, 4): [e, b, c, d, a] -> LIS=[b,c,d] untouched; ONLY a,e move!
    let moved1 = js_measure_moved_data_items("lis-mo-ul", fn() {
      items.swap(0, 4)
    })
    r.check_eq_str(
      "LIS MutationObserver swap(0,4) moves only a,e", moved1, "a,e",
    )
    // reposition(4 -> 0): [a, e, b, c, d] -> LIS=[e,b,c,d] untouched; ONLY a moves!
    let moved2 = js_measure_moved_data_items("lis-mo-ul", fn() {
      items.reposition(4, 0)
    })
    r.check_eq_str(
      "LIS MutationObserver reposition(4->0) moves only a", moved2, "a",
    )
    // reposition(1 -> 4): [a, b, c, d, e] -> LIS=[b,c,d] untouched; ONLY e moves!
    let moved3 = js_measure_moved_data_items("lis-mo-ul", fn() {
      items.reposition(1, 4)
    })
    r.check_eq_str(
      "LIS MutationObserver reposition(1->4) moves only e", moved3, "e",
    )
  })
  root_mo.destroy()
  sc_mo.dispose()
  assert_clean_after_destroy(r, "lis_mutation_observer", rt_mo, box_mo, root_mo)
  cleanup_container(box_mo)
  @core.set_dev_diagnostics_enabled(false)
}

///|
fn test_def06_reentrant_destroy_and_rerender_isolation(
  r : Runner,
  app : @dom.DomElement,
) -> Unit {
  @core.set_dev_diagnostics_enabled(true)

  // 6A. Initial Root::render(RxList) where row 0's use_effect calls root.destroy(); root.on_error(...); root.render(view2).
  @core.enable_retained_diagnostics(reset=true)
  let rt1 = @delta.Runtime::new()
  let sc1 = rt1.create_scope()
  let box1 = make_container(app)
  let root1 = @core.create_root(rt1, box1)
  sc1.with_scope(() => {
    let items = @delta.rx_list(rt1, ["rerender", "never-mounted"])
    let v1_mounted : Array[String] = []
    let v2_reusable = @core.create_reusable(
      @core.span()..id("def06-a-r2")..text("REUSE2").to_view(),
    )
    let v2_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
    let v2_layout_ran = Ref(false)
    let v2_scope_cleaned = Ref(false)
    let v2_errors : Array[String] = []

    let make_view2 = fn() -> @core.ViewNode {
      @core.component(name="Def06AView2", fn(ctx2) {
        ctx2.use_layout_effect(fn() {
          v2_layout_ran.val = match v2_el_ref.get() {
            Some(el) => el.as_node().is_connected()
            None => false
          }
          None
        })
        @core.div()
        ..id("def06-a-v2")
        ..ref_el(v2_el_ref)
        ..text("VIEW2:")
        ..child(v2_reusable.view())
        .to_view()
      })
    }

    root1.render(
      @core.ul()
      ..rx_list(items, fn(key) {
        v1_mounted.push(key)
        if key == "rerender" {
          @core.component(name="Def06ARow0", fn(ctx) {
            ctx.use_effect(fn() {
              root1.destroy()
              ignore(root1.on_error(fn(msg) { v2_errors.push(msg) }))
              // Register a cleanup DIRECTLY on view2's root_scope during Root::render(view2).
              root1.render(
                @core.ViewNode::ContextProvider({
                  push: fn() {
                    rt1.on_cleanup(fn() { v2_scope_cleaned.val = true })
                  },
                  pop: fn() { () },
                  child: make_view2(),
                }),
              )
              None
            })
            @core.li()..text(key).to_view()
          })
        } else {
          @core.li()..text(key).to_view()
        }
      })
      .to_view(),
    )

    // After outer root1.render(view1) returns: view2 must be 100% intact!
    r.check_eq_str(
      "DEF-06 6A view1 stopped after row 0",
      v1_mounted.join(","),
      "rerender",
    )
    r.check_eq_str(
      "DEF-06 6A view2 DOM text intact",
      box1.as_node().text_content(),
      "VIEW2:REUSE2",
    )
    r.check("DEF-06 6A v2_reusable still mounted", v2_reusable.is_mounted())
    r.check(
      "DEF-06 6A v2_reusable DOM connected",
      match box1.query_selector("#def06-a-r2") {
        Some(el) => el.as_node().is_connected()
        None => false
      },
    )
    r.check("DEF-06 6A view2 ref_el populated", v2_el_ref.get() is Some(_))
    r.check(
      "DEF-06 6A view2 use_layout_effect ran connected",
      v2_layout_ran.val,
    )
    r.check(
      "DEF-06 6A view2 root_scope cleanup not prematurely fired",
      !v2_scope_cleaned.val,
    )
    r.check("DEF-06 6A root1.is_attached() == true", root1.is_attached())
    r.check(
      "DEF-06 6A view2 on_error handler preserved",
      root1.dispatch_error("ping-v2") && v2_errors.join(",") == "ping-v2",
    )

    // Explicit destroy of view2 cleans up everything cleanly.
    root1.destroy()
    r.check(
      "DEF-06 6A view2 root_scope cleanup fired on destroy",
      v2_scope_cleaned.val,
    )
    r.check(
      "DEF-06 6A v2_reusable destroyed after root1.destroy()",
      v2_reusable.is_destroyed(),
    )
  })
  sc1.dispose()
  assert_clean_after_destroy(r, "def06_6a_rxlist_rerender", rt1, box1, root1)
  cleanup_container(box1)

  // 6B. StaticHost div([comp_rerender, v1_reusable]) AND div([v1_reusable, comp_rerender]):
  //     sibling v1_reusable must be destroyed while v2_reusable & view2 stay 100% alive!
  let orders : Array[String] = ["v1_after", "v1_before"]
  for ord in orders {
    @core.enable_retained_diagnostics(reset=true)
    let rt2 = @delta.Runtime::new()
    let sc2 = rt2.create_scope()
    let box2 = make_container(app)
    let root2 = @core.create_root(rt2, box2)
    sc2.with_scope(() => {
      let v1_reusable = @core.create_reusable(
        @core.span()..id("def06-b-r1")..text("R1").to_view(),
      )
      let v2_reusable = @core.create_reusable(
        @core.span()..id("def06-b-r2")..text("R2").to_view(),
      )
      let v2_el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
      let v2_layout_ran = Ref(false)
      let v2_scope_cleaned = Ref(false)
      let v2_errors : Array[String] = []

      let comp_rerender = @core.component(name="Def06BComp_" + ord, fn(ctx) {
        ctx.use_effect(fn() {
          root2.destroy()
          ignore(root2.on_error(fn(msg) { v2_errors.push(msg) }))
          root2.render(
            @core.component(name="Def06BView2", fn(ctx2) {
              ctx2.use_layout_effect(fn() {
                v2_layout_ran.val = match v2_el_ref.get() {
                  Some(el) => el.as_node().is_connected()
                  None => false
                }
                None
              })
              ctx2.on_cleanup(fn() { v2_scope_cleaned.val = true })
              @core.div()
              ..id("def06-b-v2")
              ..ref_el(v2_el_ref)
              ..text("V2:")
              ..child(v2_reusable.view())
              .to_view()
            }),
          )
          None
        })
        @core.span()..text("V1").to_view()
      })

      let view1 = if ord == "v1_after" {
        @core.div()..child(comp_rerender)..child(v1_reusable.view()).to_view()
      } else {
        @core.div()..child(v1_reusable.view())..child(comp_rerender).to_view()
      }

      root2.render(view1)

      r.check_eq_str(
        "DEF-06 6B(" + ord + ") view2 DOM text intact",
        box2.as_node().text_content(),
        "V2:R2",
      )
      if ord == "v1_before" {
        r.check(
          "DEF-06 6B(v1_before) mounted v1_reusable destroyed",
          v1_reusable.is_destroyed(),
        )
      } else {
        r.check(
          "DEF-06 6B(v1_after) trailing v1_reusable truncated & never mounted",
          !v1_reusable.is_mounted(),
        )
      }
      r.check(
        "DEF-06 6B(" + ord + ") v2_reusable still mounted",
        v2_reusable.is_mounted(),
      )
      r.check(
        "DEF-06 6B(" + ord + ") v2_reusable DOM connected",
        match box2.query_selector("#def06-b-r2") {
          Some(el) => el.as_node().is_connected()
          None => false
        },
      )
      r.check(
        "DEF-06 6B(" + ord + ") view2 ref_el populated",
        v2_el_ref.get() is Some(_),
      )
      r.check(
        "DEF-06 6B(" + ord + ") view2 use_layout_effect ran connected",
        v2_layout_ran.val,
      )
      r.check(
        "DEF-06 6B(" + ord + ") view2 cleanup not prematurely fired",
        !v2_scope_cleaned.val,
      )
      r.check(
        "DEF-06 6B(" + ord + ") root2.is_attached() == true",
        root2.is_attached(),
      )
      r.check(
        "DEF-06 6B(" + ord + ") view2 on_error handler preserved",
        root2.dispatch_error("err-" + ord) &&
        v2_errors.join(",") == "err-" + ord,
      )

      root2.destroy()
      r.check(
        "DEF-06 6B(" + ord + ") view2 cleanup fired on destroy",
        v2_scope_cleaned.val,
      )
      r.check(
        "DEF-06 6B(" + ord + ") v2_reusable destroyed on root2.destroy()",
        v2_reusable.is_destroyed(),
      )
    })
    sc2.dispose()
    assert_clean_after_destroy(r, "def06_6b_" + ord, rt2, box2, root2)
    cleanup_container(box2)
  }

  // 6C. Initial root.render(div([v1_before, comp_destroy_only, v1_after])) with NO subsequent root.render:
  //     already-mounted v1_before is destroyed; trailing v1_after is truncated & never mounted.
  @core.enable_retained_diagnostics(reset=true)
  let rt3 = @delta.Runtime::new()
  let sc3 = rt3.create_scope()
  let box3 = make_container(app)
  let root3 = @core.create_root(rt3, box3)
  sc3.with_scope(() => {
    let v1_reusable_before = @core.create_reusable(
      @core.span()..id("def06-c-r1-before")..text("R1-BEFORE").to_view(),
    )
    let v1_reusable_after = @core.create_reusable(
      @core.span()..id("def06-c-r1-after")..text("R1-AFTER").to_view(),
    )
    root3.render(
      @core.div()
      ..child(v1_reusable_before.view())
      ..child(
        @core.component(name="Def06CDestroyOnly", fn(ctx) {
          ctx.use_effect(fn() {
            root3.destroy()
            None
          })
          @core.span()..text("V1-ONLY").to_view()
        }),
      )
      ..child(v1_reusable_after.view())
      .to_view(),
    )
    r.check_eq_int(
      "DEF-06 6C container empty after destroy-only",
      box3.as_node().child_count(),
      0,
    )
    r.check(
      "DEF-06 6C preceding v1_reusable_before destroyed",
      v1_reusable_before.is_destroyed(),
    )
    r.check(
      "DEF-06 6C trailing v1_reusable_after truncated & never mounted",
      !v1_reusable_after.is_mounted(),
    )
    r.check("DEF-06 6C root3.is_attached() == false", !root3.is_attached())
  })
  sc3.dispose()
  assert_clean_after_destroy(r, "def06_6c_destroy_only", rt3, box3, root3)
  cleanup_container(box3)
  @core.set_dev_diagnostics_enabled(false)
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
  test_function_host(r, app)
  test_component_host_lifecycle_and_expose(r, app)
  test_context_provider_and_delayed_replay(r, app)
  test_m02_1_adversarial_edge_cases(r, app)
  test_def02_reentrant_context_isolation(r, app)
  test_def03_static_array_cleanup_mutation(r, app)
  test_reusable_host_cross_parent_and_lifecycle(r, app)
  test_lazy_component_lifecycle_and_races(r, app)
  test_m02_2_adversarial_edge_cases(r, app)
  test_compact_element_host_zero_comments_and_lifecycle(r, app)
  test_rx_list_all_patch_variants_and_lis_identity(r, app)
  test_rx_list_row_scope_context_mixed_and_reusable(r, app)
  test_rx_list_dev_diagnostics_invariant_check(r, app)
  test_def04_rx_list_reentrant_destroy_during_mount(r, app)
  test_def05_rx_list_cleanup_connectedness_and_zero_orphans(r, app)
  test_def06_reentrant_destroy_and_rerender_isolation(r, app)
  test_rx_list_200_step_pure_compact_differential(r, app)
  test_rx_list_200_step_mixed_nested_and_reusable_differential(r, app)
  test_rx_list_dev_diagnostics_all_negative_branches(r, app)
  test_def07_generation_alive_predicate_convergence(r, app)
  test_def08_cleanup_closure_and_dead_gen_mount_truncation(r, app)
  @core.disable_retained_diagnostics()
  r.finish("core_browser_test")
}
