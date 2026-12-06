///|
test "is_event_name strictly matches on + ASCII uppercase A..Z" {
  assert_true(@dom.is_event_name("onClick"))
  assert_true(@dom.is_event_name("onInput"))
  assert_true(@dom.is_event_name("onChange"))
  assert_true(@dom.is_event_name("onChangeCapture"))
  assert_true(@dom.is_event_name("onDoubleClick"))
  assert_true(@dom.is_event_name("onDoubleClickCapture"))
  assert_true(@dom.is_event_name("onKeyDown"))
  assert_true(@dom.is_event_name("onMouseEnter"))
  assert_true(@dom.is_event_name("onA"))
  assert_true(@dom.is_event_name("onZ"))

  // Ordinary attributes and malformed names must not be misclassified as events.
  assert_false(@dom.is_event_name(""))
  assert_false(@dom.is_event_name("o"))
  assert_false(@dom.is_event_name("on"))
  assert_false(@dom.is_event_name("once"))
  assert_false(@dom.is_event_name("online"))
  assert_false(@dom.is_event_name("onclick"))
  assert_false(@dom.is_event_name("oninput"))
  assert_false(@dom.is_event_name("on1"))
  assert_false(@dom.is_event_name("on_"))
  assert_false(@dom.is_event_name("on-"))
  assert_false(@dom.is_event_name("on@"))
  assert_false(@dom.is_event_name("on["))
  assert_false(@dom.is_event_name("OnClick"))
  assert_false(@dom.is_event_name("ONCLICK"))
  assert_false(@dom.is_event_name("click"))
  assert_false(@dom.is_event_name("data-onClick"))
}

///|
test "parse_event_spec resolves aliases, capture suffix, and boundary names" {
  assert_eq(
    @dom.parse_event_spec("onClick"),
    Some({ event_name: "click", source_key: "click", capture: false, }),
  )
  assert_eq(
    @dom.parse_event_spec("onClickCapture"),
    Some({ event_name: "click", source_key: "click", capture: true, }),
  )
  assert_eq(
    @dom.parse_event_spec("onChange"),
    Some({ event_name: "input", source_key: "change", capture: false, }),
  )
  assert_eq(
    @dom.parse_event_spec("onChangeCapture"),
    Some({ event_name: "input", source_key: "change", capture: true, }),
  )
  assert_eq(
    @dom.parse_event_spec("onDoubleClick"),
    Some({ event_name: "dblclick", source_key: "doubleclick", capture: false, }),
  )
  assert_eq(
    @dom.parse_event_spec("onDoubleClickCapture"),
    Some({ event_name: "dblclick", source_key: "doubleclick", capture: true, }),
  )
  assert_eq(
    @dom.parse_event_spec("onKeyDown"),
    Some({ event_name: "keydown", source_key: "keydown", capture: false, }),
  )
  // Edge case: "onCapture" has no event stem before "Capture", so it refers to event "capture".
  assert_eq(
    @dom.parse_event_spec("onCapture"),
    Some({ event_name: "capture", source_key: "capture", capture: false, }),
  )
  assert_eq(@dom.parse_event_spec("once"), None)
  assert_eq(@dom.parse_event_spec("online"), None)
  assert_eq(@dom.parse_event_spec("on"), None)
  assert_eq(@dom.parse_event_spec("onclick"), None)
  assert_eq(@dom.parse_event_spec(""), None)
}

///|
test "parse_explicit_event_spec handles both raw names and prop-style names" {
  assert_eq(@dom.parse_explicit_event_spec("click"), {
    event_name: "click",
    source_key: "click",
    capture: false,
  })
  assert_eq(@dom.parse_explicit_event_spec("change"), {
    event_name: "input",
    source_key: "change",
    capture: false,
  })
  assert_eq(@dom.parse_explicit_event_spec("doubleClick", capture=true), {
    event_name: "dblclick",
    source_key: "doubleclick",
    capture: true,
  })
  assert_eq(@dom.parse_explicit_event_spec("onChangeCapture"), {
    event_name: "input",
    source_key: "change",
    capture: true,
  })
  assert_eq(@dom.parse_explicit_event_spec("onClick", capture=true), {
    event_name: "click",
    source_key: "click",
    capture: true,
  })
  assert_eq(@dom.resolve_event_alias("change"), "input")
  assert_eq(@dom.resolve_event_alias("doubleclick"), "dblclick")
  assert_eq(@dom.resolve_event_alias("KeyDown"), "keydown")
}

