///|
/// Checked error type raised by DOM-free isomorphic SSR (`render_to_string`).
/// Using checked errors (rather than `abort`) guarantees all `defer` cleanup
/// blocks run deterministically so `@delta` scopes, `Context[T]` stacks,
/// `is_ssr_mode()`, and active style sinks are strictly clean after errors.
#derive(Eq, Debug)
pub suberror SsrError {
  InvalidPortalKey(String)
  DuplicatePortalKey(String)
  RawTextTerminator(tag~ : String, payload_preview~ : String)
  UnsupportedRawTextChild(tag~ : String)
}

///|
/// Serialized SSR output bucket for a single `Portal` target key.
#derive(Eq, Debug)
pub(all) struct PortalSsrPayload {
  html : String
  styles : String
}

///|
/// Full output of `render_to_string`: main tree HTML, deduplicated and
/// deterministically ordered CSS stylesheet payload, and per-key `Portal` buckets.
#derive(Eq, Debug)
pub(all) struct SsrResult {
  html : String
  styles : String
  portals : Map[String, PortalSsrPayload]
}

///|
fn is_ascii_whitespace_or_tag_end(cu : UInt16) -> Bool {
  cu == 32 || // ' '
  cu == 9 || // '\t'
  cu == 10 || // '\n'
  cu == 13 || // '\r'
  cu == 12 || // '\f'
  cu == 47 || // '/'
  cu == 62 // '>'
}

///|
fn ascii_lower_cu(cu : UInt16) -> UInt16 {
  if cu >= 65 && cu <= 90 {
    cu + 32
  } else {
    cu
  }
}

///|
/// Guards HTML RAWTEXT payloads (such as `<style>` and `<script>` content, and
/// serialized SSR `styles` buckets) against premature tag termination sequences
/// (`</<tag>` followed by whitespace, `/`, `>`, or end-of-string, case-insensitive).
pub fn assert_no_raw_text_terminator(
  payload : String,
  tag : String,
) -> Unit raise SsrError {
  let lower = @core.ascii_lower_tag(tag)
  let tlen = lower.length()
  let plen = payload.length()
  if tlen == 0 || plen < tlen + 2 {
    return
  }
  let limit = plen - (tlen + 2)
  for i = 0; i <= limit; i = i + 1 {
    if payload.code_unit_at(i) == 60 && payload.code_unit_at(i + 1) == 47 {
      // "</"
      let mut matched = true
      for j = 0; j < tlen; j = j + 1 {
        if ascii_lower_cu(payload.code_unit_at(i + 2 + j)) !=
          lower.code_unit_at(j) {
          matched = false
          break
        }
      }
      if matched {
        let after = i + 2 + tlen
        if after == plen ||
          is_ascii_whitespace_or_tag_end(payload.code_unit_at(after)) {
          let mut preview_end = if i + 40 < plen { i + 40 } else { plen }
          if preview_end > i && preview_end < plen {
            let last_cu = payload.code_unit_at(preview_end - 1)
            if last_cu >= 0xD800 && last_cu <= 0xDBFF {
              preview_end = preview_end + 1
            }
          }
          let preview = payload[i:preview_end].to_owned()
          raise SsrError::RawTextTerminator(tag=lower, payload_preview=preview)
        }
      }
    }
  }
}

///|
fn escape_html_text(s : String) -> String {
  let len = s.length()
  let mut needs_escape = false
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i)
    if cu == 38 || cu == 60 || cu == 62 {
      // '&', '<', '>'
      needs_escape = true
      break
    }
  }
  if !needs_escape {
    return s
  }
  let buf = StringBuilder(capacity=len + 16)
  let mut seg_start = 0
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i)
    if cu == 38 || cu == 60 || cu == 62 {
      if i > seg_start {
        buf.write_stringview(s[seg_start:i])
      }
      if cu == 38 {
        buf.write_string("&amp;")
      } else if cu == 60 {
        buf.write_string("&lt;")
      } else {
        buf.write_string("&gt;")
      }
      seg_start = i + 1
    }
  }
  if seg_start < len {
    buf.write_stringview(s[seg_start:len])
  }
  buf.to_string()
}

///|
fn escape_html_attr(s : String) -> String {
  let len = s.length()
  let mut needs_escape = false
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i)
    if cu == 38 || cu == 60 || cu == 62 || cu == 34 {
      // '&', '<', '>', '"'
      needs_escape = true
      break
    }
  }
  if !needs_escape {
    return s
  }
  let buf = StringBuilder(capacity=len + 16)
  let mut seg_start = 0
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i)
    if cu == 38 || cu == 60 || cu == 62 || cu == 34 {
      if i > seg_start {
        buf.write_stringview(s[seg_start:i])
      }
      if cu == 38 {
        buf.write_string("&amp;")
      } else if cu == 60 {
        buf.write_string("&lt;")
      } else if cu == 62 {
        buf.write_string("&gt;")
      } else {
        buf.write_string("&quot;")
      }
      seg_start = i + 1
    }
  }
  if seg_start < len {
    buf.write_stringview(s[seg_start:len])
  }
  buf.to_string()
}

///|
priv struct StyleBucket {
  entries : Map[String, @core.StyleSheetEntry]
  mut anon_seq : Int32
}

///|
fn StyleBucket::new() -> StyleBucket {
  { entries: Map([]), anon_seq: 0, }
}

///|
fn StyleBucket::add(self : StyleBucket, entry : @core.StyleSheetEntry) -> Unit {
  if entry.css_text == "" {
    return
  }
  let key = if entry.class_name != "" {
    entry.class_name
  } else {
    let id = self.anon_seq
    self.anon_seq = id + 1
    "__anon_" + id.to_string()
  }
  if !self.entries.contains(key) {
    self.entries[key] = entry
  }
}

