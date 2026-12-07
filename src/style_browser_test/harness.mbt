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
extern "js" fn js_computed_style_on_probe(prop : String) -> String =
  #|(prop) => {
  #|  const el = document.querySelector('[data-facet-style-probe="1"]');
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
extern "js" fn js_head_dynamic_style_classes() -> String =
  #|() => Array.from(document.head.querySelectorAll('style[data-facet-style]'))
  #|  .map((el) => el.getAttribute('data-facet-style') || '')
  #|  .join(',')

///|
extern "js" fn js_has_cssom_style_rule(
  class_name : String,
  selector_substr : String,
  prop : String,
  expected_val : String,
) -> Bool =
  #|(className, selectorSubstr, prop, expectedVal) => {
  #|  const visit = (rules) => {
  #|    for (const r of rules) {
  #|      if (r.type === CSSRule.STYLE_RULE) {
  #|        if (r.selectorText && r.selectorText.includes(selectorSubstr)) {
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
  #|    if (!owner || owner.getAttribute('data-facet-style') !== className) continue;
  #|    if (sheet.cssRules && visit(sheet.cssRules)) return true;
  #|  }
  #|  return false;
  #|}

///|
extern "js" fn js_has_cssom_keyframes_rule(
  class_name : String,
  anim_name : String,
  expected_stop_count : Int32,
) -> Bool =
  #|(className, animName, expectedStopCount) => {
  #|  for (const sheet of Array.from(document.styleSheets)) {
  #|    const owner = sheet.ownerNode;
  #|    if (!owner || owner.getAttribute('data-facet-style') !== className) continue;
  #|    for (const r of Array.from(sheet.cssRules || [])) {
  #|      if (r.type === CSSRule.KEYFRAMES_RULE && r.name === animName) {
  #|        return r.cssRules.length === expectedStopCount;
  #|      }
  #|    }
  #|  }
  #|  return false;
  #|}

///|
extern "js" fn js_cleanup_stray_styles() -> Unit =
  #|() => {
  #|  for (const el of Array.from(document.querySelectorAll('style[data-facet-style], style[data-facet-ssr]'))) {
  #|    if (el.parentNode) el.parentNode.removeChild(el);
  #|  }
  #|}

///|
fn js_computed_style(el : @dom.DomElement, prop : String) -> String {
  el.set_attribute("data-facet-style-probe", "1")
  let val = js_computed_style_on_probe(prop)
  el.remove_attribute("data-facet-style-probe")
  val
}

///|
fn js_count_dynamic_styles_in(container : @dom.DomElement) -> Int32 {
  container.query_selector_all("style[data-facet-style]").length()
}

///|
fn js_count_ssr_styles_in(container : @dom.DomElement) -> Int32 {
  container.query_selector_all("style[data-facet-ssr]").length()
}

///|
fn js_inject_ssr_style_in_head(css_text : String) -> @dom.DomElement {
  let head = @dom.document_body()
    .unwrap()
    .as_node()
    .parent_element()
    .unwrap()
    .query_selector("head")
    .unwrap()
  let el = @dom.create_html_element("style")
  el.set_attribute("data-facet-ssr", "")
  el.as_node().set_text_content(css_text)
  head.as_node().append_child(el.as_node())
  el
}

///|
fn js_prepend_ssr_style_in(
  container : @dom.DomElement,
  css_text : String,
) -> @dom.DomElement {
  let el = @dom.create_html_element("style")
  el.set_attribute("data-facet-ssr", "")
  el.as_node().set_text_content(css_text)
  container
  .as_node()
  .insert_before(el.as_node(), container.as_node().first_child())
  el
}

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
/// Verifies all 5 strict zero-residual layers:
/// 1. Dynamic `<style data-facet-style>` DOM node count == 0
/// 2. SSR `<style data-facet-ssr>` DOM node count == 0
/// 3. `StyleRetainedDiagnostics::is_clean()`
/// 4. `@core.get_retained_diagnostics(rt).is_clean()`
/// 5. `rt.diagnostics().is_clean()`
fn Runner::check_all_clean(
  self : Runner,
  name : String,
  rt : @delta.Runtime,
  mgr : @style_dom.StyleManager,
) -> Unit {
  let dyn_nodes = js_count_dynamic_styles()
  let ssr_nodes = js_count_ssr_styles()
  let style_diag = mgr.diagnostics()
  let facet_diag = @core.get_retained_diagnostics(rt)
  let delta_diag = rt.diagnostics()
  if dyn_nodes == 0 &&
    ssr_nodes == 0 &&
    style_diag.is_clean() &&
    facet_diag.is_clean() &&
    delta_diag.is_clean() {
    self.passed = self.passed + 1
  } else {
    self.failed = self.failed + 1
    self.failures.push(
      name +
      " (dyn_dom=" +
      dyn_nodes.to_string() +
      ", ssr_dom=" +
      ssr_nodes.to_string() +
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
      ", style_unscoped=" +
      style_diag.unscoped_mount_rejections.to_string() +
      ", facet_hosts=" +
      facet_diag.total_active_hosts.to_string() +
      ", facet_bindings=" +
      facet_diag.total_active_light_bindings.to_string() +
      ", facet_listeners=" +
      facet_diag.dom_listeners_active.to_string() +
      ", delta_atoms=" +
      delta_diag.active_atoms.to_string() +
      ", delta_effects=" +
      delta_diag.active_effects.to_string() +
      ", delta_scopes=" +
      delta_diag.active_scopes.to_string() +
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
fn extract_keyframes_name(css_text : String) -> String {
  let prefix = "@keyframes "
  match css_text.find(prefix) {
    Some(start) => {
      let from = start + prefix.length()
      let buf = StringBuilder()
      let len = css_text.length()
      for i = from; i < len; i = i + 1 {
        let ch = css_text.code_unit_at(i).to_int()
        if ch == '{'.to_int() || ch == ' '.to_int() {
          break
        }
        buf.write_char(Int32::unsafe_to_char(ch))
      }
      buf.to_string()
    }
    None => ""
  }
}
