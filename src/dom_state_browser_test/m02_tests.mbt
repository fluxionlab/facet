///|
/// T15: `RxDOMScroll` initial sync read, vertical/horizontal scroll updates,
/// `refresh()`, value-equality deduplication, external atom preservation & cleanup.
fn t15_scroll_sync_events_dedup_and_external(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let ext_atom : @delta.Atom[@dom_state.ScrollPosition?] = @delta.atom(rt, None)
  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let inner_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut owned_opt : @dom_state.RxDOMScroll? = None
  let mut ext_opt : @dom_state.RxDOMScroll? = None

  let app = @core.component(name="T15ScrollApp", fn(_ctx) {
    let sc_owned = @dom_state.RxDOMScroll::new(rt)
    let sc_ext = @dom_state.RxDOMScroll::new(rt, value=ext_atom)
    owned_opt = Some(sc_owned)
    ext_opt = Some(sc_ext)
    @core.div()
    ..style("width", "120px")
    ..style("height", "100px")
    ..style("overflow", "auto")
    ..style("overflow-anchor", "none")
    ..ref_el(box_ref)
    ..apply_fn(sc_owned.bind_el())
    ..apply_fn(sc_ext.bind_el())
    ..child(
      @core.div()
      ..style("width", "320px")
      ..style("height", "420px")
      ..ref_el(inner_ref)
      .to_view(),
    )
    .to_view()
  })

  root.render(app)
  let sc = owned_opt.unwrap()
  let sc_ext = ext_opt.unwrap()
  let box_el = box_ref.get().unwrap()

  let live = @dom_state.get_dom_state_diagnostics()
  r.check("scroll_live_not_clean", !live.is_clean())
  r.check_eq_int("scroll_live_instances_2", live.active_instances, 2)
  r.check_eq_int("scroll_live_listeners_2", live.active_listeners, 2)

  let init_pos = sc.peek().unwrap()
  r.check_near("scroll_init_top_0", init_pos.scroll_top, 0.0, 0.5)
  r.check_near("scroll_init_left_0", init_pos.scroll_left, 0.0, 0.5)
  r.check("scroll_init_width_ge_300", init_pos.scroll_width >= 300.0)
  r.check("scroll_init_height_ge_400", init_pos.scroll_height >= 400.0)
  r.check("scroll_ext_matches_init", ext_atom.peek() == Some(init_pos))

  let mut notifications : Int32 = 0
  let spy = @delta.on_change(rt, sc.value(), fn(_prev, _next) {
    notifications = notifications + 1
  })

  // Dedup: refresh & synthetic scroll without moving must not fire notifications
  sc.refresh()
  ignore(box_el.dispatch_simple_event("scroll", bubbles=false))
  r.check_eq_int("scroll_dedup_no_move", notifications, 0)

  // Real vertical + horizontal scroll
  js_set_scroll_top(box_el, 85.0)
  js_set_scroll_left(box_el, 40.0)
  r.after_raf(2, fn() {
    let pos1 = sc.peek().unwrap()
    r.check_near("scroll_top_85", pos1.scroll_top, 85.0, 1.0)
    r.check_near("scroll_left_40", pos1.scroll_left, 40.0, 1.0)
    r.check("scroll_ext_matches_updated", ext_atom.peek() == Some(pos1))
    r.check("scroll_notified_on_move", notifications >= 1)
    let count_after_move = notifications

    // Grow inner content and refresh()
    inner_ref.get().unwrap().set_style_property("height", "620px")
    sc.refresh()
    let pos2 = sc.peek().unwrap()
    r.check("scroll_height_refreshed_ge_600", pos2.scroll_height >= 600.0)
    r.check_eq_int(
      "scroll_notified_once_on_refresh",
      notifications,
      count_after_move + 1,
    )

    spy.dispose()
    root.destroy()

    r.check("scroll_owned_destroyed", sc.is_destroyed())
    r.check("scroll_ext_destroyed", sc_ext.is_destroyed())
    r.check("scroll_owned_none", sc.peek() == None)
    r.check("scroll_owned_atom_disposed", !sc.value().is_alive())
    r.check("scroll_ext_none", ext_atom.peek() == None)
    r.check("scroll_ext_atom_alive", ext_atom.is_alive())
    r.check_eq_int(
      "scroll_listeners_zero",
      @dom_state.get_dom_state_diagnostics().active_listeners,
      0,
    )

    // Scroll detached element -> no dirty write
    js_set_scroll_top(box_el, 150.0)
    ignore(box_el.dispatch_simple_event("scroll", bubbles=false))
    r.check("scroll_no_dirty_write_ext", ext_atom.peek() == None)

    ext_atom.dispose()
    r.check_double_clean("after_t15_destroy", rt)
    done()
  })
}

