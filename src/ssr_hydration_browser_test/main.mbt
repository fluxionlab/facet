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
extern "js" fn js_mount_adopted_iframe_div(
  frame_id : String,
  container_id : String,
) -> Bool =
  #|(frameId, containerId) => {
  #|  const frame = document.createElement('iframe');
  #|  frame.id = frameId;
  #|  document.body.appendChild(frame);
  #|  const raw = frame.contentDocument.createElement('div');
  #|  raw.id = containerId;
  #|  const adopted = document.adoptNode(raw);
  #|  document.body.appendChild(adopted);
  #|  return !(adopted instanceof HTMLElement);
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
fn Runner::check_clean(
  self : Runner,
  name : String,
  rt : @delta.Runtime,
) -> Unit {
  let snap = @core.get_retained_diagnostics(rt)
  if snap.is_clean() {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name +
      " (not clean: hosts=" +
      snap.total_active_hosts.to_string() +
      ", bindings=" +
      snap.total_active_light_bindings.to_string() +
      ", listeners=" +
      snap.dom_listeners_active.to_string() +
      ", delta_atoms=" +
      snap.delta.active_atoms.to_string() +
      ", delta_effects=" +
      snap.delta.active_effects.to_string() +
      ", delta_scopes=" +
      snap.delta.active_scopes.to_string() +
      ")",
    )
  }
}

