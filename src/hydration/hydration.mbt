///|
/// Structured category for a hydration drift/mismatch detected while claiming
/// server-rendered DOM against a client `ViewNode` blueprint.
#derive(Eq, Debug)
pub(all) enum HydrationMismatchKind {
  TextMismatch
  EmptySentinelMissing
  TagMismatch
  AttrDrift
  CommentAnchorMissing
  OrphanNode
  ListLengthMismatch
  PortalTargetMissing
}

///|
/// Human-readable canonical name for a `HydrationMismatchKind`.
pub fn HydrationMismatchKind::name(self : HydrationMismatchKind) -> String {
  match self {
    TextMismatch => "TextMismatch"
    EmptySentinelMissing => "EmptySentinelMissing"
    TagMismatch => "TagMismatch"
    AttrDrift => "AttrDrift"
    CommentAnchorMissing => "CommentAnchorMissing"
    OrphanNode => "OrphanNode"
    ListLengthMismatch => "ListLengthMismatch"
    PortalTargetMissing => "PortalTargetMissing"
  }
}

///|
/// Structured hydration mismatch record delivered to `HydrateOptions.on_mismatch`
/// (and summarized to `Root::dispatch_error`).
#derive(Eq, Debug)
pub(all) struct HydrationMismatch {
  kind : HydrationMismatchKind
  expected : String
  actual : String
}

///|
/// Optional configuration passed to `hydrate_root` / `hydrate_root_el`.
pub struct HydrateOptions {
  portals : Map[String, @dom.DomElement]?
  on_mismatch : ((HydrationMismatch) -> Unit)?
}

///|
/// Constructs a `HydrateOptions` value with optional `portals` container map
/// (taking precedence over `document.getElementById(key)`) and `on_mismatch`
/// diagnostic callback.
pub fn HydrateOptions::new(
  portals? : Map[String, @dom.DomElement],
  on_mismatch? : (HydrationMismatch) -> Unit,
) -> HydrateOptions {
  { portals, on_mismatch, }
}

///|
priv struct CursorFrame {
  parent : @dom.DomNode
  mut next_node : @dom.DomNode?
  text_mode : @core.ElementTextMode
  function_bounds : Array[@dom.DomNode?]
}

///|
priv struct CursorHydrateAdapter {
  root : @core.Root
  container : @dom.DomElement
  options : HydrateOptions?
  frames : Array[CursorFrame]
}

///|
fn CursorHydrateAdapter::new(
  root : @core.Root,
  container : @dom.DomElement,
  options : HydrateOptions?,
) -> CursorHydrateAdapter {
  let parent = container.as_node()
  let root_frame : CursorFrame = {
    parent,
    next_node: parent.first_child(),
    text_mode: @core.ElementTextMode::Normal,
    function_bounds: [],
  }
  { root, container, options, frames: [root_frame], }
}

///|
fn CursorHydrateAdapter::top(self : CursorHydrateAdapter) -> CursorFrame {
  self.frames[self.frames.length() - 1]
}

///|
fn is_ssr_style_element(node : @dom.DomNode) -> Bool {
  match node.as_element() {
    Some(el) =>
      !el.is_svg() &&
      @core.ascii_lower_tag(el.tag_name()) == "style" &&
      el.has_attribute("data-facet-ssr")
    None => false
  }
}

///|
fn is_comment_with_data(node : @dom.DomNode, expected : String) -> Bool {
  match node.as_comment() {
    Some(c) => c.data() == expected
    None => false
  }
}

///|
fn is_structural_boundary_comment(node : @dom.DomNode) -> Bool {
  match node.as_comment() {
    Some(c) => {
      let d = c.data()
      d == "root" ||
      d == "rx list" ||
      d == "rx list item" ||
      d == "computed node" ||
      d == "array item" ||
      d == "unhandledChild" ||
      d == "reusable"
    }
    None => false
  }
}

///|
/// Returns `true` for opening markers of composite SSR structural units
/// (`<!--facet:r-->`, `<!--facet:d-->`, `<!--fragment start-->`).
/// Forward exact-id searches must never penetrate across these markers into
/// a non-element row or composite host unit (DEF-08).
fn is_structural_unit_start_comment(node : @dom.DomNode) -> Bool {
  match node.as_comment() {
    Some(c) => {
      let d = c.data()
      d == "facet:r" || d == "facet:d" || d == "fragment start"
    }
    None => false
  }
}

///|
/// Given `start` immediately after an opening `<!--facet:d-->` comment, scans
/// forward with balanced `facet:d` / `computed node` nesting depth and returns
/// the matching closing `<!--computed node-->` comment node (or `None` if absent).
fn find_matching_computed_node(start : @dom.DomNode?) -> @dom.DomNode? {
  let mut cur = start
  let mut depth : Int32 = 1
  while cur is Some(node) {
    if is_comment_with_data(node, "facet:d") {
      depth = depth + 1
    } else if is_comment_with_data(node, "computed node") {
      depth = depth - 1
      if depth == 0 {
        return Some(node)
      }
    }
    cur = node.next_sibling()
  }
  None
}

