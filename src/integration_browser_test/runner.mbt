///|
extern "js" fn js_report_summary(
  suite : String,
  passed : Int32,
  failed : Int32,
  failures_json : String,
  metrics_json : String,
) -> Unit =
  #|(suite, passed, failed, failuresJson, metricsJson) => {
  #|  const metrics = JSON.parse(metricsJson);
  #|  const summary = {
  #|    suite,
  #|    passed,
  #|    failed,
  #|    failures: JSON.parse(failuresJson),
  #|  };
  #|  if (Array.isArray(metrics) && metrics.length > 0) {
  #|    summary.metrics = metrics;
  #|  }
  #|  window.__FACET_BROWSER_SUMMARY__ = summary;
  #|}

///|
extern "js" fn js_perf_now() -> Double =
  #|() => performance.now()

///|
extern "js" fn js_format_ms(ms : Double) -> String =
  #|(ms) => ms.toFixed(2) + 'ms'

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
  #|    return String(e && e.stack ? e.stack : (e && e.message ? e.message : e));
  #|  }
  #|}

///|
extern "js" fn js_after_raf(frames : Int32, f : () -> Unit) -> Unit =
  #|(frames, f) => {
  #|  let remaining = frames > 0 ? frames : 1;
  #|  const step = () => {
  #|    remaining -= 1;
  #|    if (remaining <= 0) {
  #|      f();
  #|    } else {
  #|      window.requestAnimationFrame(step);
  #|    }
  #|  };
  #|  window.requestAnimationFrame(step);
  #|}

///|
extern "js" fn js_reset_containers() -> Unit =
  #|() => {
  #|  for (const el of Array.from(document.querySelectorAll('style[data-facet-style], style[data-facet-ssr]'))) {
  #|    if (el.parentNode) el.parentNode.removeChild(el);
  #|  }
  #|  const app = document.getElementById('app');
  #|  if (app) {
  #|    app.innerHTML = '';
  #|    app.removeAttribute('style');
  #|  }
  #|  const portal = document.getElementById('portal-root');
  #|  if (portal) {
  #|    portal.innerHTML = '';
  #|    portal.removeAttribute('style');
  #|  }
  #|}

///|
extern "js" fn js_inject_ssr_style_in_head(css_text : String) -> Unit =
  #|(cssText) => {
  #|  const style = document.createElement('style');
  #|  style.setAttribute('data-facet-ssr', '');
  #|  style.textContent = cssText;
  #|  document.head.appendChild(style);
  #|}

///|
extern "js" fn js_prepend_ssr_style_in_id(
  container_id : String,
  css_text : String,
) -> Unit =
  #|(containerId, cssText) => {
  #|  const container = document.getElementById(containerId);
  #|  if (!container) return;
  #|  const style = document.createElement('style');
  #|  style.setAttribute('data-facet-ssr', '');
  #|  style.textContent = cssText;
  #|  container.insertBefore(style, container.firstChild);
  #|}

///|
extern "js" fn js_computed_style_on_probe(prop : String) -> String =
  #|(prop) => {
  #|  const el = document.querySelector('[data-facet-int-probe="1"]');
  #|  if (!el) return '';
  #|  return window.getComputedStyle(el).getPropertyValue(prop).trim();
  #|}

///|
extern "js" fn js_count_dynamic_styles() -> Int32 =
  #|() => document.querySelectorAll('style[data-facet-style]').length

///|
extern "js" fn js_count_ssr_styles() -> Int32 =
  #|() => document.querySelectorAll('style[data-facet-ssr]').length

///|
extern "js" fn js_has_claimed_cssom_rule(
  class_name : String,
  selector_substr : String,
  prop : String,
  expected_val : String,
) -> Bool =
  #|(className, selectorSubstr, prop, expectedVal) => {
  #|  const visit = (rules) => {
  #|    for (const r of rules) {
  #|      if (r.type === CSSRule.STYLE_RULE) {
  #|        if (
  #|          r.selectorText &&
  #|          r.selectorText.includes('.' + className) &&
  #|          r.selectorText.includes(selectorSubstr)
  #|        ) {
  #|          const actual = r.style.getPropertyValue(prop).trim();
  #|          if (actual === expectedVal) return true;
  #|        }
  #|      } else if (r.cssRules) {
  #|        if (visit(r.cssRules)) return true;
  #|      }
  #|    }
  #|    return false;
  #|  };
  #|  for (const sheet of Array.from(document.styleSheets)) {
  #|    const owner = sheet.ownerNode;
  #|    if (!owner) continue;
  #|    const isFacetStyle =
  #|      owner.hasAttribute('data-facet-ssr') ||
  #|      owner.getAttribute('data-facet-style') === className;
  #|    if (!isFacetStyle) continue;
  #|    if (sheet.cssRules && visit(sheet.cssRules)) return true;
  #|  }
  #|  return false;
  #|}

///|
fn js_computed_style(el : @facet.DomElement, prop : String) -> String {
  el.set_attribute("data-facet-int-probe", "1")
  let val = js_computed_style_on_probe(prop)
  el.remove_attribute("data-facet-int-probe")
  val
}

