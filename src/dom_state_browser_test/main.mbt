///|
/// T01: Real-browser positive & negative qualification of `DomStateDiagnostics`.
fn t01_diagnostics_qualification(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let el = @dom.create_html_element("div")
  el.set_style_css_text("width: 100px; height: 50px;")
  app.as_node().append_child(el.as_node())

  let sig = @delta.atom(rt, false)
  let pending_ref : @core.Ref[@dom.DomElement] = @core.create_ref()

  let s_size = @dom_state.RxDOMSize::new(rt)
  let s_inter = @dom_state.RxDOMIntersection::new(rt)
  let s_raf = @dom_state.RxDOMRect::new(rt, trigger=AnimationFrame)
  let s_interval = @dom_state.RxDOMRect::new(rt, trigger=Interval(40))
  let s_ev_win = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([@dom_state.RectEventTrigger::new(Window, "resize")]),
  )
  let s_sig = @dom_state.RxDOMRect::new(rt, trigger=Signal(sig))
  let s_mt = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([
      @dom_state.RectEventTrigger::new(PlainRef(pending_ref), "scroll"),
    ]),
  )

  s_size.set_element(Some(el))
  s_inter.set_element(Some(el))
  s_raf.set_element(Some(el))
  s_interval.set_element(Some(el))
  s_ev_win.set_element(Some(el))
  s_sig.set_element(Some(el))
  s_mt.set_element(Some(el))

  // Negative qualification: live resources MUST cause is_clean() == false and non-zero counters
  let live = @dom_state.get_dom_state_diagnostics()
  r.check("negative_not_clean", !live.is_clean())
  r.check_eq_int("live_instances", live.active_instances, 7)
  r.check_eq_int("live_resize_targets", live.active_resize_targets, 1)
  r.check_eq_int("live_resize_observers", live.active_resize_observers, 1)
  r.check_eq_int(
    "live_intersection_observers",
    live.active_intersection_observers,
    1,
  )
  r.check_eq_int("live_raf_loops", live.active_raf_loops, 1)
  r.check_eq_int("live_intervals", live.active_intervals, 1)
  r.check_eq_int("live_listeners", live.active_listeners, 1)
  r.check_eq_int("live_signal_effects", live.active_signal_effects, 1)
  r.check_eq_int("live_pending_microtasks", live.active_pending_microtasks, 1)

  // Destroy all instances synchronously and verify immediate zeroing
  s_size.destroy()
  s_inter.destroy()
  s_raf.destroy()
  s_interval.destroy()
  s_ev_win.destroy()
  s_sig.destroy()
  s_mt.destroy()
  sig.dispose()

  r.check_double_clean("after_destroy_all", rt)
  done()
}

///|
/// T02: `RxDOMRect` Manual + refresh() + value-equality dedup + external atom preservation.
fn t02_rect_manual_refresh_and_external_atom(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let ext_atom : @delta.Atom[@dom_state.RectObject?] = @delta.atom(rt, None)
  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut rect_opt : @dom_state.RxDOMRect? = None
  let mut ext_rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T02App", fn(_ctx) {
    let r_owned = @dom_state.RxDOMRect::new(rt, trigger=Manual)
    let r_ext = @dom_state.RxDOMRect::new(rt, trigger=Manual, value=ext_atom)
    rect_opt = Some(r_owned)
    ext_rect_opt = Some(r_ext)
    @core.div()
    ..style("width", "120px")
    ..style("height", "60px")
    ..style("margin-top", "10px")
    ..style("margin-left", "15px")
    ..ref_el(box_ref)
    ..apply_fn(r_owned.bind_el())
    ..apply_fn(r_ext.bind_el())
    .to_view()
  })

  root.render(app)
  let rect = rect_opt.unwrap()
  let ext_rect = ext_rect_opt.unwrap()

  let initial = rect.peek().unwrap()
  r.check_near("init_width", initial.width, 120.0, 0.5)
  r.check_near("init_height", initial.height, 60.0, 0.5)
  r.check_near(
    "init_right_minus_left",
    initial.right - initial.left,
    120.0,
    0.5,
  )
  r.check_near("init_bottom_minus_top", initial.bottom - initial.top, 60.0, 0.5)
  r.check_near("init_x_eq_left", initial.x, initial.left, 0.001)
  r.check_near("init_y_eq_top", initial.y, initial.top, 0.001)
  r.check("ext_matches_owned", ext_atom.peek() == Some(initial))

  // Spy value changes for dedup verification
  let mut notifications : Int32 = 0
  let spy = @delta.on_change(rt, rect.value(), fn(_prev, _next) {
    notifications = notifications + 1
  })

  // Refresh with no layout change must NOT fire notification
  rect.refresh()
  r.check_eq_int("dedup_no_change", notifications, 0)

  // Mutate layout; Manual mode must not auto-update until refresh()
  let el = box_ref.get().unwrap()
  el.set_style_property("margin-top", "50px")
  el.set_style_property("width", "180px")
  r.check_near(
    "manual_stale_before_refresh",
    rect.peek().unwrap().width,
    120.0,
    0.5,
  )

  rect.refresh()
  let updated = rect.peek().unwrap()
  r.check_near("refresh_width", updated.width, 180.0, 0.5)
  r.check_near("refresh_top_delta", updated.top - initial.top, 40.0, 0.5)
  r.check_eq_int("refresh_notified_once", notifications, 1)

  spy.dispose()
  root.destroy()

  r.check("owned_destroyed", rect.is_destroyed())
  r.check("ext_destroyed", ext_rect.is_destroyed())
  r.check("owned_value_none", rect.peek() == None)
  r.check("owned_atom_disposed", !rect.value().is_alive())
  r.check("ext_value_none", ext_atom.peek() == None)
  r.check("ext_atom_still_alive", ext_atom.is_alive())

  ext_atom.dispose()
  r.check_double_clean("after_root_destroy", rt)
  done()
}