///|
/// Returns `true` if `target` is equal to `start` or appears as a later sibling.
fn node_is_at_or_after(start : @dom.DomNode?, target : @dom.DomNode) -> Bool {
  let mut cur = start
  while cur is Some(n) {
    if n.same_node(target) {
      return true
    }
    cur = n.next_sibling()
  }
  false
}

///|
fn summarize_node(node_opt : @dom.DomNode?) -> String {
  match node_opt {
    None => "eof"
    Some(node) => {
      let nt = node.node_type()
      if nt == 1 {
        match node.as_element() {
          Some(el) => {
            let tag = @core.ascii_lower_tag(el.tag_name())
            match el.get_attribute("id") {
              Some(id) if id != "" => "Element(<" + tag + "#" + id + ">)"
              _ => "Element(<" + tag + ">)"
            }
          }
          None => "Element"
        }
      } else if nt == 3 {
        "Text(" + node.node_value() + ")"
      } else if nt == 8 {
        match node.as_comment() {
          Some(c) => "Comment(<!--" + c.data() + "-->)"
          None => "Comment"
        }
      } else {
        "Node(type=" + nt.to_string() + ")"
      }
    }
  }
}

///|
fn element_matches_tag(
  el : @dom.DomElement,
  tag : String,
  is_svg : Bool,
) -> Bool {
  if is_svg {
    el.is_svg() &&
    (
      el.tag_name() == tag ||
      @core.ascii_lower_tag(el.tag_name()) == @core.ascii_lower_tag(tag)
    )
  } else {
    !el.is_svg() &&
    @core.ascii_lower_tag(el.tag_name()) == @core.ascii_lower_tag(tag)
  }
}

///|
fn CursorHydrateAdapter::skip_root_ssr_styles(
  self : CursorHydrateAdapter,
) -> Unit {
  if self.frames.length() != 1 {
    return
  }
  let frame = self.frames[0]
  while frame.next_node is Some(node) {
    if is_ssr_style_element(node) {
      frame.next_node = node.next_sibling()
    } else {
      break
    }
  }
}

///|
fn CursorHydrateAdapter::report_mismatch(
  self : CursorHydrateAdapter,
  kind : HydrationMismatchKind,
  expected : String,
  actual : String,
) -> Unit {
  let mismatch : HydrationMismatch = { kind, expected, actual, }
  match self.options {
    Some(opts) =>
      match opts.on_mismatch {
        Some(cb) => cb(mismatch)
        None => ()
      }
    None => ()
  }
  let msg = "[facet] hydration mismatch (" +
    kind.name() +
    "): expected " +
    expected +
    ", got " +
    actual
  ignore(self.root.dispatch_error(msg))
}

///|
/// Drops a single mismatched content unit at `frame.next_node` without touching
/// enclosing structural boundary comments (`root`, `rx list`, `computed node`, etc.).
fn drop_mismatched_unit(frame : CursorFrame) -> Unit {
  match frame.next_node {
    None => ()
    Some(node) => {
      if is_structural_boundary_comment(node) {
        return
      }
      if is_comment_with_data(node, "facet:r") {
        let mut cursor = node.next_sibling()
        node.remove()
        let mut depth : Int32 = 1
        while cursor is Some(cur) && depth > 0 {
          let next = cur.next_sibling()
          if is_comment_with_data(cur, "facet:r") {
            depth = depth + 1
          } else if is_comment_with_data(cur, "rx list item") {
            depth = depth - 1
          }
          cur.remove()
          cursor = next
        }
        frame.next_node = cursor
      } else if is_comment_with_data(node, "facet:d") {
        let mut cursor = node.next_sibling()
        node.remove()
        let mut depth : Int32 = 1
        while cursor is Some(cur) && depth > 0 {
          let next = cur.next_sibling()
          if is_comment_with_data(cur, "facet:d") {
            depth = depth + 1
          } else if is_comment_with_data(cur, "computed node") {
            depth = depth - 1
          }
          cur.remove()
          cursor = next
        }
        // An immediately following `<!--facet:0-->` after `<!--computed node-->`
        // is always the element-parent Dynamic's trailing empty text placeholder.
        match cursor {
          Some(z) if is_comment_with_data(z, "facet:0") => {
            cursor = z.next_sibling()
            z.remove()
          }
          _ => ()
        }
        frame.next_node = cursor
      } else if is_comment_with_data(node, "fragment start") {
        let mut cursor = node.next_sibling()
        node.remove()
        while cursor is Some(cur) {
          if is_structural_boundary_comment(cur) {
            break
          }
          let next = cur.next_sibling()
          cur.remove()
          cursor = next
        }
        frame.next_node = cursor
      } else if is_comment_with_data(node, "facet:t") {
        let mut cursor = node.next_sibling()
        node.remove()
        match cursor {
          Some(mid) if mid.as_text() is Some(_) => {
            cursor = mid.next_sibling()
            mid.remove()
          }
          _ => ()
        }
        match cursor {
          Some(close) if is_comment_with_data(close, "facet:/t") => {
            cursor = close.next_sibling()
            close.remove()
          }
          _ => ()
        }
        frame.next_node = cursor
      } else {
        let after = node.next_sibling()
        node.remove()
        frame.next_node = after
      }
    }
  }
}

