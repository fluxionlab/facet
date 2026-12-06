///|
/// XML namespace for SVG elements.
pub const SVG_NAMESPACE : String = "http://www.w3.org/2000/svg"

///|
/// XML namespace for SVG `xlink:*` attributes.
pub const XLINK_NAMESPACE : String = "http://www.w3.org/1999/xlink"

///|
/// Parsed event specification returned by `parse_event_spec` / `resolve_event_spec`.
#derive(Eq, Debug)
pub(all) struct EventSpec {
  /// Final DOM event type after alias resolution (e.g. `"input"`, `"dblclick"`, `"click"`).
  event_name : String
  /// Lowercased event key prior to alias resolution (e.g. `"change"`, `"doubleclick"`, `"click"`).
  source_key : String
  /// Whether the event listener uses the capture phase (`*Capture` suffix).
  capture : Bool
}

///|
/// Single-source-of-truth attribute dispatch plan produced by `resolve_smart_attr_action`
/// and executed by `DomElement::set_smart_attribute`.
#derive(Eq, Debug)
pub(all) enum SmartAttrAction {
  SetClass(String, Bool)
  RemoveSvgClass
  SetAttrNS(String, String, String)
  RemoveAttrNS(String, String)
  SetAttr(String, String)
  RemoveAttr(String)
  SetAttrOnlyProp(String, String)
  SetInputValue(String?)
  SetInnerHtml(String)
  SetHtmlPropOrAttr(String, String)
  RemoveHtmlPropOrAttr(String)
}

///|
/// Pure, target-independent attribute routing table shared across HTML and SVG elements.
pub fn resolve_smart_attr_action(
  name : String,
  value : String?,
  is_svg : Bool,
) -> SmartAttrAction {
  if is_class_attr(name) {
    if is_svg {
      match value {
        Some(v) => return SetClass(v, true)
        None => return RemoveSvgClass
      }
    } else {
      return SetClass(normalize_optional_text(value), false)
    }
  }
  if is_svg {
    match strip_xlink_prefix(name) {
      Some(local_name) =>
        match value {
          Some(v) => SetAttrNS(XLINK_NAMESPACE, local_name, v)
          None => RemoveAttrNS(XLINK_NAMESPACE, local_name)
        }
      None => {
        let attr_name = normalize_svg_attr_name(name)
        match value {
          Some(v) => SetAttr(attr_name, v)
          None => RemoveAttr(attr_name)
        }
      }
    }
  } else if name == "value" {
    SetInputValue(value)
  } else if name == "dangerouslySetInnerHTML" {
    SetInnerHtml(normalize_optional_text(value))
  } else if is_attr_only_prop(name) {
    match value {
      Some(v) => SetAttrOnlyProp(name, v)
      None => RemoveAttr(name)
    }
  } else {
    match value {
      Some(v) => SetHtmlPropOrAttr(name, v)
      None => RemoveHtmlPropOrAttr(name)
    }
  }
}

///|
fn is_ascii_upper(cu : UInt16) -> Bool {
  cu >= 65 && cu <= 90
}

///|
fn to_ascii_lower_char(cu : UInt16) -> Char {
  if is_ascii_upper(cu) {
    (cu.to_int() + 32).unsafe_to_char()
  } else {
    cu.to_int().unsafe_to_char()
  }
}

///|
fn ascii_to_lower(s : String) -> String {
  let len = s.length()
  let mut has_upper = false
  for i = 0; i < len; i = i + 1 {
    if is_ascii_upper(s.code_unit_at(i)) {
      has_upper = true
      break
    }
  }
  if !has_upper {
    return s
  }
  let buf = StringBuilder(capacity=len)
  for i = 0; i < len; i = i + 1 {
    buf.write_char(to_ascii_lower_char(s.code_unit_at(i)))
  }
  buf.to_string()
}

