///|
priv enum NestedScope {
  Selectors(Array[Array[String]])
  AtRule(String)
}

///|
priv struct PreparedNested {
  scope : NestedScope
  node : PreparedStyleNode
}

///|
priv struct PreparedStyleNode {
  declarations : String
  keyframes : String?
  animation : String?
  nested : Array[PreparedNested]
}

///|
fn is_comma_multi_value_prop(kebab_prop : String) -> Bool {
  kebab_prop.has_prefix("box-shadow") ||
  kebab_prop.has_prefix("text-shadow") ||
  kebab_prop.has_prefix("transition") ||
  kebab_prop.has_prefix("animation") ||
  kebab_prop.has_prefix("background-image")
}

///|
fn format_prop_list_value(
  kebab_prop : String,
  values : Array[String],
) -> String {
  let sep = if is_comma_multi_value_prop(kebab_prop) { "," } else { " " }
  let buf = StringBuilder()
  let mut count = 0
  for item in values {
    if item != "" {
      if count > 0 {
        buf.write_string(sep)
      }
      buf.write_string(item)
      count = count + 1
    }
  }
  buf.to_string()
}

///|
fn find_comment_end(s : String, from : Int32) -> Int32 {
  let len = s.length()
  let mut i = from
  while i + 1 < len {
    if s.code_unit_at(i) == 42 && s.code_unit_at(i + 1) == 47 {
      // "*/"
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// Quote-, escape-, comment-, and bracket/paren-aware comma selector splitter.
fn split_selector_list(input : String) -> Array[String] {
  let parts : Array[String] = []
  let len = input.length()
  let mut depth : Int32 = 0
  let mut quote : UInt16 = 0
  let mut start : Int32 = 0
  let mut i : Int32 = 0
  while i < len {
    let cu = input.code_unit_at(i)
    if cu == 92 {
      // '\'
      i = i + 2
      continue
    }
    if quote != 0 {
      if cu == quote {
        quote = 0
      }
      i = i + 1
      continue
    }
    if cu == 34 || cu == 39 {
      // '"' or '\''
      quote = cu
      i = i + 1
      continue
    }
    if cu == 47 && i + 1 < len && input.code_unit_at(i + 1) == 42 {
      // "/*"
      let end = find_comment_end(input, i + 2)
      if end < 0 {
        break
      }
      i = end + 2
      continue
    }
    if cu == 40 || cu == 91 {
      // '(' or '['
      depth = depth + 1
    } else if cu == 41 || cu == 93 {
      // ')' or ']'
      if depth > 0 {
        depth = depth - 1
      }
    } else if cu == 44 && depth == 0 {
      // ','
      let seg = trim_ascii(input[start:i].to_owned())
      if seg != "" {
        parts.push(seg)
      }
      start = i + 1
    }
    i = i + 1
  }
  let tail = trim_ascii(input[start:len].to_owned())
  if tail != "" {
    parts.push(tail)
  }
  parts
}

///|
/// Quote-, escape-, and comment-aware `&` nesting reference splitter.
fn split_nesting_references(selector : String) -> Array[String] {
  let segments : Array[String] = []
  let len = selector.length()
  let mut start : Int32 = 0
  let mut quote : UInt16 = 0
  let mut i : Int32 = 0
  while i < len {
    let cu = selector.code_unit_at(i)
    if cu == 92 {
      // '\'
      i = i + 2
      continue
    }
    if quote != 0 {
      if cu == quote {
        quote = 0
      }
      i = i + 1
      continue
    }
    if cu == 34 || cu == 39 {
      quote = cu
      i = i + 1
      continue
    }
    if cu == 47 && i + 1 < len && selector.code_unit_at(i + 1) == 42 {
      let end = find_comment_end(selector, i + 2)
      if end < 0 {
        break
      }
      i = end + 2
      continue
    }
    if cu == 38 {
      // '&'
      segments.push(selector[start:i].to_owned())
      start = i + 1
    }
    i = i + 1
  }
  segments.push(selector[start:len].to_owned())
  segments
}

///|
fn is_rawtext_tag_boundary(cu : UInt16) -> Bool {
  cu == 32 || // ' '
  cu == 9 || // '\t'
  cu == 10 || // '\n'
  cu == 13 || // '\r'
  cu == 12 || // '\f'
  cu == 47 || // '/'
  cu == 62 // '>'
}

///|
/// Returns `true` when `payload` contains an HTML5 RAWTEXT `</style` terminator
/// sequence (case-insensitive `</style` followed by whitespace, `/`, `>`, or EOF),
/// matching `src/ssr/ssr.mbt::assert_no_raw_text_terminator(..., "style")`.
fn has_style_rawtext_terminator(payload : String) -> Bool {
  let plen = payload.length()
  if plen < 7 {
    return false
  }
  let limit = plen - 7
  for i = 0; i <= limit; i = i + 1 {
    if payload.code_unit_at(i) == 60 &&
      payload.code_unit_at(i + 1) == 47 &&
      ascii_lower_cu(payload.code_unit_at(i + 2)) == 115 && // 's'
      ascii_lower_cu(payload.code_unit_at(i + 3)) == 116 && // 't'
      ascii_lower_cu(payload.code_unit_at(i + 4)) == 121 && // 'y'
      ascii_lower_cu(payload.code_unit_at(i + 5)) == 108 && // 'l'
      ascii_lower_cu(payload.code_unit_at(i + 6)) == 101 {
      // 'e'
      let after = i + 7
      if after == plen || is_rawtext_tag_boundary(payload.code_unit_at(after)) {
        return true
      }
    }
  }
  false
}

///|
/// Single-CSS-rule escape gate and RAWTEXT terminator guard.
///
/// Quote-, escape-, comment-, and brace-depth-aware:
/// - requires a non-empty rule prelude followed by strictly one balanced outermost
///   `{ ... }` block with no non-whitespace trailing characters;
/// - allows `}` inside quoted strings (e.g. `content:"}"`) and comments, and allows
///   nested blocks inside `@media` / `@supports` / `@keyframes`;
/// - rejects multi-rule breakout injections (`}` followed by trailing rules),
///   unterminated strings/comments, and any `</style` RAWTEXT terminator sequence.
pub fn is_acceptable_single_css_rule(rule : String) -> Bool {
  let s = trim_ascii(rule)
  let len = s.length()
  if len == 0 || has_style_rawtext_terminator(s) {
    return false
  }
  let mut depth : Int32 = 0
  let mut quote : UInt16 = 0
  let mut saw_open = false
  let mut saw_prelude = false
  let mut i : Int32 = 0
  while i < len {
    let cu = s.code_unit_at(i)
    if quote != 0 {
      if cu == 92 {
        // '\'
        if i + 1 >= len {
          return false
        }
        i = i + 2
        continue
      }
      if cu == quote {
        quote = 0
      }
      i = i + 1
      continue
    }
    if cu == 92 {
      // '\' escape outside quotes (e.g. escaped ident or `\\` before `}`)
      if i + 1 >= len {
        return false
      }
      if !saw_open {
        saw_prelude = true
      }
      i = i + 2
      continue
    }
    if cu == 47 && i + 1 < len && s.code_unit_at(i + 1) == 42 {
      // "/*"
      let end = find_comment_end(s, i + 2)
      if end < 0 {
        return false
      }
      i = end + 2
      continue
    }
    if cu == 34 || cu == 39 {
      quote = cu
      if !saw_open {
        saw_prelude = true
      }
      i = i + 1
      continue
    }
    if cu == 123 {
      // '{'
      if !saw_open && !saw_prelude {
        return false
      }
      depth = depth + 1
      saw_open = true
      i = i + 1
      continue
    }
    if cu == 125 {
      // '}'
      depth = depth - 1
      if depth < 0 {
        return false
      }
      if depth == 0 {
        let mut j = i + 1
        while j < len {
          if !is_ascii_ws(s.code_unit_at(j)) {
            return false
          }
          j = j + 1
        }
        return saw_open
      }
      i = i + 1
      continue
    }
    if !saw_open && !is_ascii_ws(cu) {
      saw_prelude = true
    }
    i = i + 1
  }
  false
}

///|
fn collect_frame_decls(decls : Array[StyleDecl], out : Array[String]) -> Unit {
  for decl in decls {
    match decl {
      StyleDecl::Empty => ()
      StyleDecl::Group(inner) => collect_frame_decls(inner, out)
      StyleDecl::Prop(raw_name, raw_val) => {
        let trimmed_name = trim_ascii(raw_name)
        if trimmed_name != "" && raw_val != "" {
          let prop_name = @dom.camel_to_kebab_css_prop(trimmed_name)
          out.push(prop_name + ":" + raw_val + ";")
        }
      }
      StyleDecl::PropList(raw_name, values) => {
        let trimmed_name = trim_ascii(raw_name)
        if trimmed_name != "" {
          let prop_name = @dom.camel_to_kebab_css_prop(trimmed_name)
          let formatted = format_prop_list_value(prop_name, values)
          if formatted != "" {
            out.push(prop_name + ":" + formatted + ";")
          }
        }
      }
      StyleDecl::Nest(_, _)
      | StyleDecl::AtRule(_, _)
      | StyleDecl::Keyframes(_) => ()
    }
  }
}

///|
fn prepare_keyframes(frames : Array[(String, Array[StyleDecl])]) -> String? {
  let rendered : Array[String] = []
  for pair in frames {
    let (raw_stop, frame_decls) = pair
    let stop = trim_ascii(raw_stop)
    if stop == "" {
      continue
    }
    let decl_lines : Array[String] = []
    collect_frame_decls(frame_decls, decl_lines)
    if decl_lines.is_empty() {
      continue
    }
    let body = join_strings(decl_lines, "\n")
    let block = stop + " {\n" + body + "\n}"
    if is_acceptable_single_css_rule(block) {
      rendered.push(block)
    }
  }
  if rendered.is_empty() {
    None
  } else {
    Some(join_strings(rendered, "\n"))
  }
}

///|
fn join_strings(items : Array[String], sep : String) -> String {
  let len = items.length()
  if len == 0 {
    return ""
  }
  if len == 1 {
    return items[0]
  }
  let buf = StringBuilder()
  for i = 0; i < len; i = i + 1 {
    if i > 0 {
      buf.write_string(sep)
    }
    buf.write_string(items[i])
  }
  buf.to_string()
}

///|
fn collect_style_node(
  decls : Array[StyleDecl],
  decl_lines : Array[String],
  keyframes_ref : Ref[String?],
  animation_ref : Ref[String?],
  nested : Array[PreparedNested],
) -> Unit {
  for decl in decls {
    match decl {
      StyleDecl::Empty => ()
      StyleDecl::Group(inner) =>
        collect_style_node(
          inner, decl_lines, keyframes_ref, animation_ref, nested,
        )
      StyleDecl::Prop(raw_name, raw_val) => {
        let trimmed_name = trim_ascii(raw_name)
        if trimmed_name == "" || raw_val == "" {
          continue
        }
        let prop_name = @dom.camel_to_kebab_css_prop(trimmed_name)
        if prop_name == "animation" {
          animation_ref.val = Some(raw_val)
        } else {
          decl_lines.push(prop_name + ":" + raw_val + ";")
        }
      }
      StyleDecl::PropList(raw_name, values) => {
        let trimmed_name = trim_ascii(raw_name)
        if trimmed_name == "" {
          continue
        }
        let prop_name = @dom.camel_to_kebab_css_prop(trimmed_name)
        let formatted = format_prop_list_value(prop_name, values)
        if formatted == "" {
          continue
        }
        if prop_name == "animation" {
          animation_ref.val = Some(formatted)
        } else {
          decl_lines.push(prop_name + ":" + formatted + ";")
        }
      }
      StyleDecl::Keyframes(frames) =>
        match prepare_keyframes(frames) {
          Some(kf) => keyframes_ref.val = Some(kf)
          None => ()
        }
      StyleDecl::Nest(raw_sel, child_decls) => {
        let parts = split_selector_list(raw_sel)
        if parts.is_empty() {
          continue
        }
        let parsed : Array[Array[String]] = []
        for part in parts {
          parsed.push(split_nesting_references(part))
        }
        let child = prepare_style_node(child_decls)
        if !is_prepared_node_empty(child) {
          nested.push({ scope: NestedScope::Selectors(parsed), node: child, })
        }
      }
      StyleDecl::AtRule(header, child_decls) => {
        let trimmed = trim_ascii(header)
        if trimmed == "" || trimmed == "@" {
          continue
        }
        let child = prepare_style_node(child_decls)
        if !is_prepared_node_empty(child) {
          nested.push({ scope: NestedScope::AtRule(trimmed), node: child, })
        }
      }
    }
  }
}

///|
fn is_prepared_node_empty(node : PreparedStyleNode) -> Bool {
  node.declarations == "" &&
  node.keyframes is None &&
  node.animation is None &&
  node.nested.is_empty()
}

///|
fn prepare_style_node(decls : Array[StyleDecl]) -> PreparedStyleNode {
  let decl_lines : Array[String] = []
  let keyframes_ref : Ref[String?] = Ref(None)
  let animation_ref : Ref[String?] = Ref(None)
  let nested : Array[PreparedNested] = []
  collect_style_node(decls, decl_lines, keyframes_ref, animation_ref, nested)
  {
    declarations: join_strings(decl_lines, "\n"),
    keyframes: keyframes_ref.val,
    animation: animation_ref.val,
    nested,
  }
}

///|
fn write_hex4(buf : StringBuilder, n : Int32) -> Unit {
  let shifts : Array[Int32] = [12, 8, 4, 0]
  for sh in shifts {
    let d = (n >> sh) & 0xF
    let ch = if d < 10 {
      (48 + d).unsafe_to_char()
    } else {
      (87 + d).unsafe_to_char()
    }
    buf.write_char(ch)
  }
}

///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  let len = s.length()
  let mut seg_start : Int32 = 0
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(i)
    if cu == 34 || cu == 92 || cu < 32 {
      if i > seg_start {
        buf.write_stringview(s[seg_start:i])
      }
      if cu == 34 {
        buf.write_string("\\\"")
      } else if cu == 92 {
        buf.write_string("\\\\")
      } else if cu == 10 {
        buf.write_string("\\n")
      } else if cu == 13 {
        buf.write_string("\\r")
      } else if cu == 9 {
        buf.write_string("\\t")
      } else {
        buf.write_string("\\u")
        write_hex4(buf, cu.to_int())
      }
      seg_start = i + 1
    }
  }
  if seg_start < len {
    buf.write_stringview(s[seg_start:len])
  }
  buf.write_char('"')
}

///|
fn write_prepared_node_signature(
  buf : StringBuilder,
  node : PreparedStyleNode,
) -> Unit {
  buf.write_string("{\"declarations\":")
  write_json_string(buf, node.declarations)
  match node.keyframes {
    Some(kf) => {
      buf.write_string(",\"keyframes\":")
      write_json_string(buf, kf)
    }
    None => ()
  }
  match node.animation {
    Some(anim) => {
      buf.write_string(",\"animation\":")
      write_json_string(buf, anim)
    }
    None => ()
  }
  if !node.nested.is_empty() {
    buf.write_string(",\"nested\":[")
    let nlen = node.nested.length()
    for i = 0; i < nlen; i = i + 1 {
      if i > 0 {
        buf.write_char(',')
      }
      let item = node.nested[i]
      buf.write_string("{\"scope\":")
      match item.scope {
        NestedScope::AtRule(h) => write_json_string(buf, h)
        NestedScope::Selectors(parts) => {
          buf.write_char('[')
          let plen = parts.length()
          for j = 0; j < plen; j = j + 1 {
            if j > 0 {
              buf.write_char(',')
            }
            buf.write_char('[')
            let segs = parts[j]
            let slen = segs.length()
            for k = 0; k < slen; k = k + 1 {
              if k > 0 {
                buf.write_char(',')
              }
              write_json_string(buf, segs[k])
            }
            buf.write_char(']')
          }
          buf.write_char(']')
        }
      }
      buf.write_string(",\"node\":")
      write_prepared_node_signature(buf, item.node)
      buf.write_char('}')
    }
    buf.write_char(']')
  }
  buf.write_char('}')
}

///|
fn serialize_prepared_signature(node : PreparedStyleNode) -> String {
  let buf = StringBuilder()
  write_prepared_node_signature(buf, node)
  buf.to_string()
}

///|
fn replace_all_at_self(input : String, replacement : String) -> String {
  let len = input.length()
  if len < 5 {
    return input
  }
  let buf = StringBuilder()
  let mut seg_start : Int32 = 0
  let mut i : Int32 = 0
  let mut changed = false
  while i < len {
    if i + 5 <= len &&
      input.code_unit_at(i) == 64 && // '@'
      input.code_unit_at(i + 1) == 115 && // 's'
      input.code_unit_at(i + 2) == 101 && // 'e'
      input.code_unit_at(i + 3) == 108 && // 'l'
      input.code_unit_at(i + 4) == 102 {
      // 'f'
      if i > seg_start {
        buf.write_stringview(input[seg_start:i])
      }
      buf.write_string(replacement)
      changed = true
      i = i + 5
      seg_start = i
    } else {
      i = i + 1
    }
  }
  if !changed {
    return input
  }
  if seg_start < len {
    buf.write_stringview(input[seg_start:len])
  }
  buf.to_string()
}

///|
fn animation_identity_signature(
  selector : String,
  keyframes : String?,
  animation : String?,
) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  write_json_string(buf, selector)
  buf.write_char(',')
  match keyframes {
    Some(kf) => write_json_string(buf, kf)
    None => buf.write_string("null")
  }
  buf.write_char(',')
  match animation {
    Some(anim) => write_json_string(buf, anim)
    None => buf.write_string("null")
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn expand_nested_selectors(
  parent_selectors : Array[String],
  child_parts : Array[Array[String]],
) -> Array[String] {
  let result : Array[String] = []
  for parent in parent_selectors {
    for segments in child_parts {
      if segments.length() > 1 {
        result.push(join_strings(segments, parent))
      } else if segments.length() == 1 && segments[0] != "" {
        result.push(parent + " " + segments[0])
      }
    }
  }
  result
}

///|
fn render_style_node(
  selectors : Array[String],
  node : PreparedStyleNode,
  out : Array[String],
  direct_emitted : Ref[Bool]?,
) -> Unit {
  let selector = join_strings(selectors, ", ")
  if selector == "" {
    return
  }
  if node.declarations != "" {
    let rule = selector + " {\n" + node.declarations + "\n}"
    if is_acceptable_single_css_rule(rule) {
      out.push(rule)
      match direct_emitted {
        Some(flag) => flag.val = true
        None => ()
      }
    }
  }
  if node.keyframes is Some(_) || node.animation is Some(_) {
    let anim_sig = animation_identity_signature(
      selector,
      node.keyframes,
      node.animation,
    )
    let anim_name = "animation-" + hash_style_content(anim_sig)
    match node.keyframes {
      Some(kf) => {
        let kf_rule = "@keyframes " + anim_name + " {\n" + kf + "\n}"
        if is_acceptable_single_css_rule(kf_rule) {
          out.push(kf_rule)
        }
      }
      None => ()
    }
    match node.animation {
      Some(anim) => {
        let resolved = replace_all_at_self(anim, anim_name)
        let anim_rule = selector + " {\nanimation:" + resolved + ";\n}"
        if is_acceptable_single_css_rule(anim_rule) {
          out.push(anim_rule)
          match direct_emitted {
            Some(flag) => flag.val = true
            None => ()
          }
        }
      }
      None => ()
    }
  }
  for item in node.nested {
    match item.scope {
      NestedScope::Selectors(parts) => {
        let scoped = expand_nested_selectors(selectors, parts)
        if !scoped.is_empty() {
          render_style_node(scoped, item.node, out, None)
        }
      }
      NestedScope::AtRule(header) => {
        let inner_rules : Array[String] = []
        render_style_node(selectors, item.node, inner_rules, None)
        if !inner_rules.is_empty() {
          let at_block = header +
            " {\n" +
            join_strings(inner_rules, "\n") +
            "\n}"
          if is_acceptable_single_css_rule(at_block) {
            out.push(at_block)
          }
        }
      }
    }
  }
}

///|
/// Compiles a structured `Array[StyleDecl]` into a deterministic, content-addressed
/// `@core.StyleSheetEntry` usable directly in CSR (`ElementBuilder::style_sheet`)
/// and DOM-free isomorphic SSR (`@ssr.render_to_string`).
///
/// Returns `StyleSheetEntry::new("", "")` when all declarations are empty or
/// filtered out by the single-rule escape / RAWTEXT guard.
pub fn css(
  decls : Array[StyleDecl],
  order_tier~ : Int32 = 0,
) -> @core.StyleSheetEntry {
  let prepared = prepare_style_node(decls)
  if is_prepared_node_empty(prepared) {
    return @core.StyleSheetEntry::new("", "")
  }
  let signature = serialize_prepared_signature(prepared)
  let class_name = content_style_id(signature, order_tier~)
  let rules : Array[String] = []
  let direct_emitted = Ref(false)
  render_style_node(["." + class_name], prepared, rules, Some(direct_emitted))
  if rules.is_empty() {
    return @core.StyleSheetEntry::new("", "")
  }
  let css_text = join_strings(rules, "\n")
  let order_sub : Int32 = if direct_emitted.val { 0 } else { 1 }
  @core.StyleSheetEntry::new(
    class_name,
    css_text,
    order_tier~,
    order_sub~,
    order_key=signature,
  )
}

///|
/// Compiles an ordered array of style layers into `@core.StyleSheetEntry` values
/// with monotonically increasing `order_tier` (`0, 1, 2, ...`), ensuring later
/// layers deterministically override earlier layers in both SSR and CSR.
pub fn css_layers(
  layers : Array[Array[StyleDecl]],
) -> Array[@core.StyleSheetEntry] {
  let result : Array[@core.StyleSheetEntry] = []
  let len = layers.length()
  for i = 0; i < len; i = i + 1 {
    result.push(css(layers[i], order_tier=i))
  }
  result
}