///|
fn Runner::report(self : Runner, suite : String) -> Unit {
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
fn fresh_host_pair() -> (@dom.DomElement, @dom.DomElement) {
  let app = @dom.get_element_by_id("app").unwrap()
  let portal = @dom.get_element_by_id("portal-root").unwrap()
  app.as_node().clear_children()
  portal.as_node().clear_children()
  (app, portal)
}

///|
fn test_portal_element_id_and_selector_targets(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // Extra selector container attached to document.body.
  let toast_box = @dom.create_element("div")
  toast_box.set_attribute("class", "toast-slot")
  toast_box.set_attribute("data-portal", "toast")
  let body = @dom.document_body().unwrap()
  body.as_node().append_child(toast_box.as_node())

  // Direct element container without id.
  let direct_box = @dom.create_element("section")
  body.as_node().append_child(direct_box.as_node())

  let msg = @delta.atom(rt, "hello")
  let show_second = @delta.atom(rt, true)
  let clicks = Ref(0)

  let root = @core.create_root(rt, app)
  root.render_el(
    @core.div()
    ..text("main-body")
    ..child(
      @core.portal_to_id(
        "portal-root",
        @core.div()
        ..id("p-by-id")
        ..rx_text(msg)
        ..on_click(fn(_) { clicks.val = clicks.val + 1 })
        .to_view(),
      ),
    )
    ..child(
      @core.show(fn() { show_second.get() }, fn() {
        @core.portal_to_selector(
          ".toast-slot[data-portal=\"toast\"]",
          @core.span()..id("p-by-sel")..text("toast-msg").to_view(),
          portal_key="toast-key",
        )
      }),
    )
    ..child(
      @core.portal_to_element(
        direct_box,
        @core.p()..id("p-by-el")..rx_text(msg).to_view(),
      ),
    ),
  )

  r.check_eq_str(
    "portal targets: main text isolated",
    app.as_node().text_content(),
    "main-body",
  )
  r.check_eq_str(
    "portal targets: by id initial",
    portal_root.as_node().text_content(),
    "hello",
  )
  r.check_eq_str(
    "portal targets: by selector initial",
    toast_box.as_node().text_content(),
    "toast-msg",
  )
  r.check_eq_str(
    "portal targets: by element initial",
    direct_box.as_node().text_content(),
    "hello",
  )

  // Reactive update & event inside portal.
  msg.set("updated")
  @dom.get_element_by_id("p-by-id").unwrap().click()
  r.check_eq_str(
    "portal targets: by id reactive update",
    portal_root.as_node().text_content(),
    "updated",
  )
  r.check_eq_str(
    "portal targets: by element reactive update",
    direct_box.as_node().text_content(),
    "updated",
  )
  r.check_eq_int("portal targets: event listener fired", clicks.val, 1)

  // Conditional unmount removes only toggled portal.
  show_second.set(false)
  r.check_eq_str(
    "portal targets: conditional unmount cleared toast_box",
    toast_box.as_node().text_content(),
    "",
  )
  r.check_eq_int(
    "portal targets: toast_box has 0 children after unmount",
    toast_box.as_node().child_count(),
    0,
  )
  r.check_eq_str(
    "portal targets: sibling portal intact",
    portal_root.as_node().text_content(),
    "updated",
  )

  // Full destroy cleans all containers and diagnostics.
  root.destroy()
  msg.dispose()
  show_second.dispose()
  r.check_eq_int(
    "portal targets: portal_root empty after destroy",
    portal_root.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "portal targets: direct_box empty after destroy",
    direct_box.as_node().child_count(),
    0,
  )
  r.check_clean("portal targets: diagnostics clean", rt)

  toast_box.as_node().remove()
  direct_box.as_node().remove()
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_resolve_export_key_on_real_dom(r : Runner) -> Unit {
  let el_with_id = @dom.create_element("div")
  el_with_id.set_attribute("id", "modal-el")
  let el_no_id = @dom.create_element("div")

  match @core.portal_to_element(el_with_id, @core.empty()) {
    @core.ViewNode::Portal(bp) =>
      r.check(
        "portal key: element.id resolved",
        bp.resolve_export_key() == Some("modal-el"),
      )
    _ => r.check("portal key: expected Portal", false)
  }
  match
    @core.portal_to_element(el_with_id, @core.empty(), portal_key="override") {
    @core.ViewNode::Portal(bp) =>
      r.check(
        "portal key: portal_key overrides element.id",
        bp.resolve_export_key() == Some("override"),
      )
    _ => r.check("portal key: expected Portal", false)
  }
  match @core.portal_to_element(el_no_id, @core.empty()) {
    @core.ViewNode::Portal(bp) =>
      r.check(
        "portal key: element without id yields None",
        bp.resolve_export_key() == None,
      )
    _ => r.check("portal key: expected Portal", false)
  }
  match @core.portal_to_element(el_no_id, @core.empty(), portal_key="named") {
    @core.ViewNode::Portal(bp) =>
      r.check(
        "portal key: portal_key provides key for id-less element",
        bp.resolve_export_key() == Some("named"),
      )
    _ => r.check("portal key: expected Portal", false)
  }
}

///|
fn test_portal_cross_document_iframe_element(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()
  let is_foreign_realm = js_mount_adopted_iframe_div(
    "portal-test-frame", "adopted-iframe-portal",
  )
  let frame = @dom.get_element_by_id("portal-test-frame").unwrap()
  let foreign_container = @dom.get_element_by_id("adopted-iframe-portal").unwrap()
  r.check(
    "portal iframe: adopted element is cross-realm (not main-realm HTMLElement)",
    is_foreign_realm,
  )

  let label = @delta.atom(rt, "in-iframe")
  let root = @core.create_root(rt, app)
  root.render(
    @core.portal_to_element(
      foreign_container,
      @core.span()..rx_text(label).to_view(),
    ),
  )

  r.check_eq_str(
    "portal iframe: initial text",
    foreign_container.as_node().text_content(),
    "in-iframe",
  )
  label.set("updated-iframe")
  r.check_eq_str(
    "portal iframe: updated text",
    foreign_container.as_node().text_content(),
    "updated-iframe",
  )
  root.destroy()
  label.dispose()
  r.check_eq_int(
    "portal iframe: cleared after destroy",
    foreign_container.as_node().child_count(),
    0,
  )
  r.check_clean("portal iframe: diagnostics clean", rt)
  foreign_container.as_node().remove()
  frame.as_node().remove()
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_invalid_targets_and_error_forwarding(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // 1. Handled via root.on_error for empty ElementId, empty Selector, missing ID/Selector.
  let errors : Array[String] = []
  let root1 = @core.create_root(rt, app)
  ignore(root1.on_error(fn(msg) { errors.push(msg) }))
  root1.render_el(
    @core.div()
    ..child(@core.portal_to_id("", @core.text("x")))
    ..child(@core.portal_to_id("missing-portal-id", @core.text("y")))
    ..child(@core.portal_to_selector("", @core.text("z")))
    ..child(@core.portal_to_selector(".no-such-selector", @core.text("w"))),
  )
  r.check_eq_int("portal errors: 4 errors dispatched", errors.length(), 4)
  r.check(
    "portal errors: empty ElementId message",
    errors.get(0).unwrap_or("").contains("non-empty"),
  )
  r.check(
    "portal errors: missing id message",
    errors.get(1).unwrap_or("").contains("missing-portal-id"),
  )
  r.check(
    "portal errors: empty Selector message",
    errors.get(2).unwrap_or("").contains("non-empty"),
  )
  r.check(
    "portal errors: missing selector message",
    errors.get(3).unwrap_or("").contains(".no-such-selector"),
  )
  root1.destroy()
  r.check_clean("portal errors: diagnostics clean after handled errors", rt)

  // 2. Unhandled invalid portal target aborts cleanly.
  let root2 = @core.create_root(rt, app)
  let err_msg = js_run_catching(fn() {
    root2.render(@core.portal_to_id("", @core.text("boom")))
  })
  r.check("portal errors: unhandled empty id throws", err_msg != "")
  root2.destroy()

  // 3. Error dispatched on inner portal Root forwards to outer Root::on_error.
  let forwarded : Array[String] = []
  let inner_ref : @core.Ref[@core.Root] = @core.create_ref()
  let root3 = @core.create_root(rt, app)
  ignore(root3.on_error(fn(msg) { forwarded.push(msg) }))
  root3.render(
    @core.portal_to_element(
      portal_root,
      @core.div()..text("inner").to_view(),
      root_ref=inner_ref,
    ),
  )
  let handled = inner_ref.get().unwrap().dispatch_error("from-portal")
  r.check("portal error forward: dispatch_error returned true", handled)
  r.check_eq_int(
    "portal error forward: 1 error received",
    forwarded.length(),
    1,
  )
  r.check_eq_str(
    "portal error forward: message matches",
    forwarded.get(0).unwrap_or(""),
    "from-portal",
  )
  root3.destroy()
  r.check_clean("portal error forward: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_context_inheritance_and_nesting(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()
  let nested_box = @dom.create_element("div")
  @dom.document_body().unwrap().as_node().append_child(nested_box.as_node())

  let theme : @core.Context[String] = @core.create_context("default")
  let rev = @delta.atom(rt, 1)
  let items = @delta.rx_list(rt, ["a", "b"])

  let root = @core.create_root(rt, app)
  root.render(
    theme.provide(
      "dark",
      @core.div()
      ..child(
        @core.portal_to_element(
          portal_root,
          @core.div()
          ..child(
            @core.component(name="PortalComp", fn(ctx) {
              @core.span()
              ..id("p-ctx-comp")
              ..text(ctx.use_context(theme))
              .to_view()
            }),
          )
          ..dynamic(fn() {
            @core.span()
            ..id("p-ctx-dyn")
            ..text(theme.get() + ":" + rev.get().to_string())
            .to_view()
          })
          ..rx_list(items, fn(x) {
            @core.span()..text("[" + theme.get() + ":" + x + "]").to_view()
          })
          ..child(
            theme.provide(
              "neon",
              @core.portal_to_element(
                nested_box,
                @core.component(name="NestedPortalComp", fn(ctx) {
                  @core.span()..text(ctx.use_context(theme)).to_view()
                }),
              ),
            ),
          )
          .to_view(),
        ),
      )
      .to_view(),
    ),
  )

  r.check_eq_str(
    "portal context: component read ancestor",
    @dom.get_element_by_id("p-ctx-comp").unwrap().as_node().text_content(),
    "dark",
  )
  r.check_eq_str(
    "portal context: dynamic initial",
    @dom.get_element_by_id("p-ctx-dyn").unwrap().as_node().text_content(),
    "dark:1",
  )
  r.check_eq_str(
    "portal context: nested shadowed portal",
    nested_box.as_node().text_content(),
    "neon",
  )

  // Recompute dynamic & append to RxList inside portal -> must preserve ancestor context!
  rev.set(2)
  items.push("c")
  r.check_eq_str(
    "portal context: dynamic recompute preserved context",
    @dom.get_element_by_id("p-ctx-dyn").unwrap().as_node().text_content(),
    "dark:2",
  )
  r.check(
    "portal context: rx_list push preserved context",
    portal_root.as_node().text_content().contains("[dark:c]"),
  )
  r.check_eq_int(
    "portal context: stack depth 0 outside mount",
    theme.stack_depth(),
    0,
  )

  root.destroy()
  rev.dispose()
  items.dispose()
  r.check_eq_int(
    "portal context: nested_box cleared on outer destroy",
    nested_box.as_node().child_count(),
    0,
  )
  r.check_clean("portal context: diagnostics clean", rt)
  nested_box.as_node().remove()
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_destroy_on_unmount_and_rx_list_cleanup(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // 1. destroy_on_unmount = false retains portal DOM & reactive bindings after outer unmount.
  let persist_text = @delta.atom(rt, "stay-alive")
  let show_portal = @delta.atom(rt, true)
  let persisted_root_ref : @core.Ref[@core.Root] = @core.create_ref()
  let root = @core.create_root(rt, app)
  root.render(
    @core.show(fn() { show_portal.get() }, fn() {
      @core.portal_to_element(
        portal_root,
        @core.div()..id("persist-node")..rx_text(persist_text).to_view(),
        destroy_on_unmount=false,
        root_ref=persisted_root_ref,
      )
    }),
  )
  r.check_eq_str(
    "portal persist: mounted",
    portal_root.as_node().text_content(),
    "stay-alive",
  )
  show_portal.set(false)
  r.check_eq_str(
    "portal persist: survived outer unmount",
    portal_root.as_node().text_content(),
    "stay-alive",
  )
  persist_text.set("still-reactive")
  r.check_eq_str(
    "portal persist: bindings still reactive after outer unmount",
    portal_root.as_node().text_content(),
    "still-reactive",
  )
  r.check(
    "portal persist: root_ref retained",
    persisted_root_ref.get() is Some(_),
  )

  root.destroy()
  persisted_root_ref.get().unwrap().destroy()
  persist_text.dispose()
  show_portal.dispose()
  r.check_eq_int(
    "portal persist: cleared after manual destroy",
    portal_root.as_node().child_count(),
    0,
  )
  r.check_clean("portal persist: diagnostics clean", rt)

  // 2. Portal inside RxList rows must clean up on splice/clear (has_lifecycle_cleanup = true).
  let rows = @delta.rx_list(rt, ["r1", "r2", "r3"])
  let cleanup_log : Array[String] = []
  let root2 = @core.create_root(rt, app)
  root2.render_el(
    @core.ul()..rx_list(rows, fn(label) {
      @core.li()
      ..text(label)
      ..child(
        @core.portal_to_element(
          portal_root,
          @core.component(name="RowPortal", fn(ctx) {
            ctx.on_cleanup(fn() { cleanup_log.push(label) })
            @core.span()..text("[" + label + "]").to_view()
          }),
        ),
      )
      .to_view()
    }),
  )
  r.check_eq_str(
    "portal in rx_list: all rows portaled",
    portal_root.as_node().text_content(),
    "[r1][r2][r3]",
  )
  ignore(rows.splice(1, 1))
  r.check_eq_str(
    "portal in rx_list: middle row portal removed",
    portal_root.as_node().text_content(),
    "[r1][r3]",
  )
  r.check_eq_int("portal in rx_list: 1 cleanup ran", cleanup_log.length(), 1)
  r.check_eq_str(
    "portal in rx_list: cleaned r2",
    cleanup_log.get(0).unwrap_or(""),
    "r2",
  )

  rows.clear()
  r.check_eq_int(
    "portal in rx_list: portal_root empty after clear",
    portal_root.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "portal in rx_list: all 3 cleanups ran",
    cleanup_log.length(),
    3,
  )
  root2.destroy()
  rows.dispose()
  r.check_clean("portal in rx_list: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_offline_container_attach_forwarding(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()
  let body = @dom.document_body().unwrap()

  // Scenario A: portal container is created offline, outer root is rendered into
  // a detached host; attaching both to document.body and calling outer.notify_attach()
  // must forward attach to the inner portal root so Ref & use_layout_effect run.
  let detached_host = @dom.create_element("div")
  let offline_portal = @dom.create_element("div")
  let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let layout_ran = Ref(false)
  let layout_connected = Ref(false)
  let layout_cleaned = Ref(false)

  let root = @core.create_root(rt, detached_host)
  root.render_el(
    @core.div()..child(
      @core.portal_to_element(
        offline_portal,
        @core.component(name="OfflinePortalComp", fn(ctx) {
          ctx.use_layout_effect(fn() {
            layout_ran.val = true
            layout_connected.val = match el_ref.get() {
              Some(el) => el.as_node().is_connected()
              None => false
            }
            Some(fn() { layout_cleaned.val = true })
          })
          @core.span()..ref_el(el_ref)..text("deferred-portal").to_view()
        }),
      ),
    ),
  )

  r.check("portal attach: ref not attached while offline", el_ref.get() is None)
  r.check(
    "portal attach: layout effect deferred while offline",
    !layout_ran.val,
  )

  // Connect both containers and notify outer root.
  body.as_node().append_child(detached_host.as_node())
  body.as_node().append_child(offline_portal.as_node())
  root.notify_attach()

  r.check(
    "portal attach: ref attached after notify_attach",
    el_ref.get() is Some(_),
  )
  r.check("portal attach: layout effect ran", layout_ran.val)
  r.check(
    "portal attach: ref element connected during layout effect",
    layout_connected.val,
  )

  root.destroy()
  r.check("portal attach: layout cleanup ran on destroy", layout_cleaned.val)
  r.check("portal attach: ref detached on destroy", el_ref.get() is None)
  r.check_clean("portal attach: scenario A diagnostics clean", rt)
  detached_host.as_node().remove()
  offline_portal.as_node().remove()

  // Scenario B: outer root destroyed BEFORE offline portal container ever connects.
  let offline_never = @dom.create_element("div")
  let late_ran = Ref(false)
  let root2 = @core.create_root(rt, app)
  root2.render(
    @core.portal_to_element(
      offline_never,
      @core.component(name="NeverAttached", fn(ctx) {
        ctx.use_layout_effect(fn() {
          late_ran.val = true
          None
        })
        @core.span()..text("never").to_view()
      }),
    ),
  )
  r.check("portal attach cancel: not run before connect", !late_ran.val)
  root2.destroy()
  body.as_node().append_child(offline_never.as_node())
  root2.notify_attach()
  r.check(
    "portal attach cancel: cancelled bridge never fires after destroy",
    !late_ran.val,
  )
  r.check_clean("portal attach cancel: diagnostics clean", rt)
  offline_never.as_node().remove()

  // Scenario C: portal targeting "body" selector works and cleans up only its own nodes.
  let before_body_children = body.as_node().child_count()
  let root3 = @core.create_root(rt, app)
  root3.render(
    @core.portal_to_selector(
      "body",
      @core.div()..id("body-portal-el")..text("on-body").to_view(),
      portal_key="body-key",
    ),
  )
  let body_portal_el = @dom.get_element_by_id("body-portal-el")
  r.check("portal body selector: mounted on body", body_portal_el is Some(_))
  r.check_eq_str(
    "portal body selector: text matches",
    body_portal_el.unwrap().as_node().text_content(),
    "on-body",
  )
  root3.destroy()
  r.check(
    "portal body selector: removed on destroy",
    @dom.get_element_by_id("body-portal-el") is None,
  )
  r.check_eq_int(
    "portal body selector: body child count restored",
    body.as_node().child_count(),
    before_body_children,
  )
  r.check_clean("portal body selector: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_portal_reentrant_self_destroy(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()
  let root = @core.create_root(rt, app)
  let outer_cleanups = Ref(0)
  let portal_cleanups = Ref(0)

  root.render(
    @core.component(name="Outer", fn(ctx) {
      ctx.on_cleanup(fn() { outer_cleanups.val = outer_cleanups.val + 1 })
      @core.div()
      ..child(
        @core.portal_to_element(
          portal_root,
          @core.component(name="SelfDestructPortal", fn(pctx) {
            pctx.on_cleanup(fn() {
              portal_cleanups.val = portal_cleanups.val + 1
            })
            pctx.use_effect(fn() {
              root.destroy()
              None
            })
            @core.span()..text("ephemeral").to_view()
          }),
        ),
      )
      .to_view()
    }),
  )

  r.check_eq_int(
    "portal self-destroy: portal_root empty",
    portal_root.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "portal self-destroy: app empty",
    app.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "portal self-destroy: outer cleanup ran once",
    outer_cleanups.val,
    1,
  )
  r.check_eq_int(
    "portal self-destroy: portal cleanup ran once",
    portal_cleanups.val,
    1,
  )
  r.check_clean("portal self-destroy: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_style_sheet_slot_class_composition(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  let s_base = @core.StyleSheetEntry::new("axs-base", ".axs-base{display:flex}")
  let s_a = @core.StyleSheetEntry::new("axs-a", ".axs-a{color:red}")
  let s_b = @core.StyleSheetEntry::new("axs-b", ".axs-b{color:blue}")

  // 1. Pure static style_sheet + class + attr("class", ...) -> zero LightBindingEffect!
  let root1 = @core.create_root(rt, app)
  root1.render_el(
    @core.div()
    ..id("ss-static")
    ..class("card")
    ..style_sheet(s_base)
    ..attr("class", "extra"),
  )
  let static_el = @dom.get_element_by_id("ss-static").unwrap()
  r.check_eq_str(
    "style_sheet static: composed classes",
    static_el.get_class_name(),
    "card axs-base extra",
  )
  r.check_eq_int(
    "style_sheet static: zero light bindings allocated",
    @core.get_retained_diagnostics(rt).light_bindings_created,
    0,
  )
  root1.destroy()
  r.check_clean("style_sheet static: diagnostics clean", rt)

  // 2. Reactive style_sheet atom/computed/fn + class toggle + SVG element.
  let active = @delta.atom(rt, true)
  let dyn_sheet : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    Some(s_a),
  )
  let derived_sheet : @delta.Computed[@core.StyleSheetEntry?] = @delta.computed(
    rt,
    fn() { if active.get() { Some(s_b) } else { None } },
  )
  let root2 = @core.create_root(rt, app)
  root2.render_el(
    @core.div()
    ..child_el(
      @core.div()
      ..id("ss-rx")
      ..class("box")
      ..style_sheet(s_base)
      ..rx_style_sheet_atom(dyn_sheet)
      ..rx_style_sheet_computed(derived_sheet)
      ..rx_class_toggle("is-on", active),
    )
    ..child_el(@core.svg()..id("ss-svg")..style_sheet(s_base)),
  )

  let rx_el = @dom.get_element_by_id("ss-rx").unwrap()
  let svg_el = @dom.get_element_by_id("ss-svg").unwrap()
  r.check_eq_str(
    "style_sheet rx: initial composed classes",
    rx_el.get_class_name(),
    "box axs-base axs-a axs-b is-on",
  )
  r.check_eq_str(
    "style_sheet svg: class attribute set",
    svg_el.get_attribute("class").unwrap_or(""),
    "axs-base",
  )

  dyn_sheet.set(None)
  r.check_eq_str(
    "style_sheet rx: atom set to None preserves siblings",
    rx_el.get_class_name(),
    "box axs-base axs-b is-on",
  )
  active.set(false)
  r.check_eq_str(
    "style_sheet rx: computed & toggle cleared",
    rx_el.get_class_name(),
    "box axs-base",
  )
  dyn_sheet.set(Some(s_a))
  r.check_eq_str(
    "style_sheet rx: atom restored",
    rx_el.get_class_name(),
    "box axs-base axs-a",
  )

  root2.destroy()
  active.dispose()
  dyn_sheet.dispose()
  derived_sheet.dispose()
  r.check_clean("style_sheet rx: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
priv struct SmokeHydrateAdapter {
  frames : Array[(Array[@dom.DomNode], Int32)]
  mut finished : Bool
  mut static_attr_checks : Int32
  mut static_class_checks : Int32
  on_claim_text : ((String) -> Unit)?
}

///|
fn SmokeHydrateAdapter::new(
  container : @dom.DomElement,
  on_claim_text? : (String) -> Unit,
) -> SmokeHydrateAdapter {
  {
    frames: [(container.as_node().child_nodes(), 0)],
    finished: false,
    static_attr_checks: 0,
    static_class_checks: 0,
    on_claim_text,
  }
}

///|
fn SmokeHydrateAdapter::next_node(self : SmokeHydrateAdapter) -> @dom.DomNode {
  let idx = self.frames.length() - 1
  let (nodes, pos) = self.frames[idx]
  self.frames[idx] = (nodes, pos + 1)
  nodes[pos]
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn claim_element(
  self,
  _tag,
  _is_svg,
  _expected_id,
) {
  let node = self.next_node()
  @core.ClaimElementResult::Claimed(node.as_element().unwrap())
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn verify_static_attr(
  self,
  _el,
  _name,
  _expected,
  _is_svg,
) {
  self.static_attr_checks = self.static_attr_checks + 1
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn verify_static_bool_attr(
  self,
  _el,
  _name,
  _expected,
  _is_svg,
) {
  self.static_attr_checks = self.static_attr_checks + 1
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn verify_static_class(
  self,
  _el,
  _expected,
  _is_svg,
) {
  self.static_class_checks = self.static_class_checks + 1
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn enter_element(
  self,
  el,
  _tag,
  _is_svg,
) {
  self.frames.push((el.as_node().child_nodes(), 0))
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn enter_table_tbody(
  _self,
  _table_el,
) {
  false
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn exit_table_tbody(
  _self,
) {
  ()
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn exit_element(self) {
  ignore(self.frames.pop())
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn claim_text(
  self,
  expected,
) {
  match self.on_claim_text {
    Some(cb) => cb(expected)
    None => ()
  }
  let node = self.next_node()
  match node.as_text() {
    Some(t) => t
    None =>
      // Support <!--facet:0--> empty text sentinel replacement in test adapter.
      match node.as_comment() {
        Some(c) if c.data() == "facet:0" => {
          let t = @dom.create_text_node("")
          match node.parent_node() {
            Some(p) => {
              p.insert_before(t.as_node(), Some(node))
              node.remove()
            }
            None => ()
          }
          t
        }
        _ => node.as_text().unwrap()
      }
  }
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn claim_comment(
  self,
  _expected,
) {
  self.next_node()
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn reconcile_rx_list_tail(
  self,
  _anchor_label,
) {
  self.next_node()
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn is_at_comment(
  self,
  expected,
) {
  let idx = self.frames.length() - 1
  let (nodes, pos) = self.frames[idx]
  if pos < nodes.length() {
    match nodes[pos].as_comment() {
      Some(c) => c.data() == expected
      None => false
    }
  } else {
    false
  }
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn current_insertion_point(
  self,
) {
  let idx = self.frames.length() - 1
  let (nodes, pos) = self.frames[idx]
  let parent = nodes[0].parent_node().unwrap()
  let ref_node = if pos < nodes.length() { Some(nodes[pos]) } else { None }
  (parent, ref_node)
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn report_list_length_mismatch(
  _self,
  _expected_count,
  _actual_count,
) {
  ()
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn resolve_portal_container(
  _self,
  _export_key,
  target,
) {
  match @core.resolve_csr_portal_target(target) {
    Ok(el) => @core.PortalHydrateTarget::FallbackCsr(el)
    Err(msg) => @core.PortalHydrateTarget::Missing(msg)
  }
}

///|
impl @core.HydrateAdapter for SmokeHydrateAdapter with fn finish_root(
  self,
  _first_node,
  _root_placeholder,
) {
  self.finished = true
}

///|
fn test_hydrate_with_adapter_contract_smoke(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // Pre-populate matching DOM manually to verify Root::hydrate_with contract.
  app.set_inner_html(
    "<div id=\"h-card\" class=\"card\" data-k=\"v\">hello</div><!--root-->",
  )
  let orig_div = @dom.get_element_by_id("h-card").unwrap()
  let orig_text = orig_div.as_node().first_child().unwrap()

  let title = @delta.atom(rt, "hello")
  let clicks = Ref(0)
  let el_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let layout_saw_finished = Ref(false)

  let adapter = SmokeHydrateAdapter::new(app)
  let root = @core.create_root(rt, app)
  root.hydrate_with(
    @core.component(name="HydrateSmoke", fn(ctx) {
      ctx.use_layout_effect(fn() {
        layout_saw_finished.val = adapter.finished
        None
      })
      @core.div()
      ..id("h-card")
      ..class("card")
      ..attr("data-k", "v")
      ..ref_el(el_ref)
      ..on_click(fn(_) { clicks.val = clicks.val + 1 })
      ..rx_text(title)
      .to_view()
    }),
    adapter,
  )

  let after_div = @dom.get_element_by_id("h-card").unwrap()
  let after_text = after_div.as_node().first_child().unwrap()
  r.check(
    "hydrate_with smoke: element identity preserved",
    orig_div.same_element(after_div),
  )
  r.check(
    "hydrate_with smoke: text identity preserved",
    orig_text.same_node(after_text),
  )
  r.check("hydrate_with smoke: finish_root called", adapter.finished)
  r.check(
    "hydrate_with smoke: layout effect ran AFTER finish_root",
    layout_saw_finished.val,
  )
  r.check(
    "hydrate_with smoke: ref points to original element",
    match el_ref.get() {
      Some(el) => el.same_element(orig_div)
      None => false
    },
  )
  r.check_eq_int(
    "hydrate_with smoke: static attr verification hooked",
    adapter.static_attr_checks,
    2,
  )
  r.check_eq_int(
    "hydrate_with smoke: static class verification hooked",
    adapter.static_class_checks,
    1,
  )

  // Reactive update & event listener work on claimed DOM nodes.
  after_div.click()
  title.set("hydrated-update")
  r.check_eq_int("hydrate_with smoke: click fired", clicks.val, 1)
  r.check_eq_str(
    "hydrate_with smoke: atom updated claimed text",
    after_div.as_node().text_content(),
    "hydrated-update",
  )

  root.destroy()
  title.dispose()
  r.check_eq_int(
    "hydrate_with smoke: app cleared on destroy",
    app.as_node().child_count(),
    0,
  )
  r.check_clean("hydrate_with smoke: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_hydrate_def01_function_host_reentrant_updates(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // Scenario 1a: Host-slot FunctionHost (anchor_label = Some("root")),
  // initial subtree component use_effect synchronously switches structural branch.
  app.set_inner_html(
    "<span id=\"fh-init\">loading</span><!--computed node--><!--root-->",
  )
  let loading = @delta.atom(rt, true)
  let init_cleaned = Ref(false)
  let root1 = @core.create_root(rt, app)
  let err1 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app)
    root1.hydrate_with(
      @core.dynamic(fn() {
        if loading.get() {
          @core.component(name="LoadingComp", fn(ctx) {
            ctx.on_cleanup(fn() { init_cleaned.val = true })
            ctx.use_effect(fn() {
              loading.set(false)
              None
            })
            @core.span()..id("fh-init")..text("loading").to_view()
          })
        } else {
          @core.span()..id("fh-ready")..text("ready").to_view()
        }
      }),
      adapter,
    )
  })
  r.check_eq_str("def01 1a (host-slot branch switch): no crash", err1, "")
  r.check_eq_str(
    "def01 1a: updated DOM to ready",
    app.as_node().text_content(),
    "ready",
  )
  r.check(
    "def01 1a: initial component cleaned up",
    init_cleaned.val && @dom.get_element_by_id("fh-init") is None,
  )
  // Subsequent reactive updates after hydration must keep working (deps not dropped!).
  loading.set(true)
  // Note: switching back to true triggers LoadingComp use_effect -> sets false again -> ready.
  r.check_eq_str(
    "def01 1a: subsequent signal update still subscribed",
    app.as_node().text_content(),
    "ready",
  )
  root1.destroy()
  loading.dispose()
  r.check_eq_int(
    "def01 1a: container cleared on destroy",
    app.as_node().child_count(),
    0,
  )
  r.check_clean("def01 1a: diagnostics clean", rt)

  // Scenario 1b: Element-child FunctionHost (anchor_label = None),
  // structural -> text switch during use_effect, preserving following sibling identity!
  app.as_node().clear_children()
  app.set_inner_html(
    "<div id=\"fh-wrap\"><span id=\"fh-s1\">loading</span><!--computed node--><!--facet:0--><span id=\"fh-sib\">sib</span></div><!--root-->",
  )
  let orig_sib = @dom.get_element_by_id("fh-sib").unwrap()
  let mode = @delta.atom(rt, "loading")
  let cleaned_1b = Ref(false)
  let root2 = @core.create_root(rt, app)
  let err2 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app)
    root2.hydrate_with(
      @core.div()
      ..id("fh-wrap")
      ..dynamic(fn() {
        let m = mode.get()
        if m == "loading" {
          @core.component(name="StructToTextComp", fn(ctx) {
            ctx.on_cleanup(fn() { cleaned_1b.val = true })
            ctx.use_effect(fn() {
              mode.set("text-a")
              None
            })
            @core.span()..id("fh-s1")..text("loading").to_view()
          })
        } else if m == "struct-b" {
          @core.em()..text("struct-b").to_view()
        } else {
          @core.text(m)
        }
      })
      ..child_el(@core.span()..id("fh-sib")..text("sib"))
      .to_view(),
      adapter,
    )
  })
  r.check_eq_str("def01 1b (elem-child struct->text): no crash", err2, "")
  r.check(
    "def01 1b: following sibling identity preserved",
    match @dom.get_element_by_id("fh-sib") {
      Some(el) => orig_sib.same_element(el)
      None => false
    },
  )
  r.check("def01 1b: old structural branch cleaned", cleaned_1b.val)
  r.check_eq_str(
    "def01 1b: DOM switched to text + sibling",
    @dom.get_element_by_id("fh-wrap").unwrap().as_node().text_content(),
    "text-asib",
  )
  // Follow-up text -> text and text -> structural updates must work.
  mode.set("text-b")
  r.check_eq_str(
    "def01 1b: follow-up text update",
    @dom.get_element_by_id("fh-wrap").unwrap().as_node().text_content(),
    "text-bsib",
  )
  mode.set("struct-b")
  r.check_eq_str(
    "def01 1b: follow-up text->struct update",
    @dom.get_element_by_id("fh-wrap").unwrap().as_node().text_content(),
    "struct-bsib",
  )
  root2.destroy()
  mode.dispose()
  r.check_clean("def01 1b: diagnostics clean", rt)

  // Scenario 1c: Element-child FunctionHost (anchor_label = None),
  // text -> structural switch triggered synchronously during claim_text callback!
  app.as_node().clear_children()
  app.set_inner_html(
    "<div id=\"fh-wrap2\">init-text<span id=\"fh-sib2\">sib2</span></div><!--root-->",
  )
  let orig_sib2 = @dom.get_element_by_id("fh-sib2").unwrap()
  let kind = @delta.atom(rt, "text")
  let fired_1c = Ref(false)
  let root3 = @core.create_root(rt, app)
  let err3 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app, on_claim_text=fn(exp) {
      if exp == "init-text" && !fired_1c.val {
        fired_1c.val = true
        kind.set("struct")
      }
    })
    root3.hydrate_with(
      @core.div()
      ..id("fh-wrap2")
      ..dynamic(fn() {
        let k = kind.get()
        if k == "text" {
          @core.text("init-text")
        } else {
          @core.strong()..text("from-" + k).to_view()
        }
      })
      ..child_el(@core.span()..id("fh-sib2")..text("sib2"))
      .to_view(),
      adapter,
    )
  })
  r.check_eq_str("def01 1c (elem-child text->struct): no crash", err3, "")
  r.check(
    "def01 1c: sibling identity preserved",
    match @dom.get_element_by_id("fh-sib2") {
      Some(el) => orig_sib2.same_element(el)
      None => false
    },
  )
  r.check_eq_str(
    "def01 1c: DOM switched to struct + sibling",
    @dom.get_element_by_id("fh-wrap2").unwrap().as_node().text_content(),
    "from-structsib2",
  )
  kind.set("next")
  r.check_eq_str(
    "def01 1c: subsequent signal update works",
    @dom.get_element_by_id("fh-wrap2").unwrap().as_node().text_content(),
    "from-nextsib2",
  )
  root3.destroy()
  kind.dispose()
  r.check_clean("def01 1c: diagnostics clean", rt)

  // Scenario 1d: Multiple consecutive synchronous signal updates during use_effect
  // (step 0 -> 1 -> 2 -> 3) coalesce cleanly and remain subscribed for step 4.
  app.as_node().clear_children()
  app.set_inner_html("<span>s0</span><!--computed node--><!--root-->")
  let step = @delta.atom(rt, 0)
  let root4 = @core.create_root(rt, app)
  let err4 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app)
    root4.hydrate_with(
      @core.dynamic(fn() {
        let v = step.get()
        if v == 0 {
          @core.component(name="MultiStep", fn(ctx) {
            ctx.use_effect(fn() {
              step.set(1)
              step.set(2)
              step.set(3)
              None
            })
            @core.span()..text("s0").to_view()
          })
        } else {
          @core.span()..text("s" + v.to_string()).to_view()
        }
      }),
      adapter,
    )
  })
  r.check_eq_str("def01 1d (multi-update): no crash", err4, "")
  r.check_eq_str(
    "def01 1d: coalesced to s3",
    app.as_node().text_content(),
    "s3",
  )
  step.set(4)
  r.check_eq_str(
    "def01 1d: subsequent update to s4",
    app.as_node().text_content(),
    "s4",
  )
  root4.destroy()
  step.dispose()
  r.check_clean("def01 1d: diagnostics clean", rt)

  // Scenario 1e: Synchronous signal mutation + root.destroy() inside use_effect.
  app.as_node().clear_children()
  app.set_inner_html("<span>bye</span><!--computed node--><!--root-->")
  let flag = @delta.atom(rt, true)
  let root5 = @core.create_root(rt, app)
  let cleaned_1e = Ref(false)
  let err5 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app)
    root5.hydrate_with(
      @core.dynamic(fn() {
        if flag.get() {
          @core.component(name="SelfKillHydrate", fn(ctx) {
            ctx.on_cleanup(fn() { cleaned_1e.val = true })
            ctx.use_effect(fn() {
              flag.set(false)
              root5.destroy()
              None
            })
            @core.span()..text("bye").to_view()
          })
        } else {
          @core.span()..text("never").to_view()
        }
      }),
      adapter,
    )
  })
  r.check_eq_str(
    "def01 1e (reentrant mutate + root.destroy): no crash", err5, "",
  )
  r.check("def01 1e: cleanup ran", cleaned_1e.val)
  r.check_eq_int("def01 1e: container empty", app.as_node().child_count(), 0)
  flag.dispose()
  r.check_clean("def01 1e: diagnostics clean", rt)

  // Scenario 1f: Cascaded re-entrant chain (v0 -> v1 -> v2) with ancestor Context[T].
  app.as_node().clear_children()
  app.set_inner_html("<span>v0</span><!--computed node--><!--root-->")
  let theme : @core.Context[String] = @core.create_context("default")
  let stage = @delta.atom(rt, 0)
  let c0 = Ref(false)
  let c1 = Ref(false)
  let root6 = @core.create_root(rt, app)
  let err6 = js_run_catching(fn() {
    let adapter = SmokeHydrateAdapter::new(app)
    root6.hydrate_with(
      theme.provide(
        "pro",
        @core.dynamic(fn() {
          let s = stage.get()
          let t = theme.get()
          if s == 0 {
            @core.component(name="Stage0", fn(ctx) {
              ctx.on_cleanup(fn() { c0.val = true })
              ctx.use_effect(fn() {
                stage.set(1)
                None
              })
              @core.span()..text("v0").to_view()
            })
          } else if s == 1 {
            @core.component(name="Stage1", fn(ctx) {
              ctx.on_cleanup(fn() { c1.val = true })
              ctx.use_effect(fn() {
                stage.set(2)
                None
              })
              @core.span()..text("v1-" + t).to_view()
            })
          } else {
            @core.span()..text("v" + s.to_string() + "-" + t).to_view()
          }
        }),
      ),
      adapter,
    )
  })
  r.check_eq_str("def01 1f (cascaded v0->v1->v2 + context): no crash", err6, "")
  r.check("def01 1f: stage0 and stage1 cleaned", c0.val && c1.val)
  r.check_eq_str(
    "def01 1f: settled at v2-pro",
    app.as_node().text_content(),
    "v2-pro",
  )
  stage.set(3)
  r.check_eq_str(
    "def01 1f: subsequent update to v3-pro",
    app.as_node().text_content(),
    "v3-pro",
  )
  root6.destroy()
  stage.dispose()
  r.check_clean("def01 1f: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_hydrate_def01_atom_host_reentrant_updates(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // Scenario 2a: Element-child AtomHost (anchor_label = None) updated synchronously
  // during adapter.claim_text callback (v1 -> v2 -> v3).
  app.set_inner_html("<div id=\"ah-box\">v1</div><!--root-->")
  let orig_box = @dom.get_element_by_id("ah-box").unwrap()
  let orig_text = orig_box.as_node().first_child().unwrap()
  let label = @delta.atom(rt, "v1")
  let fired = Ref(false)
  let adapter1 = SmokeHydrateAdapter::new(app, on_claim_text=fn(exp) {
    if exp == "v1" && !fired.val {
      fired.val = true
      label.set("v2")
      label.set("v3")
    }
  })
  let root1 = @core.create_root(rt, app)
  root1.hydrate_with(
    @core.div()..id("ah-box")..rx_text(label).to_view(),
    adapter1,
  )

  let after_text = orig_box.as_node().first_child().unwrap()
  r.check(
    "def01 2a (AtomHost elem-child): text node identity preserved",
    orig_text.same_node(after_text),
  )
  r.check_eq_str(
    "def01 2a: text synced to v3 after reentrant update during claim_text",
    orig_box.as_node().text_content(),
    "v3",
  )
  label.set("v4")
  r.check_eq_str(
    "def01 2a: subsequent update synced to v4",
    orig_box.as_node().text_content(),
    "v4",
  )
  root1.destroy()
  label.dispose()
  r.check_clean("def01 2a: diagnostics clean", rt)

  // Scenario 2b: Host-slot AtomHost (Computed, anchor_label = Some("root")) updated
  // synchronously during adapter.claim_text callback.
  app.as_node().clear_children()
  app.set_inner_html("count:1<!--root-->")
  let orig_root_text = app.as_node().first_child().unwrap()
  let n = @delta.atom(rt, 1)
  let derived = @delta.computed(rt, fn() { "count:" + n.get().to_string() })
  let fired2 = Ref(false)
  let adapter2 = SmokeHydrateAdapter::new(app, on_claim_text=fn(exp) {
    if exp == "count:1" && !fired2.val {
      fired2.val = true
      n.set(2)
    }
  })
  let root2 = @core.create_root(rt, app)
  root2.hydrate_with(@core.computed_text(derived), adapter2)

  r.check(
    "def01 2b (AtomHost host-slot Computed): text identity preserved",
    orig_root_text.same_node(app.as_node().first_child().unwrap()),
  )
  r.check_eq_str(
    "def01 2b: computed text synced to count:2",
    app.as_node().text_content(),
    "count:2",
  )
  n.set(3)
  r.check_eq_str(
    "def01 2b: subsequent update synced to count:3",
    app.as_node().text_content(),
    "count:3",
  )
  root2.destroy()
  derived.dispose()
  n.dispose()
  r.check_clean("def01 2b: diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn has_residual_facet_marker_comments(node : @dom.DomNode) -> Bool {
  match node.as_comment() {
    Some(c) => {
      let d = c.data()
      if d == "facet:t" ||
        d == "facet:/t" ||
        d == "facet:0" ||
        d == "facet:r" ||
        d == "facet:d" {
        return true
      }
    }
    None => ()
  }
  for child in node.child_nodes() {
    if has_residual_facet_marker_comments(child) {
      return true
    }
  }
  false
}

///|
fn test_ssr_hydrate_e2e_identity_and_events(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  let theme : @core.Context[String] = @core.create_context("light")
  let count = @delta.atom(rt, 1)
  let label = @delta.computed(rt, fn() { "count=" + count.get().to_string() })
  let active = @delta.atom(rt, true)
  let color = @delta.atom(rt, "red")
  let input_val = @delta.atom(rt, "init")
  let clicks = Ref(0)
  let input_events = Ref(0)
  let effect_runs = Ref(0)
  let layout_runs = Ref(0)
  let cleanup_runs = Ref(0)
  let btn_ref : @core.Ref[@dom.DomElement] = @core.create_ref()
  let svg_rx_ref : @core.RxRef[@dom.DomElement] = @core.create_rx_ref(rt)
  let exposed_ref : @core.Ref[String] = @core.create_ref()

  let card_sheet = @core.StyleSheetEntry::new(
    "axs-card",
    ".axs-card{display:block}",
    order_tier=1,
  )

  let build_view = fn() {
    theme.provide(
      "midnight",
      @core.component(name="HydrateApp", fn(ctx) {
        ctx.expose_to(exposed_ref, "api-ready")
        ctx.use_effect(fn() {
          effect_runs.val = effect_runs.val + 1
          Some(fn() { cleanup_runs.val = cleanup_runs.val + 1 })
        })
        ctx.use_layout_effect(fn() {
          layout_runs.val = layout_runs.val + 1
          Some(fn() { cleanup_runs.val = cleanup_runs.val + 1 })
        })
        ctx.on_cleanup(fn() { cleanup_runs.val = cleanup_runs.val + 1 })
        let cur_theme = ctx.use_context(theme)
        @core.div()
        ..id("e2e-root")
        ..class("card")
        ..style_sheet(card_sheet)
        ..rx_class_toggle("is-active", active)
        ..attr("data-theme", cur_theme)
        ..attr("data-role", "default")
        ..apply(Some(fn(b) { b.attr("data-role", "overridden") }))
        ..bool_attr("aria-hidden", false)
        ..bool_attr("data-ready", true)
        ..style("color", "black")
        ..rx_style_prop("color", color)
        ..child_el(
          @core.h1()
          ..id("e2e-title")
          ..text("Hello <Facet> & ")
          ..rx_text_computed(label),
        )
        ..child_el(
          @core.button()
          ..id("e2e-btn")
          ..ref_el(btn_ref)
          ..on_click(fn(_e) {
            clicks.val = clicks.val + 1
            count.set(count.peek() + 1)
            active.set(!active.peek())
            color.set("green")
          })
          ..text("Inc"),
        )
        ..child_el(
          @core.input()
          ..id("e2e-input")
          ..input_type("text")
          ..rx_value(input_val)
          ..on_input(fn(_e) { input_events.val = input_events.val + 1 }),
        )
        ..child_el(@core.br())
        ..child_el(
          @core.svg()
          ..id("e2e-svg")
          ..rx_ref_el(svg_rx_ref)
          ..attr("viewBox", "0 0 10 10")
          ..child_el(
            @core.circle()
            ..id("e2e-circle")
            ..attr("r", "4")
            ..attr("strokeWidth", "2")
            ..attr("xlink:href", "#dot"),
          ),
        )
        ..child(@core.empty())
        .to_view()
      }),
    )
  }

  // 1. SSR produces deterministic HTML + styles with zero hook execution & clean runtime.
  let ssr_res = @ssr.render_to_string(rt, build_view()) catch {
    _ => abort("unexpected SsrError in e2e identity test")
  }
  r.check_eq_str(
    "ssr->hydrate e2e: SSR styles collected",
    ssr_res.styles,
    ".axs-card{display:block}",
  )
  r.check_eq_int(
    "ssr->hydrate e2e: SSR did not run use_effect",
    effect_runs.val,
    0,
  )
  r.check_eq_int(
    "ssr->hydrate e2e: SSR did not run use_layout_effect",
    layout_runs.val,
    0,
  )
  r.check_eq_int(
    "ssr->hydrate e2e: SSR context stack clean",
    theme.stack_depth(),
    0,
  )

  // 2. Write SSR HTML into real Chromium DOM and snapshot node identities BEFORE hydrate_root.
  app.set_inner_html(ssr_res.html)
  let orig_root = @dom.get_element_by_id("e2e-root").unwrap()
  let orig_title = @dom.get_element_by_id("e2e-title").unwrap()
  let orig_btn = @dom.get_element_by_id("e2e-btn").unwrap()
  let orig_input = @dom.get_element_by_id("e2e-input").unwrap()
  let orig_svg = @dom.get_element_by_id("e2e-svg").unwrap()
  let orig_circle = @dom.get_element_by_id("e2e-circle").unwrap()

  // Snapshot text nodes inside <h1>: <!--facet:t-->Hello <Facet> & <!--facet:/t--><!--facet:t-->count=1<!--facet:/t-->
  let h1_kids = orig_title.as_node().child_nodes()
  let orig_static_text = h1_kids[1]
  let orig_computed_text = h1_kids[4]
  r.check_eq_str(
    "ssr->hydrate e2e: pre-hydrate static text snapshot",
    orig_static_text.node_value(),
    "Hello <Facet> & ",
  )
  r.check_eq_str(
    "ssr->hydrate e2e: pre-hydrate computed text snapshot",
    orig_computed_text.node_value(),
    "count=1",
  )

  // 3. Hydrate in place.
  let mismatches : Array[@hydration.HydrationMismatch] = []
  let root = @hydration.hydrate_root(
    rt,
    app,
    build_view(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )

  // 4. Assert 0 mismatches, 100% node identity preservation, 0 residual facet:* comments.
  let mismatch_summary = if mismatches.is_empty() {
    ""
  } else {
    mismatches[0].kind.name() +
    ": expected=" +
    mismatches[0].expected +
    " actual=" +
    mismatches[0].actual
  }
  r.check_eq_str("ssr->hydrate e2e: zero mismatches", mismatch_summary, "")
  r.check(
    "ssr->hydrate e2e: no residual facet:* marker comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "ssr->hydrate e2e: root div identity preserved",
    orig_root.same_element(@dom.get_element_by_id("e2e-root").unwrap()),
  )
  r.check(
    "ssr->hydrate e2e: h1 identity preserved",
    orig_title.same_element(@dom.get_element_by_id("e2e-title").unwrap()),
  )
  r.check(
    "ssr->hydrate e2e: button identity preserved",
    orig_btn.same_element(@dom.get_element_by_id("e2e-btn").unwrap()),
  )
  r.check(
    "ssr->hydrate e2e: input identity preserved",
    orig_input.same_element(@dom.get_element_by_id("e2e-input").unwrap()),
  )
  r.check(
    "ssr->hydrate e2e: svg identity preserved",
    orig_svg.same_element(@dom.get_element_by_id("e2e-svg").unwrap()),
  )
  r.check(
    "ssr->hydrate e2e: circle identity preserved",
    orig_circle.same_element(@dom.get_element_by_id("e2e-circle").unwrap()),
  )
  let h1_after = orig_title.as_node().child_nodes()
  r.check_eq_int(
    "ssr->hydrate e2e: h1 has exactly 2 text children after stripping comments",
    h1_after.length(),
    2,
  )
  r.check(
    "ssr->hydrate e2e: static text node identity preserved",
    orig_static_text.same_node(h1_after[0]),
  )
  r.check(
    "ssr->hydrate e2e: computed text node identity preserved",
    orig_computed_text.same_node(h1_after[1]),
  )

  // Refs, expose_to, use_effect, use_layout_effect all wired cleanly.
  r.check(
    "ssr->hydrate e2e: btn_ref points to claimed button",
    match btn_ref.get() {
      Some(el) => el.same_element(orig_btn)
      None => false
    },
  )
  r.check(
    "ssr->hydrate e2e: svg_rx_ref points to claimed svg",
    match svg_rx_ref.peek() {
      Some(el) => el.same_element(orig_svg)
      None => false
    },
  )
  r.check_eq_str(
    "ssr->hydrate e2e: expose_to attached",
    match exposed_ref.get() {
      Some(s) => s
      None => ""
    },
    "api-ready",
  )
  r.check_eq_int("ssr->hydrate e2e: use_effect ran once", effect_runs.val, 1)
  r.check_eq_int(
    "ssr->hydrate e2e: use_layout_effect ran once",
    layout_runs.val,
    1,
  )
  r.check_eq_str(
    "ssr->hydrate e2e: modifier overridden attr synced",
    match orig_root.get_attribute("data-role") {
      Some(v) => v
      None => ""
    },
    "overridden",
  )

  // 5. Post-hydration interaction: click + Atom/Computed/class/style + input event.
  orig_btn.click()
  r.check_eq_int("ssr->hydrate e2e: click handler fired", clicks.val, 1)
  r.check_eq_str(
    "ssr->hydrate e2e: computed text updated in place",
    orig_computed_text.node_value(),
    "count=2",
  )
  r.check(
    "ssr->hydrate e2e: computed text node identity preserved after update",
    orig_computed_text.same_node(orig_title.as_node().child_nodes()[1]),
  )
  r.check_eq_str(
    "ssr->hydrate e2e: toggled class updated",
    orig_root.get_class_name(),
    "card axs-card",
  )
  r.check_eq_str(
    "ssr->hydrate e2e: inline style updated",
    orig_root.get_style_property("color"),
    "green",
  )
  ignore(orig_input.dispatch_simple_event("input", bubbles=true))
  r.check_eq_int("ssr->hydrate e2e: input event fired", input_events.val, 1)
  input_val.set("updated")
  r.check_eq_str(
    "ssr->hydrate e2e: reactive input value updated",
    orig_input.get_input_value(),
    "updated",
  )

  // 6. Destroy & assert dual-layer RetainedDiagnostics strictly clean.
  root.destroy()
  r.check_eq_int(
    "ssr->hydrate e2e: all 3 cleanups ran on destroy",
    cleanup_runs.val,
    3,
  )
  r.check("ssr->hydrate e2e: btn_ref detached", btn_ref.get() is None)
  r.check("ssr->hydrate e2e: svg_rx_ref detached", svg_rx_ref.peek() is None)
  r.check("ssr->hydrate e2e: exposed_ref detached", exposed_ref.get() is None)
  r.check_eq_int(
    "ssr->hydrate e2e: container empty after destroy",
    app.as_node().child_count(),
    0,
  )
  svg_rx_ref.dispose()
  label.dispose()
  count.dispose()
  active.dispose()
  color.dispose()
  input_val.dispose()
  r.check_clean("ssr->hydrate e2e: dual diagnostics strictly clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_ssr_hydrate_e2e_portals_and_options_priority(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // Create two dedicated portal containers in document.body.
  let portal_by_id = @dom.create_html_element("div")
  portal_by_id.set_attribute("id", "ssr-portal-by-id")
  portal_root.as_node().append_child(portal_by_id.as_node())

  let portal_by_opt = @dom.create_html_element("div")
  portal_by_opt.set_attribute("id", "ssr-portal-opt-dom")
  portal_root.as_node().append_child(portal_by_opt.as_node())

  let theme : @core.Context[String] = @core.create_context("base")
  let modal_msg = @delta.atom(rt, "open")
  let toast_count = @delta.atom(rt, 0)
  let modal_sheet = @core.StyleSheetEntry::new(
    "axs-modal", ".axs-modal{position:fixed}",
  )
  let main_sheet = @core.StyleSheetEntry::new(
    "axs-shell", ".axs-shell{margin:0}",
  )

  let build_view = fn() {
    theme.provide(
      "pro",
      @core.div()
      ..id("portal-shell")
      ..style_sheet(main_sheet)
      ..text("main-shell")
      ..child(
        @core.portal_to_id(
          "ssr-portal-by-id",
          @core.component(name="ModalComp", fn(ctx) {
            @core.div()
            ..id("modal-box")
            ..style_sheet(modal_sheet)
            ..attr("data-ctx", ctx.use_context(theme))
            ..rx_text(modal_msg)
            ..child_el(
              @core.button()
              ..id("modal-btn")
              ..on_click(fn(_e) { modal_msg.set("confirmed") })
              ..text("OK"),
            )
            .to_view()
          }),
        ),
      )
      ..child(
        @core.portal_to_selector(
          ".non-matching-selector",
          @core.div()
          ..id("toast-box")
          ..rx_text_int(toast_count)
          ..child_el(
            @core.button()
            ..id("toast-btn")
            ..on_click(fn(_e) { toast_count.set(toast_count.peek() + 1) })
            ..text("+1"),
          )
          .to_view(),
          portal_key="opt-toast",
        ),
      )
      .to_view(),
    )
  }

  let ssr_res = @ssr.render_to_string(rt, build_view()) catch {
    _ => abort("unexpected SsrError in portal test")
  }
  r.check_eq_int(
    "ssr->hydrate portals: 2 portal buckets exported",
    ssr_res.portals.length(),
    2,
  )
  r.check_eq_str(
    "ssr->hydrate portals: main styles isolated",
    ssr_res.styles,
    ".axs-shell{margin:0}",
  )
  let p1_payload = ssr_res.portals.get("ssr-portal-by-id").unwrap()
  let p2_payload = ssr_res.portals.get("opt-toast").unwrap()
  r.check_eq_str(
    "ssr->hydrate portals: modal portal styles isolated",
    p1_payload.styles,
    ".axs-modal{position:fixed}",
  )

  // Hydrate pre-filled main + both portal containers.
  app.set_inner_html(ssr_res.html)
  portal_by_id.set_inner_html(p1_payload.html)
  portal_by_opt.set_inner_html(p2_payload.html)

  let orig_shell = @dom.get_element_by_id("portal-shell").unwrap()
  let orig_modal = @dom.get_element_by_id("modal-box").unwrap()
  let orig_modal_btn = @dom.get_element_by_id("modal-btn").unwrap()
  let orig_modal_text = orig_modal.as_node().child_nodes()[1]
  let orig_toast = @dom.get_element_by_id("toast-box").unwrap()
  let orig_toast_btn = @dom.get_element_by_id("toast-btn").unwrap()

  let mismatches : Array[@hydration.HydrationMismatch] = []
  let portal_map : Map[String, @dom.DomElement] = Map([
    ("opt-toast", portal_by_opt),
  ])
  let root = @hydration.hydrate_root(
    rt,
    app,
    build_view(),
    options=@hydration.HydrateOptions::new(portals=portal_map, on_mismatch=fn(
      m,
    ) {
      mismatches.push(m)
    }),
  )

  r.check_eq_int(
    "ssr->hydrate portals: zero mismatches",
    mismatches.length(),
    0,
  )
  r.check(
    "ssr->hydrate portals: no residual facet:* comments in main or portals",
    !has_residual_facet_marker_comments(app.as_node()) &&
    !has_residual_facet_marker_comments(portal_by_id.as_node()) &&
    !has_residual_facet_marker_comments(portal_by_opt.as_node()),
  )
  r.check(
    "ssr->hydrate portals: main shell identity preserved",
    orig_shell.same_element(@dom.get_element_by_id("portal-shell").unwrap()),
  )
  r.check(
    "ssr->hydrate portals: getElementById portal element identity preserved",
    orig_modal.same_element(@dom.get_element_by_id("modal-box").unwrap()),
  )
  r.check(
    "ssr->hydrate portals: modal text identity preserved",
    orig_modal_text.same_node(orig_modal.as_node().first_child().unwrap()),
  )
  r.check(
    "ssr->hydrate portals: options.portals element identity preserved",
    orig_toast.same_element(@dom.get_element_by_id("toast-box").unwrap()),
  )
  r.check_eq_str(
    "ssr->hydrate portals: Context propagated into hydrated portal",
    match orig_modal.get_attribute("data-ctx") {
      Some(v) => v
      None => ""
    },
    "pro",
  )

  // Interact with both portals.
  orig_modal_btn.click()
  r.check_eq_str(
    "ssr->hydrate portals: modal click updated text in place",
    orig_modal_text.node_value(),
    "confirmed",
  )
  orig_toast_btn.click()
  r.check_eq_str(
    "ssr->hydrate portals: toast click updated int text",
    orig_toast.as_node().first_child().unwrap().node_value(),
    "1",
  )

  root.destroy()
  r.check_eq_int(
    "ssr->hydrate portals: main container cleared",
    app.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "ssr->hydrate portals: portal_by_id cleared on destroy",
    portal_by_id.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "ssr->hydrate portals: portal_by_opt cleared on destroy",
    portal_by_opt.as_node().child_count(),
    0,
  )
  modal_msg.dispose()
  toast_count.dispose()
  r.check_clean("ssr->hydrate portals: dual diagnostics strictly clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_ssr_hydrate_e2e_empty_sentinel_and_ssr_style_preservation(
  r : Runner,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  let empty_atom = @delta.atom(rt, "")
  let view = @core.div()
    ..id("sentinel-box")
    ..rx_text(empty_atom)
    ..child(@core.bool_text(false))
    .to_view()

  let ssr_res = @ssr.render_to_string(rt, view) catch {
    _ => abort("unexpected SsrError in sentinel test")
  }
  r.check_eq_str(
    "ssr->hydrate sentinel: SSR emits <!--facet:0--> sentinels",
    ssr_res.html,
    "<div id=\"sentinel-box\"><!--facet:0--><!--facet:0--></div><!--root-->",
  )

  // Prepend a <style data-facet-ssr> before the SSR HTML inside container (Q-03 contract).
  app.set_inner_html(
    "<style data-facet-ssr id=\"ssr-style-tag\">.x{color:red}</style>" +
    ssr_res.html,
  )
  let orig_style = @dom.get_element_by_id("ssr-style-tag").unwrap()
  let orig_box = @dom.get_element_by_id("sentinel-box").unwrap()

  let mismatches : Array[@hydration.HydrationMismatch] = []
  let root = @hydration.hydrate_root(
    rt,
    app,
    view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )

  r.check_eq_int(
    "ssr->hydrate sentinel: zero mismatches with <style data-facet-ssr>",
    mismatches.length(),
    0,
  )
  r.check(
    "ssr->hydrate sentinel: no residual <!--facet:0--> comments",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  r.check(
    "ssr->hydrate sentinel: <style data-facet-ssr> preserved with identity",
    orig_style.same_element(@dom.get_element_by_id("ssr-style-tag").unwrap()),
  )
  r.check(
    "ssr->hydrate sentinel: div#sentinel-box identity preserved",
    orig_box.same_element(@dom.get_element_by_id("sentinel-box").unwrap()),
  )

  // Updating previously-empty Atom updates the bound DomText live!
  empty_atom.set("hydrated-live")
  r.check_eq_str(
    "ssr->hydrate sentinel: empty atom became live DomText",
    orig_box.as_node().text_content(),
    "hydrated-live",
  )

  root.destroy()
  // <style data-facet-ssr> remains (unowned by root), while root DOM interval is removed.
  r.check(
    "ssr->hydrate sentinel: <style data-facet-ssr> untouched on destroy",
    @dom.get_element_by_id("ssr-style-tag") is Some(_),
  )
  r.check(
    "ssr->hydrate sentinel: app root removed on destroy",
    @dom.get_element_by_id("sentinel-box") is None,
  )
  empty_atom.dispose()
  r.check_clean("ssr->hydrate sentinel: dual diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_ssr_hydrate_e2e_basic_drift_local_self_heal(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // Server HTML has drifted text & drifted tag for first child, but matching second sibling!
  app.set_inner_html(
    "<div id=\"drift-parent\"><p>wrong-tag</p><span id=\"good-sib\"><!--facet:t-->ok<!--facet:/t--></span></div><!--root-->",
  )
  let orig_parent = @dom.get_element_by_id("drift-parent").unwrap()
  let orig_sib = @dom.get_element_by_id("good-sib").unwrap()
  let msg = @delta.atom(rt, "rebuilt")

  let mismatches : Array[@hydration.HydrationMismatch] = []
  let root = @hydration.hydrate_root(
    rt,
    app,
    @core.div()
    ..id("drift-parent")
    ..child_el(@core.strong()..id("fixed-first")..rx_text(msg))
    ..child_el(@core.span()..id("good-sib")..text("ok"))
    .to_view(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )

  r.check_eq_int(
    "ssr->hydrate drift smoke: 1 TagMismatch reported",
    mismatches.length(),
    1,
  )
  r.check(
    "ssr->hydrate drift smoke: kind is TagMismatch",
    mismatches[0].kind == @hydration.HydrationMismatchKind::TagMismatch,
  )
  r.check(
    "ssr->hydrate drift smoke: parent identity preserved",
    orig_parent.same_element(@dom.get_element_by_id("drift-parent").unwrap()),
  )
  r.check(
    "ssr->hydrate drift smoke: untouched sibling identity preserved",
    orig_sib.same_element(@dom.get_element_by_id("good-sib").unwrap()),
  )
  r.check_eq_str(
    "ssr->hydrate drift smoke: rebuilt subtree active",
    @dom.get_element_by_id("fixed-first").unwrap().as_node().text_content(),
    "rebuilt",
  )
  msg.set("rebuilt-2")
  r.check_eq_str(
    "ssr->hydrate drift smoke: rebuilt subtree reactive after heal",
    @dom.get_element_by_id("fixed-first").unwrap().as_node().text_content(),
    "rebuilt-2",
  )

  root.destroy()
  msg.dispose()
  r.check_clean("ssr->hydrate drift smoke: dual diagnostics clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_ssr_hydrate_e2e_root_variants_and_rx_style_sheet(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // 1. Root-level AtomText + update in place (identity preserved).
  let msg = @delta.atom(rt, "root-msg")
  let res1 = @ssr.render_to_string(rt, @core.atom_text(msg)) catch {
    _ => abort("unexpected SsrError in root AtomText test")
  }
  app.set_inner_html(res1.html)
  let orig_text = app.as_node().child_nodes()[1]
  let m1 : Array[@hydration.HydrationMismatch] = []
  let root1 = @hydration.hydrate_root(
    rt,
    app,
    @core.atom_text(msg),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m1.push(m) }),
  )
  r.check_eq_int("ssr->hydrate root AtomText: 0 mismatches", m1.length(), 0)
  r.check(
    "ssr->hydrate root AtomText: text identity preserved",
    orig_text.same_node(app.as_node().first_child().unwrap()),
  )
  msg.set("root-msg-2")
  r.check_eq_str(
    "ssr->hydrate root AtomText: live update",
    orig_text.node_value(),
    "root-msg-2",
  )
  root1.destroy()
  msg.dispose()
  r.check_clean("ssr->hydrate root AtomText: clean", rt)

  // 2. Root-level EmptyHost.
  let res2 = @ssr.render_to_string(rt, @core.empty()) catch {
    _ => abort("unexpected SsrError in root Empty test")
  }
  app.set_inner_html(res2.html)
  let orig_empty = app.as_node().first_child().unwrap()
  let m2 : Array[@hydration.HydrationMismatch] = []
  let root2 = @hydration.hydrate_root(
    rt,
    app,
    @core.empty(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m2.push(m) }),
  )
  r.check_eq_int("ssr->hydrate root Empty: 0 mismatches", m2.length(), 0)
  r.check(
    "ssr->hydrate root Empty: comment identity preserved",
    orig_empty.same_node(app.as_node().first_child().unwrap()),
  )
  root2.destroy()
  r.check_clean("ssr->hydrate root Empty: clean", rt)

  // 3. Root-level Portal + reactive StyleSheetBinding.
  let root_portal_el = @dom.create_html_element("div")
  root_portal_el.set_attribute("id", "root-portal-box")
  portal_root.as_node().append_child(root_portal_el.as_node())

  let s1 = @core.StyleSheetEntry::new("axs-v1", ".axs-v1{opacity:1}")
  let s2 = @core.StyleSheetEntry::new("axs-v2", ".axs-v2{opacity:0.5}")
  let active_sheet : @delta.Atom[@core.StyleSheetEntry?] = @delta.atom(
    rt,
    Some(s1),
  )
  let portal_view = @core.portal_to_id(
    "root-portal-box",
    @core.div()
    ..id("rp-inner")
    ..class("base")
    ..rx_style_sheet_atom(active_sheet)
    ..text("inside-root-portal")
    .to_view(),
  )
  let res3 = @ssr.render_to_string(rt, portal_view) catch {
    _ => abort("unexpected SsrError in root Portal test")
  }
  r.check_eq_str(
    "ssr->hydrate root Portal: main HTML is <!--empty--><!--root-->",
    res3.html,
    "<!--empty--><!--root-->",
  )
  app.set_inner_html(res3.html)
  root_portal_el.set_inner_html(
    res3.portals.get("root-portal-box").unwrap().html,
  )
  let orig_rp = @dom.get_element_by_id("rp-inner").unwrap()

  let m3 : Array[@hydration.HydrationMismatch] = []
  let root3 = @hydration.hydrate_root(
    rt,
    app,
    portal_view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m3.push(m) }),
  )
  r.check_eq_int("ssr->hydrate root Portal: 0 mismatches", m3.length(), 0)
  r.check(
    "ssr->hydrate root Portal: inner element identity preserved",
    orig_rp.same_element(@dom.get_element_by_id("rp-inner").unwrap()),
  )
  r.check_eq_str(
    "ssr->hydrate root Portal: initial rx_style_sheet class",
    orig_rp.get_class_name(),
    "base axs-v1",
  )
  active_sheet.set(Some(s2))
  r.check_eq_str(
    "ssr->hydrate root Portal: updated rx_style_sheet class",
    orig_rp.get_class_name(),
    "base axs-v2",
  )
  root3.destroy()
  active_sheet.dispose()
  r.check_eq_int(
    "ssr->hydrate root Portal: container cleared",
    app.as_node().child_count(),
    0,
  )
  r.check_eq_int(
    "ssr->hydrate root Portal: portal cleared",
    root_portal_el.as_node().child_count(),
    0,
  )
  r.check_clean("ssr->hydrate root Portal: clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn format_mismatches(ms : Array[@hydration.HydrationMismatch]) -> String {
  if ms.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  for i = 0; i < ms.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(" | ")
    }
    buf.write_string(ms[i].kind.name())
    buf.write_string("(exp=")
    buf.write_string(ms[i].expected)
    buf.write_string(",act=")
    buf.write_string(ms[i].actual)
    buf.write_char(')')
  }
  buf.to_string()
}

///|
fn test_def02_dangerously_set_inner_html_and_textarea_attr_value(
  r : Runner,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Static dangerouslySetInnerHTML: 0 mismatches, identity & innerHTML intact.
  let v1 = @core.div()
    ..id("d2-static-html")
    ..attr("dangerouslySetInnerHTML", "<b>bold</b><i>ital</i>")
    .to_view()
  let ssr1 = @ssr.render_to_string(rt, v1) catch {
    _ => abort("unexpected SsrError in DEF-02 static dangerouslySetInnerHTML")
  }
  app.set_inner_html(ssr1.html)
  let orig1 = @dom.get_element_by_id("d2-static-html").unwrap()
  let orig_b = orig1.as_node().first_child().unwrap()
  let m1 : Array[@hydration.HydrationMismatch] = []
  let root1 = @hydration.hydrate_root(
    rt,
    app,
    v1,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m1.push(m) }),
  )
  r.check_eq_str(
    "def02 static dangerouslySetInnerHTML: 0 mismatches",
    format_mismatches(m1),
    "",
  )
  r.check(
    "def02 static dangerouslySetInnerHTML: element identity preserved",
    orig1.same_element(@dom.get_element_by_id("d2-static-html").unwrap()),
  )
  r.check(
    "def02 static dangerouslySetInnerHTML: inner child identity preserved",
    match orig1.as_node().first_child() {
      Some(n) => orig_b.same_node(n)
      None => false
    },
  )
  r.check_eq_str(
    "def02 static dangerouslySetInnerHTML: innerHTML intact",
    orig1.inner_html(),
    "<b>bold</b><i>ital</i>",
  )
  root1.destroy()
  r.check_clean("def02 static dangerouslySetInnerHTML: clean", rt)

  // 2. Reactive dangerouslySetInnerHTML (Atom): 0 mismatches, intact, live update.
  let html_a = @delta.atom(rt, "<em>v1</em>")
  let v2 = @core.div()
    ..id("d2-rx-html")
    ..rx_attr("dangerouslySetInnerHTML", html_a)
    .to_view()
  let ssr2 = @ssr.render_to_string(rt, v2) catch {
    _ => abort("unexpected SsrError in DEF-02 rx dangerouslySetInnerHTML")
  }
  app.set_inner_html(ssr2.html)
  let orig2 = @dom.get_element_by_id("d2-rx-html").unwrap()
  let m2 : Array[@hydration.HydrationMismatch] = []
  let root2 = @hydration.hydrate_root(
    rt,
    app,
    v2,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m2.push(m) }),
  )
  r.check_eq_str(
    "def02 rx dangerouslySetInnerHTML: 0 mismatches",
    format_mismatches(m2),
    "",
  )
  r.check(
    "def02 rx dangerouslySetInnerHTML: element identity preserved",
    orig2.same_element(@dom.get_element_by_id("d2-rx-html").unwrap()),
  )
  r.check_eq_str(
    "def02 rx dangerouslySetInnerHTML: initial innerHTML intact",
    orig2.inner_html(),
    "<em>v1</em>",
  )
  html_a.set("<strong>v2</strong>")
  r.check_eq_str(
    "def02 rx dangerouslySetInnerHTML: live reactive update",
    orig2.inner_html(),
    "<strong>v2</strong>",
  )
  root2.destroy()
  html_a.dispose()
  r.check_clean("def02 rx dangerouslySetInnerHTML: clean", rt)

  // 3. Static textarea attr("value", ...) and reactive rx_attr("value", ...):
  // 0 mismatches, identity preserved, form value matches CSR.
  let v3 = @core.textarea()
    ..id("d2-ta-static")
    ..attr("value", "hello <world>")
    .to_view()
  let ssr3 = @ssr.render_to_string(rt, v3) catch {
    _ => abort("unexpected SsrError in DEF-02 textarea static attr(value)")
  }
  app.set_inner_html(ssr3.html)
  let orig3 = @dom.get_element_by_id("d2-ta-static").unwrap()
  let m3 : Array[@hydration.HydrationMismatch] = []
  let root3 = @hydration.hydrate_root(
    rt,
    app,
    v3,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m3.push(m) }),
  )
  r.check_eq_str(
    "def02 textarea attr(value): 0 mismatches",
    format_mismatches(m3),
    "",
  )
  r.check(
    "def02 textarea attr(value): element identity preserved",
    orig3.same_element(@dom.get_element_by_id("d2-ta-static").unwrap()),
  )
  r.check_eq_str(
    "def02 textarea attr(value): value matches CSR",
    orig3.get_input_value(),
    "hello <world>",
  )
  root3.destroy()
  r.check_clean("def02 textarea attr(value): clean", rt)

  let ta_val = @delta.atom(rt, "rx-init")
  let v4 = @core.textarea()..id("d2-ta-rx")..rx_attr("value", ta_val).to_view()
  let ssr4 = @ssr.render_to_string(rt, v4) catch {
    _ => abort("unexpected SsrError in DEF-02 textarea rx_attr(value)")
  }
  app.set_inner_html(ssr4.html)
  let orig4 = @dom.get_element_by_id("d2-ta-rx").unwrap()
  let m4 : Array[@hydration.HydrationMismatch] = []
  let root4 = @hydration.hydrate_root(
    rt,
    app,
    v4,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m4.push(m) }),
  )
  r.check_eq_str(
    "def02 textarea rx_attr(value): 0 mismatches",
    format_mismatches(m4),
    "",
  )
  r.check_eq_str(
    "def02 textarea rx_attr(value): initial value",
    orig4.get_input_value(),
    "rx-init",
  )
  ta_val.set("rx-next")
  r.check_eq_str(
    "def02 textarea rx_attr(value): reactive update",
    orig4.get_input_value(),
    "rx-next",
  )
  root4.destroy()
  ta_val.dispose()
  r.check_clean("def02 textarea rx_attr(value): clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn test_def03_style_overlay_canonical_keys_and_cross_binding_shadowing(
  r : Runner,
) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. attr("style", "background:blue") + style("color", "red"):
  // SSR preserves background:blue like CSR, Hydration reports 0 mismatches.
  let v_style = @core.div()
    ..id("d3-style-overlay")
    ..attr("style", "background:blue")
    ..style("color", "red")
    .to_view()
  let ssr_style = @ssr.render_to_string(rt, v_style) catch {
    _ => abort("unexpected SsrError in DEF-03 attr(style)+style()")
  }
  app.set_inner_html(ssr_style.html)
  let orig_style_el = @dom.get_element_by_id("d3-style-overlay").unwrap()
  r.check_eq_str(
    "def03 SSR preserves attr(style) background before hydrate",
    orig_style_el.get_style_property("background-color"),
    "blue",
  )
  r.check_eq_str(
    "def03 SSR applies style(color) before hydrate",
    orig_style_el.get_style_property("color"),
    "red",
  )
  let m_style : Array[@hydration.HydrationMismatch] = []
  let root_style = @hydration.hydrate_root(
    rt,
    app,
    v_style,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_style.push(m) }),
  )
  r.check_eq_str(
    "def03 attr(style)+style(): 0 mismatches",
    format_mismatches(m_style),
    "",
  )
  r.check(
    "def03 attr(style)+style(): element identity preserved",
    orig_style_el.same_element(
      @dom.get_element_by_id("d3-style-overlay").unwrap(),
    ),
  )
  r.check_eq_str(
    "def03 attr(style)+style(): hydrated background matches CSR",
    orig_style_el.get_style_property("background-color"),
    "blue",
  )
  r.check_eq_str(
    "def03 attr(style)+style(): hydrated color matches CSR",
    orig_style_el.get_style_property("color"),
    "red",
  )
  root_style.destroy()
  r.check_clean("def03 attr(style)+style(): clean", rt)

  // 2. attr("style", "background:blue") + style_text("padding:4px") resets baseline.
  let v_reset = @core.div()
    ..id("d3-style-reset")
    ..attr("style", "background:blue")
    ..style_text("padding:4px")
    .to_view()
  let ssr_reset = @ssr.render_to_string(rt, v_reset) catch {
    _ => abort("unexpected SsrError in DEF-03 attr(style)+style_text()")
  }
  app.set_inner_html(ssr_reset.html)
  let orig_reset_el = @dom.get_element_by_id("d3-style-reset").unwrap()
  let m_reset : Array[@hydration.HydrationMismatch] = []
  let root_reset = @hydration.hydrate_root(
    rt,
    app,
    v_reset,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_reset.push(m) }),
  )
  r.check_eq_str(
    "def03 attr(style)+style_text(): 0 mismatches",
    format_mismatches(m_reset),
    "",
  )
  r.check_eq_str(
    "def03 attr(style)+style_text(): background cleared like CSR",
    orig_reset_el.get_style_property("background-color"),
    "",
  )
  r.check_eq_str(
    "def03 attr(style)+style_text(): padding preserved",
    orig_reset_el.get_style_property("padding-top"),
    "4px",
  )
  root_reset.destroy()
  r.check_clean("def03 attr(style)+style_text(): clean", rt)

  // 3. htmlFor + for, xlinkHref + xlink:href, attr(value) + value(),
  //    bool_attr(checked) + checked(), bool_attr(selected) + selected() -> 0 mismatches!
  let v_shadow = @core.div()
    ..id("d3-shadow-wrap")
    ..child_el(
      @core.label()..id("d3-lbl")..attr("htmlFor", "a")..attr("for", "b"),
    )
    ..child_el(
      @core.svg()..child_el(
        @core.svg_el("use")
        ..id("d3-use")
        ..attr("xlinkHref", "#old")
        ..attr("xlink:href", "#new"),
      ),
    )
    ..child_el(
      @core.input()
      ..id("d3-in-val")
      ..input_type("text")
      ..attr("value", "init")
      ..value("override"),
    )
    ..child_el(
      @core.input()
      ..id("d3-in-chk")
      ..input_type("checkbox")
      ..bool_attr("checked", true)
      ..checked(false),
    )
    ..child_el(
      @core.select()
      ..id("d3-sel")
      ..child_el(
        @core.option()
        ..id("d3-opt-a")
        ..value("a")
        ..bool_attr("selected", true)
        ..selected(false)
        ..text("A"),
      )
      ..child_el(
        @core.option()..id("d3-opt-b")..value("b")..selected(true)..text("B"),
      ),
    )
    .to_view()
  let ssr_shadow = @ssr.render_to_string(rt, v_shadow) catch {
    _ => abort("unexpected SsrError in DEF-03 cross-binding shadow")
  }
  app.set_inner_html(ssr_shadow.html)
  let orig_lbl = @dom.get_element_by_id("d3-lbl").unwrap()
  let orig_use = @dom.get_element_by_id("d3-use").unwrap()
  let orig_in_val = @dom.get_element_by_id("d3-in-val").unwrap()
  let orig_in_chk = @dom.get_element_by_id("d3-in-chk").unwrap()
  let orig_opt_a = @dom.get_element_by_id("d3-opt-a").unwrap()

  let m_shadow : Array[@hydration.HydrationMismatch] = []
  let root_shadow = @hydration.hydrate_root(
    rt,
    app,
    v_shadow,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      m_shadow.push(m)
    }),
  )
  r.check_eq_str(
    "def03 canonical keys & form shadowing: 0 mismatches",
    format_mismatches(m_shadow),
    "",
  )
  r.check(
    "def03 label/use/input/option identities preserved",
    orig_lbl.same_element(@dom.get_element_by_id("d3-lbl").unwrap()) &&
    orig_use.same_element(@dom.get_element_by_id("d3-use").unwrap()) &&
    orig_in_val.same_element(@dom.get_element_by_id("d3-in-val").unwrap()) &&
    orig_in_chk.same_element(@dom.get_element_by_id("d3-in-chk").unwrap()) &&
    orig_opt_a.same_element(@dom.get_element_by_id("d3-opt-a").unwrap()),
  )
  r.check_eq_str(
    "def03 label for='b'",
    match orig_lbl.get_attribute("for") {
      Some(v) => v
      None => ""
    },
    "b",
  )
  r.check_eq_str(
    "def03 input value='override'",
    orig_in_val.get_input_value(),
    "override",
  )
  r.check("def03 checkbox checked=false", orig_in_chk.get_checked() == false)
  r.check("def03 option A selected=false", orig_opt_a.get_selected() == false)
  root_shadow.destroy()
  r.check_clean("def03 canonical keys & form shadowing: clean", rt)

  // 4. Positive AttrDrift control: genuine server-side drift on non-shadowed static
  //    htmlFor, xlinkHref, attr(style) (without bp.styles), and attr(value) (without form_bindings)
  //    MUST still trigger AttrDrift and self-heal!
  app.set_inner_html(
    "<div id=\"d3-drift\" style=\"background:green\"><label id=\"d3-drift-lbl\" for=\"stale\"></label><input id=\"d3-drift-in\" value=\"stale\"></div><!--root-->",
  )
  let orig_drift = @dom.get_element_by_id("d3-drift").unwrap()
  let orig_drift_lbl = @dom.get_element_by_id("d3-drift-lbl").unwrap()
  let orig_drift_in = @dom.get_element_by_id("d3-drift-in").unwrap()
  let m_drift : Array[@hydration.HydrationMismatch] = []
  let root_drift = @hydration.hydrate_root(
    rt,
    app,
    @core.div()
    ..id("d3-drift")
    ..attr("style", "background:blue")
    ..child_el(@core.label()..id("d3-drift-lbl")..attr("htmlFor", "fresh"))
    ..child_el(@core.input()..id("d3-drift-in")..attr("value", "fresh"))
    .to_view(),
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_drift.push(m) }),
  )
  r.check_eq_int(
    "def03 positive AttrDrift control: 3 AttrDrifts detected",
    m_drift.length(),
    3,
  )
  r.check(
    "def03 positive AttrDrift control: all 3 are AttrDrift",
    m_drift.length() == 3 &&
    m_drift[0].kind == @hydration.HydrationMismatchKind::AttrDrift &&
    m_drift[1].kind == @hydration.HydrationMismatchKind::AttrDrift &&
    m_drift[2].kind == @hydration.HydrationMismatchKind::AttrDrift,
  )
  r.check(
    "def03 positive AttrDrift control: element identities preserved on AttrDrift",
    orig_drift.same_element(@dom.get_element_by_id("d3-drift").unwrap()) &&
    orig_drift_lbl.same_element(@dom.get_element_by_id("d3-drift-lbl").unwrap()) &&
    orig_drift_in.same_element(@dom.get_element_by_id("d3-drift-in").unwrap()),
  )
  r.check_eq_str(
    "def03 positive AttrDrift control: style healed to blue",
    orig_drift.get_style_property("background-color"),
    "blue",
  )
  r.check_eq_str(
    "def03 positive AttrDrift control: label for healed to fresh",
    match orig_drift_lbl.get_attribute("for") {
      Some(v) => v
      None => ""
    },
    "fresh",
  )
  r.check_eq_str(
    "def03 positive AttrDrift control: input value healed to fresh",
    orig_drift_in.get_input_value(),
    "fresh",
  )
  root_drift.destroy()
  r.check_clean("def03 positive AttrDrift control: clean", rt)
  @core.disable_retained_diagnostics()
}