///|
/// Single-source-of-truth event property predicate.
///
/// Strictly matches `on` + ASCII uppercase `A..Z` (e.g. `onClick`, `onChangeCapture`),
/// never misclassifying ordinary attributes such as `once`, `online`, `on`, or `onclick`.
pub fn is_event_name(name : String) -> Bool {
  if name.length() < 3 {
    return false
  }
  name.code_unit_at(0) == 111 && // 'o'
  name.code_unit_at(1) == 110 && // 'n'
  is_ascii_upper(name.code_unit_at(2))
}

///|
/// Resolves framework event aliases to real DOM event types:
/// - `change` -> `input`
/// - `doubleclick` -> `dblclick`
/// - all other names -> lowercased input as-is
pub fn resolve_event_alias(raw_name : String) -> String {
  let lowered = ascii_to_lower(raw_name)
  match lowered {
    "change" => "input"
    "doubleclick" => "dblclick"
    _ => lowered
  }
}

///|
/// Parses an event prop name (such as `"onClick"`, `"onChangeCapture"`, `"onDoubleClick"`)
/// into its normalized DOM `EventSpec`. Returns `None` if `name` does not satisfy `is_event_name`.
pub fn parse_event_spec(name : String) -> EventSpec? {
  if !is_event_name(name) {
    return None
  }
  let len = name.length()
  let capture = len > 9 && name.has_suffix("Capture")
  let end = if capture { len - 7 } else { len }
  let buf = StringBuilder(capacity=end - 2)
  for i = 2; i < end; i = i + 1 {
    buf.write_char(to_ascii_lower_char(name.code_unit_at(i)))
  }
  let source_key = buf.to_string()
  let event_name = resolve_event_alias(source_key)
  Some({ event_name, source_key, capture, })
}

///|
/// Parses an explicit event name passed to `.on(name, handler)` (accepting either
/// prop-style `"onClick"` / `"onChangeCapture"` or raw DOM/alias names like `"click"` / `"change"`).
pub fn parse_explicit_event_spec(
  name : String,
  capture~ : Bool = false,
) -> EventSpec {
  match parse_event_spec(name) {
    Some(spec) =>
      if capture && !spec.capture {
        { ..spec, capture: true, }
      } else {
        spec
      }
    None => {
      let source_key = ascii_to_lower(name)
      let event_name = resolve_event_alias(source_key)
      { event_name, source_key, capture, }
    }
  }
}

///|
/// Single-source-of-truth SVG-only tag table.
///
/// Tags that exist only in SVG are created in `SVG_NAMESPACE` automatically.
/// Ambiguous HTML/SVG tags (`a`, `script`, `style`, `title`) deliberately return `false`
/// and default to HTML unless created via explicit SVG builders.
pub fn is_svg_only_tag(tag : String) -> Bool {
  match tag {
    "animate"
    | "animateMotion"
    | "animateTransform"
    | "circle"
    | "clipPath"
    | "defs"
    | "desc"
    | "ellipse"
    | "feBlend"
    | "feColorMatrix"
    | "feComponentTransfer"
    | "feComposite"
    | "feConvolveMatrix"
    | "feDiffuseLighting"
    | "feDisplacementMap"
    | "feDistantLight"
    | "feDropShadow"
    | "feFlood"
    | "feFuncA"
    | "feFuncB"
    | "feFuncG"
    | "feFuncR"
    | "feGaussianBlur"
    | "feImage"
    | "feMerge"
    | "feMergeNode"
    | "feMorphology"
    | "feOffset"
    | "fePointLight"
    | "feSpecularLighting"
    | "feSpotLight"
    | "feTile"
    | "feTurbulence"
    | "filter"
    | "foreignObject"
    | "g"
    | "image"
    | "line"
    | "linearGradient"
    | "marker"
    | "mask"
    | "metadata"
    | "mpath"
    | "path"
    | "pattern"
    | "polygon"
    | "polyline"
    | "radialGradient"
    | "rect"
    | "set"
    | "stop"
    | "svg"
    | "switch"
    | "symbol"
    | "text"
    | "textPath"
    | "tspan"
    | "use"
    | "view" => true
    _ => false
  }
}