///|
/// T16: `RxDOMFocus` pre-focused initial sync check, direct focus/blur,
/// descendant `focusin`/`focusout` bubbling without inner-move flicker,
/// `refresh()`, value-equality deduplication & external atom preservation.
fn t16_focus_sync_descendants_blur_and_external(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()

  // Part A: Element ALREADY focused BEFORE attaching RxDOMFocus -> initial Some(true)
  let pre_input = @dom.create_html_element("input")
  app.as_node().append_child(pre_input.as_node())
  pre_input.focus()
  let pre_focus = @dom_state.RxDOMFocus::new(rt)
  pre_focus.set_element(Some(pre_input))
  r.check("prefocused_init_true", pre_focus.peek() == Some(true))
  pre_input.blur()
  r.check("prefocused_after_blur_false", pre_focus.peek() == Some(false))
  pre_focus.destroy()
  r.check("prefocused_destroyed_none", pre_focus.peek() == None)
  r.check_double_clean("after_prefocused_part", rt)

  // Part B: Container with two descendant inputs + outside button
  app.as_node().clear_children()
  let root = @core.create_root(rt, app)
  let ext_atom : @delta.Atom[Bool?] = @delta.atom(rt, None)
  let in1_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let in2_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let out_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut owned_opt : @dom_state.RxDOMFocus? = None
  let mut ext_opt : @dom_state.RxDOMFocus? = None

  let view = @core.component(name="T16FocusApp", fn(_ctx) {
    let f_owned = @dom_state.RxDOMFocus::new(rt)
    let f_ext = @dom_state.RxDOMFocus::new(rt, value=ext_atom)
    owned_opt = Some(f_owned)
    ext_opt = Some(f_ext)
    @core.div()
    ..children([
      @core.div()
      ..apply_fn(f_owned.bind_el())
      ..apply_fn(f_ext.bind_el())
      ..children([
        @core.input()..ref_el(in1_ref).to_view(),
        @core.input()..ref_el(in2_ref).to_view(),
      ])
      .to_view(),
      @core.button()..ref_el(out_ref)..text("outside").to_view(),
    ])
    .to_view()
  })

  root.render(view)
  let f = owned_opt.unwrap()
  let f_ext = ext_opt.unwrap()
  let in1 = in1_ref.get().unwrap()
  let in2 = in2_ref.get().unwrap()
  let out_btn = out_ref.get().unwrap()

  let live = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("focus_live_instances_2", live.active_instances, 2)
  r.check_eq_int("focus_live_listeners_4", live.active_listeners, 4)
  r.check("focus_init_false", f.peek() == Some(false))
  r.check("focus_ext_init_false", ext_atom.peek() == Some(false))

  let mut transitions : Int32 = 0
  let spy = @delta.on_change(rt, f.value(), fn(_prev, _next) {
    transitions = transitions + 1
  })

  // Refresh while unfocused -> deduped (0 transitions)
  f.refresh()
  r.check_eq_int("focus_dedup_refresh", transitions, 0)

  // Focus descendant #1 -> true
  in1.focus()
  r.check("focus_in1_true", f.peek() == Some(true))
  r.check("focus_ext_in1_true", ext_atom.peek() == Some(true))
  r.check_eq_int("focus_transitions_1", transitions, 1)

  // Move focus directly to sibling descendant #2 inside same container -> stays true with ZERO flicker!
  in2.focus()
  r.check("focus_in2_stays_true", f.peek() == Some(true))
  r.check_eq_int("focus_no_flicker_between_descendants", transitions, 1)

  // Move focus outside container -> false
  out_btn.focus()
  r.check("focus_outside_false", f.peek() == Some(false))
  r.check("focus_ext_outside_false", ext_atom.peek() == Some(false))
  r.check_eq_int("focus_transitions_2", transitions, 2)

  // Focus in2 again then blur -> true -> false
  in2.focus()
  r.check("focus_in2_again_true", f.peek() == Some(true))
  in2.blur()
  r.check("focus_in2_blur_false", f.peek() == Some(false))
  r.check_eq_int("focus_transitions_4", transitions, 4)

  spy.dispose()
  root.destroy()

  r.check("focus_owned_destroyed", f.is_destroyed())
  r.check("focus_ext_destroyed", f_ext.is_destroyed())
  r.check("focus_owned_none", f.peek() == None)
  r.check("focus_owned_atom_disposed", !f.value().is_alive())
  r.check("focus_ext_none", ext_atom.peek() == None)
  r.check("focus_ext_atom_alive", ext_atom.is_alive())
  r.check_eq_int(
    "focus_listeners_zero",
    @dom_state.get_dom_state_diagnostics().active_listeners,
    0,
  )

  // Post-destroy focus event causes zero dirty write
  in1.focus()
  r.check("focus_no_dirty_write_ext", ext_atom.peek() == None)
  ext_atom.dispose()
  r.check_double_clean("after_t16_destroy", rt)
  done()
}

///|
/// T17: `RxDOMHover` initial `:hover` sync check, `mouseenter`/`mouseleave`,
/// value-equality dedup, `refresh()`, external atom preservation & cleanup.
fn t17_hover_sync_events_dedup_and_external(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let ext_atom : @delta.Atom[Bool?] = @delta.atom(rt, None)
  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut owned_opt : @dom_state.RxDOMHover? = None
  let mut ext_opt : @dom_state.RxDOMHover? = None

  let view = @core.component(name="T17HoverApp", fn(_ctx) {
    let h_owned = @dom_state.RxDOMHover::new(rt)
    let h_ext = @dom_state.RxDOMHover::new(rt, value=ext_atom)
    owned_opt = Some(h_owned)
    ext_opt = Some(h_ext)
    @core.div()
    ..style("width", "100px")
    ..style("height", "40px")
    ..ref_el(box_ref)
    ..apply_fn(h_owned.bind_el())
    ..apply_fn(h_ext.bind_el())
    ..text("hover target")
    .to_view()
  })

  root.render(view)
  let h = owned_opt.unwrap()
  let h_ext = ext_opt.unwrap()
  let box_el = box_ref.get().unwrap()

  let live = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("hover_live_instances_2", live.active_instances, 2)
  r.check_eq_int("hover_live_listeners_4", live.active_listeners, 4)
  r.check("hover_init_false", h.peek() == Some(false))
  r.check("hover_ext_init_false", ext_atom.peek() == Some(false))

  let mut transitions : Int32 = 0
  let spy = @delta.on_change(rt, h.value(), fn(_prev, _next) {
    transitions = transitions + 1
  })

  // Mouse enter -> true
  js_dispatch_mouse_event(box_el, "mouseenter")
  r.check("hover_enter_true", h.peek() == Some(true))
  r.check("hover_ext_enter_true", ext_atom.peek() == Some(true))
  r.check_eq_int("hover_transitions_1", transitions, 1)

  // Duplicate mouseenter -> deduped
  js_dispatch_mouse_event(box_el, "mouseenter")
  r.check_eq_int("hover_dedup_enter", transitions, 1)

  // Mouse leave -> false
  js_dispatch_mouse_event(box_el, "mouseleave")
  r.check("hover_leave_false", h.peek() == Some(false))
  r.check("hover_ext_leave_false", ext_atom.peek() == Some(false))
  r.check_eq_int("hover_transitions_2", transitions, 2)

  // Duplicate mouseleave + refresh -> deduped
  js_dispatch_mouse_event(box_el, "mouseleave")
  h.refresh()
  r.check("hover_after_refresh_false", h.peek() == Some(false))
  r.check_eq_int("hover_dedup_leave_refresh", transitions, 2)

  spy.dispose()
  root.destroy()

  r.check("hover_owned_destroyed", h.is_destroyed())
  r.check("hover_ext_destroyed", h_ext.is_destroyed())
  r.check("hover_owned_none", h.peek() == None)
  r.check("hover_owned_atom_disposed", !h.value().is_alive())
  r.check("hover_ext_none", ext_atom.peek() == None)
  r.check("hover_ext_atom_alive", ext_atom.is_alive())
  r.check_eq_int(
    "hover_listeners_zero",
    @dom_state.get_dom_state_diagnostics().active_listeners,
    0,
  )

  // Post-destroy mouseenter causes zero dirty write
  js_dispatch_mouse_event(box_el, "mouseenter")
  r.check("hover_no_dirty_write_ext", ext_atom.peek() == None)
  ext_atom.dispose()
  r.check_double_clean("after_t17_destroy", rt)
  done()
}