///|
fn compare_style_entries(
  a : @core.StyleSheetEntry,
  b : @core.StyleSheetEntry,
) -> Int32 {
  if a.order_tier != b.order_tier {
    return if a.order_tier < b.order_tier { -1 } else { 1 }
  }
  if a.order_sub != b.order_sub {
    return if a.order_sub < b.order_sub { -1 } else { 1 }
  }
  let key_cmp = a.order_key.compare(b.order_key)
  if key_cmp != 0 {
    return key_cmp
  }
  a.class_name.compare(b.class_name)
}

///|
fn StyleBucket::finalize(self : StyleBucket) -> String raise SsrError {
  if self.entries.is_empty() {
    return ""
  }
  let list : Array[@core.StyleSheetEntry] = []
  self.entries.each(fn(_k, v) { list.push(v) })
  list.sort_by(compare_style_entries)
  let buf = StringBuilder()
  let len = list.length()
  for i = 0; i < len; i = i + 1 {
    if i > 0 {
      buf.write_char('\n')
    }
    buf.write_string(list[i].css_text)
  }
  let css = buf.to_string()
  assert_no_raw_text_terminator(css, "style")
  css
}

///|
fn emit_normal_text_unit(
  ctx : SsrCtx,
  out : StringBuilder,
  text : String,
) -> Unit {
  match ctx.option_text_capture {
    Some(cap) => cap.write_string(text)
    None => ()
  }
  if text == "" {
    out.write_string("<!--facet:0-->")
  } else {
    out.write_string("<!--facet:t-->")
    out.write_string(escape_html_text(text))
    out.write_string("<!--facet:/t-->")
  }
}

///|
fn write_textarea_body_ssr(out : StringBuilder, body : String) -> Unit {
  // HTML5 §13.3: HTML parser strips a single leading U+000A (LF) inside
  // <textarea>, so emit an extra '\n' whenever the serialized body begins with '\n'.
  if body.length() > 0 && body.code_unit_at(0) == 10 {
    out.write_char('\n')
  }
  out.write_string(body)
}

///|
fn emit_comment(out : StringBuilder, label : String) -> Unit {
  out.write_string("<!--")
  out.write_string(label)
  out.write_string("-->")
}

///|
fn emit_slot_open(out : StringBuilder, close_anchor : String) -> Unit {
  match @core.ssr_slot_open_marker(close_anchor) {
    Some(marker) => emit_comment(out, marker)
    None => ()
  }
}

///|
priv enum SelectContext {
  Single(String)
  Multiple(Array[String])
}

///|
fn SelectContext::matches(self : SelectContext, value : String) -> Bool {
  match self {
    Single(v) => v == value
    Multiple(vals) => {
      for item in vals {
        if item == value {
          return true
        }
      }
      false
    }
  }
}

///|
priv struct OrderedPairs {
  keys : Array[String]
  values : Map[String, String]
}

///|
fn OrderedPairs::new() -> OrderedPairs {
  { keys: [], values: Map([]), }
}

///|
fn OrderedPairs::set(self : OrderedPairs, key : String, value : String) -> Unit {
  if !self.values.contains(key) {
    self.keys.push(key)
  }
  self.values[key] = value
}

///|
fn OrderedPairs::remove(self : OrderedPairs, key : String) -> Unit {
  self.values.remove(key)
}

///|
fn OrderedPairs::clear(self : OrderedPairs) -> Unit {
  self.keys.clear()
  self.values.clear()
}

///|
priv struct SsrCtx {
  rt : @delta.Runtime
  portals : Map[String, PortalSsrPayload]
  seen_portal_keys : Map[String, Bool]
  mut option_text_capture : StringBuilder?
}

///|
fn eval_atom_text_ssr(
  rt : @delta.Runtime,
  src : @core.AtomTextSource,
) -> String {
  match src {
    StrAtom(a) => a.peek()
    OptStrAtom(a) => @dom.normalize_optional_text(a.peek())
    StrComputed(c) => rt.untrack(fn() { c.get() })
    OptStrComputed(c) =>
      @dom.normalize_optional_text(rt.untrack(fn() { c.get() }))
    IntAtom(a) => a.peek().to_string()
    IntComputed(c) => rt.untrack(fn() { c.get() }).to_string()
    BoolAtom(a) => @dom.normalize_bool_text(a.peek())
    BoolComputed(c) => @dom.normalize_bool_text(rt.untrack(fn() { c.get() }))
    FnStr(f) => rt.untrack(fn() { f() })
    FnOptStr(f) => @dom.normalize_optional_text(rt.untrack(fn() { f() }))
  }
}

///|
fn ends_with_css_semicolon(s : String) -> Bool {
  let mut i = s.length() - 1
  while i >= 0 {
    let cu = s.code_unit_at(i)
    if cu == 32 || cu == 9 || cu == 10 || cu == 13 || cu == 12 {
      i = i - 1
    } else {
      return cu == 59
    }
  }
  false
}

