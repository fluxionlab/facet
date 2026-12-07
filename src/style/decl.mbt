///|
/// Strongly-typed, DOM-free style declaration AST for content-addressed `css(...)`.
#derive(Eq, Debug)
pub(all) enum StyleDecl {
  Empty
  Prop(String, String)
  PropList(String, Array[String])
  Nest(String, Array[StyleDecl])
  AtRule(String, Array[StyleDecl])
  Keyframes(Array[(String, Array[StyleDecl])])
  Group(Array[StyleDecl])
}

///|
fn is_ascii_ws(cu : UInt16) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13 || cu == 12
}

///|
fn trim_ascii(s : String) -> String {
  let len = s.length()
  let mut start = 0
  while start < len && is_ascii_ws(s.code_unit_at(start)) {
    start = start + 1
  }
  let mut end = len
  while end > start && is_ascii_ws(s.code_unit_at(end - 1)) {
    end = end - 1
  }
  if start == 0 && end == len {
    s
  } else if start >= end {
    ""
  } else {
    s[start:end].to_owned()
  }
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
fn has_ascii_prefix_ignore_case(s : String, prefix_lower : String) -> Bool {
  let plen = prefix_lower.length()
  if s.length() < plen {
    return false
  }
  for i = 0; i < plen; i = i + 1 {
    if ascii_lower_cu(s.code_unit_at(i)) != prefix_lower.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn normalize_double(value : Double) -> Double {
  if value == 0.0 {
    0.0
  } else {
    value
  }
}

///|
/// Declares a CSS property with a string value (camelCase, kebab-case, or `--custom`).
pub fn prop(name : String, value : String) -> StyleDecl {
  StyleDecl::Prop(name, value)
}

///|
/// Declares an optional CSS property (`None` emits nothing).
pub fn prop_opt(name : String, value : String?) -> StyleDecl {
  match value {
    Some(v) => StyleDecl::Prop(name, v)
    None => StyleDecl::Empty
  }
}

///|
/// Declares an integer CSS property, automatically appending `unit` (default `"px"`)
/// for dimensional properties via `@dom.format_css_int` while keeping unitless
/// properties (`opacity`, `zIndex`, `lineHeight`, `fontWeight`, etc.) bare.
pub fn prop_int(
  name : String,
  value : Int32,
  unit~ : String = "px",
) -> StyleDecl {
  if @dom.is_auto_unit_css_prop(name) && !@dom.is_css_unit_token(unit) {
    return StyleDecl::Empty
  }
  StyleDecl::Prop(name, @dom.format_css_int(name, value, unit~))
}

///|
/// Declares a floating-point CSS property with automatic unit suffixing via
/// `@dom.format_css_number`. Non-finite numbers (`NaN` / `Infinity`) are omitted.
pub fn prop_num(
  name : String,
  value : Double,
  unit~ : String = "px",
) -> StyleDecl {
  if value.is_nan() || value.is_inf() {
    return StyleDecl::Empty
  }
  if @dom.is_auto_unit_css_prop(name) && !@dom.is_css_unit_token(unit) {
    return StyleDecl::Empty
  }
  StyleDecl::Prop(
    name,
    @dom.format_css_number(name, normalize_double(value), unit~),
  )
}

///|
/// Declares a CSS property with an explicit dimension unit (e.g. `"rem"`, `"%"`,
/// `"ms"`, `"vh"`), validated against `@dom.is_css_unit_token`.
/// Non-finite values or unrecognized unit tokens are safely omitted.
pub fn prop_unit(name : String, value : Double, unit : String) -> StyleDecl {
  if value.is_nan() || value.is_inf() || !@dom.is_css_unit_token(unit) {
    return StyleDecl::Empty
  }
  StyleDecl::Prop(name, normalize_double(value).to_string() + unit)
}

///|
/// Declares an integer CSS property with an explicit validated dimension unit
/// (e.g. `prop_unit_int("width", 50, "%")`).
pub fn prop_unit_int(name : String, value : Int32, unit : String) -> StyleDecl {
  if !@dom.is_css_unit_token(unit) {
    return StyleDecl::Empty
  }
  StyleDecl::Prop(name, value.to_string() + unit)
}

///|
/// Declares a multi-value CSS property: comma-joined for `boxShadow`, `textShadow`,
/// `transition`, `animation`, `backgroundImage` (and kebab-case equivalents), and
/// space-joined for all other properties.
pub fn prop_list(name : String, values : Array[String]) -> StyleDecl {
  StyleDecl::PropList(name, values)
}

///|
/// Declares a nested selector block (e.g. `"&:hover"`, `"& > span"`, `"span"`,
/// `"&:hover, &:focus"`).
pub fn nest(selector : String, decls : Array[StyleDecl]) -> StyleDecl {
  StyleDecl::Nest(selector, decls)
}

///|
/// Declares an `@media` rule. Automatically prepends `"@media "` when omitted.
pub fn media(query : String, decls : Array[StyleDecl]) -> StyleDecl {
  let trimmed = trim_ascii(query)
  if trimmed == "" {
    return StyleDecl::Empty
  }
  let header = if has_ascii_prefix_ignore_case(trimmed, "@media") {
    let rest_idx = 6
    if trimmed.length() == rest_idx {
      return StyleDecl::Empty
    }
    let next_cu = trimmed.code_unit_at(rest_idx)
    if is_ascii_ws(next_cu) || next_cu == 40 {
      // whitespace or '('
      let rest = trim_ascii(trimmed[rest_idx:].to_owned())
      if rest == "" {
        return StyleDecl::Empty
      }
      "@media " + rest
    } else {
      "@media " + trimmed
    }
  } else {
    "@media " + trimmed
  }
  StyleDecl::AtRule(header, decls)
}

///|
/// Declares a general CSS at-rule block (e.g. `"@supports (display: grid)"`,
/// `"@container (min-width: 400px)"`). Automatically ensures a leading `"@"`.
pub fn at_rule(header : String, decls : Array[StyleDecl]) -> StyleDecl {
  let trimmed = trim_ascii(header)
  if trimmed == "" || trimmed == "@" {
    return StyleDecl::Empty
  }
  let normalized = if trimmed.code_unit_at(0) == 64 {
    // '@'
    trimmed
  } else {
    "@" + trimmed
  }
  StyleDecl::AtRule(normalized, decls)
}

///|
/// Declares `@keyframes` stops (`[("from", [...]), ("to", [...])]`).
/// Reference the generated deterministic animation name in `animation` via `@self`.
pub fn keyframes(frames : Array[(String, Array[StyleDecl])]) -> StyleDecl {
  StyleDecl::Keyframes(frames)
}

///|
/// Conditionally includes `decls` when `cond` is `true`; otherwise emits nothing.
pub fn when(cond : Bool, decls : Array[StyleDecl]) -> StyleDecl {
  if cond {
    StyleDecl::Group(decls)
  } else {
    StyleDecl::Empty
  }
}

///|
/// Flattens a group of declarations into the enclosing rule block.
pub fn group(decls : Array[StyleDecl]) -> StyleDecl {
  StyleDecl::Group(decls)
}