///|
/// T18: `RxDOMIntersection` in a real scrollable container (with `root`, `root_margin`,
/// and multi-step `thresholds`), viewport (`root=None`) observation, real-browser
/// negative/positive qualification of `active_intersection_observers`, external atom
/// preservation, and zero leak on destroy.
fn t18_intersection_scroll_container_viewport_and_diag(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let ext_atom : @delta.Atom[@dom_state.IntersectionState?] = @delta.atom(
    rt,
    None,
  )

  // Scroll container: 100px tall; spacer 220px; target 60px; tail 200px
  let scroller = @dom.create_html_element("div")
  scroller.set_style_css_text(
    "width: 200px; height: 100px; overflow: auto; overflow-anchor: none; position: relative;",
  )
  let top_spacer = @dom.create_html_element("div")
  top_spacer.set_style_css_text("height: 220px;")
  let target = @dom.create_html_element("div")
  target.set_style_css_text("width: 80px; height: 60px;")
  let bottom_spacer = @dom.create_html_element("div")
  bottom_spacer.set_style_css_text("height: 200px;")
  scroller.as_node().append_child(top_spacer.as_node())
  scroller.as_node().append_child(target.as_node())
  scroller.as_node().append_child(bottom_spacer.as_node())
  app.as_node().append_child(scroller.as_node())

  let inter_main = @dom_state.RxDOMIntersection::new(
    rt,
    options=@dom_state.IntersectionOptions::new(root=scroller, thresholds=[
      0.0, 0.5, 1.0,
    ]),
  )
  let inter_margin = @dom_state.RxDOMIntersection::new(
    rt,
    options=@dom_state.IntersectionOptions::new(
      root=scroller,
      root_margin="80px",
      thresholds=[0.0],
    ),
    value=ext_atom,
  )
  inter_main.set_element(Some(target))
  inter_margin.set_element(Some(target))

  // Real-browser negative diagnostic qualification: active_intersection_observers == 2 -> !is_clean()
  let live = @dom_state.get_dom_state_diagnostics()
  r.check("inter_negative_not_clean", !live.is_clean())
  r.check_eq_int("inter_live_instances_2", live.active_instances, 2)
  r.check_eq_int("inter_live_obs_2", live.active_intersection_observers, 2)

  r.after_raf(2, fn() {
    // Initially scrollTop = 0: target top is at 220px below 100px container (120px gap > 80px margin)
    let st0 = inter_main.peek().unwrap()
    let stm0 = inter_margin.peek().unwrap()
    r.check("inter_init_not_intersecting", !st0.is_intersecting)
    r.check_near("inter_init_ratio_0", st0.intersection_ratio, 0.0, 0.01)
    r.check_near(
      "inter_init_bcr_h_60",
      st0.bounding_client_rect.height,
      60.0,
      1.0,
    )
    r.check("inter_init_root_bounds_some", st0.root_bounds is Some(_))
    r.check_near(
      "inter_init_root_bounds_h_100",
      st0.root_bounds.unwrap().height,
      100.0,
      1.0,
    )
    r.check("inter_margin_init_false", !stm0.is_intersecting)

    // Scroll to 70: target top at 150px (50px below 100px container -> inside 80px root_margin, outside 0px)
    js_set_scroll_top(scroller, 70.0)
    r.after_raf(2, fn() {
      r.check(
        "inter_main_still_false_at_70",
        !inter_main.peek().unwrap().is_intersecting,
      )
      r.check(
        "inter_margin_true_at_70",
        inter_margin.peek().unwrap().is_intersecting,
      )
      r.check(
        "inter_ext_matches_margin",
        ext_atom.peek() == inter_margin.peek(),
      )

      // Scroll to 150: target top at 70px -> 30px of 60px visible (~0.5 ratio)
      js_set_scroll_top(scroller, 150.0)
      r.after_raf(2, fn() {
        let st_half = inter_main.peek().unwrap()
        r.check("inter_half_true", st_half.is_intersecting)
        r.check(
          "inter_half_ratio_mid",
          st_half.intersection_ratio >= 0.4 &&
          st_half.intersection_ratio <= 0.65,
        )

        // Scroll to 200: target top at 20px -> fully inside 0..100 (~1.0 ratio)
        js_set_scroll_top(scroller, 200.0)
        r.after_raf(2, fn() {
          let st_full = inter_main.peek().unwrap()
          r.check("inter_full_true", st_full.is_intersecting)
          r.check("inter_full_ratio_ge_095", st_full.intersection_ratio >= 0.95)
          r.check_near(
            "inter_full_rect_h_60",
            st_full.intersection_rect.height,
            60.0,
            1.0,
          )

          // Scroll back to 0 -> leaves visible area
          js_set_scroll_top(scroller, 0.0)
          r.after_raf(2, fn() {
            let st_out = inter_main.peek().unwrap()
            r.check("inter_back_out_false", !st_out.is_intersecting)
            r.check_near(
              "inter_back_out_ratio_0",
              st_out.intersection_ratio,
              0.0,
              0.01,
            )

            // Destroy both scroll-container observers
            inter_main.destroy()
            inter_margin.destroy()
            r.check("inter_main_atom_disposed", !inter_main.value().is_alive())
            r.check("inter_ext_none", ext_atom.peek() == None)
            r.check("inter_ext_alive", ext_atom.is_alive())
            r.check_eq_int(
              "inter_obs_zero_after_destroy",
              @dom_state.get_dom_state_diagnostics().active_intersection_observers,
              0,
            )

            // Part B: Viewport (root = None) observation + empty root_margin/thresholds normalization
            let vp_el = @dom.create_html_element("div")
            vp_el.set_style_css_text("width: 60px; height: 40px;")
            app.as_node().append_child(vp_el.as_node())
            let inter_vp = @dom_state.RxDOMIntersection::new(rt)
            let inter_empty_opts = @dom_state.RxDOMIntersection::new(
              rt,
              options=@dom_state.IntersectionOptions::new(root_margin="", thresholds=[]),
            )
            inter_vp.set_element(Some(vp_el))
            inter_empty_opts.set_element(Some(vp_el))
            r.check_eq_int(
              "inter_vp_obs_2",
              @dom_state.get_dom_state_diagnostics().active_intersection_observers,
              2,
            )

            r.after_raf(2, fn() {
              let vp1 = inter_vp.peek().unwrap()
              r.check("inter_vp_visible_true", vp1.is_intersecting)
              r.check("inter_vp_ratio_ge_095", vp1.intersection_ratio >= 0.95)
              r.check("inter_vp_root_bounds_some", vp1.root_bounds is Some(_))
              r.check(
                "inter_empty_opts_visible_true",
                inter_empty_opts.peek().unwrap().is_intersecting,
              )

              // Push far outside viewport
              vp_el.set_style_property("margin-top", "2500px")
              r.after_raf(2, fn() {
                let vp2 = inter_vp.peek().unwrap()
                r.check("inter_vp_offscreen_false", !vp2.is_intersecting)
                r.check_near(
                  "inter_vp_offscreen_ratio_0",
                  vp2.intersection_ratio,
                  0.0,
                  0.01,
                )
                r.check(
                  "inter_empty_opts_offscreen_false",
                  !inter_empty_opts.peek().unwrap().is_intersecting,
                )

                inter_vp.destroy()
                inter_empty_opts.destroy()
                ext_atom.dispose()
                r.check_double_clean("after_t18_destroy", rt)
                done()
              })
            })
          })
        })
      })
    })
  })
}