///|
fn compose_element_classes_ssr(
  rt : @delta.Runtime,
  classes : Array[@core.ClassBinding],
  style_sheets : Array[@core.StyleSheetBinding],
  attrs : Array[@core.AttrBinding],
) -> (Bool, String) {
  // Always evaluate & emit StyleSheetEntries into active SSR style sink.
  if classes.is_empty() && style_sheets.is_empty() {
    return (false, "")
  }
  let static_tokens : Array[String] = []
  let dynamic_slots : Array[String] = []
  let toggle_tokens : Array[String] = []

  for cb in classes {
    match cb {
      StaticClass(s) => if s != "" { static_tokens.push(s) }
      RxClassAtom(a) => {
        let s = a.peek()
        if s != "" {
          dynamic_slots.push(s)
        }
      }
      RxClassOptAtom(a) => {
        let s = @dom.normalize_optional_text(a.peek())
        if s != "" {
          dynamic_slots.push(s)
        }
      }
      RxClassComputed(c) => {
        let s = rt.untrack(fn() { c.get() })
        if s != "" {
          dynamic_slots.push(s)
        }
      }
      RxClassFn(f) => {
        let s = rt.untrack(fn() { f() })
        if s != "" {
          dynamic_slots.push(s)
        }
      }
      RxClassToggle(name, a) =>
        if a.peek() && name != "" {
          toggle_tokens.push(name)
        }
      RxClassToggleComputed(name, c) =>
        if rt.untrack(fn() { c.get() }) && name != "" {
          toggle_tokens.push(name)
        }
      RxClassToggleFn(name, f) =>
        if rt.untrack(fn() { f() }) && name != "" {
          toggle_tokens.push(name)
        }
    }
  }

  for sb in style_sheets {
    match sb {
      Static(entry) => {
        @core.emit_ssr_style(entry)
        if entry.class_name != "" {
          static_tokens.push(entry.class_name)
        }
      }
      RxAtom(a) =>
        match a.peek() {
          Some(entry) => {
            @core.emit_ssr_style(entry)
            if entry.class_name != "" {
              dynamic_slots.push(entry.class_name)
            }
          }
          None => ()
        }
      RxComputed(c) =>
        match rt.untrack(fn() { c.get() }) {
          Some(entry) => {
            @core.emit_ssr_style(entry)
            if entry.class_name != "" {
              dynamic_slots.push(entry.class_name)
            }
          }
          None => ()
        }
      RxFn(f) =>
        match rt.untrack(fn() { f() }) {
          Some(entry) => {
            @core.emit_ssr_style(entry)
            if entry.class_name != "" {
              dynamic_slots.push(entry.class_name)
            }
          }
          None => ()
        }
    }
  }

  for ab in attrs {
    match ab {
      StaticStr(n, v) =>
        if @dom.is_class_attr(n) && v != "" {
          static_tokens.push(v)
        }
      StaticOptStr(n, Some(v)) =>
        if @dom.is_class_attr(n) && v != "" {
          static_tokens.push(v)
        }
      RxStr(n, a) =>
        if @dom.is_class_attr(n) {
          let v = a.peek()
          if v != "" {
            dynamic_slots.push(v)
          }
        }
      RxStrComputed(n, c) =>
        if @dom.is_class_attr(n) {
          let v = rt.untrack(fn() { c.get() })
          if v != "" {
            dynamic_slots.push(v)
          }
        }
      RxOptStr(n, a) =>
        if @dom.is_class_attr(n) {
          let v = @dom.normalize_optional_text(a.peek())
          if v != "" {
            dynamic_slots.push(v)
          }
        }
      RxOptStrComputed(n, c) =>
        if @dom.is_class_attr(n) {
          let v = @dom.normalize_optional_text(rt.untrack(fn() { c.get() }))
          if v != "" {
            dynamic_slots.push(v)
          }
        }
      RxStrFn(n, f) =>
        if @dom.is_class_attr(n) {
          let v = @dom.normalize_optional_text(rt.untrack(fn() { f() }))
          if v != "" {
            dynamic_slots.push(v)
          }
        }
      _ => ()
    }
  }

  let buf = StringBuilder()
  let mut first = true
  for s in static_tokens {
    if !first {
      buf.write_char(' ')
    }
    buf.write_string(s)
    first = false
  }
  for s in dynamic_slots {
    if !first {
      buf.write_char(' ')
    }
    buf.write_string(s)
    first = false
  }
  for s in toggle_tokens {
    if !first {
      buf.write_char(' ')
    }
    buf.write_string(s)
    first = false
  }
  (true, buf.to_string())
}

///|
fn serialize_inline_styles_ssr(
  rt : @delta.Runtime,
  base_style_attr : String,
  styles : Array[@core.StyleBinding],
) -> String {
  if styles.is_empty() {
    return base_style_attr
  }
  let mut css_text_base = base_style_attr
  let props = OrderedPairs::new()
  for sb in styles {
    match sb {
      StaticProp(p, v) => {
        let k = @dom.camel_to_kebab_css_prop(p)
        if v == "" {
          props.remove(k)
        } else {
          props.set(k, v)
        }
      }
      StaticCssText(s) => {
        props.clear()
        css_text_base = s
      }
      RxPropAtom(p, a) => {
        let k = @dom.camel_to_kebab_css_prop(p)
        let v = a.peek()
        if v == "" {
          props.remove(k)
        } else {
          props.set(k, v)
        }
      }
      RxPropOptAtom(p, a) => {
        let k = @dom.camel_to_kebab_css_prop(p)
        let v = @dom.normalize_optional_text(a.peek())
        if v == "" {
          props.remove(k)
        } else {
          props.set(k, v)
        }
      }
      RxPropComputed(p, c) => {
        let k = @dom.camel_to_kebab_css_prop(p)
        let v = rt.untrack(fn() { c.get() })
        if v == "" {
          props.remove(k)
        } else {
          props.set(k, v)
        }
      }
      RxPropFn(p, f) => {
        let k = @dom.camel_to_kebab_css_prop(p)
        let v = @dom.normalize_optional_text(rt.untrack(fn() { f() }))
        if v == "" {
          props.remove(k)
        } else {
          props.set(k, v)
        }
      }
      RxStyleMapAtom(a) =>
        for pair in a.peek() {
          let (p, v) = pair
          let k = @dom.camel_to_kebab_css_prop(p)
          if v == "" {
            props.remove(k)
          } else {
            props.set(k, v)
          }
        }
      RxStyleMapFn(f) =>
        for pair in rt.untrack(fn() { f() }) {
          let (p, v) = pair
          let k = @dom.camel_to_kebab_css_prop(p)
          if v == "" {
            props.remove(k)
          } else {
            props.set(k, v)
          }
        }
      RxCssTextAtom(a) => {
        props.clear()
        css_text_base = a.peek()
      }
      RxCssTextFn(f) => {
        props.clear()
        css_text_base = rt.untrack(fn() { f() })
      }
    }
  }
  let buf = StringBuilder()
  let mut has_any = false
  let mut ends_with_semi = false
  if css_text_base != "" {
    buf.write_string(css_text_base)
    has_any = true
    ends_with_semi = ends_with_css_semicolon(css_text_base)
  }
  for k in props.keys {
    match props.values.get(k) {
      Some(v) => {
        if has_any && !ends_with_semi {
          buf.write_char(';')
        }
        buf.write_string(k)
        buf.write_char(':')
        buf.write_string(v)
        has_any = true
        ends_with_semi = false
      }
      None => ()
    }
  }
  buf.to_string()
}