///|
/// T03: `RxDOMRect` AnimationFrame strategy continuous tracking & cancellation.
fn t03_rect_animation_frame(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T03App", fn(_ctx) {
    let rect = @dom_state.RxDOMRect::new(rt, trigger=AnimationFrame)
    rect_opt = Some(rect)
    @core.div()
    ..style("width", "100px")
    ..style("height", "40px")
    ..style("margin-top", "0px")
    ..ref_el(box_ref)
    ..apply_fn(rect.bind_el())
    .to_view()
  })

  root.render(app)
  let rect = rect_opt.unwrap()
  let el = box_ref.get().unwrap()
  let init_top = rect.peek().unwrap().top
  r.check_eq_int(
    "raf_active",
    @dom_state.get_dom_state_diagnostics().active_raf_loops,
    1,
  )

  el.set_style_property("margin-top", "55px")
  r.after_raf(2, fn() {
    let after1 = rect.peek().unwrap().top
    r.check_near("raf_updated_top_1", after1 - init_top, 55.0, 0.5)

    // Verify continuous loop (second change still tracked!)
    el.set_style_property("margin-top", "95px")
    r.after_raf(2, fn() {
      let after2 = rect.peek().unwrap().top
      r.check_near("raf_updated_top_2", after2 - init_top, 95.0, 0.5)

      root.destroy()
      r.check_eq_int(
        "raf_stopped_after_destroy",
        @dom_state.get_dom_state_diagnostics().active_raf_loops,
        0,
      )
      r.check("raf_value_none", rect.peek() == None)
      r.check_double_clean("after_destroy", rt)

      // Mutate detached element and wait 2 frames -> no dirty write
      el.set_style_property("margin-top", "150px")
      r.after_raf(2, fn() {
        r.check("raf_no_dirty_write", rect.peek() == None)
        r.check_double_clean("after_post_destroy_frames", rt)
        done()
      })
    })
  })
}

///|
/// T04: `RxDOMRect` Interval(25) strategy periodic tracking & clearInterval cleanup.
fn t04_rect_interval(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let pad_top = @delta.atom(rt, "0px")
  let mut rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T04App", fn(_ctx) {
    let rect = @dom_state.RxDOMRect::new(rt, trigger=Interval(25))
    rect_opt = Some(rect)
    @core.div()
    ..rx_style_prop("padding-top", pad_top)
    ..child(
      @core.div()
      ..style("width", "90px")
      ..style("height", "30px")
      ..apply_fn(rect.bind_el())
      .to_view(),
    )
    .to_view()
  })

  root.render(app)
  let rect = rect_opt.unwrap()
  let init_top = rect.peek().unwrap().top
  r.check_eq_int(
    "interval_active",
    @dom_state.get_dom_state_diagnostics().active_intervals,
    1,
  )

  pad_top.set("70px")
  r.after_ms(75, fn() {
    let after_top = rect.peek().unwrap().top
    r.check_near("interval_updated_top", after_top - init_top, 70.0, 0.5)

    root.destroy()
    pad_top.dispose()
    r.check_eq_int(
      "interval_cleared",
      @dom_state.get_dom_state_diagnostics().active_intervals,
      0,
    )
    r.check("interval_value_none", rect.peek() == None)
    r.check_double_clean("after_destroy", rt)
    done()
  })
}