///|
fn main {
  let r = Runner::new()
  test_portal_element_id_and_selector_targets(r)
  test_portal_resolve_export_key_on_real_dom(r)
  test_portal_cross_document_iframe_element(r)
  test_portal_invalid_targets_and_error_forwarding(r)
  test_portal_context_inheritance_and_nesting(r)
  test_portal_destroy_on_unmount_and_rx_list_cleanup(r)
  test_portal_offline_container_attach_forwarding(r)
  test_portal_reentrant_self_destroy(r)
  test_style_sheet_slot_class_composition(r)
  test_hydrate_with_adapter_contract_smoke(r)
  test_hydrate_def01_function_host_reentrant_updates(r)
  test_hydrate_def01_atom_host_reentrant_updates(r)
  test_ssr_hydrate_e2e_identity_and_events(r)
  test_ssr_hydrate_e2e_portals_and_options_priority(r)
  test_ssr_hydrate_e2e_empty_sentinel_and_ssr_style_preservation(r)
  test_ssr_hydrate_e2e_basic_drift_local_self_heal(r)
  test_ssr_hydrate_e2e_root_variants_and_rx_style_sheet(r)
  test_def02_dangerously_set_inner_html_and_textarea_attr_value(r)
  test_def03_style_overlay_canonical_keys_and_cross_binding_shadowing(r)
  test_m02_controlled_forms_and_rcdata_rawtext(r)
  test_m02_fragment_static_array_and_function_host(r)
  test_m02_rx_list_compact_non_element_nested_and_table(r)
  test_m02_reusable_cross_parent_and_lazy_async(r)
  test_m02_reentrant_self_destroy_all_hosts(r)
  test_m02_adversarial_edge_cases(r)
  test_m02_def04_def05_def06_regressions(r)
  run_m03_tests(r)
  r.report("ssr_hydration_browser_test")
}
