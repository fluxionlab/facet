///|
test "cyrb53 matches all 6 untruncated golden vectors across all backends" {
  // Exact vectors from docs/facet-content-style/reference/cyrb53-vectors.json
  let v1 = ""
  assert_eq(v1.length(), 0)
  assert_eq(@style.hash_style_content_u64(v1), 0xbdcb81aee8d83UL)
  assert_eq(@style.hash_style_content(v1), "wvjl67o803")

  let v2 = "color:red;"
  assert_eq(v2.length(), 10)
  assert_eq(@style.hash_style_content_u64(v2), 0x1db78f90416612UL)
  assert_eq(@style.hash_style_content(v2), "2ad04wl20wi")

  let v3 = "color:rgb(1, 2, 3);\n&:hover{opacity:0.5;}"
  assert_eq(v3.length(), 41)
  assert_eq(@style.hash_style_content_u64(v3), 0x15989d862cada5UL)
  assert_eq(@style.hash_style_content(v3), "1nuqvj0qs9x")

  let v4 = "@media (min-width: 640px){display:grid;gap:12px;}"
  assert_eq(v4.length(), 49)
  assert_eq(@style.hash_style_content_u64(v4), 0xfe06fb5731254UL)
  assert_eq(@style.hash_style_content(v4), "1803a1fvrys")

  let v5 = "content:\"你好🚀\";"
  assert_eq(v5.length(), 15)
  assert_eq(@style.hash_style_content_u64(v5), 0xce6922bdd7d3bUL)
  assert_eq(@style.hash_style_content(v5), "zr5p8cjo6z")

  let buf6 = StringBuilder(capacity=256)
  for _i = 0; _i < 256; _i = _i + 1 {
    buf6.write_char('a')
  }
  let v6 = buf6.to_string()
  assert_eq(v6.length(), 256)
  assert_eq(@style.hash_style_content_u64(v6), 0xa4998ec69b176UL)
  assert_eq(@style.hash_style_content(v6), "sifgus5s3a")

  // content_style_id tier formatting (default 0, positive, negative, Int32::min_value)
  assert_eq(@style.content_style_id(v2), "axs-2ad04wl20wiF0")
  assert_eq(@style.content_style_id(v2, order_tier=2), "axs-2ad04wl20wiF2")
  assert_eq(@style.content_style_id(v2, order_tier=-1), "axs-2ad04wl20wiF_1")
  assert_eq(
    @style.content_style_id(v2, order_tier=-2147483648),
    "axs-2ad04wl20wiF_2147483648",
  )
}

///|
test "css handles basic props, camelCase, custom props, auto-units, unitless props, prop_unit, and prop_list" {
  let entry = @style.css([
    @style.prop("backgroundColor", "rgb(1, 2, 3)"),
    @style.prop("--myAccent", "#09f"),
    @style.prop_opt("borderColor", Some("red")),
    @style.prop_opt("outlineColor", None),
    @style.prop_opt("color", Some("")),
    @style.prop("", "ignored"),
    @style.prop_int("width", 120),
    @style.prop_int("marginTop", -8),
    @style.prop_int("fontSize", 2, unit="rem"),
    @style.prop_int("zIndex", 10),
    @style.prop_int("fontWeight", 700),
    @style.prop_num("paddingLeft", 12.5),
    @style.prop_num("opacity", 0.5),
    @style.prop_num("lineHeight", 1.5),
    @style.prop_num("marginBottom", -0.0),
    @style.prop_num("top", 0.0 / 0.0),
    @style.prop_unit("minHeight", 50.5, "vh"),
    @style.prop_unit_int("maxWidth", 80, "%"),
    @style.prop_unit("height", 10.0, "not-a-unit"),
    @style.prop_unit_int("left", 10, "px}body{color:red"),
    @style.prop_int("right", 10, unit="badunit"),
    @style.prop_list("boxShadow", ["0 1px 2px black", "", "0 4px 8px gray"]),
    @style.prop_list("margin", ["8px", "16px"]),
    @style.prop_list("padding", ["", ""]),
    @style.when(true, [@style.prop("display", "flex")]),
    @style.when(false, [@style.prop("display", "none")]),
    @style.group([@style.prop("cursor", "pointer")]),
  ])

  assert_true(entry.class_name.has_prefix("axs-"))
  assert_true(entry.class_name.has_suffix("F0"))
  assert_eq(entry.order_tier, 0)
  assert_eq(entry.order_sub, 0)

  let expected_css = "." +
    entry.class_name +
    " {\n" +
    "background-color:rgb(1, 2, 3);\n" +
    "--myAccent:#09f;\n" +
    "border-color:red;\n" +
    "width:120px;\n" +
    "margin-top:-8px;\n" +
    "font-size:2rem;\n" +
    "z-index:10;\n" +
    "font-weight:700;\n" +
    "padding-left:12.5px;\n" +
    "opacity:0.5;\n" +
    "line-height:1.5;\n" +
    "margin-bottom:0px;\n" +
    "min-height:50.5vh;\n" +
    "max-width:80%;\n" +
    "box-shadow:0 1px 2px black,0 4px 8px gray;\n" +
    "margin:8px 16px;\n" +
    "display:flex;\n" +
    "cursor:pointer;\n" +
    "}"
  assert_eq(entry.css_text, expected_css)
}