///|
priv struct Runner {
  mut passed : Int32
  mut failed : Int32
  failures : Array[String]
  metrics : Array[String]
  tests : Array[(String, (Runner, () -> Unit) -> Unit)]
  mut current_name : String
  mut current_abort : (() -> Unit)?
}

///|
fn Runner::new() -> Runner {
  {
    passed: 0,
    failed: 0,
    failures: [],
    metrics: [],
    tests: [],
    current_name: "",
    current_abort: None,
  }
}

///|
fn Runner::add(
  self : Runner,
  name : String,
  f : (Runner, () -> Unit) -> Unit,
) -> Unit {
  self.tests.push((name, f))
}

///|
fn Runner::add_metric(self : Runner, entry : String) -> Unit {
  self.metrics.push(entry)
}

///|
fn Runner::check(self : Runner, name : String, cond : Bool) -> Unit {
  if cond {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(self.current_name + " :: " + name)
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
      self.current_name +
      " :: " +
      name +
      " (actual=" +
      actual +
      ", expected=" +
      expected +
      ")",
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
      self.current_name +
      " :: " +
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
fn Runner::check_near(
  self : Runner,
  name : String,
  actual : Double,
  expected : Double,
  eps : Double,
) -> Unit {
  let diff = if actual >= expected {
    actual - expected
  } else {
    expected - actual
  }
  if diff <= eps {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      self.current_name +
      " :: " +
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
fn Runner::check_four_layers_clean(
  self : Runner,
  label : String,
  rt : @delta.Runtime,
) -> Unit {
  let facet_diag = @facet.get_retained_diagnostics(rt)
  let style_diag = @facet.get_style_diagnostics()
  let dom_state_diag = @facet.get_dom_state_diagnostics()
  let delta_diag = rt.diagnostics()
  let dyn_styles = js_count_dynamic_styles()
  let ssr_styles = js_count_ssr_styles()
  if facet_diag.is_clean() &&
    style_diag.is_clean() &&
    dom_state_diag.is_clean() &&
    delta_diag.is_clean() &&
    dyn_styles == 0 &&
    ssr_styles == 0 {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      self.current_name +
      " :: " +
      label +
      " not clean (" +
      "facet_hosts=" +
      facet_diag.total_active_hosts.to_string() +
      ", facet_lb=" +
      facet_diag.total_active_light_bindings.to_string() +
      ", facet_listeners=" +
      facet_diag.dom_listeners_active.to_string() +
      ", style_entries=" +
      style_diag.active_entries.to_string() +
      ", style_refs=" +
      style_diag.total_refs.to_string() +
      ", style_dyn=" +
      style_diag.active_dynamic_style_nodes.to_string() +
      ", style_ssr=" +
      style_diag.active_ssr_style_nodes.to_string() +
      ", style_claimed=" +
      style_diag.claimed_ssr_classes.to_string() +
      ", dom_state_inst=" +
      dom_state_diag.active_instances.to_string() +
      ", dom_state_resize_t=" +
      dom_state_diag.active_resize_targets.to_string() +
      ", dom_state_resize_o=" +
      dom_state_diag.active_resize_observers.to_string() +
      ", delta_atoms=" +
      delta_diag.active_atoms.to_string() +
      ", delta_effects=" +
      delta_diag.active_effects.to_string() +
      ", delta_scopes=" +
      delta_diag.active_scopes.to_string() +
      ", dom_dyn_styles=" +
      dyn_styles.to_string() +
      ", dom_ssr_styles=" +
      ssr_styles.to_string() +
      ")",
    )
  }
}

///|
fn Runner::guard_step(self : Runner, body : () -> Unit) -> Unit {
  let err = js_run_catching(body)
  if err != "" {
    self.failed = self.failed + 1
    self.failures.push(self.current_name + " :: uncaught: " + err)
    match self.current_abort {
      Some(abort_fn) => abort_fn()
      None => ()
    }
  }
}

///|
fn Runner::after_raf(self : Runner, frames : Int32, body : () -> Unit) -> Unit {
  js_after_raf(frames, fn() { self.guard_step(body) })
}

///|
fn encode_string_array_json(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(js_encode_json_string(items[i]))
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn Runner::run_from(self : Runner, index : Int32) -> Unit {
  if index >= self.tests.length() {
    js_reset_containers()
    js_report_summary(
      "integration_browser_test",
      self.passed,
      self.failed,
      encode_string_array_json(self.failures),
      encode_string_array_json(self.metrics),
    )
    return
  }
  let (name, test_fn) = self.tests[index]
  self.current_name = name
  js_reset_containers()
  @facet.default_style_manager().clear()
  @facet.enable_retained_diagnostics(reset=true)
  @facet.reset_dom_state_diagnostics()
  let mut finished = false
  let done = fn() {
    if finished {
      return
    }
    finished = true
    self.current_abort = None
    self.run_from(index + 1)
  }
  self.current_abort = Some(done)
  self.guard_step(fn() { test_fn(self, done) })
}

///|
fn Runner::run_all(self : Runner) -> Unit {
  self.run_from(0)
}

///|
fn fresh_app_and_portal() -> (@facet.DomElement, @facet.DomElement) {
  let app = @facet.get_element_by_id("app").unwrap()
  let portal = @facet.get_element_by_id("portal-root").unwrap()
  app.as_node().clear_children()
  portal.as_node().clear_children()
  (app, portal)
}