///|
/// Searches forward from `start` (without crossing structural boundary comments)
/// for a sibling element matching `(tag, is_svg)` with exact `id == want_id`.
fn find_later_exact_id_sibling(
  start : @dom.DomNode?,
  tag : String,
  is_svg : Bool,
  want_id : String,
) -> @dom.DomElement? {
  let mut cur = start
  while cur is Some(node) {
    if is_structural_boundary_comment(node) ||
      is_structural_unit_start_comment(node) {
      return None
    }
    match node.as_element() {
      Some(el) =>
        if element_matches_tag(el, tag, is_svg) &&
          el.get_attribute("id") == Some(want_id) {
          return Some(el)
        }
      None => ()
    }
    cur = node.next_sibling()
  }
  None
}

///|
/// Removes all sibling nodes starting at `frame.next_node` up to (excluding) `target`.
/// When `preserve_ssr_style` is `true` (root/portal container frame), `<style data-facet-ssr>`
/// elements are preserved untouched for Q-03 style handoff.
fn remove_nodes_before_target(
  frame : CursorFrame,
  target : @dom.DomNode,
  preserve_ssr_style : Bool,
) -> Unit {
  let mut cur = frame.next_node
  while cur is Some(node) {
    if node.same_node(target) {
      break
    }
    let next = node.next_sibling()
    if !(preserve_ssr_style && is_ssr_style_element(node)) {
      node.remove()
    }
    cur = next
  }
}