///|
fn apply_bool_attr_ssr(
  attrs_out : OrderedPairs,
  name : String,
  value : Bool,
  is_svg : Bool,
) -> Unit {
  if name == "checked" ||
    name == "selected" ||
    name == "multiple" ||
    name == "disabled" {
    if value {
      attrs_out.set(name, "true")
    } else {
      attrs_out.remove(name)
    }
    return
  }
  let attr_name = @core.canonical_attr_key(name, is_svg)
  if value {
    attrs_out.set(attr_name, "true")
  } else if @dom.preserves_false_attr_literal(attr_name) {
    attrs_out.set(attr_name, "false")
  } else {
    attrs_out.remove(attr_name)
  }
}

///|
fn serialize_element(
  ctx : SsrCtx,
  out : StringBuilder,
  bp : @core.ElementBlueprint,
  parent_select_ctx : SelectContext?,
) -> Unit raise SsrError {
  let tag_lower = @core.ascii_lower_tag(bp.tag)
  let attrs_out = OrderedPairs::new()
  let mut inner_html_override : String? = None
  let mut textarea_value : String? = None
  let mut select_ctx_from_el : SelectContext? = None

  let (skip_class_attrs, composed_class) = compose_element_classes_ssr(
    ctx.rt,
    bp.classes,
    bp.style_sheets,
    bp.attrs,
  )
  if skip_class_attrs && composed_class != "" {
    attrs_out.set("class", composed_class)
  }

  for ab in bp.attrs {
    match ab {
      StaticBool(name, v) => apply_bool_attr_ssr(attrs_out, name, v, bp.is_svg)
      RxBool(name, a) =>
        apply_bool_attr_ssr(attrs_out, name, a.peek(), bp.is_svg)
      RxBoolComputed(name, c) =>
        apply_bool_attr_ssr(
          attrs_out,
          name,
          ctx.rt.untrack(fn() { c.get() }),
          bp.is_svg,
        )
      RxBoolFn(name, f) =>
        apply_bool_attr_ssr(
          attrs_out,
          name,
          ctx.rt.untrack(fn() { f() }),
          bp.is_svg,
        )
      StaticStr(name, v) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          Some(v),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      StaticOptStr(name, v) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          v,
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxStr(name, a) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          Some(a.peek()),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxStrComputed(name, c) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          Some(ctx.rt.untrack(fn() { c.get() })),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxOptStr(name, a) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          a.peek(),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxOptStrComputed(name, c) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          ctx.rt.untrack(fn() { c.get() }),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxStrFn(name, f) =>
        apply_string_attr_ssr(
          attrs_out,
          name,
          ctx.rt.untrack(fn() { f() }),
          bp.is_svg,
          tag_lower,
          skip_class_attrs,
          fn(h) { inner_html_override = Some(h) },
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
    }
  }

  if !bp.styles.is_empty() {
    let base_style = match attrs_out.values.get("style") {
      Some(s) => s
      None => ""
    }
    let inline_style = serialize_inline_styles_ssr(
      ctx.rt,
      base_style,
      bp.styles,
    )
    if inline_style != "" {
      attrs_out.set("style", inline_style)
    } else {
      attrs_out.remove("style")
    }
  }

  for fb in bp.form_bindings {
    match fb {
      StaticValue(v) =>
        apply_form_value_ssr(
          attrs_out,
          v,
          bp.is_svg,
          tag_lower,
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxValueAtom(a) =>
        apply_form_value_ssr(
          attrs_out,
          Some(a.peek()),
          bp.is_svg,
          tag_lower,
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxValueOptAtom(a) =>
        apply_form_value_ssr(
          attrs_out,
          a.peek(),
          bp.is_svg,
          tag_lower,
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxValueComputed(c) =>
        apply_form_value_ssr(
          attrs_out,
          Some(ctx.rt.untrack(fn() { c.get() })),
          bp.is_svg,
          tag_lower,
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      RxValueFn(f) =>
        apply_form_value_ssr(
          attrs_out,
          ctx.rt.untrack(fn() { f() }),
          bp.is_svg,
          tag_lower,
          fn(tv) { textarea_value = Some(tv) },
          fn(sc) { select_ctx_from_el = Some(sc) },
        )
      StaticSelectValues(vals) =>
        if !bp.is_svg && tag_lower == "select" {
          select_ctx_from_el = Some(SelectContext::Multiple(vals))
        }
      RxSelectValuesAtom(a) =>
        if !bp.is_svg && tag_lower == "select" {
          select_ctx_from_el = Some(SelectContext::Multiple(a.peek()))
        }
      RxSelectValuesFn(f) =>
        if !bp.is_svg && tag_lower == "select" {
          select_ctx_from_el = Some(
            SelectContext::Multiple(ctx.rt.untrack(fn() { f() })),
          )
        }
      StaticChecked(b) =>
        apply_bool_attr_ssr(attrs_out, "checked", b, bp.is_svg)
      RxCheckedAtom(a) =>
        apply_bool_attr_ssr(attrs_out, "checked", a.peek(), bp.is_svg)
      RxCheckedComputed(c) =>
        apply_bool_attr_ssr(
          attrs_out,
          "checked",
          ctx.rt.untrack(fn() { c.get() }),
          bp.is_svg,
        )
      RxCheckedFn(f) =>
        apply_bool_attr_ssr(
          attrs_out,
          "checked",
          ctx.rt.untrack(fn() { f() }),
          bp.is_svg,
        )
      StaticSelected(b) =>
        apply_bool_attr_ssr(attrs_out, "selected", b, bp.is_svg)
      RxSelectedAtom(a) =>
        apply_bool_attr_ssr(attrs_out, "selected", a.peek(), bp.is_svg)
      RxSelectedComputed(c) =>
        apply_bool_attr_ssr(
          attrs_out,
          "selected",
          ctx.rt.untrack(fn() { c.get() }),
          bp.is_svg,
        )
      RxSelectedFn(f) =>
        apply_bool_attr_ssr(
          attrs_out,
          "selected",
          ctx.rt.untrack(fn() { f() }),
          bp.is_svg,
        )
    }
  }

  // Controlled <select> drives descendant <option selected="true"> (D-03.5).
  // When <option> omits an explicit `value` attribute, serialize its children once
  // into a buffer while capturing raw unescaped text so Component/Dynamic inside
  // <option> still obey strict Run-Once semantics.
  let children_mode = bp.children_mode()
  let mut pre_serialized_option_children : String? = None
  if !bp.is_svg && tag_lower == "option" {
    match parent_select_ctx {
      Some(sc) => {
        let opt_val = match attrs_out.values.get("value") {
          Some(v) => v
          None =>
            match children_mode {
              NormalChildren => {
                let child_html_buf = StringBuilder()
                let opt_text_buf = StringBuilder()
                let prev_cap = ctx.option_text_capture
                ctx.option_text_capture = Some(opt_text_buf)
                defer {
                  ctx.option_text_capture = prev_cap
                }
                serialize_children(ctx, child_html_buf, bp.children, true, None)
                pre_serialized_option_children = Some(
                  child_html_buf.to_string(),
                )
                opt_text_buf.to_string()
              }
              _ => ""
            }
        }
        if sc.matches(opt_val) {
          attrs_out.set("selected", "true")
        } else {
          attrs_out.remove("selected")
        }
      }
      None => ()
    }
  }

  out.write_char('<')
  out.write_string(bp.tag)
  for k in attrs_out.keys {
    match attrs_out.values.get(k) {
      Some(v) => {
        out.write_char(' ')
        out.write_string(k)
        out.write_string("=\"")
        out.write_string(escape_html_attr(v))
        out.write_char('"')
      }
      None => ()
    }
  }
  out.write_char('>')

  match children_mode {
    Void => return
    InnerHtmlControlled =>
      match inner_html_override {
        Some(raw_html) => {
          if @core.element_text_mode(tag_lower, bp.is_svg) ==
            @core.ElementTextMode::Rawtext {
            assert_no_raw_text_terminator(raw_html, tag_lower)
          }
          if !bp.is_svg && tag_lower == "textarea" {
            write_textarea_body_ssr(out, raw_html)
          } else {
            out.write_string(raw_html)
          }
        }
        None => ()
      }
    TextareaValueControlled =>
      match textarea_value {
        Some(tv) => write_textarea_body_ssr(out, escape_html_text(tv))
        None => ()
      }
    NormalChildren =>
      match pre_serialized_option_children {
        Some(cached_html) => out.write_string(cached_html)
        None => {
          let child_select_ctx = if !bp.is_svg && tag_lower == "select" {
            select_ctx_from_el
          } else if !bp.is_svg && tag_lower == "optgroup" {
            parent_select_ctx
          } else {
            None
          }
          let child_mode = @core.element_text_mode(tag_lower, bp.is_svg)
          if !bp.is_svg &&
            tag_lower == "table" &&
            @core.table_needs_tbody_wrap(bp.children) {
            out.write_string("<tbody>")
            serialize_children(ctx, out, bp.children, true, None)
            out.write_string("</tbody>")
          } else {
            match child_mode {
              @core.ElementTextMode::Rawtext => {
                let raw_buf = StringBuilder()
                collect_rawtext_children_ssr(
                  ctx,
                  bp.children,
                  tag_lower,
                  raw_buf,
                )
                let raw_payload = raw_buf.to_string()
                assert_no_raw_text_terminator(raw_payload, tag_lower)
                out.write_string(raw_payload)
              }
              @core.ElementTextMode::Rcdata =>
                if tag_lower == "textarea" {
                  let rc_buf = StringBuilder()
                  serialize_rcdata_children_ssr(ctx, rc_buf, bp.children)
                  write_textarea_body_ssr(out, rc_buf.to_string())
                } else {
                  serialize_rcdata_children_ssr(ctx, out, bp.children)
                }
              @core.ElementTextMode::Normal =>
                serialize_children(
                  ctx,
                  out,
                  bp.children,
                  true,
                  child_select_ctx,
                )
            }
          }
        }
      }
  }

  out.write_string("</")
  out.write_string(bp.tag)
  out.write_char('>')
}

///|
fn apply_form_value_ssr(
  attrs_out : OrderedPairs,
  val_opt : String?,
  is_svg : Bool,
  tag_lower : String,
  set_textarea_val : (String) -> Unit,
  set_select_ctx : (SelectContext) -> Unit,
) -> Unit {
  if !is_svg && tag_lower == "textarea" {
    set_textarea_val(@dom.normalize_optional_text(val_opt))
  } else if !is_svg && tag_lower == "select" {
    set_select_ctx(SelectContext::Single(@dom.normalize_optional_text(val_opt)))
  } else {
    match val_opt {
      Some(v) => attrs_out.set("value", v)
      None => attrs_out.remove("value")
    }
  }
}

///|
fn apply_string_attr_ssr(
  attrs_out : OrderedPairs,
  name : String,
  val_opt : String?,
  is_svg : Bool,
  tag_lower : String,
  skip_class_attrs : Bool,
  set_inner_html : (String) -> Unit,
  set_textarea_val : (String) -> Unit,
  set_select_ctx : (SelectContext) -> Unit,
) -> Unit {
  if skip_class_attrs && @dom.is_class_attr(name) {
    return
  }
  if @dom.is_event_name(name) {
    return
  }
  match @dom.resolve_smart_attr_action(name, val_opt, is_svg) {
    SetClass(v, is_svg_flag) =>
      if v != "" || is_svg_flag {
        attrs_out.set("class", v)
      } else {
        attrs_out.remove("class")
      }
    RemoveSvgClass => attrs_out.remove("class")
    SetAttrNS(_, _, v) =>
      attrs_out.set(@core.canonical_attr_key(name, is_svg), v)
    RemoveAttrNS(_, _) =>
      attrs_out.remove(@core.canonical_attr_key(name, is_svg))
    SetAttr(attr_name, v) => attrs_out.set(attr_name, v)
    RemoveAttr(attr_name) => attrs_out.remove(attr_name)
    SetAttrOnlyProp(attr_name, v) => attrs_out.set(attr_name, v)
    SetInputValue(v_opt) =>
      apply_form_value_ssr(
        attrs_out, v_opt, is_svg, tag_lower, set_textarea_val, set_select_ctx,
      )
    SetInnerHtml(html) => set_inner_html(html)
    SetHtmlPropOrAttr(attr_name, v) =>
      attrs_out.set(@core.canonical_attr_key(attr_name, is_svg), v)
    RemoveHtmlPropOrAttr(attr_name) =>
      attrs_out.remove(@core.canonical_attr_key(attr_name, is_svg))
  }
}

///|
fn serialize_portal_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  bp : @core.PortalBlueprint,
  anchor_label : String?,
) -> Unit raise SsrError {
  let key = match bp.resolve_export_key() {
    Some(k) => k
    None =>
      raise SsrError::InvalidPortalKey(
        "Portal requires a non-empty portal_key, ElementId, Element id, or bare #id selector for SSR",
      )
  }
  if ctx.seen_portal_keys.contains(key) {
    raise SsrError::DuplicatePortalKey(key)
  }
  ctx.seen_portal_keys[key] = true

  emit_comment(out, "empty")
  match anchor_label {
    Some(lbl) => emit_comment(out, lbl)
    None => ()
  }

  let portal_out = StringBuilder()
  let portal_styles = StyleBucket::new()
  let prev_opt_cap = ctx.option_text_capture
  ctx.option_text_capture = None
  defer {
    ctx.option_text_capture = prev_opt_cap
  }
  let portal_css = @core.with_ssr_style_sink(
    fn(entry) { portal_styles.add(entry) },
    fn() raise SsrError {
      serialize_host_slot(ctx, portal_out, bp.content, "root", None)
      portal_styles.finalize()
    },
  )
  ctx.portals[key] = { html: portal_out.to_string(), styles: portal_css, }
}

///|
fn collect_rawtext_children_ssr(
  ctx : SsrCtx,
  children : Array[@core.ViewNode],
  raw_tag : String,
  buf : StringBuilder,
) -> Unit raise SsrError {
  for child in children {
    match child {
      @core.ViewNode::Text(s) => buf.write_string(s)
      @core.ViewNode::BoolText(b) =>
        buf.write_string(@dom.normalize_bool_text(b))
      @core.ViewNode::AtomText(src) =>
        buf.write_string(eval_atom_text_ssr(ctx.rt, src))
      @core.ViewNode::Empty => ()
      @core.ViewNode::Fragment(inner) =>
        collect_rawtext_children_ssr(ctx, inner, raw_tag, buf)
      @core.ViewNode::ContextProvider(cp) => {
        (cp.push)()
        defer (cp.pop)()
        collect_rawtext_children_ssr(ctx, [cp.child], raw_tag, buf)
      }
      @core.ViewNode::Dynamic(render) => {
        let eval_scope = ctx.rt.create_detached_scope()
        defer eval_scope.dispose()
        let evaluated = ctx.rt.with_scope(eval_scope, fn() { render() })
        match evaluated {
          @core.ViewNode::Text(s) => buf.write_string(s)
          @core.ViewNode::BoolText(b) =>
            buf.write_string(@dom.normalize_bool_text(b))
          _ => raise SsrError::UnsupportedRawTextChild(tag=raw_tag)
        }
      }
      _ => raise SsrError::UnsupportedRawTextChild(tag=raw_tag)
    }
  }
}

///|
fn serialize_rcdata_children_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  children : Array[@core.ViewNode],
) -> Unit raise SsrError {
  for child in children {
    match child {
      @core.ViewNode::Text(s) => out.write_string(escape_html_text(s))
      @core.ViewNode::BoolText(b) =>
        out.write_string(escape_html_text(@dom.normalize_bool_text(b)))
      @core.ViewNode::AtomText(src) =>
        out.write_string(escape_html_text(eval_atom_text_ssr(ctx.rt, src)))
      @core.ViewNode::Empty => ()
      @core.ViewNode::Fragment(inner) | @core.ViewNode::StaticArray(inner) =>
        serialize_rcdata_children_ssr(ctx, out, inner)
      @core.ViewNode::ContextProvider(cp) => {
        (cp.push)()
        defer (cp.pop)()
        serialize_rcdata_children_ssr(ctx, out, [cp.child])
      }
      @core.ViewNode::Dynamic(render) => {
        let eval_scope = ctx.rt.create_detached_scope()
        defer eval_scope.dispose()
        let evaluated = ctx.rt.with_scope(eval_scope, fn() { render() })
        serialize_rcdata_children_ssr(ctx, out, [evaluated])
      }
      @core.ViewNode::Component(comp_bp) => {
        let comp_scope = ctx.rt.create_detached_scope()
        defer comp_scope.dispose()
        let comp_ctx = @core.ComponentCtx::new(ctx.rt, comp_scope)
        let body = ctx.rt.with_scope(comp_scope, fn() {
          (comp_bp.render)(comp_ctx)
        })
        serialize_rcdata_children_ssr(ctx, out, [body])
      }
      @core.ViewNode::RxList(list_bp) => {
        let list_scope = ctx.rt.create_detached_scope()
        defer list_scope.dispose()
        let views = ctx.rt.with_scope(list_scope, fn() { list_bp.peek_views() })
        serialize_rcdata_children_ssr(ctx, out, views)
      }
      @core.ViewNode::Reusable(handle) =>
        if !handle.is_destroyed() {
          serialize_rcdata_children_ssr(ctx, out, [handle.inner_view()])
        }
      _ => ()
    }
  }
}

///|
fn serialize_dynamic_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  render : () -> @core.ViewNode,
  anchor_label : String?,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  let eval_scope = ctx.rt.create_detached_scope()
  defer eval_scope.dispose()
  let evaluated = ctx.rt.with_scope(eval_scope, fn() { render() })
  match evaluated {
    @core.ViewNode::Text(s) => {
      emit_normal_text_unit(ctx, out, s)
      match anchor_label {
        Some(lbl) => emit_comment(out, lbl)
        None => ()
      }
    }
    @core.ViewNode::BoolText(b) => {
      emit_normal_text_unit(ctx, out, @dom.normalize_bool_text(b))
      match anchor_label {
        Some(lbl) => emit_comment(out, lbl)
        None => ()
      }
    }
    _ => {
      // LL(1) opening bracket paired 1:1 with `<!--computed node-->` via
      // single-source-of-truth `@core.ssr_slot_open_marker`.
      emit_slot_open(out, "computed node")
      serialize_host_slot(ctx, out, evaluated, "computed node", select_ctx)
      match anchor_label {
        Some(lbl) => emit_comment(out, lbl)
        None => emit_comment(out, "facet:0")
      }
    }
  }
}

///|
fn serialize_component_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  bp : @core.ComponentBlueprint,
  anchor_label : String,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  let comp_scope = ctx.rt.create_detached_scope()
  defer comp_scope.dispose()
  let comp_ctx = @core.ComponentCtx::new(ctx.rt, comp_scope)
  let body_view = ctx.rt.with_scope(comp_scope, fn() { (bp.render)(comp_ctx) })
  serialize_host_slot(ctx, out, body_view, anchor_label, select_ctx)
}

///|
fn serialize_static_array_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  items : Array[@core.ViewNode],
  anchor_label : String,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  for item in items {
    match item {
      @core.ViewNode::Text(s) => emit_normal_text_unit(ctx, out, s)
      @core.ViewNode::BoolText(b) =>
        emit_normal_text_unit(ctx, out, @dom.normalize_bool_text(b))
      _ => {
        emit_slot_open(out, "array item")
        serialize_host_slot(ctx, out, item, "array item", select_ctx)
      }
    }
  }
  emit_comment(out, anchor_label)
}