///|
test "SVG tag classification, void tags, dash attrs, and xlink prefix" {
  assert_true(@dom.is_svg_only_tag("svg"))
  assert_true(@dom.is_svg_only_tag("g"))
  assert_true(@dom.is_svg_only_tag("path"))
  assert_true(@dom.is_svg_only_tag("circle"))
  assert_true(@dom.is_svg_only_tag("rect"))
  assert_true(@dom.is_svg_only_tag("line"))
  assert_true(@dom.is_svg_only_tag("polygon"))
  assert_true(@dom.is_svg_only_tag("polyline"))
  assert_true(@dom.is_svg_only_tag("defs"))
  assert_true(@dom.is_svg_only_tag("linearGradient"))
  assert_true(@dom.is_svg_only_tag("feGaussianBlur"))
  assert_true(@dom.is_svg_only_tag("foreignObject"))
  assert_true(@dom.is_svg_only_tag("text"))
  assert_true(@dom.is_svg_only_tag("tspan"))
  assert_true(@dom.is_svg_only_tag("use"))
  assert_true(@dom.is_svg_only_tag("clipPath"))

  // HTML tags and ambiguous tags stay on HTML path by default.
  assert_false(@dom.is_svg_only_tag("div"))
  assert_false(@dom.is_svg_only_tag("span"))
  assert_false(@dom.is_svg_only_tag("a"))
  assert_false(@dom.is_svg_only_tag("script"))
  assert_false(@dom.is_svg_only_tag("style"))
  assert_false(@dom.is_svg_only_tag("title"))
  assert_false(@dom.is_svg_only_tag("input"))
  assert_false(@dom.is_svg_only_tag("SVG"))
  assert_false(@dom.is_svg_only_tag(""))

  assert_true(@dom.is_void_html_tag("br"))
  assert_true(@dom.is_void_html_tag("img"))
  assert_true(@dom.is_void_html_tag("input"))
  assert_true(@dom.is_void_html_tag("HR"))
  assert_false(@dom.is_void_html_tag("div"))
  assert_false(@dom.is_void_html_tag("span"))
  assert_false(@dom.is_void_html_tag("svg"))

  assert_eq(@dom.normalize_svg_attr_name("strokeWidth"), "stroke-width")
  assert_eq(@dom.normalize_svg_attr_name("strokeLinecap"), "stroke-linecap")
  assert_eq(@dom.normalize_svg_attr_name("strokeLinejoin"), "stroke-linejoin")
  assert_eq(
    @dom.normalize_svg_attr_name("strokeMiterlimit"),
    "stroke-miterlimit",
  )
  assert_eq(
    @dom.normalize_svg_attr_name("strokeDashoffset"),
    "stroke-dashoffset",
  )
  assert_eq(@dom.normalize_svg_attr_name("strokeDasharray"), "stroke-dasharray")
  assert_eq(@dom.normalize_svg_attr_name("strokeOpacity"), "stroke-opacity")
  assert_eq(@dom.normalize_svg_attr_name("fillOpacity"), "fill-opacity")
  assert_eq(@dom.normalize_svg_attr_name("stopOpacity"), "stop-opacity")
  assert_eq(@dom.normalize_svg_attr_name("viewBox"), "viewBox")
  assert_eq(@dom.normalize_svg_attr_name("d"), "d")

  assert_eq(@dom.strip_xlink_prefix("xlink:href"), Some("href"))
  assert_eq(@dom.strip_xlink_prefix("xlinkHref"), Some("href"))
  assert_eq(@dom.strip_xlink_prefix("xlink:title"), Some("title"))
  assert_eq(@dom.strip_xlink_prefix("href"), None)
  assert_eq(@dom.strip_xlink_prefix("xlink:"), None)
  assert_eq(@dom.strip_xlink_prefix("xlink"), None)
  assert_eq(@dom.strip_xlink_prefix("xlinkhref"), None)
}