///|
test "css preserves BMP CJK and astral emoji surrogate pairs identically across backends" {
  let entry = @style.css([
    @style.prop("content", "\"你好🚀\""),
    @style.nest("&::after", [@style.prop("content", "\"🎉完成\"")]),
  ])
  assert_eq(entry.class_name, "axs-1uw2kmyhrffF0")
  assert_eq(
    entry.css_text,
    ".axs-1uw2kmyhrffF0 {\ncontent:\"你好🚀\";\n}\n.axs-1uw2kmyhrffF0::after {\ncontent:\"🎉完成\";\n}",
  )
}

///|
test "css formats integer-valued and fractional doubles identically across all backends and supports all multi-value list properties" {
  let entry = @style.css([
    @style.prop_num("opacity", 0.0),
    @style.prop_num("flexGrow", 1.0),
    @style.prop_num("width", 100.0),
    @style.prop_num("marginLeft", -3.25),
    @style.prop_unit("fontSize", 2.0, "rem"),
    @style.prop_unit("borderRadius", 0.0, "%"),
    @style.prop_list("textShadow", ["0 1px 0 #fff", "0 2px 2px #000"]),
    @style.prop_list("transition", ["color 0.2s", "opacity 0.3s"]),
    @style.prop_list("backgroundImage", [
      "linear-gradient(red, blue)", "url(a.png)",
    ]),
    @style.prop_list("box-shadow", ["0 0 1px #000", "inset 0 0 2px #333"]),
    @style.prop_list("transform", ["translateX(4px)", "scale(1.1)"]),
  ])
  let cls = "." + entry.class_name
  assert_eq(
    entry.css_text,
    cls +
    " {\n" +
    "opacity:0;\n" +
    "flex-grow:1;\n" +
    "width:100px;\n" +
    "margin-left:-3.25px;\n" +
    "font-size:2rem;\n" +
    "border-radius:0%;\n" +
    "text-shadow:0 1px 0 #fff,0 2px 2px #000;\n" +
    "transition:color 0.2s,opacity 0.3s;\n" +
    "background-image:linear-gradient(red, blue),url(a.png);\n" +
    "box-shadow:0 0 1px #000,inset 0 0 2px #333;\n" +
    "transform:translateX(4px) scale(1.1);\n" +
    "}",
  )
}

///|
test "css expands & nested selectors, descendant selectors, comma lists, multi-level nesting, and quoted/comment/paren safety" {
  let entry = @style.css([
    @style.prop("color", "black"),
    @style.nest("&:hover, &:focus", [
      @style.prop("color", "blue"),
      @style.nest("& > span", [@style.prop("textDecoration", "underline")]),
    ]),
    @style.nest("span", [@style.prop_int("fontSize", 14)]),
    @style.nest("& + &", [@style.prop_int("marginLeft", 8)]),
    @style.nest("&[data-label=\"a&b,c\"]", [@style.prop("fontWeight", "bold")]),
    @style.nest("&:is(.a, .b)", [@style.prop_num("opacity", 0.8)]),
    @style.nest("/* a, & b */ &:active", [@style.prop("color", "green")]),
    @style.nest("&\\&escaped", [@style.prop("color", "purple")]),
  ])
  let cls = "." + entry.class_name
  assert_true(entry.css_text.contains(cls + " {\ncolor:black;\n}"))
  assert_true(
    entry.css_text.contains(cls + ":hover, " + cls + ":focus {\ncolor:blue;\n}"),
  )
  // Cartesian expansion preserves both branches for nested selectors under comma lists
  assert_true(
    entry.css_text.contains(
      cls +
      ":hover > span, " +
      cls +
      ":focus > span {\ntext-decoration:underline;\n}",
    ),
  )
  assert_true(entry.css_text.contains(cls + " span {\nfont-size:14px;\n}"))
  assert_true(
    entry.css_text.contains(cls + " + " + cls + " {\nmargin-left:8px;\n}"),
  )
  assert_true(
    entry.css_text.contains(
      cls + "[data-label=\"a&b,c\"] {\nfont-weight:bold;\n}",
    ),
  )
  assert_true(entry.css_text.contains(cls + ":is(.a, .b) {\nopacity:0.8;\n}"))
  assert_true(
    entry.css_text.contains(
      "/* a, & b */ " + cls + ":active {\ncolor:green;\n}",
    ),
  )
  assert_true(entry.css_text.contains(cls + "\\&escaped {\ncolor:purple;\n}"))
}