///|
/// T05: `RxDOMRect` Events strategy with PlainRef, ReactiveRef, Element, Window,
/// and deferred sibling PlainRef (attached later in the same sync render pass).
fn t05_rect_events_all_targets(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let outer_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let middle_rx_ref : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt)
  let later_sibling_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let custom_trigger_el = @dom.create_html_element("button")
  let target_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T05App", fn(_ctx) {
    let rect = @dom_state.RxDOMRect::new(
      rt,
      trigger=Events([
        @dom_state.RectEventTrigger::new(PlainRef(outer_ref), "scroll"),
        @dom_state.RectEventTrigger::new(ReactiveRef(middle_rx_ref), "scroll"),
        @dom_state.RectEventTrigger::new(PlainRef(later_sibling_ref), "click"),
        @dom_state.RectEventTrigger::new(
          Element(custom_trigger_el),
          "custom-recalc",
        ),
        @dom_state.RectEventTrigger::new(Window, "resize"),
      ]),
    )
    rect_opt = Some(rect)
    @core.div()
    ..style("height", "100px")
    ..style("overflow", "auto")
    ..style("overflow-anchor", "none")
    ..ref_el(outer_ref)
    ..children([
      @core.div()
      ..style("height", "250px")
      ..child(
        @core.div()
        ..style("height", "120px")
        ..style("overflow", "auto")
        ..style("overflow-anchor", "none")
        ..rx_ref_el(middle_rx_ref)
        ..child(
          @core.div()
          ..style("height", "300px")
          ..child(
            @core.div()
            ..style("width", "80px")
            ..style("height", "40px")
            ..ref_el(target_ref)
            ..apply_fn(rect.bind_el())
            .to_view(),
          )
          .to_view(),
        )
        .to_view(),
      )
      .to_view(),
      // Declared AFTER target so `later_sibling_ref` is None when target binds
      @core.button()..ref_el(later_sibling_ref)..text("trigger").to_view(),
    ])
    .to_view()
  })

  root.render(app)
  let rect = rect_opt.unwrap()
  let top0 = rect.peek().unwrap().top

  // Wait microtask so deferred sibling ref attaches
  r.after_microtask(fn() {
    let diag = @dom_state.get_dom_state_diagnostics()
    r.check_eq_int(
      "pending_mt_zero_after_drain",
      diag.active_pending_microtasks,
      0,
    )
    r.check_eq_int("all_five_listeners_attached", diag.active_listeners, 5)

    // 1. Scroll outer container (PlainRef)
    let outer_el = outer_ref.get().unwrap()
    js_set_scroll_top(outer_el, 50.0)
    r.after_raf(2, fn() {
      let top1 = rect.peek().unwrap().top
      r.check_near("outer_scroll_updated_top", top0 - top1, 50.0, 1.0)

      // 2. Scroll middle container (ReactiveRef)
      let middle_el = middle_rx_ref.peek().unwrap()
      js_set_scroll_top(middle_el, 35.0)
      r.after_raf(2, fn() {
        let top2 = rect.peek().unwrap().top
        r.check_near("middle_scroll_updated_top", top1 - top2, 35.0, 1.0)

        // 3. Deferred sibling PlainRef click trigger
        let target_el = target_ref.get().unwrap()
        target_el.set_style_property("margin-top", "20px")
        later_sibling_ref.get().unwrap().click()
        let top3 = rect.peek().unwrap().top
        r.check_near("deferred_sibling_ref_updated_top", top3 - top2, 20.0, 1.0)

        // 4. Direct Element custom event trigger
        target_el.set_style_property("margin-top", "45px")
        ignore(custom_trigger_el.dispatch_simple_event("custom-recalc"))
        let top4 = rect.peek().unwrap().top
        r.check_near("direct_element_event_updated_top", top4 - top3, 25.0, 1.0)

        // 5. Window resize event trigger
        target_el.set_style_property("margin-top", "60px")
        js_dispatch_window_resize()
        let top5 = rect.peek().unwrap().top
        r.check_near("window_event_updated_top", top5 - top4, 15.0, 1.0)

        // Destroy and verify zero listeners and zero dirty writes
        root.destroy()
        middle_rx_ref.dispose()
        r.check_eq_int(
          "events_listeners_zero",
          @dom_state.get_dom_state_diagnostics().active_listeners,
          0,
        )
        r.check("events_value_none", rect.peek() == None)
        ignore(custom_trigger_el.dispatch_simple_event("custom-recalc"))
        js_dispatch_window_resize()
        r.check("events_no_dirty_write", rect.peek() == None)
        r.check_double_clean("after_destroy", rt)
        done()
      })
    })
  })
}

///|
/// T06: `RxDOMRect` Events microtask cancellation races (retires Risk R-04).
fn t06_rect_events_microtask_races_r04(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let el_a = @dom.create_html_element("div")
  el_a.set_style_css_text("width: 100px; height: 20px;")
  let el_b = @dom.create_html_element("div")
  el_b.set_style_css_text("width: 240px; height: 20px;")
  let el_trigger = @dom.create_html_element("button")
  app.as_node().append_child(el_a.as_node())
  app.as_node().append_child(el_b.as_node())
  app.as_node().append_child(el_trigger.as_node())

  // Race A: bind with pending PlainRef, then synchronously destroy BEFORE microtask runs
  let ref_a : @core.Ref[@dom.DomElement] = @core.create_ref()
  let rect_a = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([@dom_state.RectEventTrigger::new(PlainRef(ref_a), "click")]),
  )
  rect_a.set_element(Some(el_a))
  r.check_eq_int(
    "race_a_pending_before_destroy",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    1,
  )
  rect_a.destroy()
  // Synchronously clean BEFORE microtask drains!
  r.check_eq_int(
    "race_a_pending_zero_sync",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    0,
  )
  r.check_double_clean("race_a_sync_clean", rt)
  // Populate ref_a before microtask runs to verify stale microtask does NOT attach!
  ref_a.set(Some(el_trigger))

  // Race B: bind el_a with pending ref, synchronously direct-switch to el_b BEFORE microtask runs
  let ref_b : @core.Ref[@dom.DomElement] = @core.create_ref()
  let rect_b = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([@dom_state.RectEventTrigger::new(PlainRef(ref_b), "click")]),
  )
  rect_b.set_element(Some(el_a))
  r.check_eq_int(
    "race_b_pending_1_on_a",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    1,
  )
  rect_b.set_element(Some(el_b))
  // A's pending microtask was cancelled; only B's 1 pending microtask remains
  r.check_eq_int(
    "race_b_pending_still_1_after_switch",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    1,
  )
  ref_b.set(Some(el_trigger))

  // Race C: pending ref that is NEVER mounted -> microtask skips gracefully
  let ref_never : @core.Ref[@dom.DomElement] = @core.create_ref()
  let rect_c = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([
      @dom_state.RectEventTrigger::new(PlainRef(ref_never), "click"),
    ]),
  )
  rect_c.set_element(Some(el_a))
  r.check_eq_int(
    "race_c_pending_total_2",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    2,
  )

  r.after_microtask(fn() {
    let diag = @dom_state.get_dom_state_diagnostics()
    r.check_eq_int("after_mt_pending_zero", diag.active_pending_microtasks, 0)
    // Only rect_b's listener attached; rect_a was cancelled and rect_c's ref remained None!
    r.check_eq_int("after_mt_only_rect_b_listener", diag.active_listeners, 1)

    // Mutate both el_a and el_b, click el_trigger -> rect_a stays None, rect_b tracks el_b!
    el_a.set_style_property("width", "50px")
    el_b.set_style_property("width", "310px")
    el_trigger.click()
    r.check("race_a_no_dirty_write", rect_a.peek() == None)
    r.check_near("race_b_tracks_el_b", rect_b.peek().unwrap().width, 310.0, 0.5)

    rect_b.destroy()
    rect_c.destroy()
    r.check_double_clean("after_all_races_destroyed", rt)
    done()
  })
}