///|
/// T19: `RxDOMIntersection` auxiliary re-observation triggers (`refresh()`, `Events`,
/// `Signal`, `SignalFn`) and `FunctionHost` `true -> false -> true -> root.destroy()`
/// roundtrip proving `rt.without_owner` isolation on `RxDOMIntersection`.
fn t19_intersection_triggers_and_function_host_roundtrip(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let el = @dom.create_html_element("div")
  el.set_style_css_text("width: 60px; height: 40px; margin-left: 0px;")
  let trigger_btn = @dom.create_html_element("button")
  app.as_node().append_child(el.as_node())
  app.as_node().append_child(trigger_btn.as_node())

  let sig_atom = @delta.atom(rt, false)
  let fn_tick = @delta.atom(rt, 0)

  let inter_manual = @dom_state.RxDOMIntersection::new(rt)
  let inter_ev = @dom_state.RxDOMIntersection::new(
    rt,
    trigger=Events([
      @dom_state.RectEventTrigger::new(Element(trigger_btn), "ping"),
    ]),
  )
  let inter_sig = @dom_state.RxDOMIntersection::new(
    rt,
    trigger=Signal(sig_atom),
  )
  let inter_sigfn = @dom_state.RxDOMIntersection::new(
    rt,
    trigger=SignalFn(fn() { fn_tick.get() > 0 }),
  )

  inter_manual.set_element(Some(el))
  inter_ev.set_element(Some(el))
  inter_sig.set_element(Some(el))
  inter_sigfn.set_element(Some(el))

  let d_init = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t19_obs_4", d_init.active_intersection_observers, 4)
  r.check_eq_int("t19_listeners_1", d_init.active_listeners, 1)
  r.check_eq_int("t19_sig_effects_2", d_init.active_signal_effects, 2)

  r.after_raf(2, fn() {
    let left0 = inter_manual.peek().unwrap().bounding_client_rect.left
    r.check(
      "t19_all_intersecting_init",
      inter_ev.peek().unwrap().is_intersecting,
    )

    // Move horizontally while staying 100% intersecting (no threshold crossed):
    // 1. Explicit refresh()
    el.set_style_property("margin-left", "40px")
    inter_manual.refresh()
    r.after_raf(2, fn() {
      let left1 = inter_manual.peek().unwrap().bounding_client_rect.left
      r.check_near("t19_manual_refresh_left_delta", left1 - left0, 40.0, 1.0)

      // 2. Events trigger
      el.set_style_property("margin-left", "90px")
      ignore(trigger_btn.dispatch_simple_event("ping"))
      r.after_raf(2, fn() {
        let left2 = inter_ev.peek().unwrap().bounding_client_rect.left
        r.check_near("t19_events_trigger_left_delta", left2 - left0, 90.0, 1.0)

        // 3. Signal(Atom[Bool]) trigger
        el.set_style_property("margin-left", "150px")
        sig_atom.set(true)
        r.after_raf(2, fn() {
          let left3 = inter_sig.peek().unwrap().bounding_client_rect.left
          r.check_near(
            "t19_signal_trigger_left_delta",
            left3 - left0,
            150.0,
            1.0,
          )

          // 4. SignalFn trigger
          el.set_style_property("margin-left", "210px")
          fn_tick.set(1)
          r.after_raf(2, fn() {
            let left4 = inter_sigfn.peek().unwrap().bounding_client_rect.left
            r.check_near(
              "t19_signalfn_trigger_left_delta",
              left4 - left0,
              210.0,
              1.0,
            )

            inter_manual.destroy()
            inter_ev.destroy()
            inter_sig.destroy()
            inter_sigfn.destroy()
            sig_atom.dispose()
            fn_tick.dispose()

            // Deferred PlainRef microtask cancel race on RxDOMIntersection(Events)
            let pending_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
            let inter_mt = @dom_state.RxDOMIntersection::new(
              rt,
              trigger=Events([
                @dom_state.RectEventTrigger::new(
                  PlainRef(pending_ref),
                  "scroll",
                ),
              ]),
            )
            inter_mt.set_element(Some(el))
            r.check_eq_int(
              "t19_mt_pending_1",
              @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
              1,
            )
            inter_mt.destroy()
            pending_ref.set(Some(trigger_btn))
            r.check_eq_int(
              "t19_mt_pending_0_sync",
              @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
              0,
            )
            r.check_double_clean("after_t19_part_a", rt)

            // Part B: FunctionHost true -> false -> true -> root.destroy() with RxDOMIntersection(Signal)
            app.as_node().clear_children()
            let root = @core.create_root(rt, app)
            let visible = @delta.atom(rt, true)
            let fh_sig = @delta.atom(rt, false)
            let mut fh_inter_opt : @dom_state.RxDOMIntersection? = None

            let fh_app = @core.component(name="T19FhApp", fn(_ctx) {
              let inter = @dom_state.RxDOMIntersection::new(
                rt,
                trigger=Signal(fh_sig),
              )
              fh_inter_opt = Some(inter)
              @core.div()
              ..child(
                @core.show(fn() { visible.get() }, fn() {
                  @core.div()
                  ..style("width", "70px")
                  ..style("height", "35px")
                  ..apply_fn(inter.bind_el())
                  .to_view()
                }),
              )
              .to_view()
            })

            root.render(fh_app)
            let fh_inter = fh_inter_opt.unwrap()
            let df1 = @dom_state.get_dom_state_diagnostics()
            r.check_eq_int(
              "t19_fh_p1_obs_1",
              df1.active_intersection_observers,
              1,
            )
            r.check_eq_int("t19_fh_p1_sig_1", df1.active_signal_effects, 1)

            r.after_raf(2, fn() {
              r.check(
                "t19_fh_p1_intersecting",
                fh_inter.peek().unwrap().is_intersecting,
              )

              // Hide branch -> eval_scope disposed, observer & signal effect must clean up
              visible.set(false)
              r.check("t19_fh_p2_none", fh_inter.peek() == None)
              let df2 = @dom_state.get_dom_state_diagnostics()
              r.check_eq_int(
                "t19_fh_p2_obs_0",
                df2.active_intersection_observers,
                0,
              )
              r.check_eq_int("t19_fh_p2_sig_0", df2.active_signal_effects, 0)
              fh_sig.set(true)
              fh_sig.set(false)
              r.check("t19_fh_p2_no_dirty_write", fh_inter.peek() == None)

              // Show branch again -> rx_ref & on_change MUST still be alive!
              visible.set(true)
              let df3 = @dom_state.get_dom_state_diagnostics()
              r.check_eq_int(
                "t19_fh_p3_obs_1",
                df3.active_intersection_observers,
                1,
              )
              r.check_eq_int("t19_fh_p3_sig_1", df3.active_signal_effects, 1)

              r.after_raf(2, fn() {
                r.check(
                  "t19_fh_p3_rebound_intersecting",
                  fh_inter.peek().unwrap().is_intersecting,
                )

                root.destroy()
                visible.dispose()
                fh_sig.dispose()
                r.check("t19_fh_p4_destroyed", fh_inter.is_destroyed())
                r.check("t19_fh_p4_none", fh_inter.peek() == None)
                r.check_double_clean("after_t19_part_b", rt)
                done()
              })
            })
          })
        })
      })
    })
  })
}

