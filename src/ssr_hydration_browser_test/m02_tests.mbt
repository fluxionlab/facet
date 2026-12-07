///|
fn has_comment_with_data(node : @dom.DomNode, target : String) -> Bool {
  match node.as_comment() {
    Some(c) => if c.data() == target { return true }
    None => ()
  }
  for child in node.child_nodes() {
    if has_comment_with_data(child, target) {
      return true
    }
  }
  false
}

///|
fn collect_child_texts(parent : @dom.DomElement) -> String {
  let buf = StringBuilder()
  let mut first = true
  for child in parent.as_node().child_nodes() {
    match child.as_element() {
      Some(el) => {
        if !first {
          buf.write_char(',')
        }
        buf.write_string(el.as_node().text_content())
        first = false
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
fn test_m02_controlled_forms_and_rcdata_rawtext(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Controlled <input> (text, checkbox, radio group, range with min/max & value > 100)
  //    + events updating atoms identically to create_root.
  let text_val = @delta.atom(rt, "hello")
  let checked_val = @delta.atom(rt, true)
  let radio_choice = @delta.atom(rt, "b")
  let range_val = @delta.atom(rt, "150")
  let input_events = Ref(0)

  let form_view = @core.div()
    ..id("m02-form-box")
    ..child_el(
      @core.input()
      ..id("m02-in-text")
      ..input_type("text")
      ..rx_value(text_val)
      ..on_input(fn(e) {
        input_events.val = input_events.val + 1
        text_val.set(e.target_value())
      }),
    )
    ..child_el(
      @core.input()
      ..id("m02-in-chk")
      ..input_type("checkbox")
      ..rx_checked(checked_val)
      ..on_click(fn(e) { checked_val.set(e.target_checked()) }),
    )
    ..child_el(
      @core.input()
      ..id("m02-in-rad-a")
      ..input_type("radio")
      ..attr("name", "m02-rgrp")
      ..value("a")
      ..rx_checked_fn(fn() { radio_choice.get() == "a" })
      ..on_click(fn(_) { radio_choice.set("a") }),
    )
    ..child_el(
      @core.input()
      ..id("m02-in-rad-b")
      ..input_type("radio")
      ..attr("name", "m02-rgrp")
      ..value("b")
      ..rx_checked_fn(fn() { radio_choice.get() == "b" })
      ..on_click(fn(_) { radio_choice.set("b") }),
    )
    ..child_el(
      @core.input()
      ..id("m02-in-range")
      ..input_type("range")
      ..attr("min", "0")
      ..attr("max", "200")
      ..rx_value(range_val),
    )
    .to_view()

  let ssr_form = @ssr.render_to_string(rt, form_view) catch {
    _ => abort("unexpected SsrError in M-02 form input test")
  }
  app.set_inner_html(ssr_form.html)
  let orig_in_text = @dom.get_element_by_id("m02-in-text").unwrap()
  let orig_in_chk = @dom.get_element_by_id("m02-in-chk").unwrap()
  let orig_rad_a = @dom.get_element_by_id("m02-in-rad-a").unwrap()
  let orig_rad_b = @dom.get_element_by_id("m02-in-rad-b").unwrap()
  let orig_range = @dom.get_element_by_id("m02-in-range").unwrap()

  let m_form : Array[@hydration.HydrationMismatch] = []
  let root_form = @hydration.hydrate_root(
    rt,
    app,
    form_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_form.push(m) }),
  )
  r.check_eq_str("m02 forms input: 0 mismatches", format_mismatches(m_form), "")
  r.check(
    "m02 forms input: 100% element identity preserved",
    orig_in_text.same_element(@dom.get_element_by_id("m02-in-text").unwrap()) &&
    orig_in_chk.same_element(@dom.get_element_by_id("m02-in-chk").unwrap()) &&
    orig_rad_a.same_element(@dom.get_element_by_id("m02-in-rad-a").unwrap()) &&
    orig_rad_b.same_element(@dom.get_element_by_id("m02-in-rad-b").unwrap()) &&
    orig_range.same_element(@dom.get_element_by_id("m02-in-range").unwrap()),
  )
  r.check_eq_str(
    "m02 forms input: initial text value",
    orig_in_text.get_input_value(),
    "hello",
  )
  r.check(
    "m02 forms input: initial checkbox checked",
    orig_in_chk.get_checked(),
  )
  r.check(
    "m02 forms input: initial radio b checked",
    !orig_rad_a.get_checked() && orig_rad_b.get_checked(),
  )
  r.check_eq_str(
    "m02 forms input: initial range value > 100 not clamped",
    orig_range.get_input_value(),
    "150",
  )

  // Reactive updates & DOM events after hydration.
  text_val.set("world")
  r.check_eq_str(
    "m02 forms input: text rx update",
    orig_in_text.get_input_value(),
    "world",
  )
  orig_in_text.set_input_value(Some("typed"))
  ignore(orig_in_text.dispatch_simple_event("input"))
  r.check_eq_int("m02 forms input: input event fired", input_events.val, 1)
  r.check_eq_str(
    "m02 forms input: input event synced atom",
    text_val.peek(),
    "typed",
  )

  orig_in_chk.click()
  r.check(
    "m02 forms input: checkbox click synced atom to false",
    !checked_val.peek() && !orig_in_chk.get_checked(),
  )
  checked_val.set(true)
  r.check(
    "m02 forms input: checkbox rx update back to true",
    orig_in_chk.get_checked(),
  )

  orig_rad_a.click()
  r.check(
    "m02 forms input: radio a click synced atom",
    radio_choice.peek() == "a" &&
    orig_rad_a.get_checked() &&
    !orig_rad_b.get_checked(),
  )
  range_val.set("185")
  r.check_eq_str(
    "m02 forms input: range rx update",
    orig_range.get_input_value(),
    "185",
  )

  root_form.destroy()
  text_val.dispose()
  checked_val.dispose()
  radio_choice.dispose()
  range_val.dispose()
  r.check_clean("m02 forms input: dual diagnostics clean", rt)

  // 2. <textarea>: controlled value + explicit multi-child RCDATA children.
  let ta_ctrl = @delta.atom(rt, "a < b & c")
  let ta_mid = @delta.atom(rt, "")
  let ta_suffix = @delta.atom(rt, "world")
  let ta_view = @core.div()
    ..id("m02-ta-wrap")
    ..child_el(@core.textarea()..id("m02-ta-ctrl")..rx_value(ta_ctrl))
    ..child_el(
      @core.textarea()
      ..id("m02-ta-kids")
      ..text("Hello ")
      ..rx_text(ta_mid)
      ..rx_text(ta_suffix)
      ..text("!"),
    )
    .to_view()

  let ssr_ta = @ssr.render_to_string(rt, ta_view) catch {
    _ => abort("unexpected SsrError in M-02 textarea test")
  }
  app.set_inner_html(ssr_ta.html)
  let orig_ta_ctrl = @dom.get_element_by_id("m02-ta-ctrl").unwrap()
  let orig_ta_kids = @dom.get_element_by_id("m02-ta-kids").unwrap()
  let orig_ta_first_text = orig_ta_kids.as_node().first_child().unwrap()

  let m_ta : Array[@hydration.HydrationMismatch] = []
  let root_ta = @hydration.hydrate_root(
    rt,
    app,
    ta_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_ta.push(m) }),
  )
  r.check_eq_str("m02 textarea: 0 mismatches", format_mismatches(m_ta), "")
  r.check(
    "m02 textarea: element & first text identity preserved",
    orig_ta_ctrl.same_element(@dom.get_element_by_id("m02-ta-ctrl").unwrap()) &&
    orig_ta_kids.same_element(@dom.get_element_by_id("m02-ta-kids").unwrap()) &&
    orig_ta_first_text.same_node(orig_ta_kids.as_node().first_child().unwrap()),
  )
  r.check_eq_str(
    "m02 textarea: controlled value initial",
    orig_ta_ctrl.get_input_value(),
    "a < b & c",
  )
  r.check_eq_str(
    "m02 textarea: explicit RCDATA children initial",
    orig_ta_kids.get_input_value(),
    "Hello world!",
  )
  ta_ctrl.set("updated <ta>")
  ta_mid.set("sweet ")
  ta_suffix.set("facet")
  r.check_eq_str(
    "m02 textarea: controlled value updated",
    orig_ta_ctrl.get_input_value(),
    "updated <ta>",
  )
  r.check_eq_str(
    "m02 textarea: explicit RCDATA children updated",
    orig_ta_kids.get_input_value(),
    "Hello sweet facet!",
  )
  root_ta.destroy()
  ta_ctrl.dispose()
  ta_mid.dispose()
  ta_suffix.dispose()
  r.check_clean("m02 textarea: dual diagnostics clean", rt)

  // 3. Controlled <select>: single (value, rx_value, attr("value")), multi (rx_select_values),
  //    <optgroup>, implicit text fallback <option>, bool_attr("selected", true) override,
  //    dynamic options via rx_list, and sibling independent <select>.
  let sel_single = @delta.atom(rt, "Beta")
  let sel_multi = @delta.atom(rt, ["m1", "m3"])
  let dyn_opts = @delta.rx_list(rt, ["d1", "d2"])
  let dyn_sel = @delta.atom(rt, "d2")
  let opt_label = @delta.atom(rt, "Beta")

  let select_view = @core.div()
    ..id("m02-sel-wrap")
    ..child_el(
      @core.select()
      ..id("m02-sel-single")
      ..rx_value(sel_single)
      ..child_el(
        @core.option()
        ..id("m02-opt-alpha")
        ..bool_attr("selected", true)
        ..text("Alpha"),
      )
      ..child_el(
        @core.optgroup()
        ..id("m02-og")
        ..attr("label", "Group")
        ..child_el(@core.option()..id("m02-opt-beta")..rx_text(opt_label))
        ..child_el(
          @core.option()..id("m02-opt-gamma")..value("g")..text("Gamma"),
        ),
      ),
    )
    ..child_el(
      @core.select()
      ..id("m02-sel-attr")
      ..attr("value", "k2")
      ..child_el(@core.option()..id("m02-k1")..value("k1")..text("K1"))
      ..child_el(@core.option()..id("m02-k2")..value("k2")..text("K2")),
    )
    ..child_el(
      @core.select()
      ..id("m02-sel-multi")
      ..multiple(true)
      ..rx_select_values(sel_multi)
      ..child_el(@core.option()..id("m02-m1")..value("m1")..text("M1"))
      ..child_el(@core.option()..id("m02-m2")..value("m2")..text("M2"))
      ..child_el(@core.option()..id("m02-m3")..value("m3")..text("M3")),
    )
    ..child_el(
      @core.select()
      ..id("m02-sel-dyn")
      ..rx_value(dyn_sel)
      ..rx_list(dyn_opts, fn(v) {
        @core.option()..id("m02-dyn-" + v)..value(v)..text(v).to_view()
      }),
    )
    .to_view()

  let ssr_sel = @ssr.render_to_string(rt, select_view) catch {
    _ => abort("unexpected SsrError in M-02 select test")
  }
  app.set_inner_html(ssr_sel.html)
  let orig_sel_single = @dom.get_element_by_id("m02-sel-single").unwrap()
  let orig_og = @dom.get_element_by_id("m02-og").unwrap()
  let orig_opt_alpha = @dom.get_element_by_id("m02-opt-alpha").unwrap()
  let orig_opt_beta = @dom.get_element_by_id("m02-opt-beta").unwrap()
  let orig_opt_gamma = @dom.get_element_by_id("m02-opt-gamma").unwrap()
  let orig_sel_attr = @dom.get_element_by_id("m02-sel-attr").unwrap()
  let orig_sel_multi = @dom.get_element_by_id("m02-sel-multi").unwrap()
  let orig_m1 = @dom.get_element_by_id("m02-m1").unwrap()
  let orig_m2 = @dom.get_element_by_id("m02-m2").unwrap()
  let orig_m3 = @dom.get_element_by_id("m02-m3").unwrap()
  let orig_sel_dyn = @dom.get_element_by_id("m02-sel-dyn").unwrap()
  let orig_d2 = @dom.get_element_by_id("m02-dyn-d2").unwrap()

  let m_sel : Array[@hydration.HydrationMismatch] = []
  let root_sel = @hydration.hydrate_root(
    rt,
    app,
    select_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_sel.push(m) }),
  )
  r.check_eq_str("m02 select: 0 mismatches", format_mismatches(m_sel), "")
  r.check(
    "m02 select: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "m02 select: 100% element identity preserved across select/optgroup/option",
    orig_sel_single.same_element(
      @dom.get_element_by_id("m02-sel-single").unwrap(),
    ) &&
    orig_og.same_element(@dom.get_element_by_id("m02-og").unwrap()) &&
    orig_opt_alpha.same_element(
      @dom.get_element_by_id("m02-opt-alpha").unwrap(),
    ) &&
    orig_opt_beta.same_element(@dom.get_element_by_id("m02-opt-beta").unwrap()) &&
    orig_sel_attr.same_element(@dom.get_element_by_id("m02-sel-attr").unwrap()) &&
    orig_sel_multi.same_element(
      @dom.get_element_by_id("m02-sel-multi").unwrap(),
    ) &&
    orig_m1.same_element(@dom.get_element_by_id("m02-m1").unwrap()) &&
    orig_sel_dyn.same_element(@dom.get_element_by_id("m02-sel-dyn").unwrap()) &&
    orig_d2.same_element(@dom.get_element_by_id("m02-dyn-d2").unwrap()),
  )
  r.check_eq_str(
    "m02 select: single implicit option text initial selected",
    orig_sel_single.get_input_value(),
    "Beta",
  )
  r.check(
    "m02 select: controlled override cleared alpha selected",
    !orig_opt_alpha.get_selected() && orig_opt_beta.get_selected(),
  )
  r.check_eq_str(
    "m02 select: attr(value) single select initial",
    orig_sel_attr.get_input_value(),
    "k2",
  )
  r.check(
    "m02 select: multi select initial [m1, m3]",
    orig_m1.get_selected() && !orig_m2.get_selected() && orig_m3.get_selected(),
  )
  r.check_eq_str(
    "m02 select: dynamic rx_list select initial d2",
    orig_sel_dyn.get_input_value(),
    "d2",
  )

  // Reactive updates on single, multi, and dynamic options.
  sel_single.set("g")
  r.check(
    "m02 select: single update to g",
    orig_sel_single.get_input_value() == "g" && orig_opt_gamma.get_selected(),
  )
  sel_multi.set(["m2"])
  r.check(
    "m02 select: multi update to [m2]",
    !orig_m1.get_selected() && orig_m2.get_selected() && !orig_m3.get_selected(),
  )
  dyn_sel.set("d3")
  dyn_opts.push("d3")
  r.check_eq_str(
    "m02 select: dynamic option pushed auto-selected",
    orig_sel_dyn.get_input_value(),
    "d3",
  )
  ignore(dyn_opts.splice(0, 1))
  r.check_eq_str(
    "m02 select: dynamic option splice kept d3 selected",
    orig_sel_dyn.get_input_value(),
    "d3",
  )

  root_sel.destroy()
  sel_single.dispose()
  sel_multi.dispose()
  dyn_opts.dispose()
  dyn_sel.dispose()
  opt_label.dispose()
  r.check_clean("m02 select: dual diagnostics clean", rt)

  // 4. <title> RCDATA (single & composite multi-child + rx_list) & <style>/<script> RAWTEXT.
  let title_page = @delta.atom(rt, "Home")
  let title_tags = @delta.rx_list(rt, ["[v1]", "[ssr]"])
  let style_color = @delta.atom(rt, "red")
  let script_val = @delta.atom(rt, "42")

  let rc_raw_view = @core.div()
    ..id("m02-rc-raw")
    ..child_el(
      @core.html_el("title")..id("m02-title-single")..rx_text(title_page),
    )
    ..child_el(
      @core.html_el("title")
      ..id("m02-title-multi")
      ..text("Site: ")
      ..rx_text(title_page)
      ..rx_list(title_tags, fn(t) { @core.text(t) })
      ..text("!"),
    )
    ..child_el(
      @core.html_el("style")
      ..id("m02-style-raw")
      ..text(".m02-k{color:")
      ..rx_text(style_color)
      ..child(@core.empty())
      ..text("}"),
    )
    ..child_el(
      @core.html_el("script")
      ..id("m02-script-raw")
      ..attr("type", "application/json")
      ..text("{\"n\":")
      ..rx_text(script_val)
      ..text("}"),
    )
    .to_view()

  let ssr_rc = @ssr.render_to_string(rt, rc_raw_view) catch {
    _ => abort("unexpected SsrError in M-02 RCDATA/RAWTEXT test")
  }
  app.set_inner_html(ssr_rc.html)
  let orig_t_single = @dom.get_element_by_id("m02-title-single").unwrap()
  let orig_t_single_txt = orig_t_single.as_node().first_child().unwrap()
  let orig_t_multi = @dom.get_element_by_id("m02-title-multi").unwrap()
  let orig_t_multi_txt = orig_t_multi.as_node().first_child().unwrap()
  let orig_style = @dom.get_element_by_id("m02-style-raw").unwrap()
  let orig_style_txt = orig_style.as_node().first_child().unwrap()
  let orig_script = @dom.get_element_by_id("m02-script-raw").unwrap()
  let orig_script_txt = orig_script.as_node().first_child().unwrap()

  let m_rc : Array[@hydration.HydrationMismatch] = []
  let root_rc = @hydration.hydrate_root(
    rt,
    app,
    rc_raw_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_rc.push(m) }),
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: 0 mismatches",
    format_mismatches(m_rc),
    "",
  )
  r.check(
    "m02 rcdata/rawtext: element & first text identity preserved",
    orig_t_single.same_element(
      @dom.get_element_by_id("m02-title-single").unwrap(),
    ) &&
    orig_t_single_txt.same_node(orig_t_single.as_node().first_child().unwrap()) &&
    orig_t_multi.same_element(
      @dom.get_element_by_id("m02-title-multi").unwrap(),
    ) &&
    orig_t_multi_txt.same_node(orig_t_multi.as_node().first_child().unwrap()) &&
    orig_style.same_element(@dom.get_element_by_id("m02-style-raw").unwrap()) &&
    orig_style_txt.same_node(orig_style.as_node().first_child().unwrap()) &&
    orig_script.same_element(@dom.get_element_by_id("m02-script-raw").unwrap()) &&
    orig_script_txt.same_node(orig_script.as_node().first_child().unwrap()),
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: composite title initial",
    orig_t_multi.as_node().text_content(),
    "Site: Home[v1][ssr]!",
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: style initial",
    orig_style.as_node().text_content(),
    ".m02-k{color:red}",
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: script initial",
    orig_script.as_node().text_content(),
    "{\"n\":42}",
  )

  title_page.set("Docs")
  title_tags.push("[live]")
  style_color.set("blue")
  script_val.set("99")
  r.check_eq_str(
    "m02 rcdata/rawtext: single title updated in place",
    orig_t_single_txt.node_value(),
    "Docs",
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: composite title updated with rx_list push",
    orig_t_multi.as_node().text_content(),
    "Site: Docs[v1][ssr][live]!",
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: style updated live",
    orig_style.as_node().text_content(),
    ".m02-k{color:blue}",
  )
  r.check_eq_str(
    "m02 rcdata/rawtext: script updated live",
    orig_script.as_node().text_content(),
    "{\"n\":99}",
  )

  // RAWTEXT terminator guard rejects </script> and leaves @delta clean.
  let bad_raw_caught = Ref(false)
  let _ = @ssr.render_to_string(
    rt,
    @core.html_el("script")..text("var x = '</script>';").to_view(),
  ) catch {
    @ssr.SsrError::RawTextTerminator(tag~, ..) => {
      bad_raw_caught.val = tag == "script"
      { html: "", styles: "", portals: Map([]), }
    }
    _ => { html: "", styles: "", portals: Map([]), }
  }
  r.check(
    "m02 rcdata/rawtext: RAWTEXT terminator guard fired",
    bad_raw_caught.val,
  )

  root_rc.destroy()
  title_page.dispose()
  title_tags.dispose()
  style_color.dispose()
  script_val.dispose()
  r.check_clean("m02 rcdata/rawtext: dual diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_fragment_static_array_and_function_host(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Element-flattened Fragment vs Host-slot Fragment (root & nested) + StaticArray.
  let frag_msg = @delta.atom(rt, "frag-a")
  let arr_msg = @delta.atom(rt, "arr-a")
  let root_frag_view = @core.fragment([
    @core.div()
    ..id("m02-frag-el")
    ..child(
      @core.fragment([
        @core.span()..id("m02-flat-1")..text("f1").to_view(),
        @core.span()..id("m02-flat-2")..rx_text(frag_msg).to_view(),
      ]),
    )
    .to_view(),
    @core.empty(),
    @core.atom_text(frag_msg),
    @core.static_array([
      @core.text("sa-t1"),
      @core.bool_text(false),
      @core.span()..id("m02-sa-el")..rx_text(arr_msg).to_view(),
      @core.empty(),
      @core.static_array([]),
    ]),
  ])

  let ssr_frag = @ssr.render_to_string(rt, root_frag_view) catch {
    _ => abort("unexpected SsrError in M-02 Fragment/StaticArray test")
  }
  r.check(
    "m02 frag/array: root fragment starts with <!--fragment start-->",
    ssr_frag.html.has_prefix("<!--fragment start-->"),
  )
  app.set_inner_html(ssr_frag.html)
  let orig_frag_el = @dom.get_element_by_id("m02-frag-el").unwrap()
  let orig_flat_1 = @dom.get_element_by_id("m02-flat-1").unwrap()
  let orig_flat_2 = @dom.get_element_by_id("m02-flat-2").unwrap()
  let orig_sa_el = @dom.get_element_by_id("m02-sa-el").unwrap()
  let orig_sa_el_txt = orig_sa_el.as_node().child_nodes()[1]

  let m_frag : Array[@hydration.HydrationMismatch] = []
  let root_frag = @hydration.hydrate_root(
    rt,
    app,
    root_frag_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_frag.push(m) }),
  )
  r.check_eq_str("m02 frag/array: 0 mismatches", format_mismatches(m_frag), "")
  r.check(
    "m02 frag/array: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "m02 frag/array: element-flattened fragment has zero <!--fragment start--> inside div",
    !has_comment_with_data(orig_frag_el.as_node(), "fragment start"),
  )
  r.check(
    "m02 frag/array: 100% element & text identity preserved",
    orig_frag_el.same_element(@dom.get_element_by_id("m02-frag-el").unwrap()) &&
    orig_flat_1.same_element(@dom.get_element_by_id("m02-flat-1").unwrap()) &&
    orig_flat_2.same_element(@dom.get_element_by_id("m02-flat-2").unwrap()) &&
    orig_sa_el.same_element(@dom.get_element_by_id("m02-sa-el").unwrap()) &&
    orig_sa_el_txt.same_node(orig_sa_el.as_node().first_child().unwrap()),
  )
  r.check_eq_str(
    "m02 frag/array: initial textContent",
    app.as_node().text_content(),
    "f1frag-afrag-asa-t1arr-a",
  )

  frag_msg.set("frag-b")
  arr_msg.set("arr-b")
  r.check_eq_str(
    "m02 frag/array: reactive textContent updated",
    app.as_node().text_content(),
    "f1frag-bfrag-bsa-t1arr-b",
  )
  r.check(
    "m02 frag/array: StaticArray text updated in place",
    orig_sa_el_txt.same_node(orig_sa_el.as_node().first_child().unwrap()),
  )

  root_frag.destroy()
  r.check_eq_int(
    "m02 frag/array: app empty after destroy",
    app.as_node().child_count(),
    0,
  )
  frag_msg.dispose()
  arr_msg.dispose()
  r.check_clean("m02 frag/array: dual diagnostics clean", rt)

  // 2. FunctionHost dual paths (Element parent + Host-slot parent):
  //    - Text fast path: in-place reuse -> struct -> struct -> back to text -> BoolText
  //    - Structural initial path in Element parent -> text -> text reuse -> Fragment -> Empty
  //    - show() toggling + Context replay on branch switch
  let theme : @core.Context[String] = @core.create_context("light")
  let mode_el_txt = @delta.atom(rt, "t1")
  let mode_el_struct = @delta.atom(rt, "el1")
  let mode_slot = @delta.atom(rt, "st1")
  let show_flag = @delta.atom(rt, false)

  let fn_view = theme.provide(
    "ocean",
    @core.div()
    ..id("m02-fn-root")
    ..child_el(
      @core.div()
      ..id("m02-fn-el-txt")
      ..dynamic(fn() {
        let m = mode_el_txt.get()
        if m == "t1" {
          @core.text("hello-1")
        } else if m == "t2" {
          @core.text("hello-2")
        } else if m == "span" {
          @core.span()
          ..id("m02-fn-s1")
          ..text("as-span:" + theme.get())
          .to_view()
        } else if m == "p" {
          @core.p()..id("m02-fn-p1")..text("as-p").to_view()
        } else if m == "t3" {
          @core.text("back-text")
        } else {
          @core.bool_text(false)
        }
      }),
    )
    ..child_el(
      @core.div()
      ..id("m02-fn-el-struct")
      ..dynamic(fn() {
        let m = mode_el_struct.get()
        if m == "el1" {
          @core.em()..id("m02-fn-em")..text("init-struct").to_view()
        } else if m == "txt1" {
          @core.text("now-txt-1")
        } else if m == "txt2" {
          @core.text("now-txt-2")
        } else if m == "frag" {
          @core.fragment([
            @core.span()..text("fa").to_view(),
            @core.span()..text("fb").to_view(),
          ])
        } else {
          @core.empty()
        }
      }),
    )
    ..child(
      @core.component(name="SlotFnHost", fn(_ctx) {
        @core.dynamic(fn() {
          let m = mode_slot.get()
          if m == "st1" {
            @core.text("slot-1")
          } else if m == "st2" {
            @core.text("slot-2")
          } else if m == "el" {
            @core.strong()
            ..id("m02-slot-b")
            ..text("slot-b:" + theme.get())
            .to_view()
          } else {
            @core.text("slot-3")
          }
        })
      }),
    )
    ..child(
      @core.show(fn() { show_flag.get() }, fn() {
        @core.div()..id("m02-shown")..text("visible:" + theme.get()).to_view()
      }),
    )
    .to_view(),
  )

  let ssr_fn = @ssr.render_to_string(rt, fn_view) catch {
    _ => abort("unexpected SsrError in M-02 FunctionHost test")
  }
  app.set_inner_html(ssr_fn.html)
  let orig_el_txt_box = @dom.get_element_by_id("m02-fn-el-txt").unwrap()
  let orig_el_txt_node = orig_el_txt_box.as_node().child_nodes()[1]
  let orig_em = @dom.get_element_by_id("m02-fn-em").unwrap()
  let orig_fn_root = @dom.get_element_by_id("m02-fn-root").unwrap()
  // In m02-fn-root: child 0 = div#m02-fn-el-txt, child 1 = div#m02-fn-el-struct,
  // followed by `<!--facet:c--><!--facet:t-->slot-1<!--facet:/t--><!--unhandledChild-->`.
  let orig_slot_txt = first_text_child(orig_fn_root.as_node())
    .unwrap()
    .as_node()

  let m_fn : Array[@hydration.HydrationMismatch] = []
  let root_fn = @hydration.hydrate_root(
    rt,
    app,
    fn_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_fn.push(m) }),
  )
  r.check_eq_str("m02 fn host: 0 mismatches", format_mismatches(m_fn), "")
  r.check(
    "m02 fn host: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "m02 fn host: element-parent text & structural & slot text identity preserved",
    orig_el_txt_node.same_node(orig_el_txt_box.as_node().first_child().unwrap()) &&
    orig_em.same_element(@dom.get_element_by_id("m02-fn-em").unwrap()) &&
    orig_slot_txt.same_node(orig_fn_root.as_node().child_nodes()[2]),
  )

  // Text fast path: in-place reuse!
  mode_el_txt.set("t2")
  r.check(
    "m02 fn host: element-parent text updated in place (same_node)",
    orig_el_txt_node.same_node(orig_el_txt_box.as_node().first_child().unwrap()) &&
    orig_el_txt_node.node_value() == "hello-2",
  )
  // Text -> structure (with Context replay) -> structure -> back to text (reusing optimistic DomText!) -> BoolText
  mode_el_txt.set("span")
  r.check_eq_str(
    "m02 fn host: text->span with context replay",
    @dom.get_element_by_id("m02-fn-s1").unwrap().as_node().text_content(),
    "as-span:ocean",
  )
  mode_el_txt.set("p")
  r.check(
    "m02 fn host: span->p switched cleanly",
    @dom.get_element_by_id("m02-fn-s1") is None &&
    @dom.get_element_by_id("m02-fn-p1").unwrap().as_node().text_content() ==
    "as-p",
  )
  mode_el_txt.set("t3")
  r.check(
    "m02 fn host: p->text reuses original optimistic DomText node",
    orig_el_txt_node.same_node(orig_el_txt_box.as_node().first_child().unwrap()) &&
    orig_el_txt_node.node_value() == "back-text",
  )
  mode_el_txt.set("bool")
  r.check_eq_str(
    "m02 fn host: BoolText(false) renders empty string",
    orig_el_txt_box.as_node().text_content(),
    "",
  )

  // Structural initial path -> text -> in-place text reuse -> Fragment -> Empty.
  let el_struct_box = @dom.get_element_by_id("m02-fn-el-struct").unwrap()
  mode_el_struct.set("txt1")
  let struct_txt = el_struct_box.as_node().first_child().unwrap()
  r.check_eq_str(
    "m02 fn host: struct->txt1",
    el_struct_box.as_node().text_content(),
    "now-txt-1",
  )
  mode_el_struct.set("txt2")
  r.check(
    "m02 fn host: txt1->txt2 reuses same DomText",
    struct_txt.same_node(el_struct_box.as_node().first_child().unwrap()) &&
    struct_txt.node_value() == "now-txt-2",
  )
  mode_el_struct.set("frag")
  r.check_eq_str(
    "m02 fn host: txt2->fragment",
    el_struct_box.as_node().text_content(),
    "fafb",
  )
  mode_el_struct.set("empty")
  r.check_eq_str(
    "m02 fn host: fragment->empty",
    el_struct_box.as_node().text_content(),
    "",
  )

  // Host-slot FunctionHost text reuse -> element -> back to text.
  mode_slot.set("st2")
  r.check(
    "m02 fn host: slot text updated in place (same_node)",
    orig_slot_txt.same_node(orig_fn_root.as_node().child_nodes()[2]) &&
    orig_slot_txt.node_value() == "slot-2",
  )
  mode_slot.set("el")
  r.check_eq_str(
    "m02 fn host: slot text->element with context replay",
    @dom.get_element_by_id("m02-slot-b").unwrap().as_node().text_content(),
    "slot-b:ocean",
  )
  mode_slot.set("st3")
  r.check(
    "m02 fn host: slot element->text",
    @dom.get_element_by_id("m02-slot-b") is None &&
    orig_fn_root.as_node().text_content().contains("slot-3"),
  )

  // show() false -> true -> false.
  r.check(
    "m02 fn host: show initially false",
    @dom.get_element_by_id("m02-shown") is None,
  )
  show_flag.set(true)
  r.check_eq_str(
    "m02 fn host: show toggled true with context",
    @dom.get_element_by_id("m02-shown").unwrap().as_node().text_content(),
    "visible:ocean",
  )
  show_flag.set(false)
  r.check(
    "m02 fn host: show toggled back to false",
    @dom.get_element_by_id("m02-shown") is None,
  )

  root_fn.destroy()
  r.check_eq_int(
    "m02 fn host: app empty after destroy",
    app.as_node().child_count(),
    0,
  )
  mode_el_txt.dispose()
  mode_el_struct.dispose()
  mode_slot.dispose()
  show_flag.dispose()
  r.check_clean("m02 fn host: dual diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_rx_list_compact_non_element_nested_and_table(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Single-element rows via rx_list, rx_list_indexed, rx_list_views:
  //    100% CompactElementHost, 0 <!--rx list item-->, identity preserved across reorder.
  let items = @delta.rx_list(rt, ["a", "b", "c", "d"])
  let idx_items = @delta.rx_list(rt, ["x", "y", "z"])
  let view_items = @delta.rx_list(rt, [
    @core.li()..id("m02-v-0")..text("v0").to_view(),
    @core.li()..id("m02-v-1")..text("v1").to_view(),
  ])

  let compact_view = @core.div()
    ..id("m02-compact-wrap")
    ..child_el(
      @core.ul()
      ..id("m02-ul-plain")
      ..rx_list(items, fn(s) {
        @core.li()..id("m02-li-" + s)..text(s).to_view()
      }),
    )
    ..child_el(
      @core.ul()
      ..id("m02-ul-idx")
      ..rx_list_indexed(idx_items, fn(s, idx) {
        @core.li()
        ..id("m02-idx-" + s)
        ..text(s + ":")
        ..rx_text_int(idx)
        .to_view()
      }),
    )
    ..child_el(
      @core.ul()..id("m02-ul-views")..child(@core.rx_list_views(view_items)),
    )
    .to_view()

  let ssr_compact = @ssr.render_to_string(rt, compact_view) catch {
    _ => abort("unexpected SsrError in M-02 CompactElementHost RxList test")
  }
  r.check(
    "m02 rx_list compact: SSR emits zero <!--rx list item-->",
    !ssr_compact.html.contains("<!--rx list item-->"),
  )
  app.set_inner_html(ssr_compact.html)
  let orig_a = @dom.get_element_by_id("m02-li-a").unwrap()
  let orig_b = @dom.get_element_by_id("m02-li-b").unwrap()
  let orig_c = @dom.get_element_by_id("m02-li-c").unwrap()
  let orig_d = @dom.get_element_by_id("m02-li-d").unwrap()
  let orig_x = @dom.get_element_by_id("m02-idx-x").unwrap()
  let orig_y = @dom.get_element_by_id("m02-idx-y").unwrap()
  let orig_z = @dom.get_element_by_id("m02-idx-z").unwrap()
  let orig_v0 = @dom.get_element_by_id("m02-v-0").unwrap()
  let orig_v1 = @dom.get_element_by_id("m02-v-1").unwrap()

  let m_compact : Array[@hydration.HydrationMismatch] = []
  let inv_errors : Array[String] = []
  let root_compact = @hydration.hydrate_root(
    rt,
    app,
    compact_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      m_compact.push(m)
    }),
  )
  ignore(root_compact.on_error(fn(e) { inv_errors.push(e) }))

  r.check_eq_str(
    "m02 rx_list compact: 0 mismatches",
    format_mismatches(m_compact),
    "",
  )
  r.check(
    "m02 rx_list compact: zero <!--rx list item--> comments in DOM",
    !has_comment_with_data(app.as_node(), "rx list item"),
  )
  r.check(
    "m02 rx_list compact: 100% row element identity preserved",
    orig_a.same_element(@dom.get_element_by_id("m02-li-a").unwrap()) &&
    orig_b.same_element(@dom.get_element_by_id("m02-li-b").unwrap()) &&
    orig_c.same_element(@dom.get_element_by_id("m02-li-c").unwrap()) &&
    orig_d.same_element(@dom.get_element_by_id("m02-li-d").unwrap()) &&
    orig_x.same_element(@dom.get_element_by_id("m02-idx-x").unwrap()) &&
    orig_y.same_element(@dom.get_element_by_id("m02-idx-y").unwrap()) &&
    orig_z.same_element(@dom.get_element_by_id("m02-idx-z").unwrap()) &&
    orig_v0.same_element(@dom.get_element_by_id("m02-v-0").unwrap()) &&
    orig_v1.same_element(@dom.get_element_by_id("m02-v-1").unwrap()),
  )
  r.check_eq_int(
    "m02 rx_list compact: active CompactElementHost == total row count (9)",
    @core.get_retained_diagnostics(rt).active_hosts_of(
      @core.HostKind::CompactElementHost,
    ),
    9,
  )

  // Mutate: push, splice, set_at, reorder (LIS preserves identity!), replace_all, clear.
  let ul_plain = @dom.get_element_by_id("m02-ul-plain").unwrap()
  let ul_idx = @dom.get_element_by_id("m02-ul-idx").unwrap()
  let ul_views = @dom.get_element_by_id("m02-ul-views").unwrap()

  items.push("e")
  r.check_eq_str(
    "m02 rx_list compact: push",
    collect_child_texts(ul_plain),
    "a,b,c,d,e",
  )
  // Reorder [a, b, c, d, e] -> [e, a, d, b, c] via reposition (emits ListPatch::Reorder)
  items.reposition(4, 0) // [e, a, b, c, d]
  items.reposition(4, 2) // [e, a, d, b, c]
  r.check_eq_str(
    "m02 rx_list compact: reorder DOM order",
    collect_child_texts(ul_plain),
    "e,a,d,b,c",
  )
  r.check(
    "m02 rx_list compact: reorder preserved all hydrated row identities",
    orig_a.same_element(@dom.get_element_by_id("m02-li-a").unwrap()) &&
    orig_b.same_element(@dom.get_element_by_id("m02-li-b").unwrap()) &&
    orig_c.same_element(@dom.get_element_by_id("m02-li-c").unwrap()) &&
    orig_d.same_element(@dom.get_element_by_id("m02-li-d").unwrap()),
  )
  ignore(items.splice(1, 2, inserted=["m"])) // [e, m, b, c]
  r.check_eq_str(
    "m02 rx_list compact: splice replace",
    collect_child_texts(ul_plain),
    "e,m,b,c",
  )
  items.set(0, "E")
  r.check_eq_str(
    "m02 rx_list compact: set_at",
    collect_child_texts(ul_plain),
    "E,m,b,c",
  )
  items.replace_data(["p", "q"])
  r.check_eq_str(
    "m02 rx_list compact: replace_all",
    collect_child_texts(ul_plain),
    "p,q",
  )
  items.clear()
  r.check_eq_str(
    "m02 rx_list compact: clear",
    collect_child_texts(ul_plain),
    "",
  )
  items.push("after-clear")
  r.check_eq_str(
    "m02 rx_list compact: push after clear",
    collect_child_texts(ul_plain),
    "after-clear",
  )

  // Indexed list reorder & splice syncs index atoms while preserving element identity.
  idx_items.reposition(2, 0) // [z, x, y]
  r.check_eq_str(
    "m02 rx_list indexed: reorder updated index atoms",
    collect_child_texts(ul_idx),
    "z:0,x:1,y:2",
  )
  r.check(
    "m02 rx_list indexed: reorder preserved element identities",
    orig_x.same_element(@dom.get_element_by_id("m02-idx-x").unwrap()) &&
    orig_y.same_element(@dom.get_element_by_id("m02-idx-y").unwrap()) &&
    orig_z.same_element(@dom.get_element_by_id("m02-idx-z").unwrap()),
  )
  ignore(idx_items.splice(1, 1)) // [z, y]
  r.check_eq_str(
    "m02 rx_list indexed: splice shifted tail index atoms",
    collect_child_texts(ul_idx),
    "z:0,y:1",
  )

  // rx_list_views push & clear.
  view_items.push(@core.li()..id("m02-v-2")..text("v2").to_view())
  r.check_eq_str(
    "m02 rx_list views: push",
    collect_child_texts(ul_views),
    "v0,v1,v2",
  )
  r.check_eq_int(
    "m02 rx_list compact: zero dev invariant errors",
    inv_errors.length(),
    0,
  )

  root_compact.destroy()
  items.dispose()
  idx_items.dispose()
  view_items.dispose()
  r.check_clean("m02 rx_list compact: dual diagnostics clean", rt)

  // 2. Non-element rows (Fragment, Text, Empty, Component, Dynamic) + Nested RxList (both wrapped & direct).
  let non_el_keys = @delta.rx_list(rt, ["frag", "txt", "emp", "comp", "dyn"])
  let dyn_row_flag = @delta.atom(rt, true)
  let inner_a = @delta.rx_list(rt, ["a1", "a2"])
  let inner_b = @delta.rx_list(rt, ["b1"])
  let outer_groups = @delta.rx_list(rt, [("ga", inner_a), ("gb", inner_b)])
  let direct_nested = @delta.rx_list(rt, [inner_a, inner_b])

  let complex_list_view = @core.div()
    ..id("m02-complex-lists")
    ..child_el(
      @core.div()
      ..id("m02-non-el-box")
      ..rx_list(non_el_keys, fn(k) {
        if k == "frag" {
          @core.fragment([
            @core.span()..id("m02-fr-1")..text("F1").to_view(),
            @core.span()..id("m02-fr-2")..text("F2").to_view(),
          ])
        } else if k == "txt" {
          @core.text("|TXT|")
        } else if k == "emp" {
          @core.empty()
        } else if k == "comp" {
          @core.component(name="RowComp", fn(_ctx) {
            @core.strong()..id("m02-rc-b")..text("COMP").to_view()
          })
        } else {
          @core.dynamic(fn() {
            if dyn_row_flag.get() {
              @core.em()..id("m02-dyn-em")..text("D1").to_view()
            } else {
              @core.text("D2")
            }
          })
        }
      }),
    )
    ..child_el(
      @core.div()
      ..id("m02-nested-wrapped")
      ..rx_list(outer_groups, fn(pair) {
        let (gname, sub) = pair
        @core.section()
        ..id("m02-sec-" + gname)
        ..rx_list(sub, fn(v) {
          @core.span()..id("m02-ns-" + gname + "-" + v)..text(v).to_view()
        })
        .to_view()
      }),
    )
    ..child_el(
      @core.div()
      ..id("m02-nested-direct")
      ..rx_list(direct_nested, fn(sub) {
        @core.rx_list(sub, fn(v) { @core.html_el("i")..text(v).to_view() })
      }),
    )
    .to_view()

  let ssr_complex = @ssr.render_to_string(rt, complex_list_view) catch {
    _ => abort("unexpected SsrError in M-02 complex RxList test")
  }
  app.set_inner_html(ssr_complex.html)
  let orig_fr1 = @dom.get_element_by_id("m02-fr-1").unwrap()
  let orig_fr2 = @dom.get_element_by_id("m02-fr-2").unwrap()
  let orig_rc_b = @dom.get_element_by_id("m02-rc-b").unwrap()
  let orig_dyn_em = @dom.get_element_by_id("m02-dyn-em").unwrap()
  let orig_sec_ga = @dom.get_element_by_id("m02-sec-ga").unwrap()
  let orig_ns_a1 = @dom.get_element_by_id("m02-ns-ga-a1").unwrap()

  let m_complex : Array[@hydration.HydrationMismatch] = []
  let inv_complex : Array[String] = []
  let root_complex = @hydration.hydrate_root(
    rt,
    app,
    complex_list_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      m_complex.push(m)
    }),
  )
  ignore(root_complex.on_error(fn(e) { inv_complex.push(e) }))

  r.check_eq_str(
    "m02 rx_list non-el & nested: 0 mismatches",
    format_mismatches(m_complex),
    "",
  )
  r.check(
    "m02 rx_list non-el & nested: element identities preserved",
    orig_fr1.same_element(@dom.get_element_by_id("m02-fr-1").unwrap()) &&
    orig_fr2.same_element(@dom.get_element_by_id("m02-fr-2").unwrap()) &&
    orig_rc_b.same_element(@dom.get_element_by_id("m02-rc-b").unwrap()) &&
    orig_dyn_em.same_element(@dom.get_element_by_id("m02-dyn-em").unwrap()) &&
    orig_sec_ga.same_element(@dom.get_element_by_id("m02-sec-ga").unwrap()) &&
    orig_ns_a1.same_element(@dom.get_element_by_id("m02-ns-ga-a1").unwrap()),
  )
  let non_el_box = @dom.get_element_by_id("m02-non-el-box").unwrap()
  let nested_direct_box = @dom.get_element_by_id("m02-nested-direct").unwrap()
  r.check_eq_str(
    "m02 rx_list non-el: initial textContent",
    non_el_box.as_node().text_content(),
    "F1F2|TXT|COMPD1",
  )

  // Reorder non-element rows (moves multi-node Fragment + Component + Dynamic cleanly).
  non_el_keys.reposition(0, 4) // [txt, emp, comp, dyn, frag]
  dyn_row_flag.set(false)
  r.check_eq_str(
    "m02 rx_list non-el: reorder + dynamic row switch",
    non_el_box.as_node().text_content(),
    "|TXT|COMPD2F1F2",
  )
  r.check(
    "m02 rx_list non-el: fragment & component identities preserved across reorder",
    orig_fr1.same_element(@dom.get_element_by_id("m02-fr-1").unwrap()) &&
    orig_fr2.same_element(@dom.get_element_by_id("m02-fr-2").unwrap()) &&
    orig_rc_b.same_element(@dom.get_element_by_id("m02-rc-b").unwrap()),
  )

  // Nested RxList inner + outer mutations.
  inner_a.push("a3")
  inner_a.reposition(2, 0) // [a3, a1, a2]
  r.check_eq_str(
    "m02 rx_list nested wrapped: inner push+reorder",
    orig_sec_ga.as_node().text_content(),
    "a3a1a2",
  )
  r.check_eq_str(
    "m02 rx_list nested direct: inner push+reorder",
    nested_direct_box.as_node().text_content(),
    "a3a1a2b1",
  )
  outer_groups.reposition(1, 0) // [gb, ga]
  direct_nested.reposition(1, 0) // [inner_b, inner_a]
  r.check_eq_str(
    "m02 rx_list nested direct: outer reorder",
    nested_direct_box.as_node().text_content(),
    "b1a3a1a2",
  )
  r.check(
    "m02 rx_list nested wrapped: outer reorder preserved section & inner span identity",
    orig_sec_ga.same_element(@dom.get_element_by_id("m02-sec-ga").unwrap()) &&
    orig_ns_a1.same_element(@dom.get_element_by_id("m02-ns-ga-a1").unwrap()),
  )
  r.check_eq_int(
    "m02 rx_list non-el & nested: zero dev invariant errors",
    inv_complex.length(),
    0,
  )

  root_complex.destroy()
  non_el_keys.dispose()
  dyn_row_flag.dispose()
  outer_groups.dispose()
  direct_nested.dispose()
  inner_a.dispose()
  inner_b.dispose()
  r.check_clean("m02 rx_list non-el & nested: dual diagnostics clean", rt)

  // 3. <table> implicit <tbody> avoidance (R-04 retirement!):
  //    - Bare RxList inside <table>
  //    - Bare <tr>, Fragment/ContextProvider->RxList, Dynamic, StaticArray, empty RxList
  //    - Explicit <tbody> and <thead>+<tbody>
  let tbl_rows = @delta.rx_list(rt, ["r1", "r2", "r3"])
  let tbl_empty = @delta.rx_list(rt, ([] : Array[String]))
  let tbl_ctx : @core.Context[String] = @core.create_context("def")
  let tbl_dyn = @delta.atom(rt, true)
  let tbl_explicit_rows = @delta.rx_list(rt, ["e1", "e2"])

  let table_view = @core.div()
    ..id("m02-tables")
    ..child_el(
      @core.table()
      ..id("m02-tbl-bare-list")
      ..rx_list(tbl_rows, fn(k) {
        @core.tr()
        ..id("m02-tr-" + k)
        ..child_el(@core.td()..id("m02-td-" + k)..text(k))
        .to_view()
      }),
    )
    ..child_el(
      @core.table()
      ..id("m02-tbl-penetrate")
      ..child(
        tbl_ctx.provide(
          "ctx",
          @core.fragment([
            @core.tr()
            ..id("m02-tr-bare")
            ..child_el(@core.td()..text("bare"))
            .to_view(),
            @core.dynamic(fn() {
              if tbl_dyn.get() {
                @core.tr()
                ..id("m02-tr-dyn")
                ..child_el(@core.td()..text(tbl_ctx.get()))
                .to_view()
              } else {
                @core.empty()
              }
            }),
            @core.static_array([
              @core.tr()
              ..id("m02-tr-sa")
              ..child_el(@core.td()..text("sa"))
              .to_view(),
            ]),
          ]),
        ),
      ),
    )
    ..child_el(
      @core.table()
      ..id("m02-tbl-empty")
      ..rx_list(tbl_empty, fn(k) {
        @core.tr()..id("m02-etr-" + k)..child_el(@core.td()..text(k)).to_view()
      }),
    )
    ..child_el(
      @core.table()
      ..id("m02-tbl-explicit")
      ..child_el(
        @core.thead()
        ..id("m02-thead")
        ..child_el(@core.tr()..child_el(@core.th()..text("Head"))),
      )
      ..child_el(
        @core.tbody()
        ..id("m02-tbody-exp")
        ..rx_list(tbl_explicit_rows, fn(k) {
          @core.tr()
          ..id("m02-exptr-" + k)
          ..child_el(@core.td()..text(k))
          .to_view()
        }),
      ),
    )
    .to_view()

  let ssr_tbl = @ssr.render_to_string(rt, table_view) catch {
    _ => abort("unexpected SsrError in M-02 table test")
  }
  app.set_inner_html(ssr_tbl.html)

  let orig_tbl1 = @dom.get_element_by_id("m02-tbl-bare-list").unwrap()
  let orig_tbody1 = orig_tbl1.query_selector("tbody").unwrap()
  let orig_tr1 = @dom.get_element_by_id("m02-tr-r1").unwrap()
  let orig_tr2 = @dom.get_element_by_id("m02-tr-r2").unwrap()
  let orig_tr3 = @dom.get_element_by_id("m02-tr-r3").unwrap()
  let orig_td1 = @dom.get_element_by_id("m02-td-r1").unwrap()
  let orig_tbl_pen = @dom.get_element_by_id("m02-tbl-penetrate").unwrap()
  let orig_tbody_pen = orig_tbl_pen.query_selector("tbody").unwrap()
  let orig_tr_bare = @dom.get_element_by_id("m02-tr-bare").unwrap()
  let orig_tbl_emp = @dom.get_element_by_id("m02-tbl-empty").unwrap()
  let orig_tbody_emp = orig_tbl_emp.query_selector("tbody").unwrap()
  let orig_thead = @dom.get_element_by_id("m02-thead").unwrap()
  let orig_tbody_exp = @dom.get_element_by_id("m02-tbody-exp").unwrap()
  let orig_exptr1 = @dom.get_element_by_id("m02-exptr-e1").unwrap()

  let m_tbl : Array[@hydration.HydrationMismatch] = []
  let inv_tbl : Array[String] = []
  let root_tbl = @hydration.hydrate_root(
    rt,
    app,
    table_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_tbl.push(m) }),
  )
  ignore(root_tbl.on_error(fn(e) { inv_tbl.push(e) }))

  r.check_eq_str("m02 table: 0 mismatches", format_mismatches(m_tbl), "")
  r.check(
    "m02 table: 100% table/tbody/thead/tr/td identity preserved",
    orig_tbl1.same_element(@dom.get_element_by_id("m02-tbl-bare-list").unwrap()) &&
    orig_tbody1.same_element(orig_tbl1.query_selector("tbody").unwrap()) &&
    orig_tr1.same_element(@dom.get_element_by_id("m02-tr-r1").unwrap()) &&
    orig_tr2.same_element(@dom.get_element_by_id("m02-tr-r2").unwrap()) &&
    orig_tr3.same_element(@dom.get_element_by_id("m02-tr-r3").unwrap()) &&
    orig_td1.same_element(@dom.get_element_by_id("m02-td-r1").unwrap()) &&
    orig_tbody_pen.same_element(orig_tbl_pen.query_selector("tbody").unwrap()) &&
    orig_tr_bare.same_element(@dom.get_element_by_id("m02-tr-bare").unwrap()) &&
    orig_tbody_emp.same_element(orig_tbl_emp.query_selector("tbody").unwrap()) &&
    orig_thead.same_element(@dom.get_element_by_id("m02-thead").unwrap()) &&
    orig_tbody_exp.same_element(
      @dom.get_element_by_id("m02-tbody-exp").unwrap(),
    ) &&
    orig_exptr1.same_element(@dom.get_element_by_id("m02-exptr-e1").unwrap()),
  )
  // CompactElementHost count: 3 (tbl_rows) + 0 (tbl_empty) + 2 (tbl_explicit_rows) = 5!
  r.check_eq_int(
    "m02 table: active CompactElementHost == 5",
    @core.get_retained_diagnostics(rt).active_hosts_of(
      @core.HostKind::CompactElementHost,
    ),
    5,
  )

  // Mutate bare-list table: push, splice, reorder, clear, push -> all inside orig_tbody1!
  tbl_rows.push("r4")
  let tr4 = @dom.get_element_by_id("m02-tr-r4").unwrap()
  r.check(
    "m02 table: pushed <tr> lands inside orig_tbody1",
    tr4.as_node().parent_element().unwrap().same_element(orig_tbody1),
  )
  tbl_rows.reposition(3, 0) // [r4, r1, r2, r3]
  ignore(tbl_rows.splice(2, 1)) // [r4, r1, r3]
  r.check_eq_str(
    "m02 table: reorder+splice inside tbody",
    collect_child_texts(orig_tbody1),
    "r4,r1,r3",
  )
  r.check(
    "m02 table: reordered tr1 & tr3 preserved identity",
    orig_tr1.same_element(@dom.get_element_by_id("m02-tr-r1").unwrap()) &&
    orig_tr3.same_element(@dom.get_element_by_id("m02-tr-r3").unwrap()),
  )
  tbl_rows.clear()
  r.check_eq_str(
    "m02 table: clear emptied tbody rows",
    collect_child_texts(orig_tbody1),
    "",
  )
  tbl_rows.push("r5")
  r.check(
    "m02 table: push after clear lands inside orig_tbody1",
    @dom.get_element_by_id("m02-tr-r5")
    .unwrap()
    .as_node()
    .parent_element()
    .unwrap()
    .same_element(orig_tbody1),
  )

  // Empty bare-list table push lands inside orig_tbody_emp!
  tbl_empty.push("first")
  r.check(
    "m02 table: empty table push lands inside orig_tbody_emp",
    @dom.get_element_by_id("m02-etr-first")
    .unwrap()
    .as_node()
    .parent_element()
    .unwrap()
    .same_element(orig_tbody_emp),
  )

  // Dynamic row inside penetrate table toggle.
  tbl_dyn.set(false)
  r.check(
    "m02 table: dynamic tr removed cleanly",
    @dom.get_element_by_id("m02-tr-dyn") is None,
  )

  // Explicit tbody table push & reorder.
  tbl_explicit_rows.push("e3")
  tbl_explicit_rows.reposition(2, 0)
  r.check_eq_str(
    "m02 table: explicit tbody push+reorder",
    collect_child_texts(orig_tbody_exp),
    "e3,e1,e2",
  )
  r.check_eq_int("m02 table: zero dev invariant errors", inv_tbl.length(), 0)

  root_tbl.destroy()
  tbl_rows.dispose()
  tbl_empty.dispose()
  tbl_dyn.dispose()
  tbl_explicit_rows.dispose()
  r.check_clean("m02 table: dual diagnostics clean", rt)

  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_reusable_cross_parent_and_lazy_async(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. ReusableHost: standalone & component-owned, SSR -> hydrate -> mutate input ->
  //    cross-parent move (FunctionHost & temporary park & RxList) -> preserve identity,
  //    input value, ref, event listener, reactive bindings -> destroy clean.
  let re_clicks = Ref(0)
  let re_label = @delta.atom(rt, "re-v1")
  let re_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let side = @delta.atom(rt, "a")
  let comp_re_slot = @delta.atom(rt, true)

  let standalone_handle = @core.create_reusable(
    @core.div()
    ..id("m02-re-card")
    ..ref_el(re_ref)
    ..on_click(fn(_) { re_clicks.val = re_clicks.val + 1 })
    ..child_el(@core.span()..id("m02-re-lbl")..rx_text(re_label))
    ..child_el(
      @core.input()..id("m02-re-in")..input_type("text")..value("init"),
    )
    .to_view(),
  )

  let comp_re_view = @core.component(name="OwnedReusableComp", fn(ctx) {
    let owned = ctx.reusable(
      @core.input()
      ..id("m02-owned-in")
      ..input_type("text")
      ..value("own-init")
      .to_view(),
    )
    @core.dynamic(fn() {
      if comp_re_slot.get() {
        @core.div()..id("m02-own-a")..child(owned.view()).to_view()
      } else {
        @core.section()..id("m02-own-b")..child(owned.view()).to_view()
      }
    })
  })

  let re_view = @core.div()
    ..id("m02-re-root")
    ..dynamic(fn() {
      let s = side.get()
      if s == "a" {
        @core.div()..id("m02-slot-a")..child(standalone_handle.view()).to_view()
      } else if s == "b" {
        @core.section()
        ..id("m02-slot-b")
        ..child(standalone_handle.view())
        .to_view()
      } else {
        @core.empty()
      }
    })
    ..child(comp_re_view)
    .to_view()

  let ssr_re = @ssr.render_to_string(rt, re_view) catch {
    _ => abort("unexpected SsrError in M-02 Reusable test")
  }
  r.check(
    "m02 reusable: SSR did not mount ReusableHandle",
    !standalone_handle.is_mounted(),
  )
  app.set_inner_html(ssr_re.html)
  let orig_card = @dom.get_element_by_id("m02-re-card").unwrap()
  let orig_in = @dom.get_element_by_id("m02-re-in").unwrap()
  let orig_own_in = @dom.get_element_by_id("m02-owned-in").unwrap()

  let m_re : Array[@hydration.HydrationMismatch] = []
  let root_re = @hydration.hydrate_root(
    rt,
    app,
    re_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_re.push(m) }),
  )
  r.check_eq_str("m02 reusable: 0 mismatches", format_mismatches(m_re), "")
  r.check(
    "m02 reusable: initial element & input identities preserved",
    orig_card.same_element(@dom.get_element_by_id("m02-re-card").unwrap()) &&
    orig_in.same_element(@dom.get_element_by_id("m02-re-in").unwrap()) &&
    orig_own_in.same_element(@dom.get_element_by_id("m02-owned-in").unwrap()),
  )
  r.check(
    "m02 reusable: ref attached to claimed card",
    match re_ref.get() {
      Some(el) => el.same_element(orig_card)
      None => false
    },
  )

  // Simulate user typing into both inputs before moving across parents.
  orig_in.set_input_value(Some("user-typed-42"))
  orig_own_in.set_input_value(Some("owned-typed-99"))
  orig_card.click()
  r.check_eq_int("m02 reusable: click before move", re_clicks.val, 1)

  // Move slot-a -> slot-b.
  side.set("b")
  comp_re_slot.set(false)
  r.check(
    "m02 reusable: moved to slot-b preserving DOM identity & input values",
    orig_card.same_element(@dom.get_element_by_id("m02-re-card").unwrap()) &&
    orig_in.same_element(@dom.get_element_by_id("m02-re-in").unwrap()) &&
    orig_in.get_input_value() == "user-typed-42" &&
    orig_card
    .as_node()
    .parent_element()
    .unwrap()
    .same_element(@dom.get_element_by_id("m02-slot-b").unwrap()) &&
    orig_own_in.same_element(@dom.get_element_by_id("m02-owned-in").unwrap()) &&
    orig_own_in.get_input_value() == "owned-typed-99" &&
    orig_own_in
    .as_node()
    .parent_element()
    .unwrap()
    .same_element(@dom.get_element_by_id("m02-own-b").unwrap()),
  )
  r.check(
    "m02 reusable: ref NOT detached during cross-parent move",
    match re_ref.get() {
      Some(el) => el.same_element(orig_card)
      None => false
    },
  )

  // Park in detached fragment (side = "none") then remount into slot-a!
  side.set("none")
  r.check(
    "m02 reusable: parked off DOM",
    @dom.get_element_by_id("m02-re-card") is None,
  )
  side.set("a")
  re_label.set("re-v2")
  orig_card.click()
  r.check(
    "m02 reusable: remounted after park preserving identity, value, events & rx",
    orig_card.same_element(@dom.get_element_by_id("m02-re-card").unwrap()) &&
    orig_in.same_element(@dom.get_element_by_id("m02-re-in").unwrap()) &&
    orig_in.get_input_value() == "user-typed-42" &&
    @dom.get_element_by_id("m02-re-lbl").unwrap().as_node().text_content() ==
    "re-v2" &&
    re_clicks.val == 2,
  )

  root_re.destroy()
  r.check(
    "m02 reusable: handle permanently destroyed",
    standalone_handle.is_destroyed(),
  )
  r.check("m02 reusable: ref detached on destroy", re_ref.get() is None)
  re_label.dispose()
  side.dispose()
  comp_re_slot.dispose()
  r.check_clean("m02 reusable: dual diagnostics clean", rt)

  // 2. LazyComponent & LazyComponentWith:
  //    A) Element fallback + Context propagation + use_effect/use_layout_effect + resolve
  let lazy_ctx : @core.Context[String] = @core.create_context("none")
  let loader_calls = Ref(0)
  let resolve_cb : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let lazy_a = @core.lazy_component(
    name="LazyA",
    fn(resolve, _reject) {
      loader_calls.val = loader_calls.val + 1
      resolve_cb.val = Some(resolve)
    },
    fallback=fn(_err) {
      @core.div()..id("m02-lazy-fb")..text("Loading A...").to_view()
    },
  )

  let lazy_a_view = lazy_ctx.provide(
    "ctx-val",
    @core.div()..id("m02-lazy-host")..child(lazy_a.view()).to_view(),
  )
  let ssr_la = @ssr.render_to_string(rt, lazy_a_view) catch {
    _ => abort("unexpected SsrError in M-02 LazyA test")
  }
  r.check(
    "m02 lazy A: SSR did NOT start loader (is_started == false)",
    !lazy_a.is_started() && loader_calls.val == 0,
  )
  app.set_inner_html(ssr_la.html)
  let orig_fb = @dom.get_element_by_id("m02-lazy-fb").unwrap()
  let orig_fb_txt = orig_fb.as_node().child_nodes()[1]

  let m_la : Array[@hydration.HydrationMismatch] = []
  let root_la = @hydration.hydrate_root(
    rt,
    app,
    lazy_a_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_la.push(m) }),
  )
  r.check_eq_str("m02 lazy A: 0 mismatches", format_mismatches(m_la), "")
  r.check(
    "m02 lazy A: fallback element & text identity preserved",
    orig_fb.same_element(@dom.get_element_by_id("m02-lazy-fb").unwrap()) &&
    orig_fb_txt.same_node(orig_fb.as_node().first_child().unwrap()),
  )
  r.check(
    "m02 lazy A: hydrate started loader exactly once",
    lazy_a.is_started() && loader_calls.val == 1,
  )

  let loaded_eff = Ref(false)
  let loaded_layout = Ref(false)
  let loaded_cleaned = Ref(false)
  let loaded_clicks = Ref(0)
  let loaded_atom = @delta.atom(rt, "ready")

  resolve_cb.val.unwrap()(fn(ctx) {
    let cval = ctx.use_context(lazy_ctx)
    ctx.use_effect(fn() {
      loaded_eff.val = true
      Some(fn() { loaded_cleaned.val = true })
    })
    ctx.use_layout_effect(fn() {
      loaded_layout.val = true
      None
    })
    @core.button()
    ..id("m02-lazy-loaded")
    ..on_click(fn(_) { loaded_clicks.val = loaded_clicks.val + 1 })
    ..text(cval + ":")
    ..rx_text(loaded_atom)
    .to_view()
  })

  let loaded_btn = @dom.get_element_by_id("m02-lazy-loaded").unwrap()
  r.check(
    "m02 lazy A: fallback replaced in place by resolved component",
    @dom.get_element_by_id("m02-lazy-fb") is None &&
    loaded_btn.as_node().text_content() == "ctx-val:ready",
  )
  r.check(
    "m02 lazy A: resolved use_effect & use_layout_effect ran",
    loaded_eff.val && loaded_layout.val,
  )
  loaded_btn.click()
  loaded_atom.set("live")
  r.check(
    "m02 lazy A: resolved click & rx binding active",
    loaded_clicks.val == 1 &&
    loaded_btn.as_node().text_content() == "ctx-val:live",
  )

  root_la.destroy()
  loaded_atom.dispose()
  r.check("m02 lazy A: resolved cleanup ran on destroy", loaded_cleaned.val)
  r.check_clean("m02 lazy A: dual diagnostics clean", rt)

  //    B) lazy_component_with[String]: Text fallback, Component fallback, & NO fallback (Empty)
  let res_txt : Ref[(((String, @core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let lazy_txt = @core.lazy_component_with(
    name="LazyTxt",
    fn(resolve, _reject) { res_txt.val = Some(resolve) },
    fallback=fn(_) { @core.text("loading-txt") },
  )
  let res_comp : Ref[
    (((String, @core.ComponentCtx) -> @core.ViewNode) -> Unit)?,
  ] = Ref(None)
  let lazy_comp = @core.lazy_component_with(
    name="LazyCompFb",
    fn(resolve, _reject) { res_comp.val = Some(resolve) },
    fallback=fn(_) {
      @core.component(name="FbSpinner", fn(_) {
        @core.span()..id("m02-spin")..text("spin").to_view()
      })
    },
  )
  let res_none : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let lazy_none = @core.lazy_component(name="LazyNone", fn(resolve, _reject) {
    res_none.val = Some(resolve)
  })

  let lazy_b_view = @core.div()
    ..id("m02-lazy-b")
    ..child_el(@core.div()..id("m02-lb-txt")..child(lazy_txt.view("world")))
    ..child_el(@core.div()..id("m02-lb-comp")..child(lazy_comp.view("ok")))
    ..child_el(@core.div()..id("m02-lb-none")..child(lazy_none.view()))
    .to_view()

  let ssr_lb = @ssr.render_to_string(rt, lazy_b_view) catch {
    _ => abort("unexpected SsrError in M-02 LazyB test")
  }
  r.check(
    "m02 lazy B: all 3 not started during SSR",
    !lazy_txt.is_started() && !lazy_comp.is_started() && !lazy_none.is_started(),
  )
  app.set_inner_html(ssr_lb.html)
  let orig_lb_txt_node = first_text_child(
      @dom.get_element_by_id("m02-lb-txt").unwrap().as_node(),
    )
    .unwrap()
    .as_node()
  let orig_spin = @dom.get_element_by_id("m02-spin").unwrap()
  let mut orig_lb_none_empty_opt : @dom.DomNode? = None
  for
    n in @dom.get_element_by_id("m02-lb-none").unwrap().as_node().child_nodes() {
    match n.as_comment() {
      Some(c) if c.data() == "empty" => {
        orig_lb_none_empty_opt = Some(n)
        break
      }
      _ => ()
    }
  }
  let orig_lb_none_empty = orig_lb_none_empty_opt.unwrap()

  let m_lb : Array[@hydration.HydrationMismatch] = []
  let root_lb = @hydration.hydrate_root(
    rt,
    app,
    lazy_b_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_lb.push(m) }),
  )
  r.check_eq_str("m02 lazy B: 0 mismatches", format_mismatches(m_lb), "")
  r.check(
    "m02 lazy B: text / component / empty fallback identities preserved",
    orig_lb_txt_node.same_node(
      @dom.get_element_by_id("m02-lb-txt")
      .unwrap()
      .as_node()
      .first_child()
      .unwrap(),
    ) &&
    orig_spin.same_element(@dom.get_element_by_id("m02-spin").unwrap()) &&
    orig_lb_none_empty.same_node(
      @dom.get_element_by_id("m02-lb-none")
      .unwrap()
      .as_node()
      .first_child()
      .unwrap(),
    ),
  )

  res_txt.val.unwrap()(fn(props, _ctx) {
    @core.span()..text("hello-" + props).to_view()
  })
  res_comp.val.unwrap()(fn(props, _ctx) {
    @core.span()..text("done-" + props).to_view()
  })
  res_none.val.unwrap()(fn(_ctx) { @core.span()..text("appeared").to_view() })
  r.check_eq_str(
    "m02 lazy B: text fallback resolved with props",
    @dom.get_element_by_id("m02-lb-txt").unwrap().as_node().text_content(),
    "hello-world",
  )
  r.check_eq_str(
    "m02 lazy B: component fallback resolved with props",
    @dom.get_element_by_id("m02-lb-comp").unwrap().as_node().text_content(),
    "done-ok",
  )
  r.check_eq_str(
    "m02 lazy B: empty fallback resolved",
    @dom.get_element_by_id("m02-lb-none").unwrap().as_node().text_content(),
    "appeared",
  )
  root_lb.destroy()
  r.check_clean("m02 lazy B: dual diagnostics clean", rt)

  //    C) Reject switches to error fallback + D) Early unmount ignores late resolve/reject.
  let rej_cb : Ref[((String) -> Unit)?] = Ref(None)
  let lazy_rej = @core.lazy_component(
    name="LazyRej",
    fn(_resolve, reject) { rej_cb.val = Some(reject) },
    fallback=fn(err) {
      match err {
        Some(e) => @core.span()..id("m02-lazy-err")..text("err:" + e).to_view()
        None => @core.span()..id("m02-lazy-wait")..text("wait").to_view()
      }
    },
  )
  let ssr_rej = @ssr.render_to_string(rt, lazy_rej.view()) catch {
    _ => abort("unexpected SsrError in M-02 LazyRej test")
  }
  app.set_inner_html(ssr_rej.html)
  let orig_wait = @dom.get_element_by_id("m02-lazy-wait").unwrap()
  let m_rej : Array[@hydration.HydrationMismatch] = []
  let root_rej = @hydration.hydrate_root(
    rt,
    app,
    lazy_rej.view(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_rej.push(m) }),
  )
  r.check_eq_str("m02 lazy reject: 0 mismatches", format_mismatches(m_rej), "")
  r.check(
    "m02 lazy reject: fallback identity preserved",
    orig_wait.same_element(@dom.get_element_by_id("m02-lazy-wait").unwrap()),
  )
  rej_cb.val.unwrap()("net-500")
  r.check_eq_str(
    "m02 lazy reject: error fallback rendered",
    @dom.get_element_by_id("m02-lazy-err").unwrap().as_node().text_content(),
    "err:net-500",
  )
  root_rej.destroy()
  r.check_clean("m02 lazy reject: dual diagnostics clean", rt)

  // Early unmount before resolve/reject.
  let late_res : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let late_rej : Ref[((String) -> Unit)?] = Ref(None)
  let lazy_early = @core.lazy_component(
    name="LazyEarly",
    fn(resolve, reject) {
      late_res.val = Some(resolve)
      late_rej.val = Some(reject)
    },
    fallback=fn(_) { @core.span()..text("early").to_view() },
  )
  let ssr_early = @ssr.render_to_string(rt, lazy_early.view()) catch {
    _ => abort("unexpected SsrError in M-02 LazyEarly test")
  }
  app.set_inner_html(ssr_early.html)
  let root_early = @hydration.hydrate_root(rt, app, lazy_early.view())
  root_early.destroy()
  r.check_clean("m02 lazy early unmount: clean before late settle", rt)
  let late_mounted = Ref(false)
  late_res.val.unwrap()(fn(_ctx) {
    late_mounted.val = true
    @core.div()..text("ghost").to_view()
  })
  late_rej.val.unwrap()("ignored")
  r.check(
    "m02 lazy early unmount: late resolve/reject caused zero mount & zero DOM writes",
    !late_mounted.val && app.as_node().child_count() == 0,
  )
  r.check_clean("m02 lazy early unmount: clean after late settle", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_reentrant_self_destroy_all_hosts(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // --- Claim-time synchronous root.destroy() ---

  let r1b_box : Ref[@core.Root?] = Ref(None)
  let c1b_cleaned = Ref(false)
  let v1b = @core.div()
    ..id("m02-sd-1b")
    ..child(
      @core.component(name="SDCompLayout", fn(ctx) {
        ctx.on_cleanup(fn() { c1b_cleaned.val = true })
        ctx.use_layout_effect(fn() {
          match r1b_box.val {
            Some(rt_root) => rt_root.destroy()
            None => ()
          }
          None
        })
        @core.span()..text("kill-layout").to_view()
      }),
    )
    ..child_el(@core.p()..text("sib"))
    .to_view()
  let ssr1b = @ssr.render_to_string(rt, v1b) catch {
    _ => abort("unexpected SsrError in M-02 self-destroy 1b")
  }

  // Claim-time 1: ComponentHost + unclaimed sibling self-destroy during hydrate_with_context!
  let sd1_portal = @dom.create_element("div")
  sd1_portal.set_attribute("id", "m02-sd1-p")
  portal_root.as_node().append_child(sd1_portal.as_node())
  let sd1_ref : @core.Ref[@core.Root] = @core.create_ref()
  let sd1_cleaned = Ref(false)
  let sd1_view = @core.portal_to_id(
    "m02-sd1-p",
    @core.div()
    ..id("m02-sd1-div")
    ..child(
      @core.component(name="ClaimSDComp", fn(ctx) {
        ctx.on_cleanup(fn() { sd1_cleaned.val = true })
        ctx.use_effect(fn() {
          match sd1_ref.get() {
            Some(inner) => inner.destroy()
            None => ()
          }
          None
        })
        @core.span()..text("boom").to_view()
      }),
    )
    ..child_el(@core.p()..text("tail-sibling"))
    .to_view(),
    root_ref=sd1_ref,
  )
  let ssr_sd1 = @ssr.render_to_string(rt, sd1_view) catch {
    _ => abort("unexpected SsrError in claim-time SD1")
  }
  app.set_inner_html(ssr_sd1.html)
  sd1_portal.set_inner_html(ssr_sd1.portals.get("m02-sd1-p").unwrap().html)
  let m_sd1 : Array[@hydration.HydrationMismatch] = []
  let root_sd1 = @hydration.hydrate_root(
    rt,
    app,
    sd1_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_sd1.push(m) }),
  )
  r.check_eq_str(
    "m02 self-destroy claim Component: 0 spurious mismatches",
    format_mismatches(m_sd1),
    "",
  )
  r.check("m02 self-destroy claim Component: cleanup ran", sd1_cleaned.val)
  root_sd1.destroy()
  r.check_clean("m02 self-destroy claim Component: dual diagnostics clean", rt)
  sd1_portal.as_node().remove()

  // Claim-time 2: RxList row 0 use_effect destroys root mid-list-hydration (3 rows).
  let sd2_portal = @dom.create_element("div")
  sd2_portal.set_attribute("id", "m02-sd2-p")
  portal_root.as_node().append_child(sd2_portal.as_node())
  let sd2_ref : @core.Ref[@core.Root] = @core.create_ref()
  let sd2_rows = @delta.rx_list(rt, ["r0", "r1", "r2"])
  let sd2_cleaned = Ref(0)
  let sd2_view = @core.portal_to_id(
    "m02-sd2-p",
    @core.ul()
    ..rx_list(sd2_rows, fn(k) {
      @core.component(name="SDRow", fn(ctx) {
        ctx.on_cleanup(fn() { sd2_cleaned.val = sd2_cleaned.val + 1 })
        if k == "r0" {
          ctx.use_effect(fn() {
            match sd2_ref.get() {
              Some(inner) => inner.destroy()
              None => ()
            }
            None
          })
        }
        @core.li()..text(k).to_view()
      })
    })
    .to_view(),
    root_ref=sd2_ref,
  )
  let ssr_sd2 = @ssr.render_to_string(rt, sd2_view) catch {
    _ => abort("unexpected SsrError in claim-time SD2")
  }
  app.set_inner_html(ssr_sd2.html)
  sd2_portal.set_inner_html(ssr_sd2.portals.get("m02-sd2-p").unwrap().html)
  let m_sd2 : Array[@hydration.HydrationMismatch] = []
  let root_sd2 = @hydration.hydrate_root(
    rt,
    app,
    sd2_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_sd2.push(m) }),
  )
  r.check_eq_str(
    "m02 self-destroy claim RxList: 0 spurious mismatches",
    format_mismatches(m_sd2),
    "",
  )
  r.check_eq_int(
    "m02 self-destroy claim RxList: row 0 cleanup ran once",
    sd2_cleaned.val,
    1,
  )
  root_sd2.destroy()
  sd2_rows.dispose()
  r.check_clean("m02 self-destroy claim RxList: dual diagnostics clean", rt)
  sd2_portal.as_node().remove()

  // Claim-time 3: FunctionHost + ReusableHost + Component layout_effect self-destroy.
  let sd3_portal = @dom.create_element("div")
  sd3_portal.set_attribute("id", "m02-sd3-p")
  portal_root.as_node().append_child(sd3_portal.as_node())
  let sd3_ref : @core.Ref[@core.Root] = @core.create_ref()
  let sd3_flag = @delta.atom(rt, true)
  let sd3_cleaned = Ref(false)
  let sd3_re = @core.create_reusable(
    @core.component(name="SDReusableInner", fn(ctx) {
      ctx.on_cleanup(fn() { sd3_cleaned.val = true })
      ctx.use_effect(fn() {
        match sd3_ref.get() {
          Some(inner) => inner.destroy()
          None => ()
        }
        None
      })
      @core.span()..text("re-sd").to_view()
    }),
  )
  let sd3_view = @core.portal_to_id(
    "m02-sd3-p",
    @core.div()
    ..dynamic(fn() {
      if sd3_flag.get() {
        sd3_re.view()
      } else {
        @core.empty()
      }
    })
    .to_view(),
    root_ref=sd3_ref,
  )
  let ssr_sd3 = @ssr.render_to_string(rt, sd3_view) catch {
    _ => abort("unexpected SsrError in claim-time SD3")
  }
  app.set_inner_html(ssr_sd3.html)
  sd3_portal.set_inner_html(ssr_sd3.portals.get("m02-sd3-p").unwrap().html)
  let m_sd3 : Array[@hydration.HydrationMismatch] = []
  let root_sd3 = @hydration.hydrate_root(
    rt,
    app,
    sd3_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_sd3.push(m) }),
  )
  r.check_eq_str(
    "m02 self-destroy claim FunctionHost+Reusable: 0 spurious mismatches",
    format_mismatches(m_sd3),
    "",
  )
  r.check(
    "m02 self-destroy claim FunctionHost+Reusable: inner cleanup & handle destroyed",
    sd3_cleaned.val && sd3_re.is_destroyed(),
  )
  root_sd3.destroy()
  sd3_flag.dispose()
  r.check_clean(
    "m02 self-destroy claim FunctionHost+Reusable: dual diagnostics clean", rt,
  )
  sd3_portal.as_node().remove()

  // Claim-time 4: use_layout_effect self-destroy on offline -> notify_attach().
  let detached_app = @dom.create_element("div")
  detached_app.set_inner_html(ssr1b.html)
  let root1b = @hydration.hydrate_root(rt, detached_app, v1b)
  r1b_box.val = Some(root1b)
  let body = @dom.document_body().unwrap()
  body.as_node().append_child(detached_app.as_node())
  root1b.notify_attach()
  r.check(
    "m02 self-destroy layout_effect: cleanup ran & container emptied",
    c1b_cleaned.val && detached_app.as_node().child_count() == 0,
  )
  r.check_clean("m02 self-destroy layout_effect: dual diagnostics clean", rt)
  detached_app.as_node().remove()

  // --- Activation-time synchronous root.destroy() across all Host kinds ---

  // 5. Hydrated RxList row click + FunctionHost switch + ReusableHost click + Portal click + Lazy resolve!
  // 5a: RxList row click destroys root.
  let act_rows = @delta.rx_list(rt, ["x", "y"])
  let act_r_box : Ref[@core.Root?] = Ref(None)
  let act_list_view = @core.ul()
    ..rx_list(act_rows, fn(k) {
      @core.li()
      ..id("m02-act-li-" + k)
      ..on_click(fn(_) {
        match act_r_box.val {
          Some(rt_root) => rt_root.destroy()
          None => ()
        }
      })
      ..text(k)
      .to_view()
    })
    .to_view()
  let ssr_act_l = @ssr.render_to_string(rt, act_list_view) catch {
    _ => abort("unexpected SsrError in M-02 act RxList")
  }
  app.set_inner_html(ssr_act_l.html)
  let root_act_l = @hydration.hydrate_root(rt, app, act_list_view)
  act_r_box.val = Some(root_act_l)
  @dom.get_element_by_id("m02-act-li-x").unwrap().click()
  r.check_eq_int(
    "m02 self-destroy act RxList: app emptied",
    app.as_node().child_count(),
    0,
  )
  act_rows.dispose()
  r.check_clean("m02 self-destroy act RxList: dual diagnostics clean", rt)

  // 5b: FunctionHost reactive branch switch destroys root inside new branch's use_effect.
  let act_sw = @delta.atom(rt, false)
  let act_fn_box : Ref[@core.Root?] = Ref(None)
  let act_fn_clean = Ref(false)
  let act_fn_view = @core.div()
    ..dynamic(fn() {
      if act_sw.get() {
        @core.component(name="ActFnSD", fn(ctx) {
          ctx.on_cleanup(fn() { act_fn_clean.val = true })
          ctx.use_effect(fn() {
            match act_fn_box.val {
              Some(rt_root) => rt_root.destroy()
              None => ()
            }
            None
          })
          @core.span()..text("die").to_view()
        })
      } else {
        @core.span()..text("alive").to_view()
      }
    })
    .to_view()
  let ssr_act_fn = @ssr.render_to_string(rt, act_fn_view) catch {
    _ => abort("unexpected SsrError in M-02 act FunctionHost")
  }
  app.set_inner_html(ssr_act_fn.html)
  let root_act_fn = @hydration.hydrate_root(rt, app, act_fn_view)
  act_fn_box.val = Some(root_act_fn)
  act_sw.set(true)
  r.check(
    "m02 self-destroy act FunctionHost: cleanup ran & app emptied",
    act_fn_clean.val && app.as_node().child_count() == 0,
  )
  act_sw.dispose()
  r.check_clean("m02 self-destroy act FunctionHost: dual diagnostics clean", rt)

  // 5c: ReusableHost click destroys root.
  let act_re_box : Ref[@core.Root?] = Ref(None)
  let act_re_h = @core.create_reusable(
    @core.button()
    ..id("m02-act-re-btn")
    ..on_click(fn(_) {
      match act_re_box.val {
        Some(rt_root) => rt_root.destroy()
        None => ()
      }
    })
    ..text("kill-re")
    .to_view(),
  )
  let ssr_act_re = @ssr.render_to_string(rt, act_re_h.view()) catch {
    _ => abort("unexpected SsrError in M-02 act Reusable")
  }
  app.set_inner_html(ssr_act_re.html)
  let root_act_re = @hydration.hydrate_root(rt, app, act_re_h.view())
  act_re_box.val = Some(root_act_re)
  @dom.get_element_by_id("m02-act-re-btn").unwrap().click()
  r.check(
    "m02 self-destroy act Reusable: handle destroyed & app emptied",
    act_re_h.is_destroyed() && app.as_node().child_count() == 0,
  )
  r.check_clean("m02 self-destroy act Reusable: dual diagnostics clean", rt)

  // 5d: Portal click destroys outer root.
  let act_p_box : Ref[@core.Root?] = Ref(None)
  let act_p_view = @core.div()
    ..text("main")
    ..child(
      @core.portal_to_id(
        "portal-root",
        @core.button()
        ..id("m02-act-p-btn")
        ..on_click(fn(_) {
          match act_p_box.val {
            Some(rt_root) => rt_root.destroy()
            None => ()
          }
        })
        ..text("kill-portal")
        .to_view(),
      ),
    )
    .to_view()
  let ssr_act_p = @ssr.render_to_string(rt, act_p_view) catch {
    _ => abort("unexpected SsrError in M-02 act Portal")
  }
  app.set_inner_html(ssr_act_p.html)
  portal_root.set_inner_html(ssr_act_p.portals.get("portal-root").unwrap().html)
  let root_act_p = @hydration.hydrate_root(rt, app, act_p_view)
  act_p_box.val = Some(root_act_p)
  @dom.get_element_by_id("m02-act-p-btn").unwrap().click()
  r.check(
    "m02 self-destroy act Portal: both app and portal_root emptied",
    app.as_node().child_count() == 0 && portal_root.as_node().child_count() == 0,
  )
  r.check_clean("m02 self-destroy act Portal: dual diagnostics clean", rt)

  // 5e: Lazy resolve triggers component use_effect that destroys root.
  let act_lz_box : Ref[@core.Root?] = Ref(None)
  let act_lz_res : Ref[(((@core.ComponentCtx) -> @core.ViewNode) -> Unit)?] = Ref(
    None,
  )
  let act_lz_clean = Ref(false)
  let act_lz = @core.lazy_component(
    name="ActLazySD",
    fn(resolve, _reject) { act_lz_res.val = Some(resolve) },
    fallback=fn(_) { @core.span()..text("loading").to_view() },
  )
  let ssr_act_lz = @ssr.render_to_string(rt, act_lz.view()) catch {
    _ => abort("unexpected SsrError in M-02 act Lazy")
  }
  app.set_inner_html(ssr_act_lz.html)
  let root_act_lz = @hydration.hydrate_root(rt, app, act_lz.view())
  act_lz_box.val = Some(root_act_lz)
  act_lz_res.val.unwrap()(fn(ctx) {
    ctx.on_cleanup(fn() { act_lz_clean.val = true })
    ctx.use_effect(fn() {
      match act_lz_box.val {
        Some(rt_root) => rt_root.destroy()
        None => ()
      }
      None
    })
    @core.div()..text("ephemeral-lazy").to_view()
  })
  r.check(
    "m02 self-destroy act Lazy: cleanup ran & app emptied",
    act_lz_clean.val && app.as_node().child_count() == 0,
  )
  r.check_clean("m02 self-destroy act Lazy: dual diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_adversarial_edge_cases(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. RxList with sort_self multi-element LIS reorder + ReusableHost inside CompactElementHost row
  //    rescued when row is spliced out and remounted in sibling branch.
  let sort_list = @delta.rx_list(rt, ["d", "b", "e", "a", "c"])
  let re_in_row = @core.create_reusable(
    @core.input()
    ..id("m02-adv-re-in")
    ..input_type("text")
    ..value("row-init")
    .to_view(),
  )
  let re_in_list_items = @delta.rx_list(rt, ["k0", "k1", "k2"])
  let rescue_slot = @delta.atom(rt, false)

  let adv_list_view = @core.div()
    ..id("m02-adv-wrap")
    ..child_el(
      @core.ul()
      ..id("m02-adv-sort")
      ..rx_list(sort_list, fn(s) {
        @core.li()..id("m02-sort-" + s)..text(s).to_view()
      }),
    )
    ..child_el(
      @core.ul()
      ..id("m02-adv-relist")
      ..rx_list(re_in_list_items, fn(k) {
        if k == "k1" {
          @core.li()..id("m02-rel-" + k)..child(re_in_row.view()).to_view()
        } else {
          @core.li()..id("m02-rel-" + k)..text(k).to_view()
        }
      }),
    )
    ..dynamic(fn() {
      if rescue_slot.get() {
        @core.div()..id("m02-adv-rescue")..child(re_in_row.view()).to_view()
      } else {
        @core.empty()
      }
    })
    .to_view()

  let ssr_adv1 = @ssr.render_to_string(rt, adv_list_view) catch {
    _ => abort("unexpected SsrError in M-02 adv1")
  }
  app.set_inner_html(ssr_adv1.html)
  let orig_sa = @dom.get_element_by_id("m02-sort-a").unwrap()
  let orig_sb = @dom.get_element_by_id("m02-sort-b").unwrap()
  let orig_sc = @dom.get_element_by_id("m02-sort-c").unwrap()
  let orig_sd = @dom.get_element_by_id("m02-sort-d").unwrap()
  let orig_se = @dom.get_element_by_id("m02-sort-e").unwrap()
  let orig_re_in = @dom.get_element_by_id("m02-adv-re-in").unwrap()

  let m_adv1 : Array[@hydration.HydrationMismatch] = []
  let inv_adv1 : Array[String] = []
  let root_adv1 = @hydration.hydrate_root(
    rt,
    app,
    adv_list_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_adv1.push(m) }),
  )
  ignore(root_adv1.on_error(fn(e) { inv_adv1.push(e) }))
  r.check_eq_str(
    "m02 adv sort+reusable: 0 mismatches",
    format_mismatches(m_adv1),
    "",
  )
  r.check(
    "m02 adv sort+reusable: reusable input identity preserved",
    orig_re_in.same_element(@dom.get_element_by_id("m02-adv-re-in").unwrap()),
  )

  // sort_self ascending & descending preserves 100% of all 5 row DOM identities!
  let ul_sort = @dom.get_element_by_id("m02-adv-sort").unwrap()
  sort_list.sort_self(fn(a, b) { a.compare(b) })
  r.check_eq_str(
    "m02 adv sort: ascending order",
    collect_child_texts(ul_sort),
    "a,b,c,d,e",
  )
  sort_list.sort_self(fn(a, b) { b.compare(a) })
  r.check_eq_str(
    "m02 adv sort: descending order",
    collect_child_texts(ul_sort),
    "e,d,c,b,a",
  )
  r.check(
    "m02 adv sort: all 5 hydrated row identities preserved across multi-element LIS sort",
    orig_sa.same_element(@dom.get_element_by_id("m02-sort-a").unwrap()) &&
    orig_sb.same_element(@dom.get_element_by_id("m02-sort-b").unwrap()) &&
    orig_sc.same_element(@dom.get_element_by_id("m02-sort-c").unwrap()) &&
    orig_sd.same_element(@dom.get_element_by_id("m02-sort-d").unwrap()) &&
    orig_se.same_element(@dom.get_element_by_id("m02-sort-e").unwrap()),
  )

  // Mutate input in CompactElementHost row, reorder row, then splice row out & rescue in sibling branch!
  orig_re_in.set_input_value(Some("saved-from-list"))
  re_in_list_items.reposition(1, 0)
  r.check(
    "m02 adv reusable in list: preserved across list reorder",
    orig_re_in.same_element(@dom.get_element_by_id("m02-adv-re-in").unwrap()) &&
    orig_re_in.get_input_value() == "saved-from-list",
  )
  ignore(re_in_list_items.splice(0, 1))
  rescue_slot.set(true)
  r.check(
    "m02 adv reusable in list: rescued from spliced CompactElementHost row with value intact",
    orig_re_in.same_element(@dom.get_element_by_id("m02-adv-re-in").unwrap()) &&
    orig_re_in.get_input_value() == "saved-from-list" &&
    orig_re_in
    .as_node()
    .parent_element()
    .unwrap()
    .same_element(@dom.get_element_by_id("m02-adv-rescue").unwrap()),
  )
  r.check_eq_int(
    "m02 adv sort+reusable: 0 dev invariant errors",
    inv_adv1.length(),
    0,
  )

  root_adv1.destroy()
  sort_list.dispose()
  re_in_list_items.dispose()
  rescue_slot.dispose()
  r.check_clean("m02 adv sort+reusable: dual diagnostics clean", rt)

  // 2. Root-level RxList with preceding <style data-facet-ssr>, plus root-level FunctionHost & StaticArray.
  let root_list = @delta.rx_list(rt, ["u1", "u2"])
  let rl_view = @core.rx_list(root_list, fn(k) {
    @core.div()..id("m02-rl-" + k)..text(k).to_view()
  })
  let ssr_rl = @ssr.render_to_string(rt, rl_view) catch {
    _ => abort("unexpected SsrError in M-02 root RxList")
  }
  app.set_inner_html(
    "<style data-facet-ssr id=\"m02-rl-ssr-style\">.z{margin:0}</style>" +
    ssr_rl.html,
  )
  let orig_rl_style = @dom.get_element_by_id("m02-rl-ssr-style").unwrap()
  let orig_rl1 = @dom.get_element_by_id("m02-rl-u1").unwrap()
  let m_rl : Array[@hydration.HydrationMismatch] = []
  let root_rl = @hydration.hydrate_root(
    rt,
    app,
    rl_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_rl.push(m) }),
  )
  r.check_eq_str(
    "m02 adv root RxList: 0 mismatches",
    format_mismatches(m_rl),
    "",
  )
  r.check(
    "m02 adv root RxList: row & <style data-facet-ssr> identities preserved",
    orig_rl1.same_element(@dom.get_element_by_id("m02-rl-u1").unwrap()) &&
    orig_rl_style.same_element(
      @dom.get_element_by_id("m02-rl-ssr-style").unwrap(),
    ),
  )
  root_list.clear()
  r.check(
    "m02 adv root RxList: clear() preserved <style data-facet-ssr>",
    orig_rl_style.same_element(
      @dom.get_element_by_id("m02-rl-ssr-style").unwrap(),
    ) &&
    @dom.get_element_by_id("m02-rl-u1") is None,
  )
  root_list.push("u3")
  r.check(
    "m02 adv root RxList: push after clear succeeded",
    @dom.get_element_by_id("m02-rl-u3") is Some(_),
  )
  root_rl.destroy()
  r.check(
    "m02 adv root RxList: destroy preserved <style data-facet-ssr> & removed list rows",
    orig_rl_style.same_element(
      @dom.get_element_by_id("m02-rl-ssr-style").unwrap(),
    ) &&
    @dom.get_element_by_id("m02-rl-u3") is None,
  )
  root_list.dispose()
  r.check_clean("m02 adv root RxList: dual diagnostics clean", rt)

  // 3. Structural Dynamic inside RCDATA <title> + Dynamic & ContextProvider inside RAWTEXT <style>
  //    + Uppercase <TABLE><TR> + Dynamic <option> text matching controlled <select>
  //    + Controlled <textarea> on_input.
  let rc_dyn_flag = @delta.atom(rt, true)
  let raw_ctx : @core.Context[String] = @core.create_context("black")
  let raw_dyn_size = @delta.atom(rt, "12px")
  let opt_dyn_text = @delta.atom(rt, "Initial")
  let sel_match_dyn = @delta.atom(rt, "Target")
  let ta_input_atom = @delta.atom(rt, "start")
  let ta_events = Ref(0)

  let adv2_view = raw_ctx.provide(
    "green",
    @core.div()
    ..id("m02-adv2")
    ..child_el(
      @core.html_el("title")
      ..id("m02-adv-title")
      ..dynamic(fn() {
        if rc_dyn_flag.get() {
          @core.fragment([@core.text("A"), @core.text("B")])
        } else {
          @core.empty()
        }
      })
      ..text("!"),
    )
    ..child_el(
      @core.html_el("style")
      ..id("m02-adv-style")
      ..child(
        @core.fragment([
          @core.text(".q{color:"),
          @core.dynamic(fn() {
            @core.text(raw_ctx.get() + ";font-size:" + raw_dyn_size.get())
          }),
          @core.text("}"),
        ]),
      ),
    )
    ..child_el(
      @core.html_el("TABLE")
      ..id("m02-adv-upper-tbl")
      ..child_el(
        @core.html_el("TR")
        ..id("m02-adv-upper-tr")
        ..child_el(@core.html_el("TD")..text("UP")),
      ),
    )
    ..child_el(
      @core.select()
      ..id("m02-adv-sel")
      ..rx_value(sel_match_dyn)
      ..child_el(@core.option()..id("m02-adv-o1")..text("Other"))
      ..child_el(@core.option()..id("m02-adv-o2")..rx_text(opt_dyn_text)),
    )
    ..child_el(
      @core.textarea()
      ..id("m02-adv-ta")
      ..rx_value(ta_input_atom)
      ..on_input(fn(e) {
        ta_events.val = ta_events.val + 1
        ta_input_atom.set(e.target_value())
      }),
    )
    .to_view(),
  )

  let ssr_adv2 = @ssr.render_to_string(rt, adv2_view) catch {
    _ => abort("unexpected SsrError in M-02 adv2")
  }
  app.set_inner_html(ssr_adv2.html)
  let orig_upper_tr = @dom.get_element_by_id("m02-adv-upper-tr").unwrap()
  let orig_adv_sel = @dom.get_element_by_id("m02-adv-sel").unwrap()
  let orig_adv_o2 = @dom.get_element_by_id("m02-adv-o2").unwrap()
  let orig_adv_ta = @dom.get_element_by_id("m02-adv-ta").unwrap()

  let m_adv2 : Array[@hydration.HydrationMismatch] = []
  let root_adv2 = @hydration.hydrate_root(
    rt,
    app,
    adv2_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_adv2.push(m) }),
  )
  r.check_eq_str(
    "m02 adv2 composite: 0 mismatches",
    format_mismatches(m_adv2),
    "",
  )
  r.check(
    "m02 adv2 uppercase TABLE/TR identity preserved",
    orig_upper_tr.same_element(
      @dom.get_element_by_id("m02-adv-upper-tr").unwrap(),
    ),
  )
  r.check_eq_str(
    "m02 adv2 structural Dynamic in RCDATA title initial",
    @dom.get_element_by_id("m02-adv-title").unwrap().as_node().text_content(),
    "AB!",
  )
  rc_dyn_flag.set(false)
  r.check_eq_str(
    "m02 adv2 structural Dynamic in RCDATA title switched to Empty",
    @dom.get_element_by_id("m02-adv-title").unwrap().as_node().text_content(),
    "!",
  )
  raw_dyn_size.set("16px")
  r.check_eq_str(
    "m02 adv2 Dynamic+Context in RAWTEXT style updated",
    @dom.get_element_by_id("m02-adv-style").unwrap().as_node().text_content(),
    ".q{color:green;font-size:16px}",
  )
  opt_dyn_text.set("Target")
  r.check(
    "m02 adv2 dynamic option text matched controlled select",
    orig_adv_sel.get_input_value() == "Target" && orig_adv_o2.get_selected(),
  )
  orig_adv_ta.set_input_value(Some("edited-ta"))
  ignore(orig_adv_ta.dispatch_simple_event("input"))
  r.check(
    "m02 adv2 textarea on_input synced atom",
    ta_events.val == 1 && ta_input_atom.peek() == "edited-ta",
  )

  root_adv2.destroy()
  rc_dyn_flag.dispose()
  raw_dyn_size.dispose()
  opt_dyn_text.dispose()
  sel_match_dyn.dispose()
  ta_input_atom.dispose()
  r.check_clean("m02 adv2 composite: dual diagnostics clean", rt)

  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}