///|
/// T07: `RxDOMRect` Signal(Atom[Bool]) and SignalFn(() -> Bool) triggers.
fn t07_rect_signal_and_signal_fn(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let sig = @delta.atom(rt, false)
  let tick = @delta.atom(rt, 0)
  let box_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let mut r_sig_opt : @dom_state.RxDOMRect? = None
  let mut r_fn_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T07App", fn(_ctx) {
    let r_sig = @dom_state.RxDOMRect::new(rt, trigger=Signal(sig))
    let r_fn = @dom_state.RxDOMRect::new(
      rt,
      trigger=SignalFn(fn() { tick.get() > 0 }),
    )
    r_sig_opt = Some(r_sig)
    r_fn_opt = Some(r_fn)
    @core.div()
    ..style("width", "100px")
    ..style("height", "40px")
    ..ref_el(box_ref)
    ..apply_fn(r_sig.bind_el())
    ..apply_fn(r_fn.bind_el())
    .to_view()
  })

  root.render(app)
  let r_sig = r_sig_opt.unwrap()
  let r_fn = r_fn_opt.unwrap()
  let el = box_ref.get().unwrap()

  r.check_eq_int(
    "signal_effects_2",
    @dom_state.get_dom_state_diagnostics().active_signal_effects,
    2,
  )
  r.check_near("sig_init_w", r_sig.peek().unwrap().width, 100.0, 0.5)
  r.check_near("fn_init_h", r_fn.peek().unwrap().height, 40.0, 0.5)

  // Mutate element while signals are false/0 -> must NOT update yet
  el.set_style_property("width", "220px")
  el.set_style_property("height", "90px")
  r.check_near(
    "sig_unchanged_while_false",
    r_sig.peek().unwrap().width,
    100.0,
    0.5,
  )
  r.check_near(
    "fn_unchanged_while_zero",
    r_fn.peek().unwrap().height,
    40.0,
    0.5,
  )

  // Flip sig -> true updates r_sig synchronously
  sig.set(true)
  r.check_near("sig_updated_on_true", r_sig.peek().unwrap().width, 220.0, 0.5)
  r.check_near("fn_still_unchanged", r_fn.peek().unwrap().height, 40.0, 0.5)

  // Increment tick -> updates r_fn synchronously
  tick.set(1)
  r.check_near("fn_updated_on_tick_1", r_fn.peek().unwrap().height, 90.0, 0.5)

  // Second tick update
  el.set_style_property("height", "130px")
  tick.set(2)
  r.check_near("fn_updated_on_tick_2", r_fn.peek().unwrap().height, 130.0, 0.5)

  root.destroy()
  r.check_eq_int(
    "signal_effects_zero_after_destroy",
    @dom_state.get_dom_state_diagnostics().active_signal_effects,
    0,
  )
  // Flipping signals after destroy causes zero dirty writes
  sig.set(false)
  sig.set(true)
  tick.set(3)
  r.check("sig_no_dirty_write", r_sig.peek() == None)
  r.check("fn_no_dirty_write", r_fn.peek() == None)

  sig.dispose()
  tick.dispose()
  r.check_double_clean("after_destroy", rt)
  done()
}

///|
/// T08: `RxDOMRect` Window target shape & cleanup.
fn t08_rect_window_target(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let mut rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T08App", fn(_ctx) {
    let rect = @dom_state.RxDOMRect::new(rt, trigger=Interval(50))
    rect.attach_window()
    rect_opt = Some(rect)
    @core.span()..text("win").to_view()
  })

  root.render(app)
  let rect = rect_opt.unwrap()
  let w = js_window_inner_width()
  let h = js_window_inner_height()
  let v = rect.peek().unwrap()
  r.check_near("win_top_0", v.top, 0.0, 0.001)
  r.check_near("win_left_0", v.left, 0.0, 0.001)
  r.check_near("win_x_0", v.x, 0.0, 0.001)
  r.check_near("win_y_0", v.y, 0.0, 0.001)
  r.check_near("win_width", v.width, w, 0.5)
  r.check_near("win_right", v.right, w, 0.5)
  r.check_near("win_height", v.height, h, 0.5)
  r.check_near("win_bottom", v.bottom, h, 0.5)
  r.check_eq_int(
    "win_listener_1",
    @dom_state.get_dom_state_diagnostics().active_listeners,
    1,
  )

  js_dispatch_window_resize()
  rect.refresh()
  r.check_near("win_after_resize_width", rect.peek().unwrap().width, w, 0.5)

  root.destroy()
  r.check("win_value_none", rect.peek() == None)
  r.check_double_clean("after_destroy", rt)
  done()
}