///|
test "css handles @media normalization, nested @media, and general @ at-rules" {
  let entry = @style.css([
    @style.prop("display", "block"),
    @style.media("(min-width: 640px)", [
      @style.prop("display", "grid"),
      @style.prop_int("gap", 12),
      @style.nest("&:hover", [@style.prop_num("opacity", 0.9)]),
    ]),
    @style.media("@media screen and (min-width: 1024px)", [
      @style.prop_int("gap", 24),
    ]),
    @style.media("@MEDIA (prefers-reduced-motion: reduce)", [
      @style.prop("transition", "none"),
    ]),
    @style.media("@media(max-width: 480px)", [@style.prop_int("fontSize", 12)]),
    @style.nest("&:focus", [
      @style.media("(prefers-color-scheme: dark)", [
        @style.prop("outlineColor", "white"),
      ]),
    ]),
    @style.at_rule("@supports (display: grid)", [
      @style.prop("gridTemplateColumns", "1fr 1fr"),
    ]),
    @style.at_rule("container (min-width: 400px)", [
      @style.prop_int("padding", 16),
    ]),
  ])
  let cls = "." + entry.class_name
  assert_true(
    entry.css_text.contains(
      "@media (min-width: 640px) {\n" +
      cls +
      " {\ndisplay:grid;\ngap:12px;\n}\n" +
      cls +
      ":hover {\nopacity:0.9;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@media screen and (min-width: 1024px) {\n" + cls + " {\ngap:24px;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@media (prefers-reduced-motion: reduce) {\n" +
      cls +
      " {\ntransition:none;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@media (max-width: 480px) {\n" + cls + " {\nfont-size:12px;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@media (prefers-color-scheme: dark) {\n" +
      cls +
      ":focus {\noutline-color:white;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@supports (display: grid) {\n" +
      cls +
      " {\ngrid-template-columns:1fr 1fr;\n}\n}",
    ),
  )
  assert_true(
    entry.css_text.contains(
      "@container (min-width: 400px) {\n" + cls + " {\npadding:16px;\n}\n}",
    ),
  )
}

///|
test "css handles @keyframes and deterministic @self animation name replacement" {
  let decls = [
    @style.keyframes([
      ("from", [@style.prop_int("opacity", 0)]),
      ("to", [@style.prop_int("opacity", 1)]),
    ]),
    @style.prop("animation", "1s linear infinite @self"),
  ]
  let entry1 = @style.css(decls)
  let entry2 = @style.css(decls)
  assert_eq(entry1, entry2)
  assert_eq(entry1.order_sub, 0)
  assert_true(entry1.css_text.contains("@keyframes animation-"))
  assert_true(!entry1.css_text.contains("@self"))
  assert_true(entry1.css_text.contains("from {\nopacity:0;\n}"))
  assert_true(entry1.css_text.contains("to {\nopacity:1;\n}"))
  assert_true(
    entry1.css_text.contains(
      "." + entry1.class_name + " {\nanimation:1s linear infinite animation-",
    ),
  )

  // Multiple @self occurrences and prop_list("animation", ...)
  let multi = @style.css([
    @style.keyframes([
      ("0%", [@style.prop("transform", "scale(1)")]),
      ("50%", [@style.prop("transform", "scale(1.1)")]),
      ("100%", [@style.prop("transform", "scale(1)")]),
    ]),
    @style.prop_list("animation", ["1s @self", "2s ease @self"]),
  ])
  assert_true(multi.css_text.contains("@keyframes animation-"))
  assert_true(!multi.css_text.contains("@self"))
  assert_true(multi.css_text.contains(",2s ease animation-"))

  // Keyframes nested inside @media
  let media_anim = @style.css([
    @style.media("(prefers-reduced-motion: no-preference)", [
      @style.keyframes([
        ("from", [@style.prop_int("opacity", 0)]),
        ("to", [@style.prop_int("opacity", 1)]),
      ]),
      @style.prop("animation", "300ms ease @self"),
    ]),
  ])
  assert_eq(media_anim.order_sub, 1)
  assert_true(
    media_anim.css_text.contains(
      "@media (prefers-reduced-motion: no-preference)",
    ),
  )
  assert_true(media_anim.css_text.contains("@keyframes animation-"))
  assert_true(!media_anim.css_text.contains("@self"))
}