///|
test "boolean/optional text normalization and boolean attribute literal rules" {
  assert_eq(@dom.normalize_bool_text(true), "")
  assert_eq(@dom.normalize_bool_text(false), "")
  assert_eq(@dom.normalize_optional_text(Some("hello")), "hello")
  assert_eq(@dom.normalize_optional_text(None), "")

  assert_true(@dom.preserves_false_attr_literal("aria-expanded"))
  assert_true(@dom.preserves_false_attr_literal("aria-hidden"))
  assert_true(@dom.preserves_false_attr_literal("aria-checked"))
  assert_true(@dom.preserves_false_attr_literal("data-active"))
  assert_true(@dom.preserves_false_attr_literal("data-id"))
  assert_true(@dom.preserves_false_attr_literal("contenteditable"))
  assert_true(@dom.preserves_false_attr_literal("contentEditable"))
  assert_true(@dom.preserves_false_attr_literal("CONTENTEDITABLE"))
  assert_true(@dom.preserves_false_attr_literal("ARIA-label"))
  assert_true(@dom.preserves_false_attr_literal("DATA-x"))

  assert_false(@dom.preserves_false_attr_literal("disabled"))
  assert_false(@dom.preserves_false_attr_literal("hidden"))
  assert_false(@dom.preserves_false_attr_literal("readonly"))
  assert_false(@dom.preserves_false_attr_literal("checked"))
  assert_false(@dom.preserves_false_attr_literal("aria-"))
  assert_false(@dom.preserves_false_attr_literal("data-"))
  assert_false(@dom.preserves_false_attr_literal("aria"))
  assert_false(@dom.preserves_false_attr_literal("data"))
  assert_false(@dom.preserves_false_attr_literal(""))

  assert_true(@dom.is_attr_only_prop("list"))
  assert_true(@dom.is_attr_only_prop("type"))
  assert_true(@dom.is_attr_only_prop("form"))
  assert_false(@dom.is_attr_only_prop("id"))
  assert_false(@dom.is_attr_only_prop("name"))
  assert_false(@dom.is_attr_only_prop("value"))

  assert_true(@dom.is_class_attr("class"))
  assert_true(@dom.is_class_attr("className"))
  assert_false(@dom.is_class_attr("classList"))
}

///|
test "CSS auto-unit table, formatting, kebab-case, and unit token checks" {
  assert_true(@dom.is_auto_unit_css_prop("width"))
  assert_true(@dom.is_auto_unit_css_prop("height"))
  assert_true(@dom.is_auto_unit_css_prop("top"))
  assert_true(@dom.is_auto_unit_css_prop("marginTop"))
  assert_true(@dom.is_auto_unit_css_prop("margin-top"))
  assert_true(@dom.is_auto_unit_css_prop("paddingLeft"))
  assert_true(@dom.is_auto_unit_css_prop("padding-left"))
  assert_true(@dom.is_auto_unit_css_prop("borderTopWidth"))
  assert_true(@dom.is_auto_unit_css_prop("border-top-width"))
  assert_true(@dom.is_auto_unit_css_prop("outlineWidth"))
  assert_true(@dom.is_auto_unit_css_prop("borderRadius"))
  assert_true(@dom.is_auto_unit_css_prop("border-radius"))
  assert_true(@dom.is_auto_unit_css_prop("fontSize"))
  assert_true(@dom.is_auto_unit_css_prop("font-size"))
  assert_true(@dom.is_auto_unit_css_prop("gap"))
  assert_true(@dom.is_auto_unit_css_prop("flexBasis"))
  assert_true(@dom.is_auto_unit_css_prop("flex-basis"))
  assert_true(@dom.is_auto_unit_css_prop("columnGap"))
  assert_true(@dom.is_auto_unit_css_prop("row-gap"))
  assert_true(@dom.is_auto_unit_css_prop("minWidth"))
  assert_true(@dom.is_auto_unit_css_prop("max-height"))

  // Unitless and non-length properties must not get auto units.
  assert_false(@dom.is_auto_unit_css_prop("opacity"))
  assert_false(@dom.is_auto_unit_css_prop("zIndex"))
  assert_false(@dom.is_auto_unit_css_prop("z-index"))
  assert_false(@dom.is_auto_unit_css_prop("flex"))
  assert_false(@dom.is_auto_unit_css_prop("flexGrow"))
  assert_false(@dom.is_auto_unit_css_prop("flex-shrink"))
  assert_false(@dom.is_auto_unit_css_prop("fontWeight"))
  assert_false(@dom.is_auto_unit_css_prop("lineHeight"))
  assert_false(@dom.is_auto_unit_css_prop("order"))
  assert_false(@dom.is_auto_unit_css_prop("color"))
  assert_false(@dom.is_auto_unit_css_prop("--custom-width"))

  assert_eq(@dom.format_css_int("width", 120), "120px")
  assert_eq(@dom.format_css_int("fontSize", 2, unit="rem"), "2rem")
  assert_eq(@dom.format_css_int("opacity", 1), "1")
  assert_eq(@dom.format_css_int("zIndex", 10), "10")
  assert_eq(@dom.format_css_number("paddingTop", 12.5), "12.5px")
  assert_eq(@dom.format_css_number("opacity", 0.5), "0.5")

  assert_true(@dom.is_custom_css_prop("--brand-color"))
  assert_false(@dom.is_custom_css_prop("-webkit-transform"))
  assert_eq(@dom.camel_to_kebab_css_prop("backgroundColor"), "background-color")
  assert_eq(
    @dom.camel_to_kebab_css_prop("borderTopLeftRadius"),
    "border-top-left-radius",
  )
  assert_eq(@dom.camel_to_kebab_css_prop("--myAccentColor"), "--myAccentColor")
  assert_eq(@dom.camel_to_kebab_css_prop("color"), "color")

  assert_true(@dom.is_css_unit_token("px"))
  assert_true(@dom.is_css_unit_token("rem"))
  assert_true(@dom.is_css_unit_token("EM"))
  assert_true(@dom.is_css_unit_token("%"))
  assert_true(@dom.is_css_unit_token("vh"))
  assert_true(@dom.is_css_unit_token("dvh"))
  assert_true(@dom.is_css_unit_token("cqw"))
  assert_true(@dom.is_css_unit_token("ms"))
  assert_true(@dom.is_css_unit_token("deg"))
  assert_false(@dom.is_css_unit_token("auto"))
  assert_false(@dom.is_css_unit_token("none"))
  assert_false(@dom.is_css_unit_token("solid"))
  assert_false(@dom.is_css_unit_token(""))
}

