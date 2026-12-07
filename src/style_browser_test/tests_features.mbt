///|
fn run_test_basic_units_custom_props(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let box_style = @style.css([
    @style.prop("color", "rgb(12, 34, 56)"),
    @style.prop("backgroundColor", "rgb(240, 245, 250)"),
    @style.prop("--accent-color", "rgb(99, 88, 77)"),
    @style.prop("borderColor", "var(--accent-color)"),
    @style.prop("borderStyle", "solid"),
    @style.prop_int("borderWidth", 2),
    @style.prop_list("boxShadow", [
      "0px 1px 2px rgb(1, 2, 3)", "0px 4px 8px rgb(4, 5, 6)",
    ]),
    @style.prop_list("padding", ["10px", "20px"]),
    @style.prop_int("width", 240),
    @style.prop_num("height", 80.5),
    @style.prop_int("fontSize", 18),
    @style.prop_unit("marginTop", 1.5, "rem"),
    @style.prop_unit_int("marginLeft", 25, "px"),
    @style.prop_num("opacity", 0.75),
    @style.prop_int("zIndex", 42),
    @style.prop("position", "relative"),
    @style.prop_int("fontWeight", 700),
    @style.prop_num("lineHeight", 1.5),
    @style.prop_int("flexGrow", 2),
    @style.prop_opt("letterSpacing", Some("2px")),
    @style.prop_opt("textTransform", None),
    @style.when(false, [@style.prop("color", "rgb(255, 0, 0)")]),
    @style.when(true, [@style.group([@style.prop_int("borderRadius", 6)])]),
  ])

  let root = @core.create_root(rt, app)
  root.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("basic-box")
      ..apply_fn(@style_dom.apply_style(rt, box_style, manager=mgr))
      ..text("basic")
      .to_view()
    }),
  )

  let el = app.query_selector("#basic-box").unwrap()
  r.check_eq_int("basic: 1 dynamic style node", js_count_dynamic_styles(), 1)
  r.check_eq_str(
    "basic: color",
    js_computed_style(el, "color"),
    "rgb(12, 34, 56)",
  )
  r.check_eq_str(
    "basic: background-color",
    js_computed_style(el, "background-color"),
    "rgb(240, 245, 250)",
  )
  r.check_eq_str(
    "basic: custom prop --accent-color",
    js_computed_style(el, "--accent-color"),
    "rgb(99, 88, 77)",
  )
  r.check_eq_str(
    "basic: border-top-color uses var(--accent-color)",
    js_computed_style(el, "border-top-color"),
    "rgb(99, 88, 77)",
  )
  r.check_eq_str(
    "basic: auto px border-width",
    js_computed_style(el, "border-top-width"),
    "2px",
  )
  r.check(
    "basic: comma-joined box-shadow contains both shadows",
    js_computed_style(el, "box-shadow").contains("rgb(1, 2, 3)") &&
    js_computed_style(el, "box-shadow").contains("rgb(4, 5, 6)"),
  )
  r.check_eq_str(
    "basic: space-joined padding-top",
    js_computed_style(el, "padding-top"),
    "10px",
  )
  r.check_eq_str(
    "basic: space-joined padding-left",
    js_computed_style(el, "padding-left"),
    "20px",
  )
  r.check_eq_str(
    "basic: auto px width",
    js_computed_style(el, "width"),
    "240px",
  )
  r.check_eq_str(
    "basic: auto px float height",
    js_computed_style(el, "height"),
    "80.5px",
  )
  r.check_eq_str(
    "basic: auto px font-size",
    js_computed_style(el, "font-size"),
    "18px",
  )
  r.check_eq_str(
    "basic: explicit rem margin-top (1.5rem = 24px)",
    js_computed_style(el, "margin-top"),
    "24px",
  )
  r.check_eq_str(
    "basic: explicit px margin-left",
    js_computed_style(el, "margin-left"),
    "25px",
  )
  r.check_eq_str(
    "basic: unitless opacity",
    js_computed_style(el, "opacity"),
    "0.75",
  )
  r.check_eq_str(
    "basic: unitless z-index",
    js_computed_style(el, "z-index"),
    "42",
  )
  r.check_eq_str(
    "basic: unitless font-weight",
    js_computed_style(el, "font-weight"),
    "700",
  )
  r.check_eq_str(
    "basic: unitless line-height (1.5 * 18px = 27px)",
    js_computed_style(el, "line-height"),
    "27px",
  )
  r.check_eq_str(
    "basic: unitless flex-grow",
    js_computed_style(el, "flex-grow"),
    "2",
  )
  r.check_eq_str(
    "basic: prop_opt Some letter-spacing",
    js_computed_style(el, "letter-spacing"),
    "2px",
  )
  r.check_eq_str(
    "basic: prop_opt None omitted text-transform",
    js_computed_style(el, "text-transform"),
    "none",
  )
  r.check_eq_str(
    "basic: when(true) + group border-radius",
    js_computed_style(el, "border-top-left-radius"),
    "6px",
  )

  root.destroy()
  r.check_all_clean("basic: full zero-residual cleanup", rt, mgr)

  // Security / escape guard in real browser DOM: injected `}` or `</style>` must never pollute body
  let (app2, _) = fresh_host_pair()
  let bad_escape = @style.css([
    @style.prop("color", "rgb(1, 2, 3)}body{background-color:rgb(255, 0, 255)"),
  ])
  let bad_rawtext = @style.css([
    @style.prop("content", "\"</style><script>window.__x=1</script>\""),
  ])
  r.check_eq_str(
    "escape-guard: injected } rule filtered to empty",
    bad_escape.class_name,
    "",
  )
  r.check_eq_str(
    "escape-guard: </style> rawtext rule filtered to empty",
    bad_rawtext.class_name,
    "",
  )
  let root2 = @core.create_root(rt, app2)
  root2.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("escape-safe-box")
      ..apply_fn(
        @style_dom.apply_styles(rt, [bad_escape, bad_rawtext], manager=mgr),
      )
      ..text("safe")
      .to_view()
    }),
  )
  r.check_eq_int(
    "escape-guard: 0 <style> nodes injected for rejected rules",
    js_count_dynamic_styles(),
    0,
  )
  let body_bg = js_computed_style(
    @dom.document_body().unwrap(),
    "background-color",
  )
  r.check(
    "escape-guard: body background not polluted",
    body_bg != "rgb(255, 0, 255)",
  )
  root2.destroy()
  r.check_all_clean("escape-guard: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_nesting_and_pseudo_classes(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let card_style = @style.css([
    @style.prop("color", "rgb(10, 10, 10)"),
    @style.nest("& > span", [@style.prop("color", "rgb(200, 10, 20)")]),
    @style.nest("& .desc", [@style.prop_int("paddingLeft", 14)]),
    @style.nest(".implicit-desc", [@style.prop_int("marginRight", 9)]),
    @style.nest("& > .a, & > .b", [
      @style.prop("backgroundColor", "rgb(11, 22, 33)"),
    ]),
    @style.nest("& > .outer", [
      @style.nest("& > .inner", [@style.prop_int("marginBottom", 12)]),
    ]),
    @style.nest("&:hover", [@style.prop("color", "rgb(222, 33, 44)")]),
  ])

  let input_style = @style.css([
    @style.prop("backgroundColor", "rgb(255, 255, 255)"),
    @style.nest("&:focus", [
      @style.prop("backgroundColor", "rgb(255, 240, 200)"),
    ]),
  ])

  let check_style = @style.css([
    @style.prop_int("marginLeft", 0),
    @style.nest("&:checked", [@style.prop_int("marginLeft", 16)]),
    @style.nest("&:checked + span", [@style.prop("color", "rgb(0, 128, 64)")]),
  ])

  let root = @core.create_root(rt, app)
  root.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("nest-card")
      ..apply_fn(@style_dom.apply_style(rt, card_style, manager=mgr))
      ..children([
        @core.span()..id("direct-span")..text("direct").to_view(),
        @core.div()
        ..child(@core.span()..id("nested-span")..text("nested").to_view())
        .to_view(),
        @core.div()..class("desc")..id("desc-el")..text("desc").to_view(),
        @core.div()
        ..class("implicit-desc")
        ..id("imp-desc-el")
        ..text("imp")
        .to_view(),
        @core.div()..class("a")..id("comma-a")..text("a").to_view(),
        @core.div()..class("b")..id("comma-b")..text("b").to_view(),
        @core.div()
        ..class("outer")
        ..child(
          @core.div()..class("inner")..id("deep-inner")..text("inner").to_view(),
        )
        .to_view(),
        @core.input()
        ..id("focus-input")
        ..input_type("text")
        ..apply_fn(@style_dom.apply_style(rt, input_style, manager=mgr))
        .to_view(),
        @core.div()
        ..children([
          @core.input()
          ..id("check-input")
          ..input_type("checkbox")
          ..apply_fn(@style_dom.apply_style(rt, check_style, manager=mgr))
          .to_view(),
          @core.span()..id("check-label")..text("label").to_view(),
        ])
        .to_view(),
      ])
      .to_view()
    }),
  )

  let direct_span = app.query_selector("#direct-span").unwrap()
  let nested_span = app.query_selector("#nested-span").unwrap()
  let desc_el = app.query_selector("#desc-el").unwrap()
  let imp_desc_el = app.query_selector("#imp-desc-el").unwrap()
  let comma_a = app.query_selector("#comma-a").unwrap()
  let comma_b = app.query_selector("#comma-b").unwrap()
  let deep_inner = app.query_selector("#deep-inner").unwrap()
  let focus_input = app.query_selector("#focus-input").unwrap()
  let check_input = app.query_selector("#check-input").unwrap()
  let check_label = app.query_selector("#check-label").unwrap()

  r.check_eq_str(
    "nest: & > span matches direct child",
    js_computed_style(direct_span, "color"),
    "rgb(200, 10, 20)",
  )
  r.check_eq_str(
    "nest: & > span does NOT match non-direct descendant",
    js_computed_style(nested_span, "color"),
    "rgb(10, 10, 10)",
  )
  r.check_eq_str(
    "nest: & .desc matches descendant",
    js_computed_style(desc_el, "padding-left"),
    "14px",
  )
  r.check_eq_str(
    "nest: implicit descendant selector without &",
    js_computed_style(imp_desc_el, "margin-right"),
    "9px",
  )
  r.check_eq_str(
    "nest: comma selector .a",
    js_computed_style(comma_a, "background-color"),
    "rgb(11, 22, 33)",
  )
  r.check_eq_str(
    "nest: comma selector .b",
    js_computed_style(comma_b, "background-color"),
    "rgb(11, 22, 33)",
  )
  r.check_eq_str(
    "nest: multi-level & > .outer > .inner",
    js_computed_style(deep_inner, "margin-bottom"),
    "12px",
  )

  // Real :focus interaction
  r.check_eq_str(
    "pseudo: :focus before focus",
    js_computed_style(focus_input, "background-color"),
    "rgb(255, 255, 255)",
  )
  focus_input.focus()
  r.check_eq_str(
    "pseudo: :focus while focused",
    js_computed_style(focus_input, "background-color"),
    "rgb(255, 240, 200)",
  )
  focus_input.blur()
  r.check_eq_str(
    "pseudo: :focus after blur",
    js_computed_style(focus_input, "background-color"),
    "rgb(255, 255, 255)",
  )

  // Real :checked interaction (both self and adjacent sibling)
  r.check_eq_str(
    "pseudo: :checked unchecked margin-left",
    js_computed_style(check_input, "margin-left"),
    "0px",
  )
  r.check_eq_str(
    "pseudo: :checked + span unchecked color",
    js_computed_style(check_label, "color"),
    "rgb(10, 10, 10)",
  )
  check_input.set_checked(true)
  r.check_eq_str(
    "pseudo: :checked checked margin-left",
    js_computed_style(check_input, "margin-left"),
    "16px",
  )
  r.check_eq_str(
    "pseudo: :checked + span checked color",
    js_computed_style(check_label, "color"),
    "rgb(0, 128, 64)",
  )
  check_input.set_checked(false)
  r.check_eq_str(
    "pseudo: :checked reverted margin-left",
    js_computed_style(check_input, "margin-left"),
    "0px",
  )

  // CSSOM rule verification for :hover
  r.check(
    "pseudo: CSSOM parsed :hover rule with exact selector & color",
    js_has_cssom_style_rule(
      card_style.class_name,
      "." + card_style.class_name + ":hover",
      "color",
      "rgb(222, 33, 44)",
    ),
  )

  root.destroy()
  r.check_all_clean("nest+pseudo: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_media_and_at_rules(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  // Headless Chromium viewport in scripts/browser-test.mjs is 1024x768
  let mq_style = @style.css([
    @style.prop("color", "rgb(1, 1, 1)"),
    @style.prop_int("width", 100),
    @style.media("(min-width: 600px)", [
      @style.prop("color", "rgb(20, 120, 220)"),
      @style.prop_int("width", 320),
    ]),
    @style.media("(max-width: 500px)", [
      @style.prop("color", "rgb(250, 0, 0)"),
      @style.prop_int("width", 50),
    ]),
    @style.media("@media (min-width: 800px) and (max-width: 1200px)", [
      @style.nest("& > .mq-child", [@style.prop_int("paddingTop", 19)]),
    ]),
    @style.nest("& > .mq-child", [
      @style.media("(min-width: 1600px)", [@style.prop_int("paddingTop", 99)]),
    ]),
    @style.at_rule("@supports (display: grid)", [@style.prop("display", "grid")]),
  ])

  let root = @core.create_root(rt, app)
  root.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("mq-box")
      ..apply_fn(@style_dom.apply_style(rt, mq_style, manager=mgr))
      ..child(
        @core.div()..class("mq-child")..id("mq-child")..text("mq").to_view(),
      )
      .to_view()
    }),
  )

  let mq_box = app.query_selector("#mq-box").unwrap()
  let mq_child = app.query_selector("#mq-child").unwrap()

  r.check_eq_str(
    "media: matching (min-width: 600px) applies color, non-matching (max-width: 500px) ignored",
    js_computed_style(mq_box, "color"),
    "rgb(20, 120, 220)",
  )
  r.check_eq_str(
    "media: matching (min-width: 600px) applies width=320px",
    js_computed_style(mq_box, "width"),
    "320px",
  )
  r.check_eq_str(
    "media: matching range + nested child applies 19px, non-matching nested (min-width: 1600px) ignored",
    js_computed_style(mq_child, "padding-top"),
    "19px",
  )
  r.check_eq_str(
    "at_rule: @supports (display: grid) applies display: grid",
    js_computed_style(mq_box, "display"),
    "grid",
  )

  root.destroy()
  r.check_all_clean("media+at_rule: full zero-residual cleanup", rt, mgr)
}