///|
test "is_acceptable_single_css_rule enforces single-rule escape gate and RAWTEXT guard" {
  // Positive cases
  assert_true(@style.is_acceptable_single_css_rule(".a { color: red; }"))
  assert_true(@style.is_acceptable_single_css_rule(".a { content: \"}\"; }"))
  assert_true(@style.is_acceptable_single_css_rule(".a { content: '}'; }"))
  assert_true(@style.is_acceptable_single_css_rule(".a { content: '\"}'; }"))
  assert_true(@style.is_acceptable_single_css_rule(".a { content: \"\\\\\"; }"))
  assert_true(
    @style.is_acceptable_single_css_rule(".a { content: \"\\\"}\"; }"),
  )
  assert_true(
    @style.is_acceptable_single_css_rule(".a { /* } */ color: red; }"),
  )
  assert_true(
    @style.is_acceptable_single_css_rule("/* { */ .a { color: red; }"),
  )
  assert_true(
    @style.is_acceptable_single_css_rule(
      "@media (min-width: 640px) { .a { color: red; } .a:hover { opacity: 0.5; } }",
    ),
  )
  assert_true(
    @style.is_acceptable_single_css_rule(
      "@keyframes anim { from { opacity: 0; } to { opacity: 1; } }",
    ),
  )
  assert_true(@style.is_acceptable_single_css_rule(".a\\:b { color: red; }"))
  assert_true(
    @style.is_acceptable_single_css_rule(".a { content: \"</stylefoo>\"; }"),
  )

  // Negative cases: empty, unbalanced, missing prelude, multi-rule breakout, unterminated, RAWTEXT
  assert_false(@style.is_acceptable_single_css_rule(""))
  assert_false(@style.is_acceptable_single_css_rule("   \n\t "))
  assert_false(@style.is_acceptable_single_css_rule("{ color: red; }"))
  assert_false(
    @style.is_acceptable_single_css_rule("/* comment */ { color: red; }"),
  )
  assert_false(@style.is_acceptable_single_css_rule(".a { color: red;"))
  assert_false(@style.is_acceptable_single_css_rule(".a color: red; }"))
  assert_false(
    @style.is_acceptable_single_css_rule(
      ".a { color: red; } body { color: blue; }",
    ),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { color: red; } /* trailing */"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"unterminated; }"),
  )
  assert_false(@style.is_acceptable_single_css_rule(".a { /* unterminated }"))
  assert_false(
    @style.is_acceptable_single_css_rule(
      ".a { color: red\\\\} body { color: blue; }",
    ),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"</style>\"; }"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"</STYLE>\"; }"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"</Style \"; }"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"</style/\"; }"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { content: \"</style\n\"; }"),
  )
  assert_false(
    @style.is_acceptable_single_css_rule(".a { color: red; }</style"),
  )
}