///|
fn serialize_rx_list_ssr(
  ctx : SsrCtx,
  out : StringBuilder,
  bp : @core.RxListBlueprint,
  anchor_label : String,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  let list_scope = ctx.rt.create_detached_scope()
  defer list_scope.dispose()
  let views = ctx.rt.with_scope(list_scope, fn() { bp.peek_views() })
  for row in views {
    match row {
      @core.ViewNode::Element(el_bp) =>
        serialize_element(ctx, out, el_bp, select_ctx)
      _ => {
        // LL(1) prefix marker separating every non-element RxList row from any
        // enclosing RxList closing anchor (stripped during hydrate_root).
        emit_slot_open(out, "rx list item")
        serialize_host_slot(ctx, out, row, "rx list item", select_ctx)
      }
    }
  }
  emit_comment(out, anchor_label)
}

///|
fn serialize_children(
  ctx : SsrCtx,
  out : StringBuilder,
  children : Array[@core.ViewNode],
  is_element_parent : Bool,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  for child in children {
    match child {
      @core.ViewNode::Text(s) => emit_normal_text_unit(ctx, out, s)
      @core.ViewNode::BoolText(b) =>
        emit_normal_text_unit(ctx, out, @dom.normalize_bool_text(b))
      @core.ViewNode::Element(child_bp) =>
        serialize_element(ctx, out, child_bp, select_ctx)
      @core.ViewNode::Fragment(grand_children) =>
        serialize_children(
          ctx, out, grand_children, is_element_parent, select_ctx,
        )
      @core.ViewNode::Empty =>
        if is_element_parent {
          emit_comment(out, "empty")
        } else {
          emit_slot_open(out, "unhandledChild")
          emit_comment(out, "empty")
          emit_comment(out, "unhandledChild")
        }
      @core.ViewNode::AtomText(src) =>
        if is_element_parent {
          emit_normal_text_unit(ctx, out, eval_atom_text_ssr(ctx.rt, src))
        } else {
          emit_slot_open(out, "unhandledChild")
          emit_normal_text_unit(ctx, out, eval_atom_text_ssr(ctx.rt, src))
          emit_comment(out, "unhandledChild")
        }
      @core.ViewNode::StaticArray(items) => {
        emit_slot_open(out, "unhandledChild")
        serialize_static_array_ssr(
          ctx, out, items, "unhandledChild", select_ctx,
        )
      }
      @core.ViewNode::Dynamic(render) =>
        if is_element_parent {
          serialize_dynamic_ssr(ctx, out, render, None, select_ctx)
        } else {
          emit_slot_open(out, "unhandledChild")
          serialize_dynamic_ssr(
            ctx,
            out,
            render,
            Some("unhandledChild"),
            select_ctx,
          )
        }
      @core.ViewNode::Component(comp_bp) => {
        emit_slot_open(out, "unhandledChild")
        serialize_component_ssr(ctx, out, comp_bp, "unhandledChild", select_ctx)
      }
      @core.ViewNode::Reusable(handle) => {
        emit_slot_open(out, "unhandledChild")
        if handle.is_destroyed() {
          emit_comment(out, "empty")
          emit_comment(out, "unhandledChild")
        } else {
          emit_slot_open(out, "reusable")
          serialize_host_slot(
            ctx,
            out,
            handle.inner_view(),
            "reusable",
            select_ctx,
          )
          emit_comment(out, "unhandledChild")
        }
      }
      @core.ViewNode::ContextProvider(cp) => {
        (cp.push)()
        defer (cp.pop)()
        serialize_children(ctx, out, [cp.child], is_element_parent, select_ctx)
      }
      @core.ViewNode::RxList(list_bp) =>
        serialize_rx_list_ssr(ctx, out, list_bp, "rx list", select_ctx)
      @core.ViewNode::Portal(portal_bp) =>
        if is_element_parent {
          serialize_portal_ssr(ctx, out, portal_bp, None)
        } else {
          emit_slot_open(out, "unhandledChild")
          serialize_portal_ssr(ctx, out, portal_bp, Some("unhandledChild"))
        }
    }
  }
}