///|
/// T20: Unified ALL-6-classes direct cross-element switch `A -> B` (without `None`)
/// and same-element idempotency verification. Guarantees zero stale listeners,
/// zero stale observers, and zero dirty writes from old element A across all 6 classes.
fn t20_all_six_direct_cross_element_switch(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()

  // Pair A & B for Rect/Size
  let box_a = @dom.create_html_element("div")
  box_a.set_style_css_text(
    "box-sizing: content-box; width: 100px; height: 40px;",
  )
  let box_b = @dom.create_html_element("div")
  box_b.set_style_css_text(
    "box-sizing: content-box; width: 200px; height: 40px;",
  )
  let ping_el = @dom.create_html_element("button")

  // Pair A & B for Scroll
  let scroll_a = @dom.create_html_element("div")
  scroll_a.set_style_css_text(
    "width: 100px; height: 60px; overflow: auto; overflow-anchor: none;",
  )
  let scroll_a_in = @dom.create_html_element("div")
  scroll_a_in.set_style_css_text("width: 100px; height: 300px;")
  scroll_a.as_node().append_child(scroll_a_in.as_node())

  let scroll_b = @dom.create_html_element("div")
  scroll_b.set_style_css_text(
    "width: 100px; height: 60px; overflow: auto; overflow-anchor: none;",
  )
  let scroll_b_in = @dom.create_html_element("div")
  scroll_b_in.set_style_css_text("width: 100px; height: 300px;")
  scroll_b.as_node().append_child(scroll_b_in.as_node())

  // Pair A & B for Focus
  let focus_a = @dom.create_html_element("input")
  let focus_b = @dom.create_html_element("input")

  // Pair A & B for Hover
  let hover_a = @dom.create_html_element("div")
  hover_a.set_style_css_text("width: 50px; height: 20px;")
  let hover_b = @dom.create_html_element("div")
  hover_b.set_style_css_text("width: 50px; height: 20px;")

  // Pair A & B for Intersection (independent absolute positioning so moving A never moves B)
  let inter_a = @dom.create_html_element("div")
  inter_a.set_style_css_text(
    "position: absolute; top: 0px; left: 400px; width: 50px; height: 30px;",
  )
  let inter_b = @dom.create_html_element("div")
  inter_b.set_style_css_text(
    "position: absolute; top: 0px; left: 500px; width: 80px; height: 30px;",
  )

  app.as_node().append_child(box_a.as_node())
  app.as_node().append_child(box_b.as_node())
  app.as_node().append_child(ping_el.as_node())
  app.as_node().append_child(scroll_a.as_node())
  app.as_node().append_child(scroll_b.as_node())
  app.as_node().append_child(focus_a.as_node())
  app.as_node().append_child(focus_b.as_node())
  app.as_node().append_child(hover_a.as_node())
  app.as_node().append_child(hover_b.as_node())
  app.as_node().append_child(inter_a.as_node())
  app.as_node().append_child(inter_b.as_node())

  let s_rect = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([@dom_state.RectEventTrigger::new(Element(ping_el), "ping")]),
  )
  let s_size = @dom_state.RxDOMSize::new(rt)
  let s_scroll = @dom_state.RxDOMScroll::new(rt)
  let s_focus = @dom_state.RxDOMFocus::new(rt)
  let s_hover = @dom_state.RxDOMHover::new(rt)
  let s_inter = @dom_state.RxDOMIntersection::new(rt)

  // 1. Bind all 6 to A
  s_rect.set_element(Some(box_a))
  s_size.set_element(Some(box_a))
  s_scroll.set_element(Some(scroll_a))
  s_focus.set_element(Some(focus_a))
  s_hover.set_element(Some(hover_a))
  s_inter.set_element(Some(inter_a))

  let d_a = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t20_a_instances_6", d_a.active_instances, 6)
  r.check_eq_int("t20_a_resize_targets_1", d_a.active_resize_targets, 1)
  r.check_eq_int("t20_a_resize_obs_1", d_a.active_resize_observers, 1)
  r.check_eq_int("t20_a_inter_obs_1", d_a.active_intersection_observers, 1)
  // 1 rect + 1 scroll + 2 focus + 2 hover = 6 listeners
  r.check_eq_int("t20_a_listeners_6", d_a.active_listeners, 6)

  // 2. Same-element rebind MUST be strictly idempotent for all 6
  s_rect.set_element(Some(box_a))
  s_size.set_element(Some(box_a))
  s_scroll.set_element(Some(scroll_a))
  s_focus.set_element(Some(focus_a))
  s_hover.set_element(Some(hover_a))
  s_inter.set_element(Some(inter_a))

  let d_same = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t20_same_resize_targets_1", d_same.active_resize_targets, 1)
  r.check_eq_int("t20_same_resize_obs_1", d_same.active_resize_observers, 1)
  r.check_eq_int(
    "t20_same_inter_obs_1",
    d_same.active_intersection_observers,
    1,
  )
  r.check_eq_int("t20_same_listeners_6", d_same.active_listeners, 6)

  // 3. Direct switch A -> B WITHOUT passing through None on ALL 6!
  s_rect.set_element(Some(box_b))
  s_size.set_element(Some(box_b))
  s_scroll.set_element(Some(scroll_b))
  s_focus.set_element(Some(focus_b))
  s_hover.set_element(Some(hover_b))
  s_inter.set_element(Some(inter_b))

  let d_b = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t20_b_resize_targets_1", d_b.active_resize_targets, 1)
  r.check_eq_int("t20_b_resize_obs_1", d_b.active_resize_observers, 1)
  r.check_eq_int("t20_b_inter_obs_1", d_b.active_intersection_observers, 1)
  r.check_eq_int("t20_b_listeners_6", d_b.active_listeners, 6)

  r.after_raf(2, fn() {
    r.check_near("t20_b_rect_200", s_rect.peek().unwrap().width, 200.0, 0.5)
    r.check_near("t20_b_size_200", s_size.peek().unwrap().width, 200.0, 0.5)
    r.check_near(
      "t20_b_scroll_0",
      s_scroll.peek().unwrap().scroll_top,
      0.0,
      0.5,
    )
    r.check("t20_b_focus_false", s_focus.peek() == Some(false))
    r.check("t20_b_hover_false", s_hover.peek() == Some(false))
    r.check("t20_b_inter_true", s_inter.peek().unwrap().is_intersecting)
    r.check_near(
      "t20_b_inter_w_80",
      s_inter.peek().unwrap().bounding_client_rect.width,
      80.0,
      1.0,
    )

    // Install spies AFTER B has stabilized to verify ZERO dirty writes from A!
    let mut dirty_writes : Int32 = 0
    let sp1 = @delta.on_change(rt, s_rect.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })
    let sp2 = @delta.on_change(rt, s_size.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })
    let sp3 = @delta.on_change(rt, s_scroll.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })
    let sp4 = @delta.on_change(rt, s_focus.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })
    let sp5 = @delta.on_change(rt, s_hover.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })
    let sp6 = @delta.on_change(rt, s_inter.value(), fn(_p, _n) {
      dirty_writes = dirty_writes + 1
    })

    // 4. Mutate ALL old A elements -> ZERO dirty writes!
    box_a.set_style_property("width", "390px")
    js_set_scroll_top(scroll_a, 120.0)
    focus_a.focus()
    js_dispatch_mouse_event(hover_a, "mouseenter")
    inter_a.set_style_property("top", "2600px")
    ignore(ping_el.dispatch_simple_event("ping"))

    r.after_raf(2, fn() {
      r.check_eq_int("t20_zero_dirty_writes_from_old_a", dirty_writes, 0)
      r.check_near(
        "t20_rect_still_b_200",
        s_rect.peek().unwrap().width,
        200.0,
        0.5,
      )
      r.check_near(
        "t20_size_still_b_200",
        s_size.peek().unwrap().width,
        200.0,
        0.5,
      )
      r.check_near(
        "t20_scroll_still_b_0",
        s_scroll.peek().unwrap().scroll_top,
        0.0,
        0.5,
      )
      r.check("t20_focus_still_b_false", s_focus.peek() == Some(false))
      r.check("t20_hover_still_b_false", s_hover.peek() == Some(false))
      r.check("t20_inter_still_b_true", s_inter.peek().unwrap().is_intersecting)

      // 5. Mutate ALL new B elements -> ALL 6 update to B's new state!
      box_b.set_style_property("width", "260px")
      ignore(ping_el.dispatch_simple_event("ping"))
      js_set_scroll_top(scroll_b, 90.0)
      focus_b.focus()
      js_dispatch_mouse_event(hover_b, "mouseenter")
      inter_b.set_style_property("top", "2600px")

      r.after_raf(2, fn() {
        r.check_near(
          "t20_b_rect_updated_260",
          s_rect.peek().unwrap().width,
          260.0,
          0.5,
        )
        r.check_near(
          "t20_b_size_updated_260",
          s_size.peek().unwrap().width,
          260.0,
          0.5,
        )
        r.check_near(
          "t20_b_scroll_updated_90",
          s_scroll.peek().unwrap().scroll_top,
          90.0,
          1.0,
        )
        r.check("t20_b_focus_updated_true", s_focus.peek() == Some(true))
        r.check("t20_b_hover_updated_true", s_hover.peek() == Some(true))
        r.check(
          "t20_b_inter_updated_false",
          !s_inter.peek().unwrap().is_intersecting,
        )

        sp1.dispose()
        sp2.dispose()
        sp3.dispose()
        sp4.dispose()
        sp5.dispose()
        sp6.dispose()
        s_rect.destroy()
        s_size.destroy()
        s_scroll.destroy()
        s_focus.destroy()
        s_hover.destroy()
        s_inter.destroy()
        r.check_double_clean("after_t20_destroy_all_six", rt)
        done()
      })
    })
  })
}