///|
test "css returns empty entry for empty or fully escaped/RAWTEXT-filtered declarations" {
  let empty_entry = @core.StyleSheetEntry::new("", "")
  assert_eq(@style.css([]), empty_entry)
  assert_eq(
    @style.css([@style.when(false, [@style.prop("color", "red")])]),
    empty_entry,
  )
  assert_eq(@style.css([@style.prop_opt("color", None)]), empty_entry)
  assert_eq(
    @style.css([@style.media("  ", [@style.prop("color", "red")])]),
    empty_entry,
  )
  assert_eq(
    @style.css([@style.at_rule("@", [@style.prop("color", "red")])]),
    empty_entry,
  )

  // Direct rule breakout -> filtered -> empty entry
  assert_eq(
    @style.css([@style.prop("color", "red} body{color:blue")]),
    empty_entry,
  )
  // RAWTEXT </style> injection across property value, selector, @media header, prop name, and @keyframes stop
  assert_eq(
    @style.css([@style.prop("content", "\"</style><script>alert(1)</script>\"")]),
    empty_entry,
  )
  assert_eq(
    @style.css([
      @style.nest("&[data-x=\"</STYLE>\"]", [@style.prop("color", "red")]),
    ]),
    empty_entry,
  )
  assert_eq(
    @style.css([
      @style.media("(all) /* </Style > */", [@style.prop("color", "red")]),
    ]),
    empty_entry,
  )
  assert_eq(@style.css([@style.prop("--</style>", "1")]), empty_entry)
  assert_eq(
    @style.css([
      @style.keyframes([
        ("from /* </style/> */", [@style.prop_int("opacity", 0)]),
      ]),
    ]),
    empty_entry,
  )
  // Breakout inside nested @media inner rule must NOT slip past outer braces
  assert_eq(
    @style.css([
      @style.media("(min-width: 640px)", [
        @style.prop("color", "red} body{color:blue"),
      ]),
    ]),
    empty_entry,
  )
  // Breakout inside @media header -> filtered -> empty entry
  assert_eq(
    @style.css([
      @style.media("(all) {} body { color: red } @media (all)", [
        @style.prop("color", "green"),
      ]),
    ]),
    empty_entry,
  )
  // Breakout inside @keyframes frame -> frame filtered -> empty entry
  assert_eq(
    @style.css([
      @style.keyframes([("from", [@style.prop("opacity", "0} body{color:red")])]),
    ]),
    empty_entry,
  )

  // Partial filtering: direct rule rejected, valid nested rule survives -> order_sub becomes 1
  let partial = @style.css([
    @style.prop("color", "red} body{x:1"),
    @style.nest("&:hover", [@style.prop("color", "blue")]),
  ])
  assert_true(partial.class_name != "")
  assert_eq(partial.order_sub, 1)
  assert_true(!partial.css_text.contains("body{x:1"))
  assert_true(partial.css_text.contains(":hover {\ncolor:blue;\n}"))
}

///|
test "StyleSheetOrder and css_layers enforce deterministic tier and direct-vs-nested ordering" {
  let direct = @style.css([@style.prop("color", "red")])
  let nested_only = @style.css([
    @style.nest("&:hover", [@style.prop("color", "blue")]),
  ])
  assert_eq(direct.order_tier, 0)
  assert_eq(direct.order_sub, 0)
  assert_eq(nested_only.order_tier, 0)
  assert_eq(nested_only.order_sub, 1)
  assert_eq(@style.compare_entries(direct, nested_only), -1)
  assert_eq(@style.compare_entries(nested_only, direct), 1)
  assert_eq(@style.compare_entries(direct, direct), 0)

  let neg_tier = @style.css([@style.prop("color", "gray")], order_tier=-1)
  let high_tier = @style.css([@style.prop("color", "green")], order_tier=1)
  assert_eq(@style.compare_entries(neg_tier, direct), -1)
  assert_eq(@style.compare_entries(direct, high_tier), -1)
  assert_eq(@style.compare_entries(nested_only, high_tier), -1)
  assert_eq(
    @style.compare_style_sheet_order(
      @style.style_sheet_order(direct),
      @style.style_sheet_order(high_tier),
    ),
    -1,
  )

  // css_layers([A, B]) vs css_layers([B, A]) give distinct F0/F1 classes for the same content
  let layer_a = [@style.prop("color", "rgb(255, 0, 0)")]
  let layer_b = [@style.prop("color", "rgb(0, 0, 255)")]
  let ab = @style.css_layers([layer_a, layer_b])
  let ba = @style.css_layers([layer_b, layer_a])
  assert_eq(ab.length(), 2)
  assert_eq(ba.length(), 2)
  assert_true(ab[0].class_name.has_suffix("F0"))
  assert_true(ab[1].class_name.has_suffix("F1"))
  assert_true(ba[0].class_name.has_suffix("F0"))
  assert_true(ba[1].class_name.has_suffix("F1"))
  assert_not_eq(ab[1].class_name, ba[0].class_name)
  assert_eq(@style.compare_entries(ab[0], ab[1]), -1)
  assert_eq(@style.compare_entries(ba[0], ba[1]), -1)
}