///|
/// T09: `RxDOMSize` sync initial value (content box vs border box), ResizeObserver update,
/// value-equality dedup, refresh(), and Window target.
fn t09_size_sync_init_resize_observer_and_window(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let width_atom = @delta.atom(rt, "120px")
  let mut size_opt : @dom_state.RxDOMSize? = None
  let mut win_size_opt : @dom_state.RxDOMSize? = None

  let app = @core.component(name="T09App", fn(_ctx) {
    let s = @dom_state.RxDOMSize::new(rt)
    let ws = @dom_state.RxDOMSize::new(rt)
    ws.attach_window()
    size_opt = Some(s)
    win_size_opt = Some(ws)
    @core.div()
    ..style("box-sizing", "content-box")
    ..rx_style_prop("width", width_atom)
    ..style("height", "80px")
    ..style("padding", "10px")
    ..style("border", "5px solid black")
    ..apply_fn(s.bind_el())
    .to_view()
  })

  root.render(app)
  let s = size_opt.unwrap()
  let ws = win_size_opt.unwrap()

  // Synchronous initial measurement BEFORE ResizeObserver fires!
  let init_s = s.peek().unwrap()
  r.check_near("sync_content_width", init_s.width, 120.0, 0.5)
  r.check_near("sync_content_height", init_s.height, 80.0, 0.5)
  r.check_near("sync_content_box_width", init_s.content_box_width, 120.0, 0.5)
  r.check_near("sync_content_box_height", init_s.content_box_height, 80.0, 0.5)
  r.check_near("sync_border_box_width", init_s.border_box_width, 150.0, 0.5)
  r.check_near("sync_border_box_height", init_s.border_box_height, 110.0, 0.5)

  // Window target check
  let w = js_window_inner_width()
  let h = js_window_inner_height()
  let wv = ws.peek().unwrap()
  r.check_near("win_size_w", wv.width, w, 0.5)
  r.check_near("win_size_h", wv.height, h, 0.5)
  r.check_near("win_size_bw", wv.border_box_width, w, 0.5)
  r.check_near("win_size_cw", wv.content_box_width, w, 0.5)

  let mut notifications : Int32 = 0
  let spy = @delta.on_change(rt, s.value(), fn(_prev, _next) {
    notifications = notifications + 1
  })

  // Wait 2 frames for initial ResizeObserver delivery: since value equals sync init, dedup => 0 notifications!
  r.after_raf(2, fn() {
    r.check_eq_int("initial_ro_dedup_zero_notifs", notifications, 0)

    // Now resize dynamically via reactive style
    width_atom.set("200px")
    r.after_raf(2, fn() {
      let next_s = s.peek().unwrap()
      r.check_near("ro_updated_width", next_s.width, 200.0, 0.5)
      r.check_near(
        "ro_updated_border_box_width",
        next_s.border_box_width,
        230.0,
        0.5,
      )
      r.check_near(
        "ro_updated_content_box_width",
        next_s.content_box_width,
        200.0,
        0.5,
      )
      r.check_eq_int("ro_notified_once", notifications, 1)

      // refresh() with no change produces 0 extra notifications
      s.refresh()
      r.check_eq_int("refresh_dedup_still_1", notifications, 1)

      spy.dispose()
      root.destroy()
      width_atom.dispose()
      r.check("size_none_after_destroy", s.peek() == None)
      r.check("win_size_none_after_destroy", ws.peek() == None)
      r.check_double_clean("after_destroy", rt)
      done()
    })
  })
}

///|
/// T10: `RxDOMSize` multi-observer shared `ResizeObserver` on the same element
/// and independent unmount (unobserve only when last observer detaches).
fn t10_size_multi_observer_shared(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let el = @dom.create_html_element("div")
  el.set_style_css_text("box-sizing: content-box; width: 100px; height: 40px;")
  app.as_node().append_child(el.as_node())

  let s1 = @dom_state.RxDOMSize::new(rt)
  let s2 = @dom_state.RxDOMSize::new(rt)
  s1.set_element(Some(el))
  s2.set_element(Some(el))

  let d1 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("shared_targets_1", d1.active_resize_targets, 1)
  r.check_eq_int("shared_observers_2", d1.active_resize_observers, 2)
  r.check_near("s1_init", s1.peek().unwrap().width, 100.0, 0.5)
  r.check_near("s2_init", s2.peek().unwrap().width, 100.0, 0.5)

  // Resize element -> both observers update
  el.set_style_property("width", "160px")
  r.after_raf(2, fn() {
    r.check_near("s1_after_160", s1.peek().unwrap().width, 160.0, 0.5)
    r.check_near("s2_after_160", s2.peek().unwrap().width, 160.0, 0.5)

    // Destroy ONLY s1 -> s2 must keep observing the element!
    s1.destroy()
    let d2 = @dom_state.get_dom_state_diagnostics()
    r.check("s1_none_after_destroy", s1.peek() == None)
    r.check_eq_int(
      "after_s1_destroy_targets_still_1",
      d2.active_resize_targets,
      1,
    )
    r.check_eq_int(
      "after_s1_destroy_observers_1",
      d2.active_resize_observers,
      1,
    )

    el.set_style_property("width", "240px")
    r.after_raf(2, fn() {
      r.check("s1_still_none_no_dirty_write", s1.peek() == None)
      r.check_near("s2_still_tracks_240", s2.peek().unwrap().width, 240.0, 0.5)

      // Destroy s2 (last observer) -> unobserve target and return to 0!
      s2.destroy()
      r.check("s2_none_after_destroy", s2.peek() == None)
      r.check_double_clean("after_both_destroyed", rt)
      done()
    })
  })
}