///|
/// Removes all sibling nodes starting at `frame.next_node` through `target` inclusive,
/// returning `target`'s original `next_sibling`. Preserves `<style data-facet-ssr>`
/// when `preserve_ssr_style` is `true`.
fn remove_nodes_through_target(
  frame : CursorFrame,
  target : @dom.DomNode,
  preserve_ssr_style : Bool,
) -> @dom.DomNode? {
  let after = target.next_sibling()
  remove_nodes_before_target(frame, target, preserve_ssr_style)
  if !(preserve_ssr_style && is_ssr_style_element(target)) {
    target.remove()
  }
  after
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn claim_element(
  self,
  tag,
  is_svg,
  expected_id,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  let expected_desc = match expected_id {
    Some(id) => "Element(<" + tag + "#" + id + ">)"
    None => "Element(<" + tag + ">)"
  }
  match frame.next_node {
    Some(node) =>
      match node.as_element() {
        Some(el) =>
          if element_matches_tag(el, tag, is_svg) {
            match expected_id {
              Some(want_id) =>
                if el.get_attribute("id") == Some(want_id) {
                  frame.next_node = node.next_sibling()
                  @core.ClaimElementResult::Claimed(el)
                } else {
                  match
                    find_later_exact_id_sibling(
                      node.next_sibling(),
                      tag,
                      is_svg,
                      want_id,
                    ) {
                    Some(target_el) => {
                      self.report_mismatch(
                        OrphanNode,
                        expected_desc,
                        summarize_node(Some(node)),
                      )
                      remove_nodes_before_target(
                        frame,
                        target_el.as_node(),
                        self.frames.length() == 1,
                      )
                      frame.next_node = target_el.as_node().next_sibling()
                      @core.ClaimElementResult::Claimed(target_el)
                    }
                    None => {
                      // Same tag matched, no later exact-id sibling: keep element
                      // identity and let verify_static_attr report AttrDrift & sync.
                      frame.next_node = node.next_sibling()
                      @core.ClaimElementResult::Claimed(el)
                    }
                  }
                }
              None => {
                frame.next_node = node.next_sibling()
                @core.ClaimElementResult::Claimed(el)
              }
            }
          } else {
            // Different tag at cursor.
            match expected_id {
              Some(want_id) =>
                if el.get_attribute("id") != Some(want_id) {
                  match
                    find_later_exact_id_sibling(
                      node.next_sibling(),
                      tag,
                      is_svg,
                      want_id,
                    ) {
                    Some(target_el) => {
                      self.report_mismatch(
                        OrphanNode,
                        expected_desc,
                        summarize_node(Some(node)),
                      )
                      remove_nodes_before_target(
                        frame,
                        target_el.as_node(),
                        self.frames.length() == 1,
                      )
                      frame.next_node = target_el.as_node().next_sibling()
                      return @core.ClaimElementResult::Claimed(target_el)
                    }
                    None => ()
                  }
                }
              None => ()
            }
            self.report_mismatch(
              TagMismatch,
              expected_desc,
              summarize_node(Some(node)),
            )
            let after = node.next_sibling()
            node.remove()
            frame.next_node = after
            @core.ClaimElementResult::FallbackInsertBefore(
              frame.parent,
              frame.next_node,
            )
          }
        None => {
          // Non-element node at cursor.
          match expected_id {
            Some(want_id) =>
              if !is_structural_boundary_comment(node) &&
                !is_structural_unit_start_comment(node) {
                match
                  find_later_exact_id_sibling(
                    node.next_sibling(),
                    tag,
                    is_svg,
                    want_id,
                  ) {
                  Some(target_el) => {
                    self.report_mismatch(
                      OrphanNode,
                      expected_desc,
                      summarize_node(Some(node)),
                    )
                    remove_nodes_before_target(
                      frame,
                      target_el.as_node(),
                      self.frames.length() == 1,
                    )
                    frame.next_node = target_el.as_node().next_sibling()
                    return @core.ClaimElementResult::Claimed(target_el)
                  }
                  None => ()
                }
              }
            None => ()
          }
          self.report_mismatch(
            TagMismatch,
            expected_desc,
            summarize_node(Some(node)),
          )
          drop_mismatched_unit(frame)
          @core.ClaimElementResult::FallbackInsertBefore(
            frame.parent,
            frame.next_node,
          )
        }
      }
    None => {
      self.report_mismatch(TagMismatch, expected_desc, "eof")
      @core.ClaimElementResult::FallbackInsertBefore(frame.parent, None)
    }
  }
}

///|
fn format_opt_attr(v : String?) -> String {
  match v {
    Some(s) => "\"" + s + "\""
    None => "<absent>"
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn verify_static_attr(
  self,
  el,
  name,
  expected,
  is_svg,
) {
  if @dom.is_event_name(name) {
    return
  }
  match @dom.resolve_smart_attr_action(name, expected, is_svg) {
    SetClass(v, _) => {
      let actual = el.get_class_name()
      if actual != v {
        self.report_mismatch(
          AttrDrift,
          "class=\"" + v + "\"",
          "class=\"" + actual + "\"",
        )
      }
    }
    RemoveSvgClass =>
      match el.get_attribute("class") {
        Some(actual) =>
          self.report_mismatch(
            AttrDrift,
            "class=<absent>",
            "class=\"" + actual + "\"",
          )
        None => ()
      }
    SetAttrNS(_, local_name, v) => {
      let qname = @core.canonical_attr_key(name, is_svg)
      let actual = match el.get_attribute(qname) {
        Some(a) => Some(a)
        None => el.get_attribute(local_name)
      }
      if actual != Some(v) {
        self.report_mismatch(
          AttrDrift,
          qname + "=\"" + v + "\"",
          qname + "=" + format_opt_attr(actual),
        )
      }
    }
    RemoveAttrNS(_, _) => {
      let qname = @core.canonical_attr_key(name, is_svg)
      match el.get_attribute(qname) {
        Some(actual) =>
          self.report_mismatch(
            AttrDrift,
            qname + "=<absent>",
            qname + "=\"" + actual + "\"",
          )
        None => ()
      }
    }
    SetInputValue(v_opt) => {
      let tag_lower = @core.ascii_lower_tag(el.tag_name())
      if !is_svg && (tag_lower == "textarea" || tag_lower == "select") {
        return
      }
      let actual = el.get_attribute("value")
      if actual != v_opt {
        self.report_mismatch(
          AttrDrift,
          "value=" + format_opt_attr(v_opt),
          "value=" + format_opt_attr(actual),
        )
      }
    }
    SetInnerHtml(_) => ()
    SetAttr(attr_name, v) | SetAttrOnlyProp(attr_name, v) => {
      let actual = el.get_attribute(attr_name)
      if actual != Some(v) {
        self.report_mismatch(
          AttrDrift,
          attr_name + "=\"" + v + "\"",
          attr_name + "=" + format_opt_attr(actual),
        )
      }
    }
    SetHtmlPropOrAttr(attr_name, v) => {
      let lookup = @core.canonical_attr_key(attr_name, is_svg)
      let actual = el.get_attribute(lookup)
      if actual != Some(v) {
        self.report_mismatch(
          AttrDrift,
          lookup + "=\"" + v + "\"",
          lookup + "=" + format_opt_attr(actual),
        )
      }
    }
    RemoveAttr(attr_name) | RemoveHtmlPropOrAttr(attr_name) => {
      let lookup = @core.canonical_attr_key(attr_name, is_svg)
      match el.get_attribute(lookup) {
        Some(actual) =>
          self.report_mismatch(
            AttrDrift,
            lookup + "=<absent>",
            lookup + "=\"" + actual + "\"",
          )
        None => ()
      }
    }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn verify_static_bool_attr(
  self,
  el,
  name,
  expected,
  is_svg,
) {
  let attr_name = @core.canonical_attr_key(name, is_svg)
  if expected {
    if @dom.preserves_false_attr_literal(attr_name) {
      let actual = el.get_attribute(attr_name)
      if actual != Some("true") {
        self.report_mismatch(
          AttrDrift,
          attr_name + "=\"true\"",
          attr_name + "=" + format_opt_attr(actual),
        )
      }
    } else if !el.has_attribute(attr_name) {
      self.report_mismatch(
        AttrDrift,
        attr_name + "=\"true\"",
        attr_name + "=<absent>",
      )
    }
  } else if @dom.preserves_false_attr_literal(attr_name) {
    let actual = el.get_attribute(attr_name)
    if actual != Some("false") {
      self.report_mismatch(
        AttrDrift,
        attr_name + "=\"false\"",
        attr_name + "=" + format_opt_attr(actual),
      )
    }
  } else if el.has_attribute(attr_name) {
    self.report_mismatch(
      AttrDrift,
      attr_name + "=<absent>",
      attr_name + "=\"true\"",
    )
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn verify_static_class(
  self,
  el,
  expected,
  _is_svg,
) {
  let actual = el.get_class_name()
  if actual != expected {
    self.report_mismatch(
      AttrDrift,
      "class=\"" + expected + "\"",
      "class=\"" + actual + "\"",
    )
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn enter_element(
  self,
  el,
  tag,
  is_svg,
) {
  let parent = el.as_node()
  let text_mode = @core.element_text_mode(tag, is_svg)
  self.frames.push({
    parent,
    next_node: parent.first_child(),
    text_mode,
    function_bounds: [],
  })
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn enter_table_tbody(
  self,
  table_el,
) {
  let table_node = table_el.as_node()
  match table_node.first_child() {
    Some(first) =>
      match first.as_element() {
        Some(child_el) =>
          if !child_el.is_svg() &&
            @core.ascii_lower_tag(child_el.tag_name()) == "tbody" {
            self.frames.push({
              parent: table_node,
              next_node: first.next_sibling(),
              text_mode: @core.ElementTextMode::Normal,
              function_bounds: [],
            })
            let tbody_node = child_el.as_node()
            self.frames.push({
              parent: tbody_node,
              next_node: tbody_node.first_child(),
              text_mode: @core.ElementTextMode::Normal,
              function_bounds: [],
            })
            true
          } else {
            false
          }
        None => false
      }
    None => false
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn exit_table_tbody(
  self,
) {
  @core.HydrateAdapter::exit_element(self)
  @core.HydrateAdapter::exit_element(self)
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn exit_element(self) {
  if self.frames.length() <= 1 {
    return
  }
  match self.frames.pop() {
    Some(frame) => {
      let mut cur = frame.next_node
      while cur is Some(orphan) {
        let next = orphan.next_sibling()
        orphan.remove()
        self.report_mismatch(OrphanNode, "eof", summarize_node(Some(orphan)))
        cur = next
      }
    }
    None => ()
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn claim_text(
  self,
  expected,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext =>
      if expected == "" {
        // Empty text contributes 0 characters to HTML5 RCDATA/RAWTEXT text nodes:
        // insert a fresh empty DomText before `frame.next_node` without consuming
        // any remaining sibling text.
        let fresh = @dom.create_text_node("")
        frame.parent.insert_before(fresh.as_node(), frame.next_node)
        fresh
      } else {
        match frame.next_node {
          Some(node) =>
            match node.as_text() {
              Some(t) => {
                let actual = t.data()
                if actual == expected {
                  frame.next_node = node.next_sibling()
                  t
                } else if actual.has_prefix(expected) {
                  // HTML5 merges adjacent text units inside RCDATA/RAWTEXT into
                  // a single DomText node: split in place so the first text node
                  // keeps its DOM identity and subsequent siblings claim the tail.
                  let tail = actual[expected.length():].to_owned()
                  t.set_data(expected)
                  let rem = @dom.create_text_node(tail)
                  frame.parent.insert_before(rem.as_node(), node.next_sibling())
                  frame.next_node = Some(rem.as_node())
                  t
                } else {
                  self.report_mismatch(
                    TextMismatch,
                    "Text(" + expected + ")",
                    "Text(" + actual + ")",
                  )
                  let after = node.next_sibling()
                  node.remove()
                  frame.next_node = after
                  let fresh = @dom.create_text_node(expected)
                  frame.parent.insert_before(fresh.as_node(), frame.next_node)
                  fresh
                }
              }
              None => {
                self.report_mismatch(
                  TextMismatch,
                  "Text(" + expected + ")",
                  summarize_node(Some(node)),
                )
                drop_mismatched_unit(frame)
                let fresh = @dom.create_text_node(expected)
                frame.parent.insert_before(fresh.as_node(), frame.next_node)
                fresh
              }
            }
          None => {
            self.report_mismatch(TextMismatch, "Text(" + expected + ")", "eof")
            let fresh = @dom.create_text_node(expected)
            frame.parent.insert_before(fresh.as_node(), None)
            fresh
          }
        }
      }
    Normal =>
      if expected == "" {
        match frame.next_node {
          Some(node) if is_comment_with_data(node, "facet:0") => {
            let after = node.next_sibling()
            let t = @dom.create_text_node("")
            frame.parent.insert_before(t.as_node(), Some(node))
            node.remove()
            frame.next_node = after
            t
          }
          other => {
            self.report_mismatch(
              EmptySentinelMissing,
              "Comment(<!--facet:0-->)",
              summarize_node(other),
            )
            // Only drop an explicit SSR text unit or bare DomText that occupied
            // this slot; never eat sibling Elements or structural comments when
            // `<!--facet:0-->` was simply omitted/deleted.
            match other {
              Some(node) if is_comment_with_data(node, "facet:t") ||
                node.as_text() is Some(_) => drop_mismatched_unit(frame)
              _ => ()
            }
            let fresh = @dom.create_text_node("")
            frame.parent.insert_before(fresh.as_node(), frame.next_node)
            fresh
          }
        }
      } else {
        match frame.next_node {
          Some(open) if is_comment_with_data(open, "facet:t") =>
            match open.next_sibling() {
              Some(mid_node) =>
                match mid_node.as_text() {
                  Some(t) =>
                    match mid_node.next_sibling() {
                      Some(close_node) if is_comment_with_data(
                          close_node, "facet:/t",
                        ) =>
                        if t.data() == expected {
                          let after = close_node.next_sibling()
                          open.remove()
                          close_node.remove()
                          frame.next_node = after
                          t
                        } else {
                          self.report_mismatch(
                            TextMismatch,
                            "Text(" + expected + ")",
                            "Text(" + t.data() + ")",
                          )
                          let after = close_node.next_sibling()
                          open.remove()
                          mid_node.remove()
                          close_node.remove()
                          frame.next_node = after
                          let fresh = @dom.create_text_node(expected)
                          frame.parent.insert_before(
                            fresh.as_node(),
                            frame.next_node,
                          )
                          fresh
                        }
                      _ => {
                        self.report_mismatch(
                          TextMismatch,
                          "Text(" + expected + ")",
                          summarize_node(Some(open)),
                        )
                        drop_mismatched_unit(frame)
                        let fresh = @dom.create_text_node(expected)
                        frame.parent.insert_before(
                          fresh.as_node(),
                          frame.next_node,
                        )
                        fresh
                      }
                    }
                  None => {
                    self.report_mismatch(
                      TextMismatch,
                      "Text(" + expected + ")",
                      summarize_node(Some(mid_node)),
                    )
                    drop_mismatched_unit(frame)
                    let fresh = @dom.create_text_node(expected)
                    frame.parent.insert_before(fresh.as_node(), frame.next_node)
                    fresh
                  }
                }
              None => {
                self.report_mismatch(
                  TextMismatch,
                  "Text(" + expected + ")",
                  summarize_node(Some(open)),
                )
                drop_mismatched_unit(frame)
                let fresh = @dom.create_text_node(expected)
                frame.parent.insert_before(fresh.as_node(), frame.next_node)
                fresh
              }
            }
          other => {
            self.report_mismatch(
              TextMismatch,
              "Text(" + expected + ")",
              summarize_node(other),
            )
            // Only drop an SSR empty-text sentinel or bare DomText that occupied
            // this text slot; never eat sibling Elements or structural comments
            // when the text node was simply missing from SSR.
            match other {
              Some(node) if is_comment_with_data(node, "facet:0") ||
                node.as_text() is Some(_) => drop_mismatched_unit(frame)
              _ => ()
            }
            let fresh = @dom.create_text_node(expected)
            frame.parent.insert_before(fresh.as_node(), frame.next_node)
            fresh
          }
        }
      }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn claim_comment(
  self,
  expected,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  // When closing a bounded `Dynamic` structure branch (`<!--facet:d-->` .. `<!--computed node-->`),
  // pop its recorded `<!--computed node-->` bound and sweep any leftover drifted
  // nodes inside that exact branch before claiming the closing anchor (DEF-07).
  if expected == "computed node" && !frame.function_bounds.is_empty() {
    match frame.function_bounds.pop() {
      Some(Some(bound_node)) =>
        if node_is_at_or_after(frame.next_node, bound_node) {
          match frame.next_node {
            Some(cur) if cur.same_node(bound_node) => ()
            other => {
              self.report_mismatch(
                OrphanNode,
                "Comment(<!--computed node-->)",
                summarize_node(other),
              )
              remove_nodes_before_target(
                frame,
                bound_node,
                self.frames.length() == 1,
              )
            }
          }
          frame.next_node = bound_node.next_sibling()
          return bound_node
        }
      _ => ()
    }
  }
  match frame.next_node {
    Some(node) if is_comment_with_data(node, expected) => {
      frame.next_node = node.next_sibling()
      node
    }
    other => {
      // HTML5 RCDATA/RAWTEXT cannot contain HTML comments in SSR output:
      // insert the structural anchor comment silently before `frame.next_node`.
      match frame.text_mode {
        Normal =>
          self.report_mismatch(
            CommentAnchorMissing,
            "Comment(<!--" + expected + "-->)",
            summarize_node(other),
          )
        Rcdata | Rawtext => ()
      }
      let fresh = @dom.create_comment(expected).as_node()
      frame.parent.insert_before(fresh, frame.next_node)
      fresh
    }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn is_at_comment(
  self,
  expected,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  match frame.next_node {
    Some(node) => is_comment_with_data(node, expected)
    None => false
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn current_insertion_point(
  self,
) {
  let frame = self.top()
  (frame.parent, frame.next_node)
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn report_list_length_mismatch(
  self,
  expected_count,
  actual_count,
) {
  self.report_mismatch(
    ListLengthMismatch,
    "rx_list length " + expected_count.to_string(),
    "rx_list length " + actual_count.to_string(),
  )
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn claim_function_text(
  self,
  expected,
  anchor_label,
) {
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext => return @core.HydrateAdapter::claim_text(self, expected)
    Normal => ()
  }
  self.skip_root_ssr_styles()
  let preserve_ssr_style = self.frames.length() == 1
  match frame.next_node {
    Some(node) if is_comment_with_data(node, "facet:d") => {
      let kind = if expected == "" {
        EmptySentinelMissing
      } else {
        TextMismatch
      }
      let exp_desc = if expected == "" {
        "Comment(<!--facet:0-->)"
      } else {
        "Text(" + expected + ")"
      }
      self.report_mismatch(kind, exp_desc, summarize_node(Some(node)))
      match find_matching_computed_node(node.next_sibling()) {
        Some(comp_node) => {
          frame.next_node = remove_nodes_through_target(
            frame, comp_node, preserve_ssr_style,
          )
          // For element-parent Dynamic, consume the trailing `<!--facet:0-->`
          // placeholder emitted right after `<!--computed node-->`.
          if anchor_label is None {
            match frame.next_node {
              Some(z) if is_comment_with_data(z, "facet:0") => {
                let after_z = z.next_sibling()
                z.remove()
                frame.next_node = after_z
              }
              _ => ()
            }
          }
        }
        None => drop_mismatched_unit(frame)
      }
      let fresh = @dom.create_text_node(expected)
      frame.parent.insert_before(fresh.as_node(), frame.next_node)
      fresh
    }
    _ => @core.HydrateAdapter::claim_text(self, expected)
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn enter_function_structure(
  self,
  _anchor_label,
) {
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext => return @core.FunctionStructureEnter::Hydrate
    Normal => ()
  }
  self.skip_root_ssr_styles()
  match frame.next_node {
    Some(node) if is_comment_with_data(node, "facet:d") => {
      let bound = find_matching_computed_node(node.next_sibling())
      let after = node.next_sibling()
      node.remove()
      frame.next_node = after
      frame.function_bounds.push(bound)
      @core.FunctionStructureEnter::Hydrate
    }
    Some(node) if is_comment_with_data(node, "facet:t") ||
      is_comment_with_data(node, "facet:0") ||
      node.as_text() is Some(_) => {
      // Every SSR structure branch begins with `<!--facet:d-->`; an unbracketed
      // text unit here unambiguously indicates an SSR Text branch -> Client
      // Structure branch drift (zero type whitelist, DEF-07).
      self.report_mismatch(
        TagMismatch,
        "Dynamic(structure branch)",
        summarize_node(Some(node)),
      )
      drop_mismatched_unit(frame)
      @core.FunctionStructureEnter::FallbackCsr(frame.parent, frame.next_node)
    }
    _ => {
      frame.function_bounds.push(None)
      @core.FunctionStructureEnter::Hydrate
    }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn exit_function_structure(
  self,
) {
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext => ()
    Normal => ignore(frame.function_bounds.pop())
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn prepare_rx_list_non_element_row(
  self,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext => None
    Normal =>
      match frame.next_node {
        Some(node) if is_comment_with_data(node, "facet:r") => {
          let after = node.next_sibling()
          node.remove()
          frame.next_node = after
          None
        }
        Some(node) if node.as_element() is Some(_) =>
          match node.next_sibling() {
            Some(ns) if is_comment_with_data(ns, "rx list item") => None
            _ => {
              // SSR rendered a `CompactElementHost` row where client expects a
              // non-element row: remove that single element and fall back to
              // local CSR so subsequent rows preserve identity.
              self.report_mismatch(
                TagMismatch,
                "RxList(non-element row)",
                summarize_node(Some(node)),
              )
              let after = node.next_sibling()
              node.remove()
              frame.next_node = after
              Some((frame.parent, frame.next_node))
            }
          }
        _ => None
      }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn strip_rx_list_item_start(
  self,
) {
  self.skip_root_ssr_styles()
  let frame = self.top()
  match frame.text_mode {
    Normal =>
      match frame.next_node {
        Some(node) if is_comment_with_data(node, "facet:r") => {
          let after = node.next_sibling()
          node.remove()
          frame.next_node = after
        }
        _ => ()
      }
    Rcdata | Rawtext => ()
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn reconcile_rx_list_tail(
  self,
  anchor_label,
) {
  let frame = self.top()
  match frame.text_mode {
    Rcdata | Rawtext =>
      return @core.HydrateAdapter::claim_comment(self, anchor_label)
    Normal => ()
  }
  let preserve_ssr_style = self.frames.length() == 1
  if preserve_ssr_style {
    self.skip_root_ssr_styles()
  }
  // Peek ahead to verify `<!--anchor_label-->` exists before removing nodes;
  // if the anchor comment itself was omitted from SSR, preserve following
  // siblings and let `claim_comment` report `CommentAnchorMissing` & insert it.
  let mut anchor_found = false
  let mut peek = frame.next_node
  let mut peek_depth : Int32 = 0
  while peek is Some(node) {
    if peek_depth == 0 {
      if is_comment_with_data(node, anchor_label) {
        anchor_found = true
        break
      }
      if is_structural_boundary_comment(node) {
        break
      }
    }
    if is_comment_with_data(node, "facet:r") {
      peek_depth = peek_depth + 1
    } else if peek_depth > 0 && is_comment_with_data(node, "rx list item") {
      peek_depth = peek_depth - 1
    }
    peek = node.next_sibling()
  }
  if !anchor_found {
    return @core.HydrateAdapter::claim_comment(self, anchor_label)
  }
  let mut removed_extra = false
  let mut row_depth : Int32 = 0
  while frame.next_node is Some(node) {
    if row_depth == 0 {
      if is_comment_with_data(node, anchor_label) {
        break
      }
      if is_structural_boundary_comment(node) {
        break
      }
    }
    if is_comment_with_data(node, "facet:r") {
      row_depth = row_depth + 1
    } else if row_depth > 0 && is_comment_with_data(node, "rx list item") {
      row_depth = row_depth - 1
    }
    let next = node.next_sibling()
    if preserve_ssr_style && is_ssr_style_element(node) {
      frame.next_node = next
      continue
    }
    node.remove()
    frame.next_node = next
    removed_extra = true
  }
  if removed_extra {
    self.report_mismatch(
      ListLengthMismatch,
      "Comment(<!--" + anchor_label + "-->)",
      "extra SSR list nodes",
    )
  }
  @core.HydrateAdapter::claim_comment(self, anchor_label)
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn resolve_portal_container(
  self,
  export_key,
  target,
) {
  // 1. options.portals[key] takes highest priority (per R-05 / D-06).
  match export_key {
    Some(key) => {
      match self.options {
        Some(opts) =>
          match opts.portals {
            Some(map) =>
              match map.get(key) {
                Some(el) => {
                  let child = CursorHydrateAdapter::new(
                    self.root,
                    el,
                    self.options,
                  )
                  return @core.PortalHydrateTarget::Claim(
                    el,
                    child as &@core.HydrateAdapter,
                  )
                }
                None => ()
              }
            None => ()
          }
        None => ()
      }
      // 2. Fallback to document.getElementById(key).
      match @dom.get_element_by_id(key) {
        Some(el) => {
          let child = CursorHydrateAdapter::new(self.root, el, self.options)
          return @core.PortalHydrateTarget::Claim(
            el,
            child as &@core.HydrateAdapter,
          )
        }
        None => ()
      }
    }
    None => ()
  }
  // 3. Fallback to CSR target resolution (e.g. detached/iframe Element or selector).
  match @core.resolve_csr_portal_target(target) {
    Ok(el) =>
      if el.as_node().first_child() is Some(_) {
        let child = CursorHydrateAdapter::new(self.root, el, self.options)
        @core.PortalHydrateTarget::Claim(el, child as &@core.HydrateAdapter)
      } else {
        @core.PortalHydrateTarget::FallbackCsr(el)
      }
    Err(msg) => {
      let expected = match export_key {
        Some(k) => "PortalContainer(#" + k + ")"
        None => "PortalContainer"
      }
      self.report_mismatch(PortalTargetMissing, expected, msg)
      @core.PortalHydrateTarget::Missing(msg)
    }
  }
}

///|
impl @core.HydrateAdapter for CursorHydrateAdapter with fn finish_root(
  self,
  first_node,
  root_placeholder,
) {
  let root_node = self.container.as_node()
  // Clean leading orphan nodes before `first_node` (preserving <style data-facet-ssr>).
  match first_node.parent_node() {
    Some(p) if p.same_node(root_node) => {
      let mut cur = root_node.first_child()
      while cur is Some(node) {
        if node.same_node(first_node) {
          break
        }
        let next = node.next_sibling()
        if !is_ssr_style_element(node) {
          node.remove()
          self.report_mismatch(
            OrphanNode,
            "root start",
            summarize_node(Some(node)),
          )
        }
        cur = next
      }
    }
    _ => ()
  }
  // Clean trailing orphan nodes after `root_placeholder` (preserving <style data-facet-ssr>).
  match root_placeholder.parent_node() {
    Some(p) if p.same_node(root_node) => {
      let mut cur = root_placeholder.next_sibling()
      while cur is Some(node) {
        let next = node.next_sibling()
        if !is_ssr_style_element(node) {
          node.remove()
          self.report_mismatch(
            OrphanNode,
            "eof after <!--root-->",
            summarize_node(Some(node)),
          )
        }
        cur = next
      }
    }
    _ => ()
  }
}

///|
/// Hydrates server-rendered DOM inside an existing `root` (allowing callers to
/// register `root.on_error(...)` before hydration runs).
pub fn hydrate_into_root(
  root : @core.Root,
  view : @core.ViewNode,
  options? : HydrateOptions,
) -> Unit {
  let adapter = CursorHydrateAdapter::new(root, root.container(), options)
  root.hydrate_with(view, adapter)
}

///|
/// Hydrates server-rendered DOM inside `container` against `view`, claiming
/// matching elements and text nodes in place (preserving 100% DOM reference
/// identity), stripping `<!--facet:t-->`/`<!--facet:/t-->` wrappers, replacing
/// `<!--facet:0-->` sentinels, attaching single-bind events and `@delta`
/// reactive bindings, and locally self-healing mismatches at the cursor.
pub fn hydrate_root(
  rt : @delta.Runtime,
  container : @dom.DomElement,
  view : @core.ViewNode,
  options? : HydrateOptions,
) -> @core.Root {
  let root = @core.create_root(rt, container)
  hydrate_into_root(root, view, options?)
  root
}

///|
/// Convenience entry hydrating an `ElementBuilder` directly via `hydrate_root`.
pub fn hydrate_root_el(
  rt : @delta.Runtime,
  container : @dom.DomElement,
  builder : @core.ElementBuilder,
  options? : HydrateOptions,
) -> @core.Root {
  hydrate_root(rt, container, builder.to_view(), options?)
}