///|
test "src/style integrates with @ssr.render_to_string across main tree and Portal buckets with dedup and deterministic ordering" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut result : @ssr.SsrResult? = None
  let mut red_cls = ""
  let mut blue_cls = ""
  let mut nested_cls = ""
  let mut modal_cls = ""
  let mut anim_cls = ""

  scope.with_scope(() => {
    let red_f0 = @style.css(
      [@style.prop("color", "rgb(255, 0, 0)")],
      order_tier=0,
    )
    let blue_f1 = @style.css(
      [@style.prop("color", "rgb(0, 0, 255)")],
      order_tier=1,
    )
    let nested_f0 = @style.css(
      [@style.nest("&:hover", [@style.prop_num("opacity", 0.5)])],
      order_tier=0,
    )
    let anim_f0 = @style.css([
      @style.keyframes([
        ("from", [@style.prop_int("opacity", 0)]),
        ("to", [@style.prop_int("opacity", 1)]),
      ]),
      @style.prop("animation", "1s linear infinite @self"),
    ])
    let modal_f0 = @style.css([
      @style.prop_int("zIndex", 99),
      @style.media("(min-width: 640px)", [@style.prop_int("padding", 24)]),
    ])
    // Unsafe RAWTEXT entry is safely dropped to empty entry so SSR never raises RawTextTerminator
    let unsafe_entry = @style.css([
      @style.prop("content", "\"</style><script>bad()</script>\""),
    ])

    red_cls = red_f0.class_name
    blue_cls = blue_f1.class_name
    nested_cls = nested_f0.class_name
    modal_cls = modal_f0.class_name
    anim_cls = anim_f0.class_name

    let dyn_style = @delta.atom(rt, Some(red_f0))
    let comp_style = @delta.computed(rt, fn() { Some(nested_f0) })

    // Deliberately encounter F1 before F0 in tree order to verify deterministic tier sorting,
    // and repeat red_f0 across multiple elements to verify deduplication.
    let view = @core.div()
      ..id("root")
      ..child_el(
        @core.div()
        ..id("first")
        ..style_sheet(blue_f1)
        ..style_sheet(unsafe_entry),
      )
      ..child_el(
        @core.div()
        ..id("second")
        ..rx_style_sheet_atom(dyn_style)
        ..rx_style_sheet_computed(comp_style)
        ..style_sheet(blue_f1),
      )
      ..child_el(
        @core.div()
        ..id("dup")
        ..style_sheet(red_f0)
        ..rx_style_sheet(fn() { Some(anim_f0) }),
      )
      ..child(
        @core.portal_to_id(
          "modal",
          @core.div()
          ..id("modal-box")
          ..style_sheet(modal_f0)
          ..child_el(@core.span()..style_sheet(modal_f0)..text("hi"))
          .to_view(),
        ),
      )
      .to_view()

    result = Some(@ssr.render_to_string(rt, view))
  })
  scope.dispose()

  let res = result.unwrap()
  // Main tree styles: deduped and sorted (order_tier 0 order_sub 0 < order_tier 0 order_sub 1 < order_tier 1)
  assert_true(res.styles.contains("." + red_cls))
  assert_true(res.styles.contains("." + anim_cls))
  assert_true(res.styles.contains("." + nested_cls))
  assert_true(res.styles.contains("." + blue_cls))
  // Portal style must stay isolated in portal bucket, not leaked into main tree styles
  assert_false(res.styles.contains("." + modal_cls))

  let idx_red = res.styles.find("." + red_cls).unwrap()
  let idx_nested = res.styles.find("." + nested_cls).unwrap()
  let idx_blue = res.styles.find("." + blue_cls).unwrap()
  assert_true(idx_red < idx_nested)
  assert_true(idx_nested < idx_blue)

  // Verify dedup: red_cls appears only once in res.styles
  let second_red = res.styles[idx_red + 1:].find("." + red_cls)
  assert_true(second_red is None)

  // Portal bucket styles: present, deduped, and contains @media rule
  let portal = res.portals.get("modal").unwrap()
  assert_true(portal.styles.contains("." + modal_cls))
  assert_true(portal.styles.contains("z-index:99;"))
  assert_true(portal.styles.contains("@media (min-width: 640px)"))
  assert_false(portal.styles.contains("." + red_cls))
  let idx_modal = portal.styles.find("." + modal_cls).unwrap()
  // Appears twice in css_text (direct rule + @media inner rule), not duplicated across the two elements
  assert_eq(portal.styles.split("z-index:99;").count(), 2)
  assert_true(idx_modal >= 0)

  // Clean SSR state and zero leaked delta diagnostics
  assert_eq(@core.is_ssr_mode(), false)
  assert_eq(@core.has_active_ssr_style_sink(), false)
  assert_true(rt.diagnostics().is_clean())
}