///|
/// T11: Direct cross-element `ref` switch (A -> B without `None`) & same-element idempotency
/// for both `RxDOMSize` and `RxDOMRect`, verifying zero old listener/observer leakage and zero dirty writes.
fn t11_direct_cross_element_switch(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()
  let el_a = @dom.create_html_element("div")
  el_a.set_style_css_text(
    "box-sizing: content-box; width: 100px; height: 40px;",
  )
  let el_b = @dom.create_html_element("div")
  el_b.set_style_css_text(
    "box-sizing: content-box; width: 200px; height: 60px;",
  )
  app.as_node().append_child(el_a.as_node())
  app.as_node().append_child(el_b.as_node())

  let size = @dom_state.RxDOMSize::new(rt)
  let rect = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([@dom_state.RectEventTrigger::new(Element(el_a), "ping")]),
  )

  let mut size_changes : Int32 = 0
  let size_spy = @delta.on_change(rt, size.value(), fn(_p, _n) {
    size_changes = size_changes + 1
  })

  // Bind to el_a
  size.set_element(Some(el_a))
  rect.set_element(Some(el_a))
  r.check_near("size_a_init", size.peek().unwrap().width, 100.0, 0.5)
  r.check_near("rect_a_init", rect.peek().unwrap().width, 100.0, 0.5)
  r.check_eq_int("size_changes_1", size_changes, 1)

  // Re-bind SAME element el_a -> must be strictly idempotent!
  size.set_element(Some(el_a))
  rect.set_element(Some(el_a))
  let d_same = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("same_el_resize_targets_1", d_same.active_resize_targets, 1)
  r.check_eq_int("same_el_resize_obs_1", d_same.active_resize_observers, 1)
  r.check_eq_int("same_el_listeners_1", d_same.active_listeners, 1)
  r.check_eq_int("same_el_no_extra_change", size_changes, 1)

  // Direct switch A -> B WITHOUT None!
  size.set_element(Some(el_b))
  rect.set_element(Some(el_b))
  let d_switched = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int(
    "switched_resize_targets_1",
    d_switched.active_resize_targets,
    1,
  )
  r.check_eq_int("switched_resize_obs_1", d_switched.active_resize_observers, 1)
  r.check_eq_int("switched_listeners_1", d_switched.active_listeners, 1)
  r.check_near("size_b_sync", size.peek().unwrap().width, 200.0, 0.5)
  r.check_near("rect_b_sync", rect.peek().unwrap().width, 200.0, 0.5)
  // Batching ensures A->B emits only 1 transition (not A->None->B = 2)!
  r.check_eq_int("direct_switch_single_batched_change", size_changes, 2)

  // Mutate OLD element el_a -> MUST NOT dirty-write to size!
  el_a.set_style_property("width", "350px")
  r.after_raf(2, fn() {
    r.check_near(
      "old_el_a_mutation_ignored_by_size",
      size.peek().unwrap().width,
      200.0,
      0.5,
    )
    r.check_eq_int("old_el_a_no_size_notification", size_changes, 2)

    // Mutate NEW element el_b -> size updates to 260!
    el_b.set_style_property("width", "260px")
    r.after_raf(2, fn() {
      r.check_near(
        "new_el_b_tracks_260",
        size.peek().unwrap().width,
        260.0,
        0.5,
      )

      // Trigger event on el_a -> rect tracks el_b's new width (260), NOT el_a (350)!
      ignore(el_a.dispatch_simple_event("ping"))
      r.check_near(
        "rect_tracks_el_b_not_a",
        rect.peek().unwrap().width,
        260.0,
        0.5,
      )

      size_spy.dispose()
      size.destroy()
      rect.destroy()
      r.check_double_clean("after_destroy", rt)
      done()
    })
  })
}

///|
/// T12: `FunctionHost` `true -> false -> true -> root.destroy()` full roundtrip.
/// Proves `D-02` `rt.without_owner` isolation prevents `FunctionHost::eval_scope`
/// disposal from killing outer-component `rx_ref` / `on_change` / `Signal` subscriptions.
fn t12_function_host_roundtrip_without_owner(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let visible = @delta.atom(rt, true)
  let sig = @delta.atom(rt, false)
  let width_atom = @delta.atom(rt, "110px")
  let mut size_opt : @dom_state.RxDOMSize? = None
  let mut rect_opt : @dom_state.RxDOMRect? = None

  let app = @core.component(name="T12App", fn(_ctx) {
    let size = @dom_state.RxDOMSize::new(rt)
    let rect = @dom_state.RxDOMRect::new(rt, trigger=Signal(sig))
    size_opt = Some(size)
    rect_opt = Some(rect)
    @core.div()
    ..child(
      @core.show(fn() { visible.get() }, fn() {
        @core.div()
        ..style("box-sizing", "content-box")
        ..rx_style_prop("width", width_atom)
        ..style("height", "50px")
        ..apply_fn(size.bind_el())
        ..apply_fn(rect.bind_el())
        .to_view()
      }),
    )
    .to_view()
  })

  // Phase 1: visible = true
  root.render(app)
  let size = size_opt.unwrap()
  let rect = rect_opt.unwrap()
  r.check_near("p1_size_110", size.peek().unwrap().width, 110.0, 0.5)
  r.check_near("p1_rect_110", rect.peek().unwrap().width, 110.0, 0.5)
  let d1 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("p1_instances_2", d1.active_instances, 2)
  r.check_eq_int("p1_resize_targets_1", d1.active_resize_targets, 1)
  r.check_eq_int("p1_signal_effects_1", d1.active_signal_effects, 1)

  // Phase 2: visible = false (eval_scope disposed, element unmounted)
  visible.set(false)
  r.check("p2_size_none", size.peek() == None)
  r.check("p2_rect_none", rect.peek() == None)
  let d2 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("p2_instances_still_2", d2.active_instances, 2)
  r.check_eq_int("p2_resize_targets_0", d2.active_resize_targets, 0)
  r.check_eq_int("p2_resize_obs_0", d2.active_resize_observers, 0)
  r.check_eq_int("p2_signal_effects_0", d2.active_signal_effects, 0)

  // Triggering signal while hidden causes zero dirty writes
  sig.set(true)
  sig.set(false)
  r.check("p2_rect_still_none_on_sig", rect.peek() == None)

  // Phase 3: visible = true again -> rx_ref & on_change MUST still be alive!
  visible.set(true)
  r.check_near("p3_size_rebound_110", size.peek().unwrap().width, 110.0, 0.5)
  r.check_near("p3_rect_rebound_110", rect.peek().unwrap().width, 110.0, 0.5)
  let d3 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("p3_resize_targets_1", d3.active_resize_targets, 1)
  r.check_eq_int("p3_signal_effects_1", d3.active_signal_effects, 1)

  // Resize remounted element & trigger signal
  width_atom.set("190px")
  sig.set(true)
  r.check_near("p3_rect_updated_190", rect.peek().unwrap().width, 190.0, 0.5)

  r.after_raf(2, fn() {
    r.check_near("p3_size_updated_190", size.peek().unwrap().width, 190.0, 0.5)

    // Phase 4: root.destroy() -> comp_scope disposes everything cleanly
    root.destroy()
    visible.dispose()
    sig.dispose()
    width_atom.dispose()
    r.check("p4_size_destroyed", size.is_destroyed())
    r.check("p4_rect_destroyed", rect.is_destroyed())
    r.check("p4_size_none", size.peek() == None)
    r.check("p4_rect_none", rect.peek() == None)
    r.check_double_clean("p4_after_root_destroy", rt)
    done()
  })
}

