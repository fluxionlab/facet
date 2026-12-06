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
}

///|
fn SmokeHydrateAdapter::new(container : @dom.DomElement) -> SmokeHydrateAdapter {
  {
    frames: [(container.as_node().child_nodes(), 0)],
    finished: false,
    static_attr_checks: 0,
    static_class_checks: 0,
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
  _expected,
) {
  let node = self.next_node()
  node.as_text().unwrap()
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
  _self,
  _expected,
) {
  false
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
  r.report("ssr_hydration_browser_test")
}