///|
/// T21: `FunctionHost` branches and `RxListHost` rows automatically clean up
/// `RxDOMScroll`, `RxDOMFocus`, `RxDOMHover`, and `RxDOMIntersection`.
fn t21_function_host_and_rx_list_m02_cleanup(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let show_branch = @delta.atom(rt, true)
  let rows = @delta.rx_list(rt, ["r1", "r2"])

  let view = @core.div()
    ..children([
      @core.show(fn() { show_branch.get() }, fn() {
        let sc = @dom_state.RxDOMScroll::new(rt)
        let fc = @dom_state.RxDOMFocus::new(rt)
        let hv = @dom_state.RxDOMHover::new(rt)
        @core.div()
        ..style("height", "40px")
        ..style("overflow", "auto")
        ..apply_fn(sc.bind_el())
        ..apply_fn(fc.bind_el())
        ..apply_fn(hv.bind_el())
        ..child(@core.input().to_view())
        .to_view()
      }),
      @core.rx_list(rows, fn(label) {
        let inter = @dom_state.RxDOMIntersection::new(rt)
        let hv = @dom_state.RxDOMHover::new(rt)
        @core.div()
        ..style("height", "24px")
        ..text(label)
        ..apply_fn(inter.bind_el())
        ..apply_fn(hv.bind_el())
        .to_view()
      }),
    ])
    .to_view()

  root.render(view)
  let d1 = @dom_state.get_dom_state_diagnostics()
  // branch: 3 instances (scroll 1 + focus 2 + hover 2 = 5 listeners)
  // 2 rows: 4 instances (2 inter obs + 2*2 = 4 hover listeners)
  r.check_eq_int("t21_init_instances_7", d1.active_instances, 7)
  r.check_eq_int("t21_init_listeners_9", d1.active_listeners, 9)
  r.check_eq_int("t21_init_inter_obs_2", d1.active_intersection_observers, 2)

  // Turn off FunctionHost branch -> 3 instances & 5 listeners immediately freed
  show_branch.set(false)
  let d2 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t21_branch_off_instances_4", d2.active_instances, 4)
  r.check_eq_int("t21_branch_off_listeners_4", d2.active_listeners, 4)
  r.check_eq_int(
    "t21_branch_off_inter_obs_2",
    d2.active_intersection_observers,
    2,
  )

  // Remove 1 row from RxList -> 2 instances, 2 listeners, 1 inter obs freed
  ignore(rows.splice(0, 1))
  let d3 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t21_splice_instances_2", d3.active_instances, 2)
  r.check_eq_int("t21_splice_listeners_2", d3.active_listeners, 2)
  r.check_eq_int("t21_splice_inter_obs_1", d3.active_intersection_observers, 1)

  root.destroy()
  show_branch.dispose()
  rows.dispose()
  r.check_double_clean("after_t21_destroy", rt)
  done()
}