///|
/// T13: States constructed INSIDE `FunctionHost` branch (`eval_scope`) and `RxListHost`
/// rows automatically destroy when the branch or row unmounts.
fn t13_inner_eval_scope_and_rx_list_auto_cleanup(
  r : Runner,
  done : () -> Unit,
) -> Unit {
  let rt = @delta.Runtime::new()
  let root = @core.create_root(rt, app_container())
  let show_branch = @delta.atom(rt, true)
  let items = @delta.rx_list(rt, ["a", "b", "c"])

  let app = @core.div()
    ..children([
      @core.show(fn() { show_branch.get() }, fn() {
        let branch_size = @dom_state.RxDOMSize::new(rt)
        @core.div()
        ..style("width", "80px")
        ..style("height", "20px")
        ..apply_fn(branch_size.bind_el())
        .to_view()
      }),
      @core.rx_list(items, fn(label) {
        let row_rect = @dom_state.RxDOMRect::new(rt, trigger=AnimationFrame)
        @core.div()
        ..style("width", "100px")
        ..style("height", "20px")
        ..text(label)
        ..apply_fn(row_rect.bind_el())
        .to_view()
      }),
    ])
    .to_view()

  root.render(app)
  let d1 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("init_4_instances", d1.active_instances, 4)
  r.check_eq_int("init_1_resize_target", d1.active_resize_targets, 1)
  r.check_eq_int("init_3_raf_loops", d1.active_raf_loops, 3)

  // Toggle FunctionHost branch off -> branch_size destroyed immediately
  show_branch.set(false)
  let d2 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("branch_off_3_instances", d2.active_instances, 3)
  r.check_eq_int("branch_off_0_resize_targets", d2.active_resize_targets, 0)
  r.check_eq_int("branch_off_3_raf_loops", d2.active_raf_loops, 3)

  // Remove 2 rows from RxList -> 2 row_rect instances & rAF loops destroyed
  ignore(items.splice(0, 2))
  let d3 = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("after_splice_1_instance", d3.active_instances, 1)
  r.check_eq_int("after_splice_1_raf_loop", d3.active_raf_loops, 1)

  root.destroy()
  show_branch.dispose()
  items.dispose()
  r.check_double_clean("after_destroy", rt)
  done()
}

