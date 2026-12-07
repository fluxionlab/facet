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
  #|    return String(e && e.stack ? e.stack : (e && e.message ? e.message : e));
  #|  }
  #|}

///|
extern "js" fn js_set_timeout(ms : Int32, f : () -> Unit) -> Unit =
  #|(ms, f) => { window.setTimeout(f, ms); }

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
extern "js" fn js_queue_microtask(f : () -> Unit) -> Unit =
  #|(f) => { queueMicrotask(f); }

///|
extern "js" fn js_reset_app_container() -> Unit =
  #|() => {
  #|  document.documentElement.style.margin = '0';
  #|  document.documentElement.style.padding = '0';
  #|  document.body.style.margin = '0';
  #|  document.body.style.padding = '0';
  #|  const app = document.getElementById('app');
  #|  if (app) {
  #|    app.innerHTML = '';
  #|    app.removeAttribute('style');
  #|  }
  #|}

///|
extern "js" fn js_set_scroll_top(el : @dom.DomElement, top : Double) -> Unit =
  #|(el, top) => {
  #|  const raw = el && el.raw ? el.raw : el;
  #|  raw.scrollTop = top;
  #|}

///|
extern "js" fn js_set_scroll_left(el : @dom.DomElement, left : Double) -> Unit =
  #|(el, left) => {
  #|  const raw = el && el.raw ? el.raw : el;
  #|  raw.scrollLeft = left;
  #|}

///|
extern "js" fn js_dispatch_mouse_event(
  el : @dom.DomElement,
  event_type : String,
) -> Unit =
  #|(el, eventType) => {
  #|  const raw = el && el.raw ? el.raw : el;
  #|  raw.dispatchEvent(new MouseEvent(eventType, { bubbles: false }));
  #|}

///|
extern "js" fn js_dispatch_window_resize() -> Unit =
  #|() => {
  #|  window.dispatchEvent(new Event('resize'));
  #|}

///|
extern "js" fn js_window_inner_width() -> Double =
  #|() => window.innerWidth

///|
extern "js" fn js_window_inner_height() -> Double =
  #|() => window.innerHeight

///|
priv struct Runner {
  mut passed : Int32
  mut failed : Int32
  failures : Array[String]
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
fn Runner::check(self : Runner, name : String, cond : Bool) -> Unit {
  if cond {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(self.current_name + " :: " + name)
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
fn Runner::check_double_clean(
  self : Runner,
  label : String,
  rt : @delta.Runtime,
) -> Unit {
  let ds = @dom_state.get_dom_state_diagnostics()
  let core_diag = @core.get_retained_diagnostics(rt)
  if ds.is_clean() {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      self.current_name +
      " :: " +
      label +
      " dom_state not clean: inst=" +
      ds.active_instances.to_string() +
      ", listeners=" +
      ds.active_listeners.to_string() +
      ", resize_targets=" +
      ds.active_resize_targets.to_string() +
      ", resize_obs=" +
      ds.active_resize_observers.to_string() +
      ", inter_obs=" +
      ds.active_intersection_observers.to_string() +
      ", raf=" +
      ds.active_raf_loops.to_string() +
      ", interval=" +
      ds.active_intervals.to_string() +
      ", mt=" +
      ds.active_pending_microtasks.to_string() +
      ", sig=" +
      ds.active_signal_effects.to_string(),
    )
  }
  if core_diag.is_clean() {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      self.current_name +
      " :: " +
      label +
      " core/delta not clean: hosts=" +
      core_diag.total_active_hosts.to_string() +
      ", lb=" +
      core_diag.total_active_light_bindings.to_string() +
      ", dom_l=" +
      core_diag.dom_listeners_active.to_string() +
      ", delta_scopes=" +
      core_diag.delta.active_scopes.to_string() +
      ", delta_atoms=" +
      core_diag.delta.active_atoms.to_string() +
      ", delta_effects=" +
      core_diag.delta.active_effects.to_string(),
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
fn Runner::after_ms(self : Runner, ms : Int32, body : () -> Unit) -> Unit {
  js_set_timeout(ms, fn() { self.guard_step(body) })
}

///|
fn Runner::after_raf(self : Runner, frames : Int32, body : () -> Unit) -> Unit {
  js_after_raf(frames, fn() { self.guard_step(body) })
}

///|
fn Runner::after_microtask(self : Runner, body : () -> Unit) -> Unit {
  js_queue_microtask(fn() { self.guard_step(body) })
}

///|
fn Runner::encode_failures_json(self : Runner) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < self.failures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(js_encode_json_string(self.failures[i]))
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn Runner::run_from(self : Runner, index : Int32) -> Unit {
  if index >= self.tests.length() {
    js_reset_app_container()
    js_report_summary(
      "dom_state_browser_test",
      self.passed,
      self.failed,
      self.encode_failures_json(),
    )
    return
  }
  let (name, test_fn) = self.tests[index]
  self.current_name = name
  js_reset_app_container()
  @core.enable_retained_diagnostics(reset=true)
  @dom_state.reset_dom_state_diagnostics()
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
fn app_container() -> @dom.DomElement {
  @dom.get_element_by_id("app").unwrap()
}