///|
fn serialize_host_slot(
  ctx : SsrCtx,
  out : StringBuilder,
  view : @core.ViewNode,
  anchor_label : String,
  select_ctx : SelectContext?,
) -> Unit raise SsrError {
  match view {
    @core.ViewNode::Empty => {
      emit_comment(out, "empty")
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::Text(s) => {
      emit_normal_text_unit(ctx, out, s)
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::BoolText(b) => {
      emit_normal_text_unit(ctx, out, @dom.normalize_bool_text(b))
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::Element(bp) => {
      serialize_element(ctx, out, bp, select_ctx)
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::Fragment(children) => {
      emit_comment(out, "fragment start")
      serialize_children(ctx, out, children, false, select_ctx)
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::StaticArray(items) =>
      serialize_static_array_ssr(ctx, out, items, anchor_label, select_ctx)
    @core.ViewNode::AtomText(src) => {
      emit_normal_text_unit(ctx, out, eval_atom_text_ssr(ctx.rt, src))
      emit_comment(out, anchor_label)
    }
    @core.ViewNode::Dynamic(render) =>
      serialize_dynamic_ssr(ctx, out, render, Some(anchor_label), select_ctx)
    @core.ViewNode::Component(comp_bp) =>
      serialize_component_ssr(ctx, out, comp_bp, anchor_label, select_ctx)
    @core.ViewNode::Reusable(handle) =>
      if handle.is_destroyed() {
        emit_comment(out, "empty")
        emit_comment(out, anchor_label)
      } else {
        emit_slot_open(out, "reusable")
        serialize_host_slot(
          ctx,
          out,
          handle.inner_view(),
          "reusable",
          select_ctx,
        )
        emit_comment(out, anchor_label)
      }
    @core.ViewNode::ContextProvider(cp) => {
      (cp.push)()
      defer (cp.pop)()
      serialize_host_slot(ctx, out, cp.child, anchor_label, select_ctx)
    }
    @core.ViewNode::RxList(list_bp) =>
      serialize_rx_list_ssr(ctx, out, list_bp, anchor_label, select_ctx)
    @core.ViewNode::Portal(portal_bp) =>
      serialize_portal_ssr(ctx, out, portal_bp, Some(anchor_label))
  }
}

///|
/// Pure MoonBit, zero-DOM, tri-backend (`js` / `native` / `wasm-gc`) server-side
/// renderer serializing `view` into HTML, deterministically sorted CSS styles,
/// and per-key `Portal` buckets.
///
/// Guarantees zero `@delta` leaked scopes/signals/effects, `is_ssr_mode() == false`,
/// `has_active_ssr_style_sink() == false`, and `Context::stack_depth() == 0`
/// upon both normal return and `raise SsrError`.
pub fn render_to_string(
  rt : @delta.Runtime,
  view : @core.ViewNode,
) -> SsrResult raise SsrError {
  let root_scope = rt.create_detached_scope()
  defer root_scope.dispose()
  let out = StringBuilder()
  let main_styles = StyleBucket::new()
  let portals : Map[String, PortalSsrPayload] = Map([])
  let seen_portal_keys : Map[String, Bool] = Map([])
  let ctx : SsrCtx = {
    rt,
    portals,
    seen_portal_keys,
    option_text_capture: None,
  }
  let styles = rt.untrack(fn() raise SsrError {
    rt.with_scope(root_scope, fn() raise SsrError {
      @core.with_ssr_mode(fn() raise SsrError {
        @core.with_ssr_style_sink(fn(entry) { main_styles.add(entry) }, fn() raise SsrError {
          serialize_host_slot(ctx, out, view, "root", None)
          main_styles.finalize()
        })
      })
    })
  })
  { html: out.to_string(), styles, portals, }
}

///|
/// Convenience entry rendering an `ElementBuilder` directly via `render_to_string`.
pub fn render_to_string_el(
  rt : @delta.Runtime,
  builder : @core.ElementBuilder,
) -> SsrResult raise SsrError {
  render_to_string(rt, builder.to_view())
}

///|
/// Convenience entry for stateless views without external `@delta` signals.
/// Creates a dedicated temporary `@delta.Runtime` internally.
pub fn render_to_string_stateless(
  view : @core.ViewNode,
) -> SsrResult raise SsrError {
  let rt = @delta.Runtime::new()
  render_to_string(rt, view)
}