///|
/// HTML void elements (self-closing with no end tag in HTML serialization).
pub fn is_void_html_tag(tag : String) -> Bool {
  match ascii_to_lower(tag) {
    "area"
    | "base"
    | "br"
    | "col"
    | "embed"
    | "hr"
    | "img"
    | "input"
    | "link"
    | "meta"
    | "param"
    | "source"
    | "track"
    | "wbr" => true
    _ => false
  }
}

///|
/// Normalizes camelCase SVG presentation attributes that must be kebab-cased on SVG elements.
pub fn normalize_svg_attr_name(name : String) -> String {
  match name {
    "strokeWidth" => "stroke-width"
    "strokeLinecap" => "stroke-linecap"
    "strokeLinejoin" => "stroke-linejoin"
    "strokeMiterlimit" => "stroke-miterlimit"
    "strokeDashoffset" => "stroke-dashoffset"
    "strokeDasharray" => "stroke-dasharray"
    "strokeOpacity" => "stroke-opacity"
    "fillOpacity" => "fill-opacity"
    "stopOpacity" => "stop-opacity"
    _ => name
  }
}

///|
/// Extracts the local attribute name for SVG `xlink:*` attributes (`xlink:href` / `xlinkHref` -> `Some("href")`).
pub fn strip_xlink_prefix(name : String) -> String? {
  if name.has_prefix("xlink:") && name.length() > 6 {
    let rest = name[6:].to_owned()
    Some(ascii_to_lower(rest))
  } else if name.has_prefix("xlink") &&
    name.length() > 5 &&
    is_ascii_upper(name.code_unit_at(5)) {
    let rest = name[5:].to_owned()
    Some(ascii_to_lower(rest))
  } else {
    None
  }
}

///|
/// Single-source-of-truth boolean text normalization:
/// booleans render as the empty string `""`, never `"true"` or `"false"`.
pub fn normalize_bool_text(_value : Bool) -> String {
  ""
}

///|
/// Single-source-of-truth optional text normalization (`None` -> `""`).
pub fn normalize_optional_text(value : String?) -> String {
  match value {
    Some(s) => s
    None => ""
  }
}

///|
/// Returns `true` for HTML attributes where boolean `false` is semantically meaningful
/// and must be serialized as the literal `"false"` rather than removing the attribute:
/// `aria-*`, `data-*`, and `contenteditable` (case-insensitive).
pub fn preserves_false_attr_literal(name : String) -> Bool {
  let len = name.length()
  if len == 0 {
    return false
  }
  if name.has_prefix("aria-") && len > 5 {
    return true
  }
  if name.has_prefix("data-") && len > 5 {
    return true
  }
  let lowered = ascii_to_lower(name)
  if lowered == "contenteditable" {
    return true
  }
  (lowered.has_prefix("aria-") && len > 5) ||
  (lowered.has_prefix("data-") && len > 5)
}

///|
/// Attributes whose matching DOM properties are read-only or behave specially,
/// so they must always be written via `setAttribute` rather than JS property assignment.
pub fn is_attr_only_prop(name : String) -> Bool {
  name == "list" || name == "type" || name == "form"
}

///|
/// Returns `true` if `name` denotes the element class attribute (`"class"` or `"className"`).
pub fn is_class_attr(name : String) -> Bool {
  name == "class" || name == "className"
}

///|
/// Returns `true` if `name` is a CSS custom property (`--*`).
pub fn is_custom_css_prop(name : String) -> Bool {
  name.has_prefix("--")
}

