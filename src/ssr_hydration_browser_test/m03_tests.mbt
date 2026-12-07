///|
/// Helper checking whether `mismatches` contains at least one record of `kind`.
fn has_mismatch_kind(
  mismatches : Array[@hydration.HydrationMismatch],
  kind : @hydration.HydrationMismatchKind,
) -> Bool {
  for m in mismatches {
    if m.kind == kind {
      return true
    }
  }
  false
}

///|
/// Helper counting records of `kind` in `mismatches`.
fn count_mismatch_kind(
  mismatches : Array[@hydration.HydrationMismatch],
  kind : @hydration.HydrationMismatchKind,
) -> Int32 {
  let mut n : Int32 = 0
  for m in mismatches {
    if m.kind == kind {
      n = n + 1
    }
  }
  n
}

///|
/// Helper finding the first direct Text child node of `parent`.
fn first_text_child(parent : @dom.DomNode) -> @dom.DomText? {
  for child in parent.child_nodes() {
    match child.as_text() {
      Some(t) => return Some(t)
      None => ()
    }
  }
  None
}

///|
/// Helper replacing the first occurrence of `needle` with `replacement` in `s`.
fn replace_first(s : String, needle : String, replacement : String) -> String {
  if needle == "" {
    return s
  }
  let s_len = s.length()
  let n_len = needle.length()
  if n_len > s_len {
    return s
  }
  for i = 0; i <= s_len - n_len; i = i + 1 {
    if s[i:i + n_len].to_owned() == needle {
      let buf = StringBuilder()
      buf.write_string(s[:i].to_owned())
      buf.write_string(replacement)
      buf.write_string(s[i + n_len:].to_owned())
      return buf.to_string()
    }
  }
  s
}

///|
/// Helper replacing all occurrences of `needle` with `replacement` in `s`.
fn replace_all(s : String, needle : String, replacement : String) -> String {
  if needle == "" {
    return s
  }
  let s_len = s.length()
  let n_len = needle.length()
  if n_len > s_len {
    return s
  }
  let buf = StringBuilder()
  let mut i = 0
  while i <= s_len - n_len {
    if s[i:i + n_len].to_owned() == needle {
      buf.write_string(replacement)
      i = i + n_len
    } else {
      buf.write_string(s[i:i + 1].to_owned())
      i = i + 1
    }
  }
  if i < s_len {
    buf.write_string(s[i:].to_owned())
  }
  buf.to_string()
}