///|
/// T22: Joint `@ssr.render_to_string` + `@hydration.hydrate_root` with ALL 6
/// `dom_state` classes. Verifies:
/// 1. SSR executes cleanly with zero browser DOM access and leaves zero leaks;
/// 2. `hydrate_root` claims existing SSR DOM elements with 0 mismatches and
///    100% DOM element reference identity (`same_element`);
/// 3. All 6 `dom_state` instances bind to the hydrated nodes, report accurate
///    initial state, respond to live post-hydration DOM interactions, and clean
///    up to strict double-layer zero on `root.destroy()`.
fn t22_ssr_and_hydrate_root_all_six_states(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let ssr_rt = @delta.Runtime::new()

  let mut h_rect_opt : @dom_state.RxDOMRect? = None
  let mut h_size_opt : @dom_state.RxDOMSize? = None
  let mut h_scroll_opt : @dom_state.RxDOMScroll? = None
  let mut h_focus_opt : @dom_state.RxDOMFocus? = None
  let mut h_hover_opt : @dom_state.RxDOMHover? = None
  let mut h_inter_opt : @dom_state.RxDOMIntersection? = None

  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let scroll_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let focus_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let hover_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let inter_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

  let build_view = fn(rt : @delta.Runtime, capture : Bool) -> @core.ViewNode {
    @core.component(name="T22HydrateApp", fn(_ctx) {
      let s_rect = @dom_state.RxDOMRect::new(rt, trigger=Manual)
      let s_size = @dom_state.RxDOMSize::new(rt)
      let s_scroll = @dom_state.RxDOMScroll::new(rt)
      let s_focus = @dom_state.RxDOMFocus::new(rt)
      let s_hover = @dom_state.RxDOMHover::new(rt)
      let s_inter = @dom_state.RxDOMIntersection::new(rt)
      if capture {
        h_rect_opt = Some(s_rect)
        h_size_opt = Some(s_size)
        h_scroll_opt = Some(s_scroll)
        h_focus_opt = Some(s_focus)
        h_hover_opt = Some(s_hover)
        h_inter_opt = Some(s_inter)
      }
      @core.div()
      ..children([
        @core.div()
        ..id("h-box")
        ..style("box-sizing", "content-box")
        ..style("width", "120px")
        ..style("height", "45px")
        ..ref_el(box_ref)
        ..apply_fn(s_rect.bind_el())
        ..apply_fn(s_size.bind_el())
        ..text("box")
        .to_view(),
        @core.div()
        ..id("h-scroll")
        ..style("width", "100px")
        ..style("height", "60px")
        ..style("overflow", "auto")
        ..style("overflow-anchor", "none")
        ..ref_el(scroll_ref)
        ..apply_fn(s_scroll.bind_el())
        ..child(@core.div()..style("height", "240px").to_view())
        .to_view(),
        @core.input()
        ..id("h-focus")
        ..ref_el(focus_ref)
        ..apply_fn(s_focus.bind_el())
        .to_view(),
        @core.div()
        ..id("h-hover")
        ..style("width", "80px")
        ..style("height", "30px")
        ..ref_el(hover_ref)
        ..apply_fn(s_hover.bind_el())
        ..text("hover")
        .to_view(),
        @core.div()
        ..id("h-inter")
        ..style("width", "70px")
        ..style("height", "30px")
        ..ref_el(inter_ref)
        ..apply_fn(s_inter.bind_el())
        ..text("inter")
        .to_view(),
      ])
      .to_view()
    })
  }

  // 1. Server-side render via @ssr.render_to_string
  let mut ssr_html = ""
  let mut ssr_ok = true
  try {
    let res = @ssr.render_to_string(ssr_rt, build_view(ssr_rt, false))
    ssr_html = res.html
  } catch {
    _ => ssr_ok = false
  }
  r.check("t22_ssr_ok", ssr_ok)
  r.check("t22_ssr_html_non_empty", ssr_html != "")
  // Immediately after SSR, all temporary dom_state instances & delta signals MUST be clean!
  r.check_double_clean("after_t22_ssr", ssr_rt)

  // 2. Inject SSR HTML and capture pre-hydration DOM element references
  let app = app_container()
  app.set_inner_html(ssr_html)
  let ssr_box = @dom.get_element_by_id("h-box").unwrap()
  let ssr_scroll = @dom.get_element_by_id("h-scroll").unwrap()
  let ssr_focus = @dom.get_element_by_id("h-focus").unwrap()
  let ssr_hover = @dom.get_element_by_id("h-hover").unwrap()
  let ssr_inter = @dom.get_element_by_id("h-inter").unwrap()

  // 3. Hydrate into existing SSR DOM via @hydration.hydrate_root
  let rt = @delta.Runtime::new()
  let mut mismatch_count : Int32 = 0
  let opts = @hydration.HydrateOptions::new(on_mismatch=fn(_m) {
    mismatch_count = mismatch_count + 1
  })
  let root = @hydration.hydrate_root(
    rt,
    app,
    build_view(rt, true),
    options=opts,
  )

  r.check_eq_int("t22_hydrate_zero_mismatches", mismatch_count, 0)
  // 100% DOM node reference identity preserved across hydration!
  r.check("t22_identity_box", ssr_box.same_element(box_ref.get().unwrap()))
  r.check(
    "t22_identity_scroll",
    ssr_scroll.same_element(scroll_ref.get().unwrap()),
  )
  r.check(
    "t22_identity_focus",
    ssr_focus.same_element(focus_ref.get().unwrap()),
  )
  r.check(
    "t22_identity_hover",
    ssr_hover.same_element(hover_ref.get().unwrap()),
  )
  r.check(
    "t22_identity_inter",
    ssr_inter.same_element(inter_ref.get().unwrap()),
  )

  let h_rect = h_rect_opt.unwrap()
  let h_size = h_size_opt.unwrap()
  let h_scroll = h_scroll_opt.unwrap()
  let h_focus = h_focus_opt.unwrap()
  let h_hover = h_hover_opt.unwrap()
  let h_inter = h_inter_opt.unwrap()

  let live = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("t22_live_instances_6", live.active_instances, 6)
  r.check_eq_int("t22_live_resize_targets_1", live.active_resize_targets, 1)
  r.check_eq_int("t22_live_inter_obs_1", live.active_intersection_observers, 1)
  r.check_eq_int("t22_live_listeners_5", live.active_listeners, 5)

  // Initial hydrated values
  r.check_near("t22_init_rect_120", h_rect.peek().unwrap().width, 120.0, 0.5)
  r.check_near("t22_init_size_120", h_size.peek().unwrap().width, 120.0, 0.5)
  r.check_near(
    "t22_init_scroll_0",
    h_scroll.peek().unwrap().scroll_top,
    0.0,
    0.5,
  )
  r.check("t22_init_focus_false", h_focus.peek() == Some(false))
  r.check("t22_init_hover_false", h_hover.peek() == Some(false))

  r.after_raf(2, fn() {
    r.check("t22_init_inter_true", h_inter.peek().unwrap().is_intersecting)

    // 4. Exercise live post-hydration DOM mutations on the SAME SSR-originated nodes
    ssr_box.set_style_property("width", "210px")
    h_rect.refresh()
    js_set_scroll_top(ssr_scroll, 75.0)
    ssr_focus.focus()
    js_dispatch_mouse_event(ssr_hover, "mouseenter")
    ssr_inter.set_style_property("margin-top", "2600px")

    r.after_raf(2, fn() {
      r.check_near(
        "t22_live_rect_210",
        h_rect.peek().unwrap().width,
        210.0,
        0.5,
      )
      r.check_near(
        "t22_live_size_210",
        h_size.peek().unwrap().width,
        210.0,
        0.5,
      )
      r.check_near(
        "t22_live_scroll_75",
        h_scroll.peek().unwrap().scroll_top,
        75.0,
        1.0,
      )
      r.check("t22_live_focus_true", h_focus.peek() == Some(true))
      r.check("t22_live_hover_true", h_hover.peek() == Some(true))
      r.check("t22_live_inter_false", !h_inter.peek().unwrap().is_intersecting)

      // 5. Destroy hydrated root -> strict double-layer zero!
      root.destroy()
      r.check("t22_all_destroyed_rect", h_rect.is_destroyed())
      r.check("t22_all_destroyed_size", h_size.is_destroyed())
      r.check("t22_all_destroyed_scroll", h_scroll.is_destroyed())
      r.check("t22_all_destroyed_focus", h_focus.is_destroyed())
      r.check("t22_all_destroyed_hover", h_hover.is_destroyed())
      r.check("t22_all_destroyed_inter", h_inter.is_destroyed())
      r.check("t22_all_none_rect", h_rect.peek() == None)
      r.check("t22_all_none_inter", h_inter.peek() == None)
      r.check_double_clean("after_t22_destroy", rt)
      done()
    })
  })
}