///|
/// T14: Adversarial edge cases — deferred ReactiveRef microtask attach & cancel,
/// Window <-> Element direct switching, border-box & zero-width clamp, ref_cb(),
/// and re-entrant destroy during Signal(true) mount.
fn t14_adversarial_edge_cases(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let app = app_container()

  // 1. Border-box & zero-width clamp on RxDOMSize
  let el_bb = @dom.create_html_element("div")
  el_bb.set_style_css_text(
    "box-sizing: border-box; width: 100px; height: 60px; padding: 10px; border: 5px solid black;",
  )
  let el_clamp = @dom.create_html_element("div")
  el_clamp.set_style_css_text(
    "box-sizing: border-box; width: 10px; height: 10px; padding: 12px;",
  )
  app.as_node().append_child(el_bb.as_node())
  app.as_node().append_child(el_clamp.as_node())

  let s_bb = @dom_state.RxDOMSize::new(rt)
  let cb = s_bb.ref_cb()
  cb(Some(el_bb))
  let v_bb = s_bb.peek().unwrap()
  r.check_near("border_box_w_100", v_bb.border_box_width, 100.0, 0.5)
  r.check_near("border_box_content_w_70", v_bb.content_box_width, 70.0, 0.5)
  r.check_near("border_box_h_60", v_bb.border_box_height, 60.0, 0.5)
  r.check_near("border_box_content_h_30", v_bb.content_box_height, 30.0, 0.5)

  // Switch via ref_cb() directly to clamped element
  cb(Some(el_clamp))
  let v_clamp = s_bb.peek().unwrap()
  r.check_near("clamped_content_w_0", v_clamp.content_box_width, 0.0, 0.001)
  r.check_near("clamped_content_h_0", v_clamp.content_box_height, 0.0, 0.001)
  r.check("clamped_non_negative_w", v_clamp.width >= 0.0)

  // Window <-> Element direct switching on RxDOMSize
  s_bb.attach_window()
  let d_win = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("el_to_win_resize_targets_0", d_win.active_resize_targets, 0)
  r.check_eq_int("el_to_win_listeners_1", d_win.active_listeners, 1)
  s_bb.set_element(Some(el_bb))
  let d_el = @dom_state.get_dom_state_diagnostics()
  r.check_eq_int("win_to_el_resize_targets_1", d_el.active_resize_targets, 1)
  r.check_eq_int("win_to_el_listeners_0", d_el.active_listeners, 0)
  cb(None)
  r.check("ref_cb_none_detaches", s_bb.peek() == None)
  s_bb.destroy()

  // 2. Re-entrant destroy triggered inside subscriber when Signal(true) mounts
  let sig_true = @delta.atom(rt, true)
  let r_reent = @dom_state.RxDOMRect::new(rt, trigger=Signal(sig_true))
  let mut reent_fired : Int32 = 0
  let reent_spy = @delta.on_change(rt, r_reent.value(), fn(_p, next) {
    if next is Some(_) {
      reent_fired = reent_fired + 1
      r_reent.destroy()
    }
  })
  r_reent.set_element(Some(el_bb))
  r.check_eq_int("reent_fired_once", reent_fired, 1)
  r.check("reent_destroyed", r_reent.is_destroyed())
  r.check_eq_int(
    "reent_signal_effects_0",
    @dom_state.get_dom_state_diagnostics().active_signal_effects,
    0,
  )
  reent_spy.dispose()
  sig_true.dispose()

  // 3. Deferred ReactiveRef microtask attach & cancel race
  let rx_attach : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt)
  let rx_cancel : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt)
  let trigger_btn = @dom.create_html_element("button")
  app.as_node().append_child(trigger_btn.as_node())

  let r_attach = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([
      @dom_state.RectEventTrigger::new(ReactiveRef(rx_attach), "click"),
    ]),
  )
  let r_cancel = @dom_state.RxDOMRect::new(
    rt,
    trigger=Events([
      @dom_state.RectEventTrigger::new(ReactiveRef(rx_cancel), "click"),
    ]),
  )
  r_attach.set_element(Some(el_bb))
  r_cancel.set_element(Some(el_bb))
  r.check_eq_int(
    "rx_mt_pending_2",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    2,
  )
  // Synchronously destroy r_cancel before microtask runs
  r_cancel.destroy()
  r.check_eq_int(
    "rx_mt_pending_1_after_cancel",
    @dom_state.get_dom_state_diagnostics().active_pending_microtasks,
    1,
  )
  rx_attach.set(Some(trigger_btn))
  rx_cancel.set(Some(trigger_btn))

  r.after_microtask(fn() {
    let dm = @dom_state.get_dom_state_diagnostics()
    r.check_eq_int("rx_mt_pending_0", dm.active_pending_microtasks, 0)
    r.check_eq_int("rx_mt_listeners_1", dm.active_listeners, 1)

    el_bb.set_style_property("width", "140px")
    trigger_btn.click()
    r.check_near(
      "rx_deferred_updated_w",
      r_attach.peek().unwrap().width,
      140.0,
      0.5,
    )
    r.check("rx_cancelled_no_dirty_write", r_cancel.peek() == None)

    r_attach.destroy()
    rx_attach.dispose()
    rx_cancel.dispose()
    r.check_double_clean("after_t14_cleanup", rt)
    done()
  })
}

///|
fn main {
  let runner = Runner::new()
  runner.add("T01_diagnostics_qualification", t01_diagnostics_qualification)
  runner.add(
    "T02_rect_manual_refresh_and_external_atom", t02_rect_manual_refresh_and_external_atom,
  )
  runner.add("T03_rect_animation_frame", t03_rect_animation_frame)
  runner.add("T04_rect_interval", t04_rect_interval)
  runner.add("T05_rect_events_all_targets", t05_rect_events_all_targets)
  runner.add(
    "T06_rect_events_microtask_races_r04", t06_rect_events_microtask_races_r04,
  )
  runner.add("T07_rect_signal_and_signal_fn", t07_rect_signal_and_signal_fn)
  runner.add("T08_rect_window_target", t08_rect_window_target)
  runner.add(
    "T09_size_sync_init_resize_observer_and_window", t09_size_sync_init_resize_observer_and_window,
  )
  runner.add("T10_size_multi_observer_shared", t10_size_multi_observer_shared)
  runner.add("T11_direct_cross_element_switch", t11_direct_cross_element_switch)
  runner.add(
    "T12_function_host_roundtrip_without_owner", t12_function_host_roundtrip_without_owner,
  )
  runner.add(
    "T13_inner_eval_scope_and_rx_list_auto_cleanup", t13_inner_eval_scope_and_rx_list_auto_cleanup,
  )
  runner.add("T14_adversarial_edge_cases", t14_adversarial_edge_cases)
  runner.add(
    "T15_scroll_sync_events_dedup_and_external", t15_scroll_sync_events_dedup_and_external,
  )
  runner.add(
    "T16_focus_sync_descendants_blur_and_external", t16_focus_sync_descendants_blur_and_external,
  )
  runner.add(
    "T17_hover_sync_events_dedup_and_external", t17_hover_sync_events_dedup_and_external,
  )
  runner.add(
    "T18_intersection_scroll_container_viewport_and_diag", t18_intersection_scroll_container_viewport_and_diag,
  )
  runner.add(
    "T19_intersection_triggers_and_function_host_roundtrip", t19_intersection_triggers_and_function_host_roundtrip,
  )
  runner.add(
    "T20_all_six_direct_cross_element_switch", t20_all_six_direct_cross_element_switch,
  )
  runner.add(
    "T21_function_host_and_rx_list_m02_cleanup", t21_function_host_and_rx_list_m02_cleanup,
  )
  runner.add(
    "T22_ssr_and_hydrate_root_all_six_states", t22_ssr_and_hydrate_root_all_six_states,
  )
  runner.run_all()
}