///|
/// M-03 #1a: Text content drift (Text, AtomText, Comment-ph RxList rows,
/// RCDATA `<textarea>`, RAWTEXT `<style>`) and `<!--facet:0-->` empty sentinel
/// missing (deleted, replaced by non-empty text, replaced by element).
fn test_m03_text_and_empty_sentinel_drift(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Static Text tamper: both on_mismatch & root.on_error fire; tampered text
  //    gets new DomText identity while matched sibling keeps element & text identity.
  {
    let view = @core.div()
      ..id("m3-t-wrap")
      ..child_el(@core.span()..id("m3-t-a")..text("hello"))
      ..child_el(@core.span()..id("m3-t-b")..text("world"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)

    let a_before = @dom.get_element_by_id("m3-t-a").unwrap()
    let b_before = @dom.get_element_by_id("m3-t-b").unwrap()
    let a_text_before = first_text_child(a_before.as_node()).unwrap()
    let b_text_before = first_text_child(b_before.as_node()).unwrap()
    a_text_before.set_data("TAMPERED")

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root_errors : Array[String] = []
    let root = @core.create_root(rt, app)
    ignore(root.on_error(fn(msg) { root_errors.push(msg) }))
    @hydration.hydrate_into_root(
      root,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check_eq_int(
      "m03 text drift: 1 mismatch reported",
      mismatches.length(),
      1,
    )
    r.check(
      "m03 text drift: kind is TextMismatch",
      mismatches[0].kind == @hydration.HydrationMismatchKind::TextMismatch,
    )
    r.check(
      "m03 text drift: expected/actual populated",
      mismatches[0].expected == "Text(hello)" &&
      mismatches[0].actual == "Text(TAMPERED)",
    )
    r.check_eq_int(
      "m03 text drift: root.dispatch_error received mismatch",
      root_errors.length(),
      1,
    )
    r.check(
      "m03 text drift: span#a and span#b identities preserved",
      a_before.same_element(@dom.get_element_by_id("m3-t-a").unwrap()) &&
      b_before.same_element(@dom.get_element_by_id("m3-t-b").unwrap()),
    )
    let a_text_after = first_text_child(a_before.as_node()).unwrap()
    let b_text_after = first_text_child(b_before.as_node()).unwrap()
    r.check_eq_str(
      "m03 text drift: healed text value",
      a_text_after.data(),
      "hello",
    )
    r.check(
      "m03 text drift: tampered text rebuilt with new identity",
      !a_text_after.as_node().same_node(a_text_before.as_node()),
    )
    r.check(
      "m03 text drift: matched sibling text keeps original identity",
      b_text_after.as_node().same_node(b_text_before.as_node()),
    )
    r.check(
      "m03 text drift: zero residual facet comments",
      !has_residual_facet_marker_comments(app.as_node()),
    )
    root.destroy()
    r.check_clean("m03 text drift: clean", rt)
  }

  // 2. AtomText & Comment-ph (RxList AtomText / PrimitiveHost / FunctionHost text rows)
  //    tamper: rebuild with new identity + live reactive updates on new DomText.
  {
    let a_atom = @delta.atom(rt, "client-atom")
    let row_atom = @delta.atom(rt, "row-atom")
    let fn_atom = @delta.atom(rt, "row-fn")
    let rows = @delta.rx_list(rt, ["atom", "fn", "prim"])
    let view = @core.div()
      ..id("m3-atom-wrap")
      ..child_el(@core.p()..id("m3-atom-p")..rx_text(a_atom))
      ..child_el(
        @core.div()
        ..id("m3-list-text")
        ..rx_list(rows, fn(kind) {
          if kind == "atom" {
            @core.atom_text(row_atom)
          } else if kind == "fn" {
            @core.dynamic(fn() { @core.text(fn_atom.get()) })
          } else {
            @core.text("row-prim")
          }
        }),
      )
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)

    let p_el = @dom.get_element_by_id("m3-atom-p").unwrap()
    let p_txt_before = first_text_child(p_el.as_node()).unwrap()
    p_txt_before.set_data("stale-atom")

    let list_el = @dom.get_element_by_id("m3-list-text").unwrap()
    let list_texts_before : Array[@dom.DomText] = []
    for ch in list_el.as_node().child_nodes() {
      match ch.as_text() {
        Some(t) => list_texts_before.push(t)
        None => ()
      }
    }
    r.check_eq_int(
      "m03 comment-ph text drift: 3 initial text nodes in list",
      list_texts_before.length(),
      3,
    )
    list_texts_before[0].set_data("stale-row-atom")
    list_texts_before[1].set_data("stale-row-fn")
    list_texts_before[2].set_data("stale-row-prim")

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check_eq_int(
      "m03 comment-ph text drift: 4 TextMismatch reported",
      count_mismatch_kind(mismatches, TextMismatch),
      4,
    )
    let p_txt_after = first_text_child(p_el.as_node()).unwrap()
    r.check(
      "m03 comment-ph text drift: atom text rebuilt with new identity",
      !p_txt_after.as_node().same_node(p_txt_before.as_node()) &&
      p_txt_after.data() == "client-atom",
    )
    a_atom.set("live-atom-2")
    r.check_eq_str(
      "m03 comment-ph text drift: atom updates healed DomText",
      p_txt_after.data(),
      "live-atom-2",
    )

    let list_texts_after : Array[@dom.DomText] = []
    for ch in list_el.as_node().child_nodes() {
      match ch.as_text() {
        Some(t) => list_texts_after.push(t)
        None => ()
      }
    }
    r.check_eq_int(
      "m03 comment-ph text drift: 3 healed text nodes in list",
      list_texts_after.length(),
      3,
    )
    r.check(
      "m03 comment-ph text drift: all 3 list text nodes rebuilt with new identity",
      !list_texts_after[0].as_node().same_node(list_texts_before[0].as_node()) &&
      !list_texts_after[1].as_node().same_node(list_texts_before[1].as_node()) &&
      !list_texts_after[2].as_node().same_node(list_texts_before[2].as_node()),
    )
    row_atom.set("row-atom-2")
    fn_atom.set("row-fn-2")
    r.check_eq_str(
      "m03 comment-ph text drift: list reactive text updates live",
      list_el.as_node().text_content(),
      "row-atom-2row-fn-2row-prim",
    )
    r.check(
      "m03 comment-ph text drift: zero residual facet comments",
      !has_residual_facet_marker_comments(app.as_node()),
    )
    root.destroy()
    a_atom.dispose()
    row_atom.dispose()
    fn_atom.dispose()
    rows.dispose()
    r.check_clean("m03 comment-ph text drift: clean", rt)
  }

  // 3. RCDATA (<textarea>) & RAWTEXT (<style>) text content drift.
  {
    let ta_atom = @delta.atom(rt, "expected-ta")
    let view = @core.div()
      ..id("m3-raw-wrap")
      ..child_el(@core.textarea()..id("m3-ta")..rx_text(ta_atom))
      ..child_el(@core.el("style")..id("m3-st")..text(".m3-ok{color:blue}"))
      ..child_el(@core.span()..id("m3-raw-sib")..text("keep"))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-raw-wrap\"><textarea id=\"m3-ta\">TAMPERED-TA</textarea><style id=\"m3-st\">.m3-bad{color:red}</style><span id=\"m3-raw-sib\"><!--facet:t-->keep<!--facet:/t--></span></div><!--root-->",
    )
    let ta_before = @dom.get_element_by_id("m3-ta").unwrap()
    let st_before = @dom.get_element_by_id("m3-st").unwrap()
    let sib_before = @dom.get_element_by_id("m3-raw-sib").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check_eq_int(
      "m03 RCDATA/RAWTEXT drift: 2 TextMismatch reported",
      count_mismatch_kind(mismatches, TextMismatch),
      2,
    )
    r.check(
      "m03 RCDATA/RAWTEXT drift: element identities preserved",
      ta_before.same_element(@dom.get_element_by_id("m3-ta").unwrap()) &&
      st_before.same_element(@dom.get_element_by_id("m3-st").unwrap()) &&
      sib_before.same_element(@dom.get_element_by_id("m3-raw-sib").unwrap()),
    )
    r.check_eq_str(
      "m03 RCDATA/RAWTEXT drift: textarea healed",
      ta_before.as_node().text_content(),
      "expected-ta",
    )
    r.check_eq_str(
      "m03 RCDATA/RAWTEXT drift: style healed",
      st_before.as_node().text_content(),
      ".m3-ok{color:blue}",
    )
    ta_atom.set("live-ta-2")
    r.check_eq_str(
      "m03 RCDATA/RAWTEXT drift: textarea reactive update works",
      ta_before.as_node().text_content(),
      "live-ta-2",
    )
    root.destroy()
    ta_atom.dispose()
    r.check_clean("m03 RCDATA/RAWTEXT drift: clean", rt)
  }

  // 4. Missing <!--facet:0--> sentinel: (a) deleted before sibling,
  //    (b) replaced by non-empty text unit, (c) replaced by element;
  //    plus (d) deleted non-empty text before sibling.
  {
    let empty_a = @delta.atom(rt, "")
    let empty_b = @delta.atom(rt, "")
    let empty_c = @delta.atom(rt, "")
    let non_empty_d = @delta.atom(rt, "restored")
    let view = @core.div()
      ..id("m3-sent-wrap")
      ..child_el(
        @core.div()
        ..id("m3-s-del")
        ..rx_text(empty_a)
        ..child_el(@core.span()..id("m3-s-del-sib")..text("S1")),
      )
      ..child_el(
        @core.div()
        ..id("m3-s-txt")
        ..rx_text(empty_b)
        ..child_el(@core.span()..id("m3-s-txt-sib")..text("S2")),
      )
      ..child_el(
        @core.div()
        ..id("m3-s-el")
        ..rx_text(empty_c)
        ..child_el(@core.span()..id("m3-s-el-sib")..text("S3")),
      )
      ..child_el(
        @core.div()
        ..id("m3-t-del")
        ..rx_text(non_empty_d)
        ..child_el(@core.span()..id("m3-t-del-sib")..text("S4")),
      )
      .to_view()

    app.set_inner_html(
      "<div id=\"m3-sent-wrap\">" +
      "<div id=\"m3-s-del\"><span id=\"m3-s-del-sib\"><!--facet:t-->S1<!--facet:/t--></span></div>" +
      "<div id=\"m3-s-txt\"><!--facet:t-->stale-nonempty<!--facet:/t--><span id=\"m3-s-txt-sib\"><!--facet:t-->S2<!--facet:/t--></span></div>" +
      "<div id=\"m3-s-el\"><em id=\"m3-junk-em\">junk</em><span id=\"m3-s-el-sib\"><!--facet:t-->S3<!--facet:/t--></span></div>" +
      "<div id=\"m3-t-del\"><span id=\"m3-t-del-sib\"><!--facet:t-->S4<!--facet:/t--></span></div>" +
      "</div><!--root-->",
    )
    let s1_before = @dom.get_element_by_id("m3-s-del-sib").unwrap()
    let s2_before = @dom.get_element_by_id("m3-s-txt-sib").unwrap()
    let s3_before = @dom.get_element_by_id("m3-s-el-sib").unwrap()
    let s4_before = @dom.get_element_by_id("m3-t-del-sib").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check_eq_int(
      "m03 empty sentinel drift: 3 EmptySentinelMissing reported",
      count_mismatch_kind(mismatches, EmptySentinelMissing),
      3,
    )
    r.check_eq_int(
      "m03 empty sentinel drift: 1 TextMismatch for deleted non-empty text",
      count_mismatch_kind(mismatches, TextMismatch),
      1,
    )
    r.check(
      "m03 empty sentinel drift: junk element removed",
      @dom.get_element_by_id("m3-junk-em") is None,
    )
    r.check(
      "m03 empty sentinel drift: all 4 following siblings preserve exact DOM identity",
      s1_before.same_element(@dom.get_element_by_id("m3-s-del-sib").unwrap()) &&
      s2_before.same_element(@dom.get_element_by_id("m3-s-txt-sib").unwrap()) &&
      s3_before.same_element(@dom.get_element_by_id("m3-s-el-sib").unwrap()) &&
      s4_before.same_element(@dom.get_element_by_id("m3-t-del-sib").unwrap()),
    )
    r.check(
      "m03 empty sentinel drift: zero residual facet comments",
      !has_residual_facet_marker_comments(app.as_node()),
    )

    empty_a.set("A1")
    empty_b.set("B2")
    empty_c.set("C3")
    non_empty_d.set("D4")
    r.check_eq_str(
      "m03 empty sentinel drift: healed empty_a updates live",
      @dom.get_element_by_id("m3-s-del").unwrap().as_node().text_content(),
      "A1S1",
    )
    r.check_eq_str(
      "m03 empty sentinel drift: healed empty_b updates live",
      @dom.get_element_by_id("m3-s-txt").unwrap().as_node().text_content(),
      "B2S2",
    )
    r.check_eq_str(
      "m03 empty sentinel drift: healed empty_c updates live",
      @dom.get_element_by_id("m3-s-el").unwrap().as_node().text_content(),
      "C3S3",
    )
    r.check_eq_str(
      "m03 empty sentinel drift: healed non_empty_d updates live",
      @dom.get_element_by_id("m3-t-del").unwrap().as_node().text_content(),
      "D4S4",
    )
    root.destroy()
    empty_a.dispose()
    empty_b.dispose()
    empty_c.dispose()
    non_empty_d.dispose()
    r.check_clean("m03 empty sentinel drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #1b: Static attribute, id, boolean attr, SVG attr, and static class drift
/// all report AttrDrift, preserve 100% element identity, and overwrite DOM values;
/// positive control confirms combined `..class("a")..attr("class", "b")` yields 0 drift.
fn test_m03_static_attr_id_bool_svg_class_drift(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Positive control: combined ..class("a")..attr("class", "b") has 0 AttrDrift!
  {
    let view = @core.div()
      ..id("m3-cls-ok")
      ..class("alpha")
      ..attr("class", "beta")
      ..text("ok")
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)
    let orig = @dom.get_element_by_id("m3-cls-ok").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check_eq_int(
      "m03 class+attr positive control: zero AttrDrift",
      mismatches.length(),
      0,
    )
    r.check(
      "m03 class+attr positive control: identity preserved",
      orig.same_element(@dom.get_element_by_id("m3-cls-ok").unwrap()),
    )
    r.check_eq_str(
      "m03 class+attr positive control: composed class intact",
      orig.get_class_name(),
      "alpha beta",
    )
    root.destroy()
    r.check_clean("m03 class+attr positive control: clean", rt)
  }

  // 2. Comprehensive AttrDrift matrix: id, title, bool disabled (true/false),
  //    aria-expanded (false literal), static class, SVG viewBox/strokeWidth/xlink:href.
  {
    let view = @core.div()
      ..id("m3-attr-root")
      ..child_el(
        @core.div()
        ..id("m3-id-ok")
        ..attr("title", "client-title")
        ..class("btn primary")
        ..text("x"),
      )
      ..child_el(
        @core.button()
        ..id("m3-btn-dis")
        ..disabled(true)
        ..bool_attr("aria-expanded", false)
        ..text("go"),
      )
      ..child_el(@core.button()..id("m3-btn-en")..disabled(false)..text("free"))
      ..child_el(
        @core.svg_el("svg")
        ..id("m3-svg")
        ..attr("viewBox", "0 0 24 24")
        ..class("icon-ok")
        ..child_el(
          @core.svg_el("use")
          ..id("m3-use")
          ..attr("strokeWidth", "3")
          ..attr("xlink:href", "#client-sym"),
        ),
      )
      .to_view()

    app.set_inner_html(
      "<div id=\"m3-attr-root\">" +
      "<div id=\"WRONG-ID\" title=\"HACK\" class=\"stale-cls\"><!--facet:t-->x<!--facet:/t--></div>" +
      "<button id=\"m3-btn-dis\" aria-expanded=\"true\"><!--facet:t-->go<!--facet:/t--></button>" +
      "<button id=\"m3-btn-en\" disabled=\"\"><!--facet:t-->free<!--facet:/t--></button>" +
      "<svg id=\"m3-svg\" viewBox=\"0 0 10 10\" class=\"icon-bad\"><use id=\"m3-use\" stroke-width=\"1\" xlink:href=\"#old-sym\"></use></svg>" +
      "</div><!--root-->",
    )

    let id_el_before = @dom.get_element_by_id("WRONG-ID").unwrap()
    let btn_dis_before = @dom.get_element_by_id("m3-btn-dis").unwrap()
    let btn_en_before = @dom.get_element_by_id("m3-btn-en").unwrap()
    let svg_before = @dom.get_element_by_id("m3-svg").unwrap()
    let use_before = @dom.get_element_by_id("m3-use").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root_errors : Array[String] = []
    let root = @core.create_root(rt, app)
    ignore(root.on_error(fn(msg) { root_errors.push(msg) }))
    @hydration.hydrate_into_root(
      root,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    // Expected AttrDrift: class + id + title (3) + disabled(true) + aria-expanded (2)
    // + disabled(false) (1) + svg class + viewBox (2) + stroke-width + xlink:href (2) = 10
    r.check_eq_int(
      "m03 attr drift: all 10 AttrDrift records reported",
      count_mismatch_kind(mismatches, AttrDrift),
      10,
    )
    r.check_eq_int(
      "m03 attr drift: root.dispatch_error received all 10 AttrDrift messages",
      root_errors.length(),
      10,
    )
    r.check(
      "m03 attr drift: 100% element identity preserved across HTML & SVG",
      id_el_before.same_element(@dom.get_element_by_id("m3-id-ok").unwrap()) &&
      btn_dis_before.same_element(@dom.get_element_by_id("m3-btn-dis").unwrap()) &&
      btn_en_before.same_element(@dom.get_element_by_id("m3-btn-en").unwrap()) &&
      svg_before.same_element(@dom.get_element_by_id("m3-svg").unwrap()) &&
      use_before.same_element(@dom.get_element_by_id("m3-use").unwrap()),
    )
    r.check(
      "m03 attr drift: old WRONG-ID absent",
      @dom.get_element_by_id("WRONG-ID") is None,
    )
    r.check_eq_str(
      "m03 attr drift: title overwritten",
      id_el_before.get_attribute("title").unwrap_or(""),
      "client-title",
    )
    r.check_eq_str(
      "m03 attr drift: static class overwritten",
      id_el_before.get_class_name(),
      "btn primary",
    )
    r.check(
      "m03 attr drift: disabled(true) restored & aria-expanded=\"false\" restored",
      btn_dis_before.has_attribute("disabled") &&
      btn_dis_before.get_attribute("aria-expanded") == Some("false"),
    )
    r.check(
      "m03 attr drift: disabled(false) removed",
      !btn_en_before.has_attribute("disabled"),
    )
    r.check_eq_str(
      "m03 attr drift: SVG class & viewBox overwritten",
      svg_before.get_class_name() +
      "|" +
      svg_before.get_attribute("viewBox").unwrap_or(""),
      "icon-ok|0 0 24 24",
    )
    r.check_eq_str(
      "m03 attr drift: SVG stroke-width & xlink:href overwritten",
      use_before.get_attribute("stroke-width").unwrap_or("") +
      "|" +
      use_before.get_attribute("xlink:href").unwrap_or(""),
      "3|#client-sym",
    )
    root.destroy()
    r.check_clean("m03 attr drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #2a: Tag mismatch never steals next same-tag sibling (with or without id),
/// middle wrong-tag rebuilds middle only, swapped tags/ids preserve client roles,
/// and interstitial junk before static-id element is cleaned while claiming exact id.
fn test_m03_tag_mismatch_no_steal_and_id_junk_cleanup(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Wrong-tag child WITH matching id (`em#a` before `span#b`): must NOT steal `span#b`!
  {
    let a = @delta.atom(rt, "A")
    let b = @delta.atom(rt, "B")
    let view = @core.div()
      ..id("m3-ns1")
      ..child_el(@core.span()..id("m3-ns1-a")..rx_text(a))
      ..child_el(@core.span()..id("m3-ns1-b")..rx_text(b))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-ns1\"><em id=\"m3-ns1-a\"><!--facet:t-->A<!--facet:/t--></em><span id=\"m3-ns1-b\"><!--facet:t-->B<!--facet:/t--></span></div><!--root-->",
    )
    let b_before = @dom.get_element_by_id("m3-ns1-b").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 no-steal (with id): TagMismatch reported",
      has_mismatch_kind(mismatches, TagMismatch),
    )
    r.check(
      "m03 no-steal (with id): em#a removed & span#a rebuilt",
      app.query_selector("em#m3-ns1-a") is None &&
      app.query_selector("span#m3-ns1-a") is Some(_),
    )
    r.check(
      "m03 no-steal (with id): span#b NOT stolen — exact identity preserved",
      b_before.same_element(@dom.get_element_by_id("m3-ns1-b").unwrap()),
    )
    a.set("AA")
    b.set("BB")
    r.check_eq_str(
      "m03 no-steal (with id): both atoms update correct spans",
      @dom.get_element_by_id("m3-ns1-a").unwrap().as_node().text_content() +
      "|" +
      b_before.as_node().text_content(),
      "AA|BB",
    )
    r.check(
      "m03 no-steal (with id): zero residual facet comments",
      !has_residual_facet_marker_comments(app.as_node()),
    )
    root.destroy()
    a.dispose()
    b.dispose()
    r.check_clean("m03 no-steal (with id): clean", rt)
  }

  // 2. Wrong-tag child WITHOUT id (`em` before `span`): must NOT steal second `span`!
  {
    let a = @delta.atom(rt, "A")
    let b = @delta.atom(rt, "B")
    let view = @core.div()
      ..id("m3-ns2")
      ..child_el(@core.span()..rx_text(a))
      ..child_el(@core.span()..rx_text(b))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-ns2\"><em><!--facet:t-->A<!--facet:/t--></em><span><!--facet:t-->B<!--facet:/t--></span></div><!--root-->",
    )
    let second_before = app.query_selector("#m3-ns2 > span").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 no-steal (no id): TagMismatch reported",
      has_mismatch_kind(mismatches, TagMismatch),
    )
    let spans = app.query_selector_all("#m3-ns2 > span")
    r.check(
      "m03 no-steal (no id): em removed & 2 spans exist",
      app.query_selector("#m3-ns2 > em") is None && spans.length() == 2,
    )
    r.check(
      "m03 no-steal (no id): second span preserves exact identity",
      spans[1].same_element(second_before),
    )
    a.set("AA")
    b.set("BB")
    r.check_eq_str(
      "m03 no-steal (no id): both atoms update correct spans",
      spans[0].as_node().text_content() +
      "|" +
      spans[1].as_node().text_content(),
      "AA|BB",
    )
    root.destroy()
    a.dispose()
    b.dispose()
    r.check_clean("m03 no-steal (no id): clean", rt)
  }

  // 3. Middle wrong-tag between correct siblings + swapped tags + swapped same-tag ids.
  {
    let a = @delta.atom(rt, "A")
    let b = @delta.atom(rt, "B")
    let c = @delta.atom(rt, "C")
    let view_mid = @core.div()
      ..id("m3-mid")
      ..child_el(@core.span()..id("m3-mid-a")..rx_text(a))
      ..child_el(@core.span()..id("m3-mid-b")..rx_text(b))
      ..child_el(@core.span()..id("m3-mid-c")..rx_text(c))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-mid\"><span id=\"m3-mid-a\"><!--facet:t-->A<!--facet:/t--></span><em id=\"m3-mid-b\"><!--facet:t-->B<!--facet:/t--></em><span id=\"m3-mid-c\"><!--facet:t-->C<!--facet:/t--></span></div><!--root-->",
    )
    let a_before = @dom.get_element_by_id("m3-mid-a").unwrap()
    let c_before = @dom.get_element_by_id("m3-mid-c").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view_mid,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 middle wrong-tag: #a and #c keep identity, em#b replaced by span#b",
      a_before.same_element(@dom.get_element_by_id("m3-mid-a").unwrap()) &&
      c_before.same_element(@dom.get_element_by_id("m3-mid-c").unwrap()) &&
      app.query_selector("em#m3-mid-b") is None &&
      app.query_selector("span#m3-mid-b") is Some(_),
    )
    a.set("A2")
    b.set("B2")
    c.set("C2")
    r.check_eq_str(
      "m03 middle wrong-tag: all 3 atoms live",
      @dom.get_element_by_id("m3-mid").unwrap().as_node().text_content(),
      "A2B2C2",
    )
    root.destroy()

    // Swapped tags: <p id="a"> + <span id="b"> vs client <span id="a"> + <p id="b">.
    a.set("A")
    b.set("B")
    let view_swap_tag = @core.div()
      ..id("m3-sw-t")
      ..child_el(@core.span()..id("m3-swt-a")..rx_text(a))
      ..child_el(@core.p()..id("m3-swt-b")..rx_text(b))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-sw-t\"><p id=\"m3-swt-a\"><!--facet:t-->A<!--facet:/t--></p><span id=\"m3-swt-b\"><!--facet:t-->B<!--facet:/t--></span></div><!--root-->",
    )
    let m_sw1 : Array[@hydration.HydrationMismatch] = []
    let root2 = @hydration.hydrate_root(
      rt,
      app,
      view_swap_tag,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_sw1.push(m) }),
    )
    r.check(
      "m03 swapped tags: span#a then p#b restored with TagMismatch",
      count_mismatch_kind(m_sw1, TagMismatch) >= 2 &&
      app.query_selector("span#m3-swt-a") is Some(_) &&
      app.query_selector("p#m3-swt-b") is Some(_),
    )
    a.set("AA")
    b.set("BB")
    r.check_eq_str(
      "m03 swapped tags: bindings not cross-wired",
      app.query_selector("span#m3-swt-a").unwrap().as_node().text_content() +
      "|" +
      app.query_selector("p#m3-swt-b").unwrap().as_node().text_content(),
      "AA|BB",
    )
    root2.destroy()

    // Swapped same-tag ids: <span id="b">A</span><span id="a">B</span> vs client <span id="a">{a}</span><span id="b">{b}</span>.
    a.set("A")
    b.set("B")
    let view_swap_id = @core.div()
      ..id("m3-sw-id")
      ..child_el(@core.span()..id("m3-swi-a")..rx_text(a))
      ..child_el(@core.span()..id("m3-swi-b")..rx_text(b))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-sw-id\"><span id=\"m3-swi-b\"><!--facet:t-->A<!--facet:/t--></span><span id=\"m3-swi-a\"><!--facet:t-->B<!--facet:/t--></span></div><!--root-->",
    )
    let root3 = @hydration.hydrate_root(rt, app, view_swap_id)
    let kids = app.query_selector_all("#m3-sw-id > span")
    r.check(
      "m03 swapped same-tag ids: client order a then b restored",
      kids.length() == 2 &&
      kids[0].get_attribute("id") == Some("m3-swi-a") &&
      kids[1].get_attribute("id") == Some("m3-swi-b"),
    )
    a.set("A9")
    b.set("B9")
    r.check_eq_str(
      "m03 swapped same-tag ids: bindings not cross-wired",
      kids[0].as_node().text_content() + "|" + kids[1].as_node().text_content(),
      "A9|B9",
    )
    r.check(
      "m03 swapped same-tag ids: zero residual facet comments",
      !has_residual_facet_marker_comments(app.as_node()),
    )
    root3.destroy()
    a.dispose()
    b.dispose()
    c.dispose()
    r.check_clean("m03 middle/swapped tags & ids: clean", rt)
  }

  // 4. Interstitial mixed different-tag & same-tag wrong-id junk before static-id element:
  //    junk removed (OrphanNode) and target exact-id element claimed with identity preserved!
  {
    let a = @delta.atom(rt, "A")
    let b = @delta.atom(rt, "B")
    let c = @delta.atom(rt, "C")
    let view = @core.div()
      ..id("m3-junk")
      ..child_el(@core.span()..id("m3-j-a")..rx_text(a))
      ..child_el(@core.span()..id("m3-j-b")..rx_text(b))
      ..child_el(@core.span()..id("m3-j-c")..rx_text(c))
      .to_view()
    app.set_inner_html(
      "<div id=\"m3-junk\">" +
      "<span id=\"m3-j-a\"><!--facet:t-->A<!--facet:/t--></span>" +
      "<div id=\"m3-x1\">j1</div><em id=\"m3-x2\">j2</em>" +
      "<span id=\"m3-j-b\"><!--facet:t-->B<!--facet:/t--></span>" +
      "<span id=\"m3-x3\">j3</span><span id=\"m3-x4\">j4</span>" +
      "<span id=\"m3-j-c\"><!--facet:t-->C<!--facet:/t--></span>" +
      "</div><!--root-->",
    )
    let a_before = @dom.get_element_by_id("m3-j-a").unwrap()
    let b_before = @dom.get_element_by_id("m3-j-b").unwrap()
    let c_before = @dom.get_element_by_id("m3-j-c").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 interstitial junk: OrphanNode reported",
      count_mismatch_kind(mismatches, OrphanNode) >= 2,
    )
    r.check(
      "m03 interstitial junk: all 4 junk elements removed",
      @dom.get_element_by_id("m3-x1") is None &&
      @dom.get_element_by_id("m3-x2") is None &&
      @dom.get_element_by_id("m3-x3") is None &&
      @dom.get_element_by_id("m3-x4") is None,
    )
    r.check(
      "m03 interstitial junk: #a, #b, #c all keep exact DOM identity",
      a_before.same_element(@dom.get_element_by_id("m3-j-a").unwrap()) &&
      b_before.same_element(@dom.get_element_by_id("m3-j-b").unwrap()) &&
      c_before.same_element(@dom.get_element_by_id("m3-j-c").unwrap()),
    )
    a.set("A1")
    b.set("B1")
    c.set("C1")
    r.check_eq_str(
      "m03 interstitial junk: all 3 live atoms update claimed spans",
      @dom.get_element_by_id("m3-junk").unwrap().as_node().text_content(),
      "A1B1C1",
    )
    root.destroy()
    a.dispose()
    b.dispose()
    c.dispose()
    r.check_clean("m03 interstitial junk: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #2b: Element trailing orphans (element/text/after RxList) and root container
/// leading/pre-root/trailing orphans (style/script/link/div/text), while strictly
/// preserving `<style data-facet-ssr>` in leading, interleaved, and trailing positions.
fn test_m03_orphan_nodes_and_ssr_style_preservation(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Element trailing mixed junk (element + text + element) and trailing junk after RxList.
  {
    let items = @delta.rx_list(rt, ["x", "y"])
    let a = @delta.atom(rt, "A")
    let view = @core.div()
      ..id("m3-tr")
      ..child_el(
        @core.div()
        ..id("m3-tr-box")
        ..child_el(@core.span()..id("m3-tr-a")..rx_text(a)),
      )
      ..child_el(
        @core.div()
        ..id("m3-tr-list")
        ..rx_list(items, fn(s) { @core.span()..class("it")..text(s).to_view() }),
      )
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)

    let box_el = @dom.get_element_by_id("m3-tr-box").unwrap()
    let a_before = @dom.get_element_by_id("m3-tr-a").unwrap()
    let j1 = @dom.create_element("span")
    j1.set_attribute("id", "m3-tr-j1")
    let j2 = @dom.create_element("div")
    j2.set_attribute("id", "m3-tr-j2")
    box_el.as_node().append_child(j1.as_node())
    box_el.as_node().append_child(@dom.create_text_node("TAIL-TEXT").as_node())
    box_el.as_node().append_child(j2.as_node())

    let list_el = @dom.get_element_by_id("m3-tr-list").unwrap()
    let j3 = @dom.create_element("span")
    j3.set_attribute("id", "m3-tr-j3")
    list_el.as_node().append_child(j3.as_node())

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 element trailing orphans: 4 OrphanNode reported",
      count_mismatch_kind(mismatches, OrphanNode) == 4,
    )
    r.check(
      "m03 element trailing orphans: all trailing junk elements & text removed",
      @dom.get_element_by_id("m3-tr-j1") is None &&
      @dom.get_element_by_id("m3-tr-j2") is None &&
      @dom.get_element_by_id("m3-tr-j3") is None &&
      box_el.as_node().text_content() == "A",
    )
    r.check(
      "m03 element trailing orphans: matched child keeps identity",
      a_before.same_element(@dom.get_element_by_id("m3-tr-a").unwrap()),
    )
    a.set("A2")
    items.push("z")
    r.check_eq_str(
      "m03 element trailing orphans: post-heal updates work",
      box_el.as_node().text_content() +
      "|" +
      list_el.query_selector_all("span.it").length().to_string(),
      "A2|3",
    )
    root.destroy()
    a.dispose()
    items.dispose()
    r.check_clean("m03 element trailing orphans: clean", rt)
  }

  // 2. Container leading non-SSR style/script/link/div + interleaved <style data-facet-ssr>
  //    + pre-root junk + trailing junk + trailing <style data-facet-ssr>.
  {
    let a = @delta.atom(rt, "OK")
    let view = @core.div()..id("m3-root-ok")..rx_text(a).to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    let html_with_orphans = "<div id=\"m3-lead-div\">lead</div>" +
      "<style id=\"m3-evil-style\">.evil{}</style>" +
      "<style data-facet-ssr id=\"m3-keep-lead\">.lead{color:green}</style>" +
      "<script id=\"m3-evil-script\" type=\"text/plain\">noop</script>" +
      "<link id=\"m3-evil-link\" rel=\"stylesheet\" href=\"data:text/css,\">" +
      replace_first(
        ssr.html,
        "<!--root-->",
        "<div id=\"m3-pre-root\">pre</div><!--root--><div id=\"m3-trail-div\">trail</div><style data-facet-ssr id=\"m3-keep-trail\">.trail{color:blue}</style>TAIL",
      )
    app.set_inner_html(html_with_orphans)

    let orig_root = @dom.get_element_by_id("m3-root-ok").unwrap()
    let orig_lead_ssr = @dom.get_element_by_id("m3-keep-lead").unwrap()
    let orig_trail_ssr = @dom.get_element_by_id("m3-keep-trail").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check(
      "m03 root orphans: OrphanNode reported",
      has_mismatch_kind(mismatches, OrphanNode),
    )
    r.check(
      "m03 root orphans: all non-ssr leading/pre-root/trailing orphans removed",
      @dom.get_element_by_id("m3-lead-div") is None &&
      @dom.get_element_by_id("m3-evil-style") is None &&
      @dom.get_element_by_id("m3-evil-script") is None &&
      @dom.get_element_by_id("m3-evil-link") is None &&
      @dom.get_element_by_id("m3-pre-root") is None &&
      @dom.get_element_by_id("m3-trail-div") is None,
    )
    r.check(
      "m03 root orphans: BOTH <style data-facet-ssr> tags preserved with exact identity",
      orig_lead_ssr.same_element(
        @dom.get_element_by_id("m3-keep-lead").unwrap(),
      ) &&
      orig_trail_ssr.same_element(
        @dom.get_element_by_id("m3-keep-trail").unwrap(),
      ),
    )
    r.check(
      "m03 root orphans: matched #m3-root-ok preserved with exact identity",
      orig_root.same_element(@dom.get_element_by_id("m3-root-ok").unwrap()),
    )
    a.set("OK2")
    r.check_eq_str(
      "m03 root orphans: root reactive update works",
      orig_root.as_node().text_content(),
      "OK2",
    )
    root.destroy()
    // Both <style data-facet-ssr> remain after destroy for Q-03 style handoff!
    r.check(
      "m03 root orphans: <style data-facet-ssr> untouched by root.destroy()",
      @dom.get_element_by_id("m3-keep-lead") is Some(_) &&
      @dom.get_element_by_id("m3-keep-trail") is Some(_) &&
      @dom.get_element_by_id("m3-root-ok") is None,
    )
    a.dispose()
    r.check_clean("m03 root orphans: clean", rt)
  }

  // 3. Non-id root element with leading non-SSR <style id="evil">: evil removed,
  //    no duplicate root div, no leftover facet markers.
  {
    let view = @core.div()..class("anon-root")..text("clean").to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html("<style id=\"m3-anon-evil\">.bad{}</style>" + ssr.html)
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 anon root leading evil style: evil removed & single div remains",
      @dom.get_element_by_id("m3-anon-evil") is None &&
      app.query_selector_all("div.anon-root").length() == 1 &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    r.check(
      "m03 anon root leading evil style: mismatch reported",
      mismatches.length() > 0,
    )
    root.destroy()
    r.check_clean("m03 anon root leading evil style: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #3a: `FunctionHost` branch drift in both directions (Element/Fragment -> Text,
/// Text -> Element/Fragment, Fragment -> Element, Element A -> Element B) inside both
/// element parents and host slots, preserving sibling identity and live branch switching.
fn test_m03_function_host_branch_drift(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Element-parent FunctionHost drifts with untouched following sibling `<p id="m3-fn-sib">`.
  {
    let ssr_mode = @delta.atom(rt, "el")
    let client_mode = @delta.atom(rt, "text")
    let clicks = Ref(0)

    let make_view = fn(mode_atom : @delta.Atom[String]) {
      @core.div()
      ..id("m3-fn-wrap")
      ..child(
        @core.dynamic(fn() {
          let m = mode_atom.get()
          if m == "el" {
            @core.span()
            ..id("m3-fn-el")
            ..on_click(fn(_) { clicks.val = clicks.val + 1 })
            ..text("branch-el")
            .to_view()
          } else if m == "frag" {
            @core.fragment([
              @core.span()..id("m3-fn-f1")..text("F1").to_view(),
              @core.span()..id("m3-fn-f2")..text("F2").to_view(),
            ])
          } else if m == "empty-text" {
            @core.text("")
          } else if m == "p-el" {
            @core.p()..id("m3-fn-p")..text("branch-p").to_view()
          } else {
            @core.text("branch-text")
          }
        }),
      )
      ..child_el(@core.p()..id("m3-fn-sib")..text("KEEP-SIB"))
      .to_view()
    }

    // (a) SSR = Element, Client = Text
    {
      ssr_mode.set("el")
      client_mode.set("text")
      let ssr = @ssr.render_to_string(rt, make_view(ssr_mode)) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr.html)
      let sib_before = @dom.get_element_by_id("m3-fn-sib").unwrap()
      let mismatches : Array[@hydration.HydrationMismatch] = []
      let root = @hydration.hydrate_root(
        rt,
        app,
        make_view(client_mode),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
          mismatches.push(m)
        }),
      )
      r.check(
        "m03 fn drift (el->text): TextMismatch reported",
        has_mismatch_kind(mismatches, TextMismatch),
      )
      r.check(
        "m03 fn drift (el->text): sibling identity preserved & zero facet markers",
        sib_before.same_element(@dom.get_element_by_id("m3-fn-sib").unwrap()) &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      r.check_eq_str(
        "m03 fn drift (el->text): DOM content matches client branch",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "branch-textKEEP-SIB",
      )
      client_mode.set("el")
      @dom.get_element_by_id("m3-fn-el").unwrap().click()
      r.check(
        "m03 fn drift (el->text): reactive toggle back to element + click works",
        clicks.val == 1 &&
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content() ==
        "branch-elKEEP-SIB",
      )
      root.destroy()
    }

    // (b) SSR = Fragment, Client = empty Text ("")
    {
      ssr_mode.set("frag")
      client_mode.set("empty-text")
      let ssr = @ssr.render_to_string(rt, make_view(ssr_mode)) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr.html)
      let sib_before = @dom.get_element_by_id("m3-fn-sib").unwrap()
      let mismatches : Array[@hydration.HydrationMismatch] = []
      let root = @hydration.hydrate_root(
        rt,
        app,
        make_view(client_mode),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
          mismatches.push(m)
        }),
      )
      r.check(
        "m03 fn drift (frag->empty-text): EmptySentinelMissing reported",
        has_mismatch_kind(mismatches, EmptySentinelMissing),
      )
      r.check(
        "m03 fn drift (frag->empty-text): old fragment cleaned, sibling preserved, zero markers",
        @dom.get_element_by_id("m3-fn-f1") is None &&
        @dom.get_element_by_id("m3-fn-f2") is None &&
        sib_before.same_element(@dom.get_element_by_id("m3-fn-sib").unwrap()) &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      client_mode.set("text")
      r.check_eq_str(
        "m03 fn drift (frag->empty-text): reactive update to text works",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "branch-textKEEP-SIB",
      )
      root.destroy()
    }

    // (c) SSR = Text, Client = Element
    {
      ssr_mode.set("text")
      client_mode.set("el")
      clicks.val = 0
      let ssr = @ssr.render_to_string(rt, make_view(ssr_mode)) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr.html)
      let sib_before = @dom.get_element_by_id("m3-fn-sib").unwrap()
      let mismatches : Array[@hydration.HydrationMismatch] = []
      let root = @hydration.hydrate_root(
        rt,
        app,
        make_view(client_mode),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
          mismatches.push(m)
        }),
      )
      r.check(
        "m03 fn drift (text->el): TagMismatch reported",
        has_mismatch_kind(mismatches, TagMismatch),
      )
      r.check(
        "m03 fn drift (text->el): sibling preserved & zero facet markers",
        sib_before.same_element(@dom.get_element_by_id("m3-fn-sib").unwrap()) &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      @dom.get_element_by_id("m3-fn-el").unwrap().click()
      r.check_eq_int(
        "m03 fn drift (text->el): event on rebuilt element fires",
        clicks.val,
        1,
      )
      client_mode.set("text")
      r.check_eq_str(
        "m03 fn drift (text->el): toggle back to text works",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "branch-textKEEP-SIB",
      )
      root.destroy()
    }

    // (d) SSR = Text, Client = Fragment (multi-node)
    {
      ssr_mode.set("text")
      client_mode.set("frag")
      let ssr = @ssr.render_to_string(rt, make_view(ssr_mode)) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr.html)
      let sib_before = @dom.get_element_by_id("m3-fn-sib").unwrap()
      let mismatches : Array[@hydration.HydrationMismatch] = []
      let root = @hydration.hydrate_root(
        rt,
        app,
        make_view(client_mode),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
          mismatches.push(m)
        }),
      )
      r.check(
        "m03 fn drift (text->frag): TagMismatch reported & sibling preserved",
        has_mismatch_kind(mismatches, TagMismatch) &&
        sib_before.same_element(@dom.get_element_by_id("m3-fn-sib").unwrap()) &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      r.check_eq_str(
        "m03 fn drift (text->frag): both fragment spans rendered before sibling",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "F1F2KEEP-SIB",
      )
      client_mode.set("p-el")
      r.check_eq_str(
        "m03 fn drift (text->frag): switch to p-el works",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "branch-pKEEP-SIB",
      )
      root.destroy()
    }

    // (e) SSR = Fragment, Client = Element (p-el)
    {
      ssr_mode.set("frag")
      client_mode.set("p-el")
      let ssr = @ssr.render_to_string(rt, make_view(ssr_mode)) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr.html)
      let sib_before = @dom.get_element_by_id("m3-fn-sib").unwrap()
      let mismatches : Array[@hydration.HydrationMismatch] = []
      let root = @hydration.hydrate_root(
        rt,
        app,
        make_view(client_mode),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
          mismatches.push(m)
        }),
      )
      r.check(
        "m03 fn drift (frag->el): TagMismatch reported, old fragment gone, sibling preserved",
        has_mismatch_kind(mismatches, TagMismatch) &&
        @dom.get_element_by_id("m3-fn-f1") is None &&
        @dom.get_element_by_id("m3-fn-f2") is None &&
        sib_before.same_element(@dom.get_element_by_id("m3-fn-sib").unwrap()) &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      r.check_eq_str(
        "m03 fn drift (frag->el): p-el rendered cleanly",
        @dom.get_element_by_id("m3-fn-wrap").unwrap().as_node().text_content(),
        "branch-pKEEP-SIB",
      )
      root.destroy()
    }

    // (f) Host-slot (root) FunctionHost: SSR = Element -> Client = Text, and SSR = Text -> Client = Element.
    {
      let ssr_root_el = @ssr.render_to_string(
        rt,
        @core.dynamic(fn() {
          @core.span()..id("m3-rf-old")..text("old").to_view()
        }),
      ) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr_root_el.html)
      client_mode.set("text")
      let m1 : Array[@hydration.HydrationMismatch] = []
      let root1 = @hydration.hydrate_root(
        rt,
        app,
        @core.dynamic(fn() {
          if client_mode.get() == "text" {
            @core.text("root-text")
          } else {
            @core.strong()..id("m3-rf-new")..text("root-el").to_view()
          }
        }),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m1.push(m) }),
      )
      r.check(
        "m03 root fn drift (el->text): TextMismatch reported, old span gone, zero markers",
        has_mismatch_kind(m1, TextMismatch) &&
        @dom.get_element_by_id("m3-rf-old") is None &&
        app.as_node().text_content() == "root-text" &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      client_mode.set("el")
      r.check_eq_str(
        "m03 root fn drift (el->text): switch to element works",
        app.as_node().text_content(),
        "root-el",
      )
      root1.destroy()

      let ssr_root_txt = @ssr.render_to_string(
        rt,
        @core.dynamic(fn() { @core.text("ssr-txt") }),
      ) catch {
        _ => abort("ssr err")
      }
      app.set_inner_html(ssr_root_txt.html)
      let m2 : Array[@hydration.HydrationMismatch] = []
      let root2 = @hydration.hydrate_root(
        rt,
        app,
        @core.dynamic(fn() {
          if client_mode.get() == "el" {
            @core.section()..id("m3-rf-sec")..text("client-sec").to_view()
          } else {
            @core.text("back-txt")
          }
        }),
        options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m2.push(m) }),
      )
      r.check(
        "m03 root fn drift (text->el): TagMismatch reported, section rendered, zero markers",
        has_mismatch_kind(m2, TagMismatch) &&
        @dom.get_element_by_id("m3-rf-sec") is Some(_) &&
        app.as_node().text_content() == "client-sec" &&
        !has_residual_facet_marker_comments(app.as_node()),
      )
      client_mode.set("text")
      r.check_eq_str(
        "m03 root fn drift (text->el): switch to text works",
        app.as_node().text_content(),
        "back-txt",
      )
      root2.destroy()
    }

    ssr_mode.dispose()
    client_mode.dispose()
    r.check_clean("m03 fn branch drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #3b: `RxList` extra rows, fewer rows, empty-to-nonempty, nonempty-to-empty,
/// and row structure drift (CompactElementHost <-> non-element Fragment row) with
/// sibling & matched-row identity preservation and full subsequent list mutations.
fn test_m03_rx_list_length_and_row_structure_drift(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Extra SSR rows (4 SSR rows vs 2 client rows) + untouched following sibling.
  {
    let ssr_items = @delta.rx_list(rt, ["r0", "r1", "r2", "r3"])
    let client_items = @delta.rx_list(rt, ["r0", "r1"])
    let make_view = fn(list : @delta.RxList[String]) {
      @core.div()
      ..id("m3-rl-extra")
      ..rx_list(list, fn(s) { @core.li()..id("m3-e-" + s)..text(s).to_view() })
      ..child_el(@core.p()..id("m3-rl-e-sib")..text("AFTER"))
      .to_view()
    }
    let ssr = @ssr.render_to_string(rt, make_view(ssr_items)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr.html)
    let r0_before = @dom.get_element_by_id("m3-e-r0").unwrap()
    let r1_before = @dom.get_element_by_id("m3-e-r1").unwrap()
    let sib_before = @dom.get_element_by_id("m3-rl-e-sib").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      make_view(client_items),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 rx_list extra rows: ListLengthMismatch reported",
      has_mismatch_kind(mismatches, ListLengthMismatch),
    )
    r.check(
      "m03 rx_list extra rows: extra r2/r3 removed, r0/r1 & sib preserve identity",
      @dom.get_element_by_id("m3-e-r2") is None &&
      @dom.get_element_by_id("m3-e-r3") is None &&
      r0_before.same_element(@dom.get_element_by_id("m3-e-r0").unwrap()) &&
      r1_before.same_element(@dom.get_element_by_id("m3-e-r1").unwrap()) &&
      sib_before.same_element(@dom.get_element_by_id("m3-rl-e-sib").unwrap()),
    )
    client_items.push("r9")
    client_items.reposition(2, 0)
    r.check_eq_str(
      "m03 rx_list extra rows: post-heal push+reposition work",
      @dom.get_element_by_id("m3-rl-extra").unwrap().as_node().text_content(),
      "r9r0r1AFTER",
    )
    client_items.clear()
    r.check_eq_str(
      "m03 rx_list extra rows: post-heal clear works",
      @dom.get_element_by_id("m3-rl-extra").unwrap().as_node().text_content(),
      "AFTER",
    )
    root.destroy()
    ssr_items.dispose()
    client_items.dispose()
    r.check_clean("m03 rx_list extra rows: clean", rt)
  }

  // 2. Fewer SSR rows (1 SSR row vs 3 client rows, and 0 SSR rows vs 2 client rows).
  {
    let ssr_items = @delta.rx_list(rt, ["a"])
    let client_items = @delta.rx_list(rt, ["a", "b", "c"])
    let make_view = fn(list : @delta.RxList[String]) {
      @core.div()
      ..id("m3-rl-few")
      ..rx_list(list, fn(s) { @core.li()..id("m3-f-" + s)..text(s).to_view() })
      ..child_el(@core.p()..id("m3-rl-f-sib")..text("AFTER"))
      .to_view()
    }
    let ssr = @ssr.render_to_string(rt, make_view(ssr_items)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr.html)
    let a_before = @dom.get_element_by_id("m3-f-a").unwrap()
    let sib_before = @dom.get_element_by_id("m3-rl-f-sib").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      make_view(client_items),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check_eq_int(
      "m03 rx_list fewer rows: 1 ListLengthMismatch reported",
      count_mismatch_kind(mismatches, ListLengthMismatch),
      1,
    )
    r.check(
      "m03 rx_list fewer rows: row a & sibling preserve identity, b & c inserted",
      a_before.same_element(@dom.get_element_by_id("m3-f-a").unwrap()) &&
      sib_before.same_element(@dom.get_element_by_id("m3-rl-f-sib").unwrap()) &&
      @dom.get_element_by_id("m3-f-b") is Some(_) &&
      @dom.get_element_by_id("m3-f-c") is Some(_),
    )
    ignore(client_items.splice(1, 1, inserted=["b2"]))
    r.check_eq_str(
      "m03 rx_list fewer rows: post-heal splice works",
      @dom.get_element_by_id("m3-rl-few").unwrap().as_node().text_content(),
      "ab2cAFTER",
    )
    root.destroy()
    ssr_items.dispose()
    client_items.dispose()
    r.check_clean("m03 rx_list fewer rows: clean", rt)
  }

  // 3. Row structure drift:
  //    (a) Row 0 SSR = CompactElementHost, Client = Fragment; Row 1 matched!
  //    (b) Row 0 SSR = Fragment (with <!--facet:r-->), Client = CompactElementHost; Row 1 matched!
  {
    let list_a = @delta.rx_list(rt, ["0", "1"])
    let make_compact_view = fn(l : @delta.RxList[String]) {
      @core.div()
      ..id("m3-row-drift")
      ..rx_list(l, fn(s) { @core.li()..id("m3-rd-" + s)..text(s).to_view() })
      ..child_el(@core.p()..id("m3-rd-sib")..text("SIB"))
      .to_view()
    }
    let make_mixed_view = fn(l : @delta.RxList[String]) {
      @core.div()
      ..id("m3-row-drift")
      ..rx_list(l, fn(s) {
        if s == "0" {
          @core.fragment([
            @core.span()..id("m3-rd-0a")..text("0A").to_view(),
            @core.span()..id("m3-rd-0b")..text("0B").to_view(),
          ])
        } else {
          @core.li()..id("m3-rd-" + s)..text(s).to_view()
        }
      })
      ..child_el(@core.p()..id("m3-rd-sib")..text("SIB"))
      .to_view()
    }

    // (a) SSR compact -> Client mixed (row 0 becomes Fragment, row 1 stays li#m3-rd-1)
    let ssr_compact = @ssr.render_to_string(rt, make_compact_view(list_a)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr_compact.html)
    let r1_before = @dom.get_element_by_id("m3-rd-1").unwrap()
    let sib_before = @dom.get_element_by_id("m3-rd-sib").unwrap()
    let m_a : Array[@hydration.HydrationMismatch] = []
    let root_a = @hydration.hydrate_root(
      rt,
      app,
      make_mixed_view(list_a),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_a.push(m) }),
    )
    r.check(
      "m03 row drift (compact->frag): TagMismatch reported, li#0 gone, li#1 & sib preserved",
      has_mismatch_kind(m_a, TagMismatch) &&
      @dom.get_element_by_id("m3-rd-0") is None &&
      @dom.get_element_by_id("m3-rd-0a") is Some(_) &&
      @dom.get_element_by_id("m3-rd-0b") is Some(_) &&
      r1_before.same_element(@dom.get_element_by_id("m3-rd-1").unwrap()) &&
      sib_before.same_element(@dom.get_element_by_id("m3-rd-sib").unwrap()) &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    list_a.push("2")
    r.check_eq_str(
      "m03 row drift (compact->frag): post-heal push works",
      @dom.get_element_by_id("m3-row-drift").unwrap().as_node().text_content(),
      "0A0B12SIB",
    )
    root_a.destroy()

    // (b) SSR mixed (row 0 has <!--facet:r-->..<!--rx list item-->) -> Client compact
    let list_b = @delta.rx_list(rt, ["0", "1"])
    let ssr_mixed = @ssr.render_to_string(rt, make_mixed_view(list_b)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr_mixed.html)
    let r1_b_before = @dom.get_element_by_id("m3-rd-1").unwrap()
    let sib_b_before = @dom.get_element_by_id("m3-rd-sib").unwrap()
    let m_b : Array[@hydration.HydrationMismatch] = []
    let root_b = @hydration.hydrate_root(
      rt,
      app,
      make_compact_view(list_b),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_b.push(m) }),
    )
    r.check(
      "m03 row drift (frag->compact): TagMismatch reported, frag gone, li#1 & sib preserved, zero markers",
      has_mismatch_kind(m_b, TagMismatch) &&
      @dom.get_element_by_id("m3-rd-0a") is None &&
      @dom.get_element_by_id("m3-rd-0b") is None &&
      @dom.get_element_by_id("m3-rd-0") is Some(_) &&
      r1_b_before.same_element(@dom.get_element_by_id("m3-rd-1").unwrap()) &&
      sib_b_before.same_element(@dom.get_element_by_id("m3-rd-sib").unwrap()) &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    list_b.reposition(1, 0)
    r.check_eq_str(
      "m03 row drift (frag->compact): post-heal reposition works",
      @dom.get_element_by_id("m3-row-drift").unwrap().as_node().text_content(),
      "10SIB",
    )
    root_b.destroy()
    list_a.dispose()
    list_b.dispose()
    r.check_clean("m03 row drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #3c: Structural comment anchor missing (`<!--empty-->`, `<!--fragment start-->`,
/// `<!--array item-->`, `<!--computed node-->`, `<!--reusable-->`, `<!--rx list-->`,
/// `<!--root-->`): every one reports `CommentAnchorMissing`, inserts a fresh anchor in
/// place, preserves sibling/child element identities, and leaves zero residual markers.
fn test_m03_comment_anchor_missing_all_types(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  // 1. Missing <!--empty--> before matched sibling.
  {
    let view = @core.div()
      ..id("m3-anc-1")
      ..child(@core.empty())
      ..child_el(@core.span()..id("m3-anc-s1")..text("S1"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--empty-->", ""))
    let s1 = @dom.get_element_by_id("m3-anc-s1").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (empty): CommentAnchorMissing + sibling identity preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      s1.same_element(@dom.get_element_by_id("m3-anc-s1").unwrap()),
    )
    root.destroy()
  }

  // 2. Missing <!--fragment start--> on root Fragment.
  {
    let view = @core.fragment([
      @core.span()..id("m3-anc-f1")..text("F1").to_view(),
      @core.span()..id("m3-anc-f2")..text("F2").to_view(),
    ])
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--fragment start-->", ""))
    let f1 = @dom.get_element_by_id("m3-anc-f1").unwrap()
    let f2 = @dom.get_element_by_id("m3-anc-f2").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (fragment start): CommentAnchorMissing + both children preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      f1.same_element(@dom.get_element_by_id("m3-anc-f1").unwrap()) &&
      f2.same_element(@dom.get_element_by_id("m3-anc-f2").unwrap()),
    )
    root.destroy()
  }

  // 3. Missing <!--array item--> inside StaticArray.
  {
    let view = @core.div()
      ..id("m3-anc-3")
      ..child(
        @core.static_array([
          @core.span()..id("m3-anc-a1")..text("A1").to_view(),
          @core.span()..id("m3-anc-a2")..text("A2").to_view(),
        ]),
      )
      ..child_el(@core.span()..id("m3-anc-s3")..text("S3"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_first(ssr.html, "<!--array item-->", ""))
    let a1 = @dom.get_element_by_id("m3-anc-a1").unwrap()
    let a2 = @dom.get_element_by_id("m3-anc-a2").unwrap()
    let s3 = @dom.get_element_by_id("m3-anc-s3").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (array item): CommentAnchorMissing + a1/a2/s3 preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      a1.same_element(@dom.get_element_by_id("m3-anc-a1").unwrap()) &&
      a2.same_element(@dom.get_element_by_id("m3-anc-a2").unwrap()) &&
      s3.same_element(@dom.get_element_by_id("m3-anc-s3").unwrap()),
    )
    root.destroy()
  }

  // 4. Missing <!--computed node--> on Dynamic element before matched sibling.
  {
    let flag = @delta.atom(rt, true)
    let view = @core.div()
      ..id("m3-anc-4")
      ..child(
        @core.dynamic(fn() {
          if flag.get() {
            @core.span()..id("m3-anc-c1")..text("C1").to_view()
          } else {
            @core.em()..id("m3-anc-c2")..text("C2").to_view()
          }
        }),
      )
      ..child_el(@core.span()..id("m3-anc-s4")..text("S4"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--computed node-->", ""))
    let c1 = @dom.get_element_by_id("m3-anc-c1").unwrap()
    let s4 = @dom.get_element_by_id("m3-anc-s4").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (computed node): CommentAnchorMissing + c1 & s4 preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      c1.same_element(@dom.get_element_by_id("m3-anc-c1").unwrap()) &&
      s4.same_element(@dom.get_element_by_id("m3-anc-s4").unwrap()),
    )
    flag.set(false)
    r.check(
      "m03 anchor missing (computed node): reactive branch switch works & s4 still preserved",
      @dom.get_element_by_id("m3-anc-c2") is Some(_) &&
      s4.same_element(@dom.get_element_by_id("m3-anc-s4").unwrap()),
    )
    root.destroy()
    flag.dispose()
  }

  // 5. Missing <!--reusable--> before matched sibling + cross-parent move after hydrate.
  {
    let slot_toggle = @delta.atom(rt, true)
    let handle = @core.create_reusable(
      @core.span()..id("m3-anc-ru")..text("RU").to_view(),
    )
    let view = @core.div()
      ..id("m3-anc-5")
      ..child_el(
        @core.div()
        ..id("m3-anc-ru-a")
        ..child(
          @core.dynamic(fn() {
            if slot_toggle.get() {
              @core.reusable(handle)
            } else {
              @core.empty()
            }
          }),
        )
        ..child_el(@core.span()..id("m3-anc-s5")..text("S5")),
      )
      ..child_el(
        @core.div()
        ..id("m3-anc-ru-b")
        ..child(
          @core.dynamic(fn() {
            if !slot_toggle.get() {
              @core.reusable(handle)
            } else {
              @core.empty()
            }
          }),
        ),
      )
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--reusable-->", ""))
    let ru_before = @dom.get_element_by_id("m3-anc-ru").unwrap()
    let s5_before = @dom.get_element_by_id("m3-anc-s5").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (reusable): CommentAnchorMissing + ru & s5 preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      ru_before.same_element(@dom.get_element_by_id("m3-anc-ru").unwrap()) &&
      s5_before.same_element(@dom.get_element_by_id("m3-anc-s5").unwrap()),
    )
    slot_toggle.set(false)
    r.check(
      "m03 anchor missing (reusable): cross-parent move preserves exact ru identity",
      ru_before.same_element(
        @dom.get_element_by_id("m3-anc-ru-b")
        .unwrap()
        .query_selector("#m3-anc-ru")
        .unwrap(),
      ),
    )
    root.destroy()
    slot_toggle.dispose()
  }

  // 6. Missing <!--rx list--> before matched sibling: must NOT eat sibling!
  {
    let items = @delta.rx_list(rt, ["x1", "x2"])
    let view = @core.div()
      ..id("m3-anc-6")
      ..rx_list(items, fn(s) {
        @core.li()..id("m3-anc-" + s)..text(s).to_view()
      })
      ..child_el(@core.span()..id("m3-anc-s6")..text("S6"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--rx list-->", ""))
    let x1_before = @dom.get_element_by_id("m3-anc-x1").unwrap()
    let x2_before = @dom.get_element_by_id("m3-anc-x2").unwrap()
    let s6_before = @dom.get_element_by_id("m3-anc-s6").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (rx list): CommentAnchorMissing (no ListLengthMismatch) + rows & s6 preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      count_mismatch_kind(m, ListLengthMismatch) == 0 &&
      x1_before.same_element(@dom.get_element_by_id("m3-anc-x1").unwrap()) &&
      x2_before.same_element(@dom.get_element_by_id("m3-anc-x2").unwrap()) &&
      s6_before.same_element(@dom.get_element_by_id("m3-anc-s6").unwrap()),
    )
    items.push("x3")
    r.check_eq_str(
      "m03 anchor missing (rx list): push inserts before s6",
      @dom.get_element_by_id("m3-anc-6").unwrap().as_node().text_content(),
      "x1x2x3S6",
    )
    root.destroy()
    items.dispose()
  }

  // 7. Missing <!--root--> at end of container.
  {
    let view = @core.div()..id("m3-anc-7")..text("root-ok").to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(replace_all(ssr.html, "<!--root-->", ""))
    let d7 = @dom.get_element_by_id("m3-anc-7").unwrap()
    let m : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(x) { m.push(x) }),
    )
    r.check(
      "m03 anchor missing (root): CommentAnchorMissing + root element preserved",
      count_mismatch_kind(m, CommentAnchorMissing) == 1 &&
      d7.same_element(@dom.get_element_by_id("m3-anc-7").unwrap()) &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    root.destroy()
    r.check(
      "m03 anchor missing (root): destroy cleans container",
      @dom.get_element_by_id("m3-anc-7") is None,
    )
  }

  r.check_clean("m03 comment anchor missing (all 7): clean", rt)
  @core.disable_retained_diagnostics()
}

///|
/// M-03 #3d: `Portal` target missing (`PortalTargetMissing` without aborting, preserving
/// main-tree siblings) and `Portal` container content/orphan drift (preserving
/// `<style data-facet-ssr>` inside portal and healing portal subtree live).
fn test_m03_portal_target_missing_and_portal_content_drift(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // 1. Portal target missing: must NOT abort, reports PortalTargetMissing once to
  //    both on_mismatch and root.on_error, main-tree sibling preserves identity.
  {
    let sib_txt = @delta.atom(rt, "sib-live")
    let view = @core.div()
      ..id("m3-pm-wrap")
      ..child(
        @core.portal_to_id(
          "m3-nonexistent-portal-container",
          @core.div()..id("m3-pm-body")..text("never").to_view(),
        ),
      )
      ..child_el(@core.span()..id("m3-pm-sib")..rx_text(sib_txt))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)
    let sib_before = @dom.get_element_by_id("m3-pm-sib").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root_errors : Array[String] = []
    let root = @core.create_root(rt, app)
    ignore(root.on_error(fn(msg) { root_errors.push(msg) }))
    @hydration.hydrate_into_root(
      root,
      view,
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )

    r.check_eq_int(
      "m03 portal target missing: 1 PortalTargetMissing reported",
      count_mismatch_kind(mismatches, PortalTargetMissing),
      1,
    )
    r.check_eq_int(
      "m03 portal target missing: root.on_error dispatched exactly once (no double dispatch)",
      root_errors.length(),
      1,
    )
    r.check(
      "m03 portal target missing: main sibling preserves identity",
      sib_before.same_element(@dom.get_element_by_id("m3-pm-sib").unwrap()),
    )
    sib_txt.set("sib-updated")
    r.check_eq_str(
      "m03 portal target missing: main sibling reactive update works",
      sib_before.as_node().text_content(),
      "sib-updated",
    )
    root.destroy()
    sib_txt.dispose()
    r.check_clean("m03 portal target missing: clean", rt)
  }

  // 2. Portal container content drift + leading evil style + trailing junk +
  //    preserved <style data-facet-ssr> inside portal.
  {
    let p_msg = @delta.atom(rt, "client-portal")
    let p_clicks = Ref(0)
    let main_msg = @delta.atom(rt, "main-ok")
    let view = @core.div()
      ..id("m3-pd-main")
      ..child(
        @core.portal_to_id(
          "portal-root",
          @core.div()
          ..id("m3-pd-box")
          ..child_el(
            @core.button()
            ..id("m3-pd-btn")
            ..on_click(fn(_) { p_clicks.val = p_clicks.val + 1 })
            ..rx_text(p_msg),
          )
          ..child_el(@core.span()..id("m3-pd-keep")..text("KEEP-P"))
          .to_view(),
        ),
      )
      ..child_el(@core.span()..id("m3-pd-main-sib")..rx_text(main_msg))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(ssr.html)
    let p_ssr = ssr.portals.get("portal-root").unwrap().html
    // Tamper portal HTML: prepend evil <style>, keep <style data-facet-ssr>,
    // turn <button> into <p>, and append trailing junk!
    let tampered_p = "<style id=\"m3-p-evil\">.bad{}</style>" +
      "<style data-facet-ssr id=\"m3-p-ssr-style\">.p{color:green}</style>" +
      replace_first(
        replace_first(
          p_ssr, "<button id=\"m3-pd-btn\">", "<p id=\"m3-pd-btn\">",
        ),
        "</button>",
        "</p>",
      ) +
      "<div id=\"m3-p-trail\">junk</div>"
    portal_root.set_inner_html(tampered_p)

    let main_sib_before = @dom.get_element_by_id("m3-pd-main-sib").unwrap()
    let p_box_before = @dom.get_element_by_id("m3-pd-box").unwrap()
    let p_keep_before = @dom.get_element_by_id("m3-pd-keep").unwrap()
    let p_ssr_style_before = @dom.get_element_by_id("m3-p-ssr-style").unwrap()

    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(
        portals={ "portal-root": portal_root },
        on_mismatch=fn(m) { mismatches.push(m) },
      ),
    )

    r.check(
      "m03 portal content drift: TagMismatch & OrphanNode reported",
      has_mismatch_kind(mismatches, TagMismatch) &&
      has_mismatch_kind(mismatches, OrphanNode),
    )
    r.check(
      "m03 portal content drift: evil style & trailing junk removed, <style data-facet-ssr> preserved",
      @dom.get_element_by_id("m3-p-evil") is None &&
      @dom.get_element_by_id("m3-p-trail") is None &&
      p_ssr_style_before.same_element(
        @dom.get_element_by_id("m3-p-ssr-style").unwrap(),
      ),
    )
    r.check(
      "m03 portal content drift: main sibling, portal box, and matched portal sibling keep identity",
      main_sib_before.same_element(
        @dom.get_element_by_id("m3-pd-main-sib").unwrap(),
      ) &&
      p_box_before.same_element(@dom.get_element_by_id("m3-pd-box").unwrap()) &&
      p_keep_before.same_element(@dom.get_element_by_id("m3-pd-keep").unwrap()),
    )
    r.check(
      "m03 portal content drift: zero residual facet markers in app & portal",
      !has_residual_facet_marker_comments(app.as_node()) &&
      !has_residual_facet_marker_comments(portal_root.as_node()),
    )
    @dom.get_element_by_id("m3-pd-btn").unwrap().click()
    p_msg.set("healed-portal-live")
    main_msg.set("main-live-2")
    r.check(
      "m03 portal content drift: rebuilt portal button event & reactive updates work",
      p_clicks.val == 1 &&
      @dom.get_element_by_id("m3-pd-btn").unwrap().as_node().text_content() ==
      "healed-portal-live" &&
      main_sib_before.as_node().text_content() == "main-live-2",
    )
    root.destroy()
    r.check(
      "m03 portal content drift: <style data-facet-ssr> remains after destroy",
      @dom.get_element_by_id("m3-p-ssr-style") is Some(_) &&
      @dom.get_element_by_id("m3-pd-box") is None,
    )
    p_msg.dispose()
    main_msg.dispose()
    r.check_clean("m03 portal content drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
/// M-03 #3e: Post-drift synchronous reentrant `root.destroy()` inside a rebuilt
/// node's click handler leaves dual retained diagnostics strictly clean.
fn test_m03_drift_with_reentrant_self_destroy(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_host_pair()

  let root_box : Ref[@core.Root?] = Ref(None)
  let items = @delta.rx_list(rt, ["k1", "k2"])
  let mode = @delta.atom(rt, "btn")
  let view = @core.div()
    ..id("m3-reent")
    ..child(
      @core.dynamic(fn() {
        if mode.get() == "btn" {
          @core.button()
          ..id("m3-reent-btn")
          ..on_click(fn(_) {
            match root_box.val {
              Some(rt_root) => rt_root.destroy()
              None => ()
            }
          })
          ..text("boom")
          .to_view()
        } else {
          @core.text("idle")
        }
      }),
    )
    ..rx_list(items, fn(s) { @core.span()..text(s).to_view() })
    .to_view()

  // Deliberately inject triple drift: FunctionHost text->el + extra RxList row + trailing orphan!
  app.set_inner_html(
    "<div id=\"m3-reent\"><!--facet:t-->stale<!--facet:/t--><span><!--facet:t-->k1<!--facet:/t--></span><span><!--facet:t-->k2<!--facet:/t--></span><span><!--facet:t-->extra<!--facet:/t--></span><!--rx list--><em id=\"m3-reent-junk\">j</em></div><!--root-->",
  )
  let mismatches : Array[@hydration.HydrationMismatch] = []
  let root = @hydration.hydrate_root(
    rt,
    app,
    view,
    options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
      mismatches.push(m)
    }),
  )
  root_box.val = Some(root)
  r.check(
    "m03 drift + reentrant destroy: TagMismatch, ListLengthMismatch, OrphanNode all reported",
    has_mismatch_kind(mismatches, TagMismatch) &&
    has_mismatch_kind(mismatches, ListLengthMismatch) &&
    has_mismatch_kind(mismatches, OrphanNode),
  )
  r.check(
    "m03 drift + reentrant destroy: zero residual facet markers",
    !has_residual_facet_marker_comments(app.as_node()),
  )
  @dom.get_element_by_id("m3-reent-btn").unwrap().click()
  r.check(
    "m03 drift + reentrant destroy: DOM removed on reentrant destroy",
    @dom.get_element_by_id("m3-reent") is None,
  )
  mode.dispose()
  items.dispose()
  r.check_clean("m03 drift + reentrant destroy: clean", rt)
  @core.disable_retained_diagnostics()
}

///|
/// M-03 adversarial compound drifts: consecutive Dynamic siblings (fn1 text->frag
/// while fn2 stays matched), root-level RxList with `<style data-facet-ssr>`,
/// mixed-to-empty RxList, `<table>` tbody drift, empty portal container & missing
/// selector portal, and id drift alongside another same-tag sibling.
fn test_m03_adversarial_compound_drifts(r : Runner) -> Unit {
  @core.enable_retained_diagnostics(reset=true)
  let rt = @delta.Runtime::new()
  let (app, portal_root) = fresh_host_pair()

  // 1. Consecutive Dynamic siblings: fn1 drifts Text -> Fragment while fn2 stays matched Element!
  {
    let fn1_flag = @delta.atom(rt, false)
    let fn2_flag = @delta.atom(rt, true)
    let make_view = fn(f1 : @delta.Atom[Bool]) {
      @core.div()
      ..id("m3-adv-consec")
      ..child(
        @core.dynamic(fn() {
          if f1.get() {
            @core.fragment([
              @core.span()..id("m3-adv-f1a")..text("A").to_view(),
              @core.span()..id("m3-adv-f1b")..text("B").to_view(),
            ])
          } else {
            @core.text("stale-f1")
          }
        }),
      )
      ..child(
        @core.dynamic(fn() {
          if fn2_flag.get() {
            @core.em()..id("m3-adv-f2")..text("KEEP-F2").to_view()
          } else {
            @core.text("f2-off")
          }
        }),
      )
      .to_view()
    }
    let ssr = @ssr.render_to_string(rt, make_view(fn1_flag)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr.html)
    let f2_before = @dom.get_element_by_id("m3-adv-f2").unwrap()
    let client_f1 = @delta.atom(rt, true)
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      make_view(client_f1),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) {
        mismatches.push(m)
      }),
    )
    r.check(
      "m03 adv consecutive Dynamic: TagMismatch reported, fn1 rebuilt, fn2 keeps exact identity",
      has_mismatch_kind(mismatches, TagMismatch) &&
      @dom.get_element_by_id("m3-adv-f1a") is Some(_) &&
      @dom.get_element_by_id("m3-adv-f1b") is Some(_) &&
      f2_before.same_element(@dom.get_element_by_id("m3-adv-f2").unwrap()) &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    client_f1.set(false)
    fn2_flag.set(false)
    r.check_eq_str(
      "m03 adv consecutive Dynamic: both branches update independently",
      @dom.get_element_by_id("m3-adv-consec").unwrap().as_node().text_content(),
      "stale-f1f2-off",
    )
    root.destroy()
    fn1_flag.dispose()
    client_f1.dispose()
    fn2_flag.dispose()
    r.check_clean("m03 adv consecutive Dynamic: clean", rt)
  }

  // 2. Root-level RxList: (a) 3 SSR rows -> 1 client row + <style data-facet-ssr>;
  //    (b) 0 SSR rows -> 2 client rows + <style data-facet-ssr>;
  //    (c) 3 mixed non-element/compact SSR rows -> 0 client rows before matched sibling.
  {
    let ssr_l = @delta.rx_list(rt, ["a", "b", "c"])
    let cli_l = @delta.rx_list(rt, ["a"])
    let make_root_list = fn(l : @delta.RxList[String]) {
      @core.rx_list(l, fn(s) {
        @core.div()..id("m3-adv-rl-" + s)..text(s).to_view()
      })
    }
    let ssr = @ssr.render_to_string(rt, make_root_list(ssr_l)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(
      "<style data-facet-ssr id=\"m3-adv-rl-st\">.rl{}</style>" + ssr.html,
    )
    let a_before = @dom.get_element_by_id("m3-adv-rl-a").unwrap()
    let st_before = @dom.get_element_by_id("m3-adv-rl-st").unwrap()
    let m1 : Array[@hydration.HydrationMismatch] = []
    let r1 = @hydration.hydrate_root(
      rt,
      app,
      make_root_list(cli_l),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m1.push(m) }),
    )
    r.check(
      "m03 adv root RxList extra: ListLengthMismatch, b/c removed, a & ssr style preserved",
      has_mismatch_kind(m1, ListLengthMismatch) &&
      @dom.get_element_by_id("m3-adv-rl-b") is None &&
      @dom.get_element_by_id("m3-adv-rl-c") is None &&
      a_before.same_element(@dom.get_element_by_id("m3-adv-rl-a").unwrap()) &&
      st_before.same_element(@dom.get_element_by_id("m3-adv-rl-st").unwrap()),
    )
    r1.destroy()

    // 0 SSR rows -> 2 client rows at root
    let empty_l : @delta.RxList[String] = @delta.rx_list(rt, [])
    let two_l = @delta.rx_list(rt, ["x", "y"])
    let ssr_e = @ssr.render_to_string(rt, make_root_list(empty_l)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(
      "<style data-facet-ssr id=\"m3-adv-rl-st2\">.rl2{}</style>" + ssr_e.html,
    )
    let st2_before = @dom.get_element_by_id("m3-adv-rl-st2").unwrap()
    let m2 : Array[@hydration.HydrationMismatch] = []
    let r2 = @hydration.hydrate_root(
      rt,
      app,
      make_root_list(two_l),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m2.push(m) }),
    )
    r.check(
      "m03 adv root RxList 0->2: ListLengthMismatch, x & y inserted, ssr style preserved",
      count_mismatch_kind(m2, ListLengthMismatch) == 1 &&
      @dom.get_element_by_id("m3-adv-rl-x") is Some(_) &&
      @dom.get_element_by_id("m3-adv-rl-y") is Some(_) &&
      st2_before.same_element(@dom.get_element_by_id("m3-adv-rl-st2").unwrap()),
    )
    r2.destroy()

    // 3 mixed SSR rows (Fragment + Compact + Empty) -> 0 client rows before matched sibling
    let mixed_ssr = @delta.rx_list(rt, ["frag", "el", "empty"])
    let zero_cli : @delta.RxList[String] = @delta.rx_list(rt, [])
    let make_mixed = fn(l : @delta.RxList[String]) {
      @core.div()
      ..id("m3-adv-mix0")
      ..rx_list(l, fn(k) {
        if k == "frag" {
          @core.fragment([
            @core.span()..id("m3-adv-mf1")..text("1").to_view(),
            @core.span()..id("m3-adv-mf2")..text("2").to_view(),
          ])
        } else if k == "el" {
          @core.span()..id("m3-adv-mel")..text("E").to_view()
        } else {
          @core.empty()
        }
      })
      ..child_el(@core.p()..id("m3-adv-m0-sib")..text("TAIL"))
      .to_view()
    }
    let ssr_m = @ssr.render_to_string(rt, make_mixed(mixed_ssr)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr_m.html)
    let sib_m0 = @dom.get_element_by_id("m3-adv-m0-sib").unwrap()
    let m3 : Array[@hydration.HydrationMismatch] = []
    let r3 = @hydration.hydrate_root(
      rt,
      app,
      make_mixed(zero_cli),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m3.push(m) }),
    )
    r.check(
      "m03 adv mixed 3->0 RxList: ListLengthMismatch, all extra rows removed, sib preserved, zero markers",
      has_mismatch_kind(m3, ListLengthMismatch) &&
      @dom.get_element_by_id("m3-adv-mf1") is None &&
      @dom.get_element_by_id("m3-adv-mel") is None &&
      sib_m0.same_element(@dom.get_element_by_id("m3-adv-m0-sib").unwrap()) &&
      !has_residual_facet_marker_comments(app.as_node()),
    )
    zero_cli.push("el")
    r.check_eq_str(
      "m03 adv mixed 3->0 RxList: post-heal push works before sib",
      @dom.get_element_by_id("m3-adv-mix0").unwrap().as_node().text_content(),
      "ETAIL",
    )
    r3.destroy()

    ssr_l.dispose()
    cli_l.dispose()
    empty_l.dispose()
    two_l.dispose()
    mixed_ssr.dispose()
    zero_cli.dispose()
    r.check_clean("m03 adv root/mixed RxList: clean", rt)
  }

  // 3. `<table>` implicit `<tbody>` drift: extra <tr> in RxList + empty <table> missing <tbody>.
  {
    let ssr_rows = @delta.rx_list(rt, ["t1", "t2", "t3"])
    let cli_rows = @delta.rx_list(rt, ["t1", "t2"])
    let make_tbl = fn(l : @delta.RxList[String]) {
      @core.el("table")
      ..id("m3-adv-tbl")
      ..rx_list(l, fn(s) {
        @core.el("tr")
        ..id("m3-tr-" + s)
        ..child_el(@core.el("td")..text(s))
        .to_view()
      })
      .to_view()
    }
    let ssr_t = @ssr.render_to_string(rt, make_tbl(ssr_rows)) catch {
      _ => abort("ssr err")
    }
    app.set_inner_html(ssr_t.html)
    let tr1_before = @dom.get_element_by_id("m3-tr-t1").unwrap()
    let tr2_before = @dom.get_element_by_id("m3-tr-t2").unwrap()
    let m_t : Array[@hydration.HydrationMismatch] = []
    let rt1 = @hydration.hydrate_root(
      rt,
      app,
      make_tbl(cli_rows),
      options=@hydration.HydrateOptions::new(on_mismatch=fn(m) { m_t.push(m) }),
    )
    r.check(
      "m03 adv table tbody extra row: ListLengthMismatch, t3 removed, t1 & t2 preserved",
      has_mismatch_kind(m_t, ListLengthMismatch) &&
      @dom.get_element_by_id("m3-tr-t3") is None &&
      tr1_before.same_element(@dom.get_element_by_id("m3-tr-t1").unwrap()) &&
      tr2_before.same_element(@dom.get_element_by_id("m3-tr-t2").unwrap()),
    )
    cli_rows.push("t4")
    r.check_eq_str(
      "m03 adv table tbody extra row: post-heal push works",
      @dom.get_element_by_id("m3-adv-tbl").unwrap().as_node().text_content(),
      "t1t2t4",
    )
    rt1.destroy()
    ssr_rows.dispose()
    cli_rows.dispose()
    r.check_clean("m03 adv table tbody drift: clean", rt)
  }

  // 4. Empty portal container self-heal + missing selector portal (no abort!) +
  //    id drift alongside another same-tag sibling (both keep exact identity).
  {
    let p_atom = @delta.atom(rt, "from-empty-portal")
    let view = @core.div()
      ..id("m3-adv-pwrap")
      ..child(
        @core.portal_to_id(
          "portal-root",
          @core.span()..id("m3-adv-p-in")..rx_text(p_atom).to_view(),
        ),
      )
      ..child(
        @core.portal_to_selector(
          ".m3-does-not-exist",
          @core.span()..text("nope").to_view(),
          portal_key="missing-sel",
        ),
      )
      ..child_el(@core.span()..id("m3-adv-id-a")..text("A"))
      ..child_el(@core.span()..id("m3-adv-id-b")..text("B"))
      .to_view()
    let ssr = @ssr.render_to_string(rt, view) catch { _ => abort("ssr err") }
    app.set_inner_html(
      replace_first(ssr.html, "id=\"m3-adv-id-a\"", "id=\"m3-adv-WRONG\""),
    )
    // Intentionally leave portal_root empty!
    portal_root.as_node().clear_children()

    let a_before = @dom.get_element_by_id("m3-adv-WRONG").unwrap()
    let b_before = @dom.get_element_by_id("m3-adv-id-b").unwrap()
    let mismatches : Array[@hydration.HydrationMismatch] = []
    let root = @hydration.hydrate_root(
      rt,
      app,
      view,
      options=@hydration.HydrateOptions::new(
        portals={ "portal-root": portal_root },
        on_mismatch=fn(m) { mismatches.push(m) },
      ),
    )
    r.check(
      "m03 adv empty portal + missing selector + id drift: PortalTargetMissing & AttrDrift reported",
      count_mismatch_kind(mismatches, PortalTargetMissing) == 1 &&
      count_mismatch_kind(mismatches, AttrDrift) == 1 &&
      has_mismatch_kind(mismatches, TagMismatch),
    )
    r.check(
      "m03 adv id drift alongside sibling: BOTH spans preserve exact identity & id healed",
      a_before.same_element(@dom.get_element_by_id("m3-adv-id-a").unwrap()) &&
      b_before.same_element(@dom.get_element_by_id("m3-adv-id-b").unwrap()) &&
      @dom.get_element_by_id("m3-adv-WRONG") is None,
    )
    p_atom.set("portal-live-2")
    r.check_eq_str(
      "m03 adv empty portal: locally healed portal updates live",
      @dom.get_element_by_id("m3-adv-p-in").unwrap().as_node().text_content(),
      "portal-live-2",
    )
    root.destroy()
    p_atom.dispose()
    r.check_clean("m03 adv empty portal + missing sel + id drift: clean", rt)
  }

  @core.disable_retained_diagnostics()
}

///|
fn run_m03_tests(r : Runner) -> Unit {
  test_m03_text_and_empty_sentinel_drift(r)
  test_m03_static_attr_id_bool_svg_class_drift(r)
  test_m03_tag_mismatch_no_steal_and_id_junk_cleanup(r)
  test_m03_orphan_nodes_and_ssr_style_preservation(r)
  test_m03_function_host_branch_drift(r)
  test_m03_rx_list_length_and_row_structure_drift(r)
  test_m03_comment_anchor_missing_all_types(r)
  test_m03_portal_target_missing_and_portal_content_drift(r)
  test_m03_drift_with_reentrant_self_destroy(r)
  test_m03_adversarial_compound_drifts(r)
}