///|
/// Converts a camelCase CSS property name to kebab-case (`backgroundColor` -> `background-color`).
/// CSS custom properties (`--*`) are returned unchanged.
pub fn camel_to_kebab_css_prop(name : String) -> String {
  if is_custom_css_prop(name) {
    return name
  }
  let len = name.length()
  let mut has_upper = false
  for i = 0; i < len; i = i + 1 {
    if is_ascii_upper(name.code_unit_at(i)) {
      has_upper = true
      break
    }
  }
  if !has_upper {
    return name
  }
  let buf = StringBuilder(capacity=len + 4)
  for i = 0; i < len; i = i + 1 {
    let cu = name.code_unit_at(i)
    if is_ascii_upper(cu) {
      buf.write_char('-')
      buf.write_char(to_ascii_lower_char(cu))
    } else {
      buf.write_char(cu.to_int().unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
/// Single-source-of-truth CSS property table that receives automatic unit suffixing
/// (default `"px"`) for numeric values. Accepts both camelCase and kebab-case property names.
pub fn is_auto_unit_css_prop(name : String) -> Bool {
  match name {
    "width"
    | "height"
    | "top"
    | "left"
    | "right"
    | "bottom"
    | "margin"
    | "marginTop"
    | "margin-top"
    | "marginRight"
    | "margin-right"
    | "marginBottom"
    | "margin-bottom"
    | "marginLeft"
    | "margin-left"
    | "padding"
    | "paddingTop"
    | "padding-top"
    | "paddingRight"
    | "padding-right"
    | "paddingBottom"
    | "padding-bottom"
    | "paddingLeft"
    | "padding-left"
    | "borderWidth"
    | "border-width"
    | "borderTopWidth"
    | "border-top-width"
    | "borderRightWidth"
    | "border-right-width"
    | "borderBottomWidth"
    | "border-bottom-width"
    | "borderLeftWidth"
    | "border-left-width"
    | "outlineWidth"
    | "outline-width"
    | "borderRadius"
    | "border-radius"
    | "fontSize"
    | "font-size"
    | "letterSpacing"
    | "letter-spacing"
    | "wordSpacing"
    | "word-spacing"
    | "textIndent"
    | "text-indent"
    | "maxWidth"
    | "max-width"
    | "maxHeight"
    | "max-height"
    | "minHeight"
    | "min-height"
    | "minWidth"
    | "min-width"
    | "gap"
    | "flexBasis"
    | "flex-basis"
    | "columnGap"
    | "column-gap"
    | "rowGap"
    | "row-gap"
    | "columnWidth"
    | "column-width" => true
    _ => false
  }
}

///|
/// Formats an integer CSS value, appending `unit` (default `"px"`) when `prop` is in `is_auto_unit_css_prop`.
pub fn format_css_int(
  prop : String,
  value : Int32,
  unit~ : String = "px",
) -> String {
  if is_auto_unit_css_prop(prop) {
    value.to_string() + unit
  } else {
    value.to_string()
  }
}

///|
/// Formats a floating-point CSS value, appending `unit` (default `"px"`) when `prop` is in `is_auto_unit_css_prop`.
pub fn format_css_number(
  prop : String,
  value : Double,
  unit~ : String = "px",
) -> String {
  if is_auto_unit_css_prop(prop) {
    value.to_string() + unit
  } else {
    value.to_string()
  }
}

///|
/// Returns `true` if `token` is a recognized CSS dimension unit (case-insensitive).
pub fn is_css_unit_token(token : String) -> Bool {
  match ascii_to_lower(token) {
    "px"
    | "em"
    | "rem"
    | "%"
    | "vw"
    | "vh"
    | "vmin"
    | "vmax"
    | "pt"
    | "pc"
    | "in"
    | "cm"
    | "mm"
    | "q"
    | "ex"
    | "ch"
    | "ic"
    | "cap"
    | "lh"
    | "rlh"
    | "fr"
    | "s"
    | "ms"
    | "deg"
    | "rad"
    | "grad"
    | "turn"
    | "dpi"
    | "dpcm"
    | "dppx"
    | "cqw"
    | "cqh"
    | "cqi"
    | "cqb"
    | "cqmin"
    | "cqmax"
    | "svw"
    | "svh"
    | "lvw"
    | "lvh"
    | "dvw"
    | "dvh" => true
    _ => false
  }
}