///|
fn test_m02_def04_def05_def06_regressions(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  @core.set_dev_diagnostics_enabled(true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // =========================================================================
  // DEF-04: Nested / Host-slot RxList with empty containers (no anchor ambiguity)
  // =========================================================================

  // ADV-1a: 2-level direct nested RxList where inner RxList has [StaticArray([]), <span>s1</span>, <span>s2</span>]
  let a1_inner = @delta.rx_list(rt, [0, 1, 2])
  let a1_outer = @delta.rx_list(rt, [a1_inner])
  let v_a1 = @core.div()
    ..id("def04-a1")
    ..rx_list(a1_outer, fn(sub) {
      @core.rx_list(sub, fn(k) {
        if k == 0 {
          @core.static_array([])
        } else {
          @core.span()
          ..id("def04-a1-s" + k.to_string())
          ..text("s" + k.to_string())
          .to_view()
        }
      })
    })
    .to_view()
  let ssr_a1 = @ssr.render_to_string(rt, v_a1) catch {
    _ => abort("unexpected SsrError in DEF-04 ADV-1a")
  }
  app.set_inner_html(ssr_a1.html)
  let orig_a1_s1 = @dom.get_element_by_id("def04-a1-s1").unwrap()
  let orig_a1_s2 = @dom.get_element_by_id("def04-a1-s2").unwrap()
  let orig_a1_s1_txt = orig_a1_s1.as_node().child_nodes()[1]
  let m_a1 : Array[@hydration.HydrationMismatch] = []
  let r_a1 = @hydration.hydrate_root(
    rt,
    app,
    v_a1,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_a1.push(m) }),
  )
  r.check_eq_str("def04 ADV-1a: 0 mismatches", format_mismatches(m_a1), "")
  r.check(
    "def04 ADV-1a: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "def04 ADV-1a: spans & text preserve identity",
    orig_a1_s1.same_element(@dom.get_element_by_id("def04-a1-s1").unwrap()) &&
    orig_a1_s2.same_element(@dom.get_element_by_id("def04-a1-s2").unwrap()) &&
    orig_a1_s1_txt.same_node(orig_a1_s1.as_node().first_child().unwrap()),
  )
  r.check_eq_int(
    "def04 ADV-1a: active CompactElementHost == 2",
    @core.get_retained_diagnostics(rt).active_hosts_of(
      @core.HostKind::CompactElementHost,
    ),
    2,
  )
  r_a1.destroy()
  a1_outer.dispose()
  a1_inner.dispose()
  r.check_clean("def04 ADV-1a: clean", rt)

  // ADV-1b: 3-level direct nested RxList with empty leaf list followed by <strong>ok</strong>,
  //         plus live push/splice/reorder/clear on the previously-empty leaf list!
  let l3_empty = @delta.rx_list(rt, ([] : Array[String]))
  let l2_rows = @delta.rx_list(rt, [0, 1])
  let l1_rows = @delta.rx_list(rt, [0])
  let v_a1b = @core.div()
    ..id("def04-a1b")
    ..rx_list(l1_rows, fn(_) {
      @core.rx_list(l2_rows, fn(k) {
        if k == 0 {
          @core.rx_list(l3_empty, fn(s) {
            @core.em()..id("def04-l3-" + s)..text(s).to_view()
          })
        } else {
          @core.strong()..id("def04-a1b-ok")..text("ok").to_view()
        }
      })
    })
    .to_view()
  let ssr_a1b = @ssr.render_to_string(rt, v_a1b) catch {
    _ => abort("unexpected SsrError in DEF-04 ADV-1b")
  }
  app.set_inner_html(ssr_a1b.html)
  let orig_a1b_ok = @dom.get_element_by_id("def04-a1b-ok").unwrap()
  let m_a1b : Array[@hydration.HydrationMismatch] = []
  let inv_a1b : Array[String] = []
  let r_a1b = @hydration.hydrate_root(
    rt,
    app,
    v_a1b,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_a1b.push(m) }),
  )
  ignore(r_a1b.on_error(fn(e) { inv_a1b.push(e) }))
  r.check_eq_str("def04 ADV-1b: 0 mismatches", format_mismatches(m_a1b), "")
  r.check(
    "def04 ADV-1b: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "def04 ADV-1b: <strong> identity preserved",
    orig_a1b_ok.same_element(@dom.get_element_by_id("def04-a1b-ok").unwrap()),
  )
  r.check_eq_int(
    "def04 ADV-1b: active CompactElementHost == 1",
    @core.get_retained_diagnostics(rt).active_hosts_of(
      @core.HostKind::CompactElementHost,
    ),
    1,
  )
  let a1b_box = @dom.get_element_by_id("def04-a1b").unwrap()
  l3_empty.push("x")
  l3_empty.push("y")
  r.check_eq_str(
    "def04 ADV-1b: empty leaf push works before ok",
    a1b_box.as_node().text_content(),
    "xyok",
  )
  l3_empty.reposition(1, 0)
  r.check_eq_str(
    "def04 ADV-1b: empty leaf reorder works",
    a1b_box.as_node().text_content(),
    "yxok",
  )
  ignore(l3_empty.splice(0, 1, inserted=["z"]))
  r.check_eq_str(
    "def04 ADV-1b: empty leaf splice works",
    a1b_box.as_node().text_content(),
    "zxok",
  )
  l3_empty.clear()
  r.check_eq_str(
    "def04 ADV-1b: empty leaf clear leaves ok intact",
    a1b_box.as_node().text_content(),
    "ok",
  )
  r.check(
    "def04 ADV-1b: <strong> still identical after leaf mutations",
    orig_a1b_ok.same_element(@dom.get_element_by_id("def04-a1b-ok").unwrap()),
  )
  r.check_eq_int("def04 ADV-1b: 0 dev invariant errors", inv_a1b.length(), 0)
  r_a1b.destroy()
  l1_rows.dispose()
  l2_rows.dispose()
  l3_empty.dispose()
  r.check_clean("def04 ADV-1b: clean", rt)

  // ADV-1c: StaticArray -> RxList -> [StaticArray([StaticArray([])]), <span>c</span>]
  let a1c_rows = @delta.rx_list(rt, [0, 1])
  let v_a1c = @core.div()
    ..id("def04-a1c")
    ..child(
      @core.static_array([
        @core.rx_list(a1c_rows, fn(k) {
          if k == 0 {
            @core.static_array([@core.static_array([])])
          } else {
            @core.span()..id("def04-a1c-sp")..text("c").to_view()
          }
        }),
      ]),
    )
    .to_view()
  let ssr_a1c = @ssr.render_to_string(rt, v_a1c) catch {
    _ => abort("unexpected SsrError in DEF-04 ADV-1c")
  }
  app.set_inner_html(ssr_a1c.html)
  let orig_a1c_sp = @dom.get_element_by_id("def04-a1c-sp").unwrap()
  let m_a1c : Array[@hydration.HydrationMismatch] = []
  let r_a1c = @hydration.hydrate_root(
    rt,
    app,
    v_a1c,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_a1c.push(m) }),
  )
  r.check_eq_str("def04 ADV-1c: 0 mismatches", format_mismatches(m_a1c), "")
  r.check(
    "def04 ADV-1c: span identity preserved",
    orig_a1c_sp.same_element(@dom.get_element_by_id("def04-a1c-sp").unwrap()),
  )
  r_a1c.destroy()
  a1c_rows.dispose()
  r.check_clean("def04 ADV-1c: clean", rt)

  // ADV-1d: Dynamic -> ContextProvider -> Component -> RxList -> [Dynamic(StaticArray([])), Component(StaticArray([])), <span>d</span>]
  let a1d_rows = @delta.rx_list(rt, [0, 1, 2])
  let a1d_ctx : @core.Context[String] = @core.create_context("def")
  let v_a1d = @core.div()
    ..id("def04-a1d")
    ..dynamic(fn() {
      a1d_ctx.provide(
        "ok",
        @core.component(name="WrapList", fn(_) {
          @core.rx_list(a1d_rows, fn(k) {
            if k == 0 {
              @core.dynamic(fn() { @core.static_array([]) })
            } else if k == 1 {
              @core.component(name="EmptyCompRow", fn(_) {
                @core.static_array([])
              })
            } else {
              @core.span()
              ..id("def04-a1d-sp")
              ..text("d:" + a1d_ctx.get())
              .to_view()
            }
          })
        }),
      )
    })
    .to_view()
  let ssr_a1d = @ssr.render_to_string(rt, v_a1d) catch {
    _ => abort("unexpected SsrError in DEF-04 ADV-1d")
  }
  app.set_inner_html(ssr_a1d.html)
  let orig_a1d_sp = @dom.get_element_by_id("def04-a1d-sp").unwrap()
  let m_a1d : Array[@hydration.HydrationMismatch] = []
  let r_a1d = @hydration.hydrate_root(
    rt,
    app,
    v_a1d,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_a1d.push(m) }),
  )
  r.check_eq_str("def04 ADV-1d: 0 mismatches", format_mismatches(m_a1d), "")
  r.check(
    "def04 ADV-1d: no residual <!--facet:*--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "def04 ADV-1d: span identity preserved",
    orig_a1d_sp.same_element(@dom.get_element_by_id("def04-a1d-sp").unwrap()),
  )
  r_a1d.destroy()
  a1d_rows.dispose()
  r.check_clean("def04 ADV-1d: clean", rt)

  // DEF-04 positive drift controls:
  // (1) Genuine fewer server rows on nested RxList -> ListLengthMismatch + local CSR fill.
  let drift_l1 = @delta.rx_list(rt, [0])
  let drift_srv_l2 = @delta.rx_list(rt, [0])
  let drift_cli_l2 = @delta.rx_list(rt, [0, 1])
  let drift_l3 = @delta.rx_list(rt, ([] : Array[String]))
  let make_drift_view = fn(l2 : @delta.RxList[Int32]) {
    @core.div()
    ..id("def04-drift")
    ..rx_list(drift_l1, fn(_) {
      @core.rx_list(l2, fn(k) {
        if k == 0 {
          @core.rx_list(drift_l3, fn(s) { @core.em()..text(s).to_view() })
        } else {
          @core.strong()..id("def04-drift-healed")..text("healed").to_view()
        }
      })
    })
    .to_view()
  }
  let ssr_fewer = @ssr.render_to_string(rt, make_drift_view(drift_srv_l2)) catch {
    _ => abort("unexpected SsrError in DEF-04 fewer drift")
  }
  app.set_inner_html(ssr_fewer.html)
  let m_fewer : Array[@hydration.HydrationMismatch] = []
  let r_fewer = @hydration.hydrate_root(
    rt,
    app,
    make_drift_view(drift_cli_l2),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_fewer.push(m) }),
  )
  r.check(
    "def04 positive drift (fewer rows): reports ListLengthMismatch",
    m_fewer.length() == 1 &&
    m_fewer[0].kind == @hydration.HydrationMismatchKind::ListLengthMismatch,
  )
  r.check_eq_str(
    "def04 positive drift (fewer rows): missing row self-healed",
    @dom.get_element_by_id("def04-drift-healed")
    .unwrap()
    .as_node()
    .text_content(),
    "healed",
  )
  r_fewer.destroy()

  // (2) Genuine extra non-element server row on nested RxList -> ListLengthMismatch + clean removal.
  let drift_extra_srv = @delta.rx_list(rt, [0, 2])
  let make_extra_view = fn(l2 : @delta.RxList[Int32]) {
    @core.div()
    ..id("def04-extra")
    ..rx_list(drift_l1, fn(_) {
      @core.rx_list(l2, fn(k) {
        if k == 0 {
          @core.rx_list(drift_l3, fn(s) { @core.em()..text(s).to_view() })
        } else {
          @core.fragment([
            @core.span()..id("def04-extra-sp")..text("extra").to_view(),
          ])
        }
      })
    })
    .to_view()
  }
  let ssr_extra = @ssr.render_to_string(rt, make_extra_view(drift_extra_srv)) catch {
    _ => abort("unexpected SsrError in DEF-04 extra drift")
  }
  app.set_inner_html(ssr_extra.html)
  let m_extra : Array[@hydration.HydrationMismatch] = []
  let r_extra = @hydration.hydrate_root(
    rt,
    app,
    make_extra_view(drift_srv_l2),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_extra.push(m) }),
  )
  r.check(
    "def04 positive drift (extra non-element row): reports ListLengthMismatch",
    m_extra.length() == 1 &&
    m_extra[0].kind == @hydration.HydrationMismatchKind::ListLengthMismatch,
  )
  r.check(
    "def04 positive drift (extra non-element row): extra row removed",
    @dom.get_element_by_id("def04-extra-sp") is None,
  )
  r_extra.destroy()
  drift_extra_srv.dispose()
  drift_srv_l2.dispose()
  drift_cli_l2.dispose()
  drift_l3.dispose()
  drift_l1.dispose()
  r.check_clean("def04 positive drifts: clean", rt)

  // =========================================================================
  // DEF-05: Controlled <select> <option> StaticStr/StaticOptStr/StaticBool selected
  // =========================================================================

  let v_d5 = @core.div()
    ..id("def05-wrap")
    ..child_el(
      @core.select()
      ..id("def05-sel-ctrl")
      ..value("b")
      ..child_el(
        @core.option()
        ..id("def05-opt-str")
        ..value("a")
        ..attr("selected", "selected")
        ..text("A"),
      )
      ..child_el(
        @core.option()
        ..id("def05-opt-optstr")
        ..value("b")
        ..attr_opt("selected", None)
        ..text("B"),
      )
      ..child_el(
        @core.option()
        ..id("def05-opt-optstr-some")
        ..value("c")
        ..attr_opt("selected", Some("true"))
        ..text("C"),
      )
      ..child_el(
        @core.option()
        ..id("def05-opt-bool")
        ..value("d")
        ..bool_attr("selected", true)
        ..text("D"),
      ),
    )
    .to_view()
  let ssr_d5 = @ssr.render_to_string(rt, v_d5) catch {
    _ => abort("unexpected SsrError in DEF-05")
  }
  app.set_inner_html(ssr_d5.html)
  let orig_d5_sel = @dom.get_element_by_id("def05-sel-ctrl").unwrap()
  let orig_d5_a = @dom.get_element_by_id("def05-opt-str").unwrap()
  let orig_d5_b = @dom.get_element_by_id("def05-opt-optstr").unwrap()
  let orig_d5_c = @dom.get_element_by_id("def05-opt-optstr-some").unwrap()
  let orig_d5_d = @dom.get_element_by_id("def05-opt-bool").unwrap()

  let m_d5 : Array[@hydration.HydrationMismatch] = []
  let r_d5 = @hydration.hydrate_root(
    rt,
    app,
    v_d5,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_d5.push(m) }),
  )
  r.check_eq_str(
    "def05 ADV-2 controlled select StaticStr/StaticOptStr/StaticBool selected: 0 mismatches",
    format_mismatches(m_d5),
    "",
  )
  r.check(
    "def05 ADV-2: element identities preserved & selected matches controlled select",
    orig_d5_sel.same_element(@dom.get_element_by_id("def05-sel-ctrl").unwrap()) &&
    orig_d5_a.same_element(@dom.get_element_by_id("def05-opt-str").unwrap()) &&
    orig_d5_b.same_element(@dom.get_element_by_id("def05-opt-optstr").unwrap()) &&
    orig_d5_c.same_element(
      @dom.get_element_by_id("def05-opt-optstr-some").unwrap(),
    ) &&
    orig_d5_d.same_element(@dom.get_element_by_id("def05-opt-bool").unwrap()) &&
    orig_d5_sel.get_input_value() == "b" &&
    !orig_d5_a.get_selected() &&
    orig_d5_b.get_selected() &&
    !orig_d5_c.get_selected() &&
    !orig_d5_d.get_selected(),
  )
  r_d5.destroy()

  // Positive control: UNCONTROLLED <select> with genuinely drifted static `selected` MUST report AttrDrift!
  app.set_inner_html(
    "<select id=\"def05-unctrl\"><option id=\"def05-u1\" value=\"x\"><!--facet:t-->X<!--facet:/t--></option><option id=\"def05-u2\" value=\"y\"><!--facet:t-->Y<!--facet:/t--></option></select><!--root-->",
  )
  let orig_u1 = @dom.get_element_by_id("def05-u1").unwrap()
  let orig_u2 = @dom.get_element_by_id("def05-u2").unwrap()
  let m_d5_ctrl : Array[@hydration.HydrationMismatch] = []
  let r_d5_ctrl = @hydration.hydrate_root(
    rt,
    app,
    @core.select()
    ..id("def05-unctrl")
    ..child_el(
      @core.option()
      ..id("def05-u1")
      ..value("x")
      ..attr("selected", "selected")
      ..text("X"),
    )
    ..child_el(
      @core.option()
      ..id("def05-u2")
      ..value("y")
      ..bool_attr("selected", true)
      ..text("Y"),
    )
    .to_view(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      m_d5_ctrl.push(m)
    }),
  )
  r.check(
    "def05 positive control (uncontrolled select drift): 2 AttrDrifts reported",
    m_d5_ctrl.length() == 2 &&
    m_d5_ctrl[0].kind == @hydration.HydrationMismatchKind::AttrDrift &&
    m_d5_ctrl[1].kind == @hydration.HydrationMismatchKind::AttrDrift,
  )
  r.check(
    "def05 positive control: identities preserved on AttrDrift",
    orig_u1.same_element(@dom.get_element_by_id("def05-u1").unwrap()) &&
    orig_u2.same_element(@dom.get_element_by_id("def05-u2").unwrap()),
  )
  r_d5_ctrl.destroy()
  r.check_clean("def05: clean", rt)

  // =========================================================================
  // DEF-06: HTML <textarea> leading newline preservation (value & RCDATA children)
  // =========================================================================

  let empty_lead = @delta.atom(rt, "")
  let rx_ta_nl = @delta.atom(rt, "\n\nhello")
  let v_d6 = @core.div()
    ..id("def06-wrap")
    ..child_el(@core.textarea()..id("def06-ta-val")..value("\nhello"))
    ..child_el(@core.textarea()..id("def06-ta-rxval")..rx_value(rx_ta_nl))
    ..child_el(@core.textarea()..id("def06-ta-only-nl")..attr("value", "\n"))
    ..child_el(@core.textarea()..id("def06-ta-plain")..value("plain"))
    ..child_el(@core.textarea()..id("def06-ta-kid")..text("\nworld"))
    ..child_el(
      @core.textarea()
      ..id("def06-ta-empty-prefix")
      ..text("")
      ..rx_text(empty_lead)
      ..text("\nsecond"),
    )
    ..child_el(
      @core.html_el("title")..id("def06-title-nl")..text("\nTitleLine"),
    )
    ..child_el(
      @core.html_el("style")..id("def06-style-nl")..text("\n.k{margin:0}"),
    )
    ..child_el(
      @core.html_el("script")
      ..id("def06-script-nl")
      ..attr("type", "application/json")
      ..text("\n{\"ok\":1}"),
    )
    .to_view()

  let ssr_d6 = @ssr.render_to_string(rt, v_d6) catch {
    _ => abort("unexpected SsrError in DEF-06")
  }
  app.set_inner_html(ssr_d6.html)

  let orig_ta_val = @dom.get_element_by_id("def06-ta-val").unwrap()
  let orig_ta_rxval = @dom.get_element_by_id("def06-ta-rxval").unwrap()
  let orig_ta_only_nl = @dom.get_element_by_id("def06-ta-only-nl").unwrap()
  let orig_ta_plain = @dom.get_element_by_id("def06-ta-plain").unwrap()
  let orig_ta_kid = @dom.get_element_by_id("def06-ta-kid").unwrap()
  let orig_ta_kid_txt = orig_ta_kid.as_node().first_child().unwrap()
  let orig_ta_ep = @dom.get_element_by_id("def06-ta-empty-prefix").unwrap()
  let orig_ta_ep_txt = orig_ta_ep.as_node().first_child().unwrap()
  let orig_title_nl = @dom.get_element_by_id("def06-title-nl").unwrap()
  let orig_title_nl_txt = orig_title_nl.as_node().first_child().unwrap()
  let orig_style_nl = @dom.get_element_by_id("def06-style-nl").unwrap()
  let orig_style_nl_txt = orig_style_nl.as_node().first_child().unwrap()
  let orig_script_nl = @dom.get_element_by_id("def06-script-nl").unwrap()
  let orig_script_nl_txt = orig_script_nl.as_node().first_child().unwrap()

  r.check_eq_str(
    "def06 ADV-3 pre-hydration textarea value(\"\\nhello\")",
    orig_ta_val.get_input_value(),
    "\nhello",
  )
  r.check_eq_str(
    "def06 ADV-3 pre-hydration textarea rx_value(\"\\n\\nhello\")",
    orig_ta_rxval.get_input_value(),
    "\n\nhello",
  )
  r.check_eq_str(
    "def06 ADV-3 pre-hydration textarea attr(value, \"\\n\")",
    orig_ta_only_nl.get_input_value(),
    "\n",
  )
  r.check_eq_str(
    "def06 ADV-3 pre-hydration textarea plain (no extra newline)",
    orig_ta_plain.get_input_value(),
    "plain",
  )
  r.check_eq_str(
    "def06 ADV-3 pre-hydration textarea child text(\"\\nworld\")",
    orig_ta_kid.get_input_value(),
    "\nworld",
  )
  r.check_eq_str(
    "def06 ADV-3b pre-hydration textarea empty-prefixed child \"\\nsecond\"",
    orig_ta_ep.get_input_value(),
    "\nsecond",
  )
  r.check_eq_str(
    "def06 ADV-3b pre-hydration title/style/script leading \\n not doubled",
    orig_title_nl.as_node().text_content() +
    "|" +
    orig_style_nl.as_node().text_content() +
    "|" +
    orig_script_nl.as_node().text_content(),
    "\nTitleLine|\n.k{margin:0}|\n{\"ok\":1}",
  )

  let m_d6 : Array[@hydration.HydrationMismatch] = []
  let r_d6 = @hydration.hydrate_root(
    rt,
    app,
    v_d6,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_d6.push(m) }),
  )
  r.check_eq_str(
    "def06 ADV-3/3b textarea/title/style/script leading newline: 0 mismatches",
    format_mismatches(m_d6),
    "",
  )
  r.check(
    "def06 ADV-3/3b: text node identities preserved (same_node === true)",
    orig_ta_kid_txt.same_node(orig_ta_kid.as_node().first_child().unwrap()) &&
    orig_ta_ep_txt.same_node(orig_ta_ep.as_node().last_child().unwrap()) &&
    orig_title_nl_txt.same_node(orig_title_nl.as_node().first_child().unwrap()) &&
    orig_style_nl_txt.same_node(orig_style_nl.as_node().first_child().unwrap()) &&
    orig_script_nl_txt.same_node(
      orig_script_nl.as_node().first_child().unwrap(),
    ),
  )

  rx_ta_nl.set("\nupdated")
  empty_lead.set("FIRST")
  r.check_eq_str(
    "def06: rx_value updated",
    orig_ta_rxval.get_input_value(),
    "\nupdated",
  )
  r.check_eq_str(
    "def06: empty_lead updated before \\nsecond",
    orig_ta_ep.get_input_value(),
    "FIRST\nsecond",
  )

  r_d6.destroy()
  empty_lead.dispose()
  rx_ta_nl.dispose()
  r.check_clean("def06: clean", rt)

  @core.set_dev_diagnostics_enabled(false)
  @core.disable_retained_diagnostics()
}