///|
fn run_test_keyframes_animation(r : Runner) -> Unit {
  let rt = @delta.Runtime::new()
  let mgr = @style_dom.StyleManager::new()
  let (app, _) = fresh_host_pair()

  let fade_style = @style.css([
    @style.keyframes([
      ("0%", [@style.prop_num("opacity", 0.2)]),
      ("50%", [@style.prop_num("opacity", 0.6)]),
      ("100%", [@style.prop_num("opacity", 1.0)]),
    ]),
    @style.prop("animation", "@self 2s linear infinite"),
  ])

  let anim_name = extract_keyframes_name(fade_style.css_text)
  r.check(
    "keyframes: generated animation name starts with animation-",
    anim_name.has_prefix("animation-") && anim_name.length() > 10,
  )
  r.check(
    "keyframes: @self placeholder completely replaced in css_text",
    !fade_style.css_text.contains("@self"),
  )

  let root = @core.create_root(rt, app)
  root.render(
    @core.component(fn(_ctx) {
      @core.div()
      ..id("anim-box")
      ..apply_fn(@style_dom.apply_style(rt, fade_style, manager=mgr))
      ..text("fade")
      .to_view()
    }),
  )

  let el = app.query_selector("#anim-box").unwrap()
  r.check_eq_str(
    "keyframes: computed animation-name matches deterministic hash name",
    js_computed_style(el, "animation-name"),
    anim_name,
  )
  r.check_eq_str(
    "keyframes: computed animation-duration",
    js_computed_style(el, "animation-duration"),
    "2s",
  )
  r.check(
    "keyframes: CSSOM parsed CSSKeyframesRule with 3 stops",
    js_has_cssom_keyframes_rule(fade_style.class_name, anim_name, 3),
  )

  root.destroy()
  r.check_all_clean("keyframes: full zero-residual cleanup", rt, mgr)
}