///|
test "DomNode null sentinel works identically across all backends" {
  let n = @dom.DomNode::null_handle()
  assert_true(n.is_null())
  assert_eq(n.node_type(), 0)
  assert_false(n.is_connected())
  assert_true(n.as_element() is None)
  assert_true(n.as_text() is None)
  assert_true(n.as_comment() is None)
}

///|
test "exhaustive check of SVG-only tag table and auto-unit CSS table" {
  let svg_tags = [
    "animate", "animateMotion", "animateTransform", "circle", "clipPath", "defs",
    "desc", "ellipse", "feBlend", "feColorMatrix", "feComponentTransfer", "feComposite",
    "feConvolveMatrix", "feDiffuseLighting", "feDisplacementMap", "feDistantLight",
    "feDropShadow", "feFlood", "feFuncA", "feFuncB", "feFuncG", "feFuncR", "feGaussianBlur",
    "feImage", "feMerge", "feMergeNode", "feMorphology", "feOffset", "fePointLight",
    "feSpecularLighting", "feSpotLight", "feTile", "feTurbulence", "filter", "foreignObject",
    "g", "image", "line", "linearGradient", "marker", "mask", "metadata", "mpath",
    "path", "pattern", "polygon", "polyline", "radialGradient", "rect", "set", "stop",
    "svg", "switch", "symbol", "text", "textPath", "tspan", "use", "view",
  ]
  for tag in svg_tags {
    assert_true(@dom.is_svg_only_tag(tag))
  }

  let auto_unit_props = [
    "width", "height", "top", "left", "right", "bottom", "margin", "marginTop", "marginRight",
    "marginBottom", "marginLeft", "padding", "paddingTop", "paddingRight", "paddingBottom",
    "paddingLeft", "borderWidth", "borderTopWidth", "borderRightWidth", "borderBottomWidth",
    "borderLeftWidth", "outlineWidth", "borderRadius", "fontSize", "letterSpacing",
    "wordSpacing", "textIndent", "maxWidth", "maxHeight", "minHeight", "minWidth",
    "gap", "flexBasis", "columnGap", "rowGap", "columnWidth",
  ]
  for prop in auto_unit_props {
    assert_true(@dom.is_auto_unit_css_prop(prop))
    assert_true(@dom.is_auto_unit_css_prop(@dom.camel_to_kebab_css_prop(prop)))
  }

  assert_eq(
    @dom.camel_to_kebab_css_prop("WebkitTransform"),
    "-webkit-transform",
  )
  assert_eq(@dom.camel_to_kebab_css_prop(""), "")
}

///|
test "resolve_smart_attr_action routes HTML and SVG attributes consistently" {
  // SVG class & className (Some / None) must route through class attribute, never literal "className"
  assert_eq(
    @dom.resolve_smart_attr_action("className", Some("svg-cls"), true),
    @dom.SmartAttrAction::SetClass("svg-cls", true),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("class", Some("svg-cls"), true),
    @dom.SmartAttrAction::SetClass("svg-cls", true),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("className", None, true),
    @dom.SmartAttrAction::RemoveSvgClass,
  )
  assert_eq(
    @dom.resolve_smart_attr_action("class", None, true),
    @dom.SmartAttrAction::RemoveSvgClass,
  )
  assert_not_eq(
    @dom.resolve_smart_attr_action("className", Some("svg-cls"), true),
    @dom.SmartAttrAction::SetAttr("className", "svg-cls"),
  )

  // HTML class & className (Some / None)
  assert_eq(
    @dom.resolve_smart_attr_action("className", Some("box"), false),
    @dom.SmartAttrAction::SetClass("box", false),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("class", Some("box"), false),
    @dom.SmartAttrAction::SetClass("box", false),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("className", None, false),
    @dom.SmartAttrAction::SetClass("", false),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("class", None, false),
    @dom.SmartAttrAction::SetClass("", false),
  )

  // SVG xlink:* namespace attributes
  assert_eq(
    @dom.resolve_smart_attr_action("xlink:href", Some("#icon"), true),
    @dom.SmartAttrAction::SetAttrNS(@dom.XLINK_NAMESPACE, "href", "#icon"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("xlinkHref", Some("#icon"), true),
    @dom.SmartAttrAction::SetAttrNS(@dom.XLINK_NAMESPACE, "href", "#icon"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("xlink:href", None, true),
    @dom.SmartAttrAction::RemoveAttrNS(@dom.XLINK_NAMESPACE, "href"),
  )

  // SVG dash presentation & standard SVG attributes
  assert_eq(
    @dom.resolve_smart_attr_action("strokeWidth", Some("2"), true),
    @dom.SmartAttrAction::SetAttr("stroke-width", "2"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("strokeWidth", None, true),
    @dom.SmartAttrAction::RemoveAttr("stroke-width"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("viewBox", Some("0 0 10 10"), true),
    @dom.SmartAttrAction::SetAttr("viewBox", "0 0 10 10"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("value", Some("v"), true),
    @dom.SmartAttrAction::SetAttr("value", "v"),
  )

  // HTML value, dangerouslySetInnerHTML, attr-only props (list/type/form), and ordinary props
  assert_eq(
    @dom.resolve_smart_attr_action("value", Some("hello"), false),
    @dom.SmartAttrAction::SetInputValue(Some("hello")),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("value", None, false),
    @dom.SmartAttrAction::SetInputValue(None),
  )
  assert_eq(
    @dom.resolve_smart_attr_action(
      "dangerouslySetInnerHTML",
      Some("<b>hi</b>"),
      false,
    ),
    @dom.SmartAttrAction::SetInnerHtml("<b>hi</b>"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("dangerouslySetInnerHTML", None, false),
    @dom.SmartAttrAction::SetInnerHtml(""),
  )
  for attr_only in ["list", "type", "form"] {
    assert_eq(
      @dom.resolve_smart_attr_action(attr_only, Some("x"), false),
      @dom.SmartAttrAction::SetAttrOnlyProp(attr_only, "x"),
    )
    assert_eq(
      @dom.resolve_smart_attr_action(attr_only, None, false),
      @dom.SmartAttrAction::RemoveAttr(attr_only),
    )
  }
  assert_eq(
    @dom.resolve_smart_attr_action("id", Some("app"), false),
    @dom.SmartAttrAction::SetHtmlPropOrAttr("id", "app"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("id", None, false),
    @dom.SmartAttrAction::RemoveHtmlPropOrAttr("id"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("data-test", Some("1"), false),
    @dom.SmartAttrAction::SetHtmlPropOrAttr("data-test", "1"),
  )
  assert_eq(
    @dom.resolve_smart_attr_action("data-test", None, false),
    @dom.SmartAttrAction::RemoveHtmlPropOrAttr("data-test"),
  )
}
