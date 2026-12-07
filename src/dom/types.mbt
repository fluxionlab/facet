///|
/// Opaque handle to a DOM `Node`.
pub struct DomNode {
  priv raw : RawDomNode
}

///|
/// Opaque handle to a DOM `Element` (`HTMLElement` or `SVGElement`).
pub struct DomElement {
  priv raw : RawDomElement
}

///|
/// Opaque handle to a DOM `Text` node.
pub struct DomText {
  priv raw : RawDomText
}

///|
/// Opaque handle to a DOM `Comment` node.
pub struct DomComment {
  priv raw : RawDomComment
}

///|
/// Opaque handle to a DOM `DocumentFragment`.
pub struct DomFragment {
  priv raw : RawDomFragment
}

///|
/// Opaque handle to a DOM `Event`.
pub struct DomEvent {
  priv raw : RawDomEvent
}

///|
/// Opaque handle to a DOM `Range`.
pub struct DomRange {
  priv raw : RawDomRange
}

///|
/// Opaque handle returned when attaching an event listener, passed back to
/// `remove_event_listener` to guarantee exact listener identity removal.
pub struct EventListenerHandle {
  priv raw : RawEventListenerHandle
}

///|
/// Creates an element in the SVG namespace if `is_svg_only_tag(tag)` is true,
/// otherwise creates a standard HTML element.
pub fn create_element(tag : String) -> DomElement {
  if is_svg_only_tag(tag) {
    create_svg_element(tag)
  } else {
    create_html_element(tag)
  }
}

///|
/// Explicitly creates an HTML element via `document.createElement`.
pub fn create_html_element(tag : String) -> DomElement {
  { raw: raw_create_html_element(tag), }
}

///|
/// Explicitly creates an SVG element via `document.createElementNS(SVG_NAMESPACE, tag)`.
pub fn create_svg_element(tag : String) -> DomElement {
  { raw: raw_create_svg_element(SVG_NAMESPACE, tag), }
}

///|
/// Creates a DOM `Text` node with the given initial string.
pub fn create_text_node(text : String) -> DomText {
  { raw: raw_create_text_node(text), }
}

///|
/// Creates a DOM `Comment` node with the given content.
pub fn create_comment(text : String) -> DomComment {
  { raw: raw_create_comment(text), }
}

///|
/// Creates an empty DOM `DocumentFragment`.
pub fn create_document_fragment() -> DomFragment {
  { raw: raw_create_document_fragment(), }
}

///|
/// Creates a DOM `Range`.
pub fn create_range() -> DomRange {
  { raw: raw_create_range(), }
}

///|
/// Looks up an element by ID in the current document.
pub fn get_element_by_id(id : String) -> DomElement? {
  let raw = raw_get_element_by_id(id)
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `document.body` if present.
pub fn document_body() -> DomElement? {
  let raw = raw_document_body()
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns the first descendant matching `selector` under `root`.
pub fn DomElement::query_selector(
  self : DomElement,
  selector : String,
) -> DomElement? {
  let raw = raw_query_selector(self.raw, selector)
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns all descendants matching `selector` under `root`.
pub fn DomElement::query_selector_all(
  self : DomElement,
  selector : String,
) -> Array[DomElement] {
  let list = raw_query_selector_all(self.raw, selector)
  let len = raw_element_list_length(list)
  let out : Array[DomElement] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    out.push({ raw: raw_element_list_item(list, i), })
  }
  out
}

///|
/// Returns a null `DomNode` sentinel handle.
pub fn DomNode::null_handle() -> DomNode {
  { raw: raw_null_node(), }
}

///|
/// Returns `true` if this `DomNode` handle is null/undefined (or stubbed).
pub fn DomNode::is_null(self : DomNode) -> Bool {
  raw_node_is_null(self.raw)
}

///|
/// Upcasts `DomElement` to `DomNode`.
pub fn DomElement::as_node(self : DomElement) -> DomNode {
  { raw: raw_element_as_node(self.raw), }
}

///|
/// Upcasts `DomText` to `DomNode`.
pub fn DomText::as_node(self : DomText) -> DomNode {
  { raw: raw_text_as_node(self.raw), }
}

///|
/// Upcasts `DomComment` to `DomNode`.
pub fn DomComment::as_node(self : DomComment) -> DomNode {
  { raw: raw_comment_as_node(self.raw), }
}

///|
/// Upcasts `DomFragment` to `DomNode`.
pub fn DomFragment::as_node(self : DomFragment) -> DomNode {
  { raw: raw_fragment_as_node(self.raw), }
}

///|
/// Reference identity comparison (`===`) between two `DomNode` handles.
pub fn DomNode::same_node(self : DomNode, other : DomNode) -> Bool {
  raw_same_node(self.raw, other.raw)
}

///|
/// Reference identity comparison (`===`) between two `DomElement` handles.
pub fn DomElement::same_element(self : DomElement, other : DomElement) -> Bool {
  raw_same_element(self.raw, other.raw)
}

///|
/// Returns the DOM `nodeType` (`1` Element, `3` Text, `8` Comment, `11` DocumentFragment).
pub fn DomNode::node_type(self : DomNode) -> Int32 {
  raw_node_type(self.raw)
}

///|
/// Returns `true` if the node is connected to a document (`node.isConnected`).
pub fn DomNode::is_connected(self : DomNode) -> Bool {
  raw_node_is_connected(self.raw)
}

///|
/// Downcasts a `DomNode` to `DomElement` when `nodeType == 1`.
pub fn DomNode::as_element(self : DomNode) -> DomElement? {
  if self.node_type() == 1 {
    Some({ raw: raw_node_to_element_unchecked(self.raw), })
  } else {
    None
  }
}

///|
/// Downcasts a `DomNode` to `DomText` when `nodeType == 3`.
pub fn DomNode::as_text(self : DomNode) -> DomText? {
  if self.node_type() == 3 {
    Some({ raw: raw_node_to_text_unchecked(self.raw), })
  } else {
    None
  }
}

///|
/// Downcasts a `DomNode` to `DomComment` when `nodeType == 8`.
pub fn DomNode::as_comment(self : DomNode) -> DomComment? {
  if self.node_type() == 8 {
    Some({ raw: raw_node_to_comment_unchecked(self.raw), })
  } else {
    None
  }
}

///|
/// Returns `node.parentNode`.
pub fn DomNode::parent_node(self : DomNode) -> DomNode? {
  let raw = raw_parent_node(self.raw)
  if raw_node_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `node.parentElement`.
pub fn DomNode::parent_element(self : DomNode) -> DomElement? {
  let raw = raw_parent_element(self.raw)
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `node.firstChild`.
pub fn DomNode::first_child(self : DomNode) -> DomNode? {
  let raw = raw_first_child(self.raw)
  if raw_node_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `node.lastChild`.
pub fn DomNode::last_child(self : DomNode) -> DomNode? {
  let raw = raw_last_child(self.raw)
  if raw_node_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `node.nextSibling`.
pub fn DomNode::next_sibling(self : DomNode) -> DomNode? {
  let raw = raw_next_sibling(self.raw)
  if raw_node_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `node.previousSibling`.
pub fn DomNode::previous_sibling(self : DomNode) -> DomNode? {
  let raw = raw_previous_sibling(self.raw)
  if raw_node_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns the number of child nodes (`node.childNodes.length`).
pub fn DomNode::child_count(self : DomNode) -> Int32 {
  raw_child_count(self.raw)
}

///|
/// Snapshots `node.childNodes` into a MoonBit `Array[DomNode]`.
pub fn DomNode::child_nodes(self : DomNode) -> Array[DomNode] {
  let list = raw_child_nodes(self.raw)
  let len = raw_node_list_length(list)
  let out : Array[DomNode] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    out.push({ raw: raw_node_list_item(list, i), })
  }
  out
}

///|
/// Appends `child` to `self` and replays controlled `<select>` value when applicable.
pub fn DomNode::append_child(self : DomNode, child : DomNode) -> Unit {
  raw_append_child(self.raw, child.raw)
}

///|
/// Inserts `new_node` before `ref_node` (or appends if `None`) and replays
/// controlled `<select>` value when applicable.
pub fn DomNode::insert_before(
  self : DomNode,
  new_node : DomNode,
  ref_node : DomNode?,
) -> Unit {
  let ref_raw = match ref_node {
    Some(r) => r.raw
    None => raw_null_node()
  }
  raw_insert_before(self.raw, new_node.raw, ref_raw)
}

///|
/// Removes `child` from `self`.
pub fn DomNode::remove_child(self : DomNode, child : DomNode) -> Unit {
  raw_remove_child(self.raw, child.raw)
}

///|
/// Removes `self` from its `parentNode` if attached.
pub fn DomNode::remove(self : DomNode) -> Unit {
  raw_remove_node(self.raw)
}

///|
/// Replaces all children of `self` with a single `node` (`parent.replaceChildren(node)`).
pub fn DomNode::replace_children_with_node(
  self : DomNode,
  node : DomNode,
) -> Unit {
  raw_replace_children_with_node(self.raw, node.raw)
}

///|
/// Removes all children of `self` (`parent.replaceChildren()`).
pub fn DomNode::clear_children(self : DomNode) -> Unit {
  raw_clear_children(self.raw)
}

///|
/// Iteratively inserts all sibling nodes in the inclusive range `[first .. last]`
/// before `ref_node` in `ref_node.parentNode`, replaying controlled `<select>` value if needed.
pub fn insert_range_before(
  first : DomNode,
  last : DomNode,
  ref_node : DomNode,
) -> Unit {
  raw_insert_range_before(first.raw, last.raw, ref_node.raw)
}

///|
/// Iteratively moves all sibling nodes in the inclusive range `[first .. last]`
/// into `fragment` (used when detaching reusable subtrees without destroying DOM state).
pub fn move_range_to_fragment(
  first : DomNode,
  last : DomNode,
  fragment : DomFragment,
) -> Unit {
  raw_move_range_to_fragment(first.raw, last.raw, fragment.raw)
}

///|
/// Removes all sibling nodes in the inclusive range `[first .. last]` from their parent
/// (single-node fast path or `Range::deleteContents()` bulk path).
pub fn delete_node_range(first : DomNode, last : DomNode) -> Unit {
  raw_delete_node_range(first.raw, last.raw)
}

///|
/// Returns `node.textContent ?? ""`.
pub fn DomNode::text_content(self : DomNode) -> String {
  raw_get_text_content(self.raw)
}

///|
/// Sets `node.textContent = text`.
pub fn DomNode::set_text_content(self : DomNode, text : String) -> Unit {
  raw_set_text_content(self.raw, text)
}

///|
/// Returns `node.nodeValue ?? ""`.
pub fn DomNode::node_value(self : DomNode) -> String {
  raw_get_node_value(self.raw)
}

///|
/// Sets `node.nodeValue = value`.
pub fn DomNode::set_node_value(self : DomNode, value : String) -> Unit {
  raw_set_node_value(self.raw, value)
}

///|
/// Returns the text data of a `DomText` node.
pub fn DomText::data(self : DomText) -> String {
  raw_get_node_value(raw_text_as_node(self.raw))
}

///|
/// Updates a `DomText` node's value in place and replays controlled owner `<select>`
/// when the text node belongs to an `<option>` element.
pub fn DomText::set_data(self : DomText, value : String) -> Unit {
  raw_text_set_data(self.raw, value)
}

///|
/// Returns the string content of a `DomComment` node.
pub fn DomComment::data(self : DomComment) -> String {
  raw_get_node_value(raw_comment_as_node(self.raw))
}

///|
/// Returns `el.tagName` (uppercase for HTML elements, case-preserving for SVG).
pub fn DomElement::tag_name(self : DomElement) -> String {
  raw_tag_name(self.raw)
}

///|
/// Returns `el.namespaceURI ?? ""`.
pub fn DomElement::namespace_uri(self : DomElement) -> String {
  raw_namespace_uri(self.raw)
}

///|
/// Returns `true` if the element resides in `SVG_NAMESPACE`.
pub fn DomElement::is_svg(self : DomElement) -> Bool {
  self.namespace_uri() == SVG_NAMESPACE
}

///|
/// Returns `el.getAttribute(name)`.
pub fn DomElement::get_attribute(self : DomElement, name : String) -> String? {
  if raw_has_attribute(self.raw, name) {
    Some(raw_get_attribute_unchecked(self.raw, name))
  } else {
    None
  }
}

///|
/// Returns `el.hasAttribute(name)`.
pub fn DomElement::has_attribute(self : DomElement, name : String) -> Bool {
  raw_has_attribute(self.raw, name)
}

///|
/// Sets an attribute via `el.setAttribute(name, value)`.
pub fn DomElement::set_attribute(
  self : DomElement,
  name : String,
  value : String,
) -> Unit {
  raw_set_attribute(self.raw, name, value)
}

///|
/// Removes an attribute via `el.removeAttribute(name)`.
pub fn DomElement::remove_attribute(self : DomElement, name : String) -> Unit {
  raw_remove_attribute(self.raw, name)
}

///|
/// Sets a namespaced attribute via `el.setAttributeNS(ns, name, value)`.
pub fn DomElement::set_attribute_ns(
  self : DomElement,
  ns : String,
  name : String,
  value : String,
) -> Unit {
  raw_set_attribute_ns(self.raw, ns, name, value)
}

///|
/// Removes a namespaced attribute via `el.removeAttributeNS(ns, name)`.
pub fn DomElement::remove_attribute_ns(
  self : DomElement,
  ns : String,
  name : String,
) -> Unit {
  raw_remove_attribute_ns(self.raw, ns, name)
}

///|
/// Sets or removes an attribute/property according to single-source-of-truth HTML/SVG rules
/// (`resolve_smart_attr_action`):
/// - `class` / `className` routes through `set_class_name` on both HTML and SVG (`None` removes `"class"` on SVG and clears `className` on HTML)
/// - SVG `xlink:*` attributes use `XLINK_NAMESPACE`
/// - SVG dash presentation attributes normalize (`strokeWidth` -> `stroke-width`)
/// - `value` routes through controlled `set_input_value`
/// - `list` / `type` / `form` always use attribute APIs (replaying `<input>` value on `type` flip)
/// - Other HTML properties write DOM properties with attribute fallback
pub fn DomElement::set_smart_attribute(
  self : DomElement,
  name : String,
  value : String?,
  is_svg : Bool,
) -> Unit {
  match resolve_smart_attr_action(name, value, is_svg) {
    SetClass(v, svg_flag) => self.set_class_name(v, svg_flag)
    RemoveSvgClass => self.remove_attribute("class")
    SetAttrNS(ns, local_name, v) => self.set_attribute_ns(ns, local_name, v)
    RemoveAttrNS(ns, local_name) => self.remove_attribute_ns(ns, local_name)
    SetAttr(attr_name, v) => self.set_attribute(attr_name, v)
    RemoveAttr(attr_name) => self.remove_attribute(attr_name)
    SetAttrOnlyProp(attr_name, v) =>
      raw_set_attr_only_prop(self.raw, attr_name, v)
    SetInputValue(v) => self.set_input_value(v)
    SetInnerHtml(html) => self.set_inner_html(html)
    SetHtmlPropOrAttr(attr_name, v) =>
      raw_set_html_prop_or_attr(self.raw, attr_name, v)
    RemoveHtmlPropOrAttr(attr_name) =>
      raw_remove_html_prop_or_attr(self.raw, attr_name)
  }
}

///|
/// Sets a boolean attribute/property according to single-source-of-truth rules:
/// - `checked` / `selected` / `multiple` / `disabled` synchronize both property and attribute
/// - `aria-*` / `data-*` / `contenteditable` preserve literal `"false"` when `value == false`
/// - All other boolean attributes set `"true"` on `true` and remove the attribute on `false`
pub fn DomElement::set_bool_attribute(
  self : DomElement,
  name : String,
  value : Bool,
  is_svg : Bool,
) -> Unit {
  if name == "checked" {
    self.set_checked(value)
    return
  }
  if name == "selected" {
    self.set_selected(value)
    return
  }
  if name == "multiple" {
    self.set_multiple(value)
    return
  }
  if name == "disabled" {
    raw_set_disabled(self.raw, value)
    return
  }
  let attr_name = if is_svg { normalize_svg_attr_name(name) } else { name }
  if value {
    self.set_attribute(attr_name, "true")
  } else if preserves_false_attr_literal(attr_name) {
    self.set_attribute(attr_name, "false")
  } else {
    raw_clear_bool_attr(self.raw, attr_name, is_svg)
  }
}

///|
/// Sets the element's class string (`setAttribute("class", ...)` for SVG, `.className` for HTML).
pub fn DomElement::set_class_name(
  self : DomElement,
  value : String,
  is_svg : Bool,
) -> Unit {
  if is_svg {
    self.set_attribute("class", value)
  } else {
    raw_set_class_name(self.raw, value)
  }
}

///|
/// Returns the element's class attribute/string.
pub fn DomElement::get_class_name(self : DomElement) -> String {
  raw_get_class_name(self.raw)
}

///|
/// Sets `el.style.cssText = css_text`.
pub fn DomElement::set_style_css_text(
  self : DomElement,
  css_text : String,
) -> Unit {
  raw_set_style_css_text(self.raw, css_text)
}

///|
/// Sets or clears an inline CSS property (accepting camelCase, kebab-case, or `--custom`).
/// An empty string `""` removes the property.
pub fn DomElement::set_style_property(
  self : DomElement,
  name : String,
  value : String,
) -> Unit {
  let css_prop = camel_to_kebab_css_prop(name)
  raw_set_style_property(self.raw, css_prop, value)
}

///|
/// Reads an inline CSS property value (`el.style.getPropertyValue(...)`).
pub fn DomElement::get_style_property(
  self : DomElement,
  name : String,
) -> String {
  let css_prop = camel_to_kebab_css_prop(name)
  raw_get_style_property(self.raw, css_prop)
}

///|
/// Returns `el.innerHTML`.
pub fn DomElement::inner_html(self : DomElement) -> String {
  raw_get_inner_html(self.raw)
}

///|
/// Sets `el.innerHTML = html`.
pub fn DomElement::set_inner_html(self : DomElement, html : String) -> Unit {
  raw_set_inner_html(self.raw, html)
}

///|
/// Returns `el.outerHTML`.
pub fn DomElement::outer_html(self : DomElement) -> String {
  raw_get_outer_html(self.raw)
}

///|
/// Focuses the element (`el.focus()`).
pub fn DomElement::focus(self : DomElement) -> Unit {
  raw_focus(self.raw)
}

///|
/// Blurs the element (`el.blur()`).
pub fn DomElement::blur(self : DomElement) -> Unit {
  raw_blur(self.raw)
}

///|
/// Controlled form value setter supporting `<input>`, `<textarea>`, `<select>`, `<option>`,
/// and elements with `value` property/attribute.
pub fn DomElement::set_input_value(self : DomElement, value : String?) -> Unit {
  match value {
    Some(v) => raw_set_input_value(self.raw, true, v)
    None => raw_set_input_value(self.raw, false, "")
  }
}

///|
/// Controlled multi-select value setter for `<select multiple>`.
pub fn DomElement::set_select_values(
  self : DomElement,
  values : Array[String],
) -> Unit {
  let arr = raw_str_array_new()
  for v in values {
    raw_str_array_push(arr, v)
  }
  raw_set_select_values(self.raw, arr)
}

///|
/// Replays any stored controlled `<select>` value on `self` or its owning `<select>`.
pub fn DomElement::replay_owner_select_value(self : DomElement) -> Unit {
  raw_replay_owner_select_value(self.raw)
}

///|
/// Reads the current `.value` property of a form control (or `""`).
pub fn DomElement::get_input_value(self : DomElement) -> String {
  raw_get_input_value(self.raw)
}

///|
/// Sets both `.checked` property and `checked` attribute (ensuring controlled sync after dirty user edits).
pub fn DomElement::set_checked(self : DomElement, checked : Bool) -> Unit {
  raw_set_checked(self.raw, checked)
}

///|
/// Reads the current `.checked` boolean property.
pub fn DomElement::get_checked(self : DomElement) -> Bool {
  raw_get_checked(self.raw)
}

///|
/// Sets both `.selected` property and `selected` attribute on `<option>`.
pub fn DomElement::set_selected(self : DomElement, selected : Bool) -> Unit {
  raw_set_selected(self.raw, selected)
}

///|
/// Reads the current `.selected` boolean property on `<option>`.
pub fn DomElement::get_selected(self : DomElement) -> Bool {
  raw_get_selected(self.raw)
}

///|
/// Sets `.multiple` on `<select>` and replays stored multi/single select value.
pub fn DomElement::set_multiple(self : DomElement, multiple : Bool) -> Unit {
  raw_set_multiple(self.raw, multiple)
}

///|
/// Attaches a DOM event listener once and returns an `EventListenerHandle` for exact removal.
pub fn DomElement::add_event_listener(
  self : DomElement,
  event_name : String,
  capture : Bool,
  handler : (DomEvent) -> Unit,
) -> EventListenerHandle {
  let raw = raw_add_event_listener(self.raw, event_name, capture, fn(raw_evt) {
    handler({ raw: raw_evt, })
  })
  { raw, }
}

///|
/// Removes a previously attached DOM event listener using its `EventListenerHandle`.
pub fn DomElement::remove_event_listener(
  self : DomElement,
  event_name : String,
  capture : Bool,
  handle : EventListenerHandle,
) -> Unit {
  raw_remove_event_listener(self.raw, event_name, capture, handle.raw)
}

///|
/// Dispatches a synthetic DOM `Event(event_name, { bubbles, cancelable: true })`.
pub fn DomElement::dispatch_simple_event(
  self : DomElement,
  event_name : String,
  bubbles~ : Bool = true,
) -> Bool {
  raw_dispatch_simple_event(self.raw, event_name, bubbles)
}

///|
/// Programmatically invokes `el.click()`.
pub fn DomElement::click(self : DomElement) -> Unit {
  raw_click(self.raw)
}

///|
/// Returns `event.type`.
pub fn DomEvent::event_type(self : DomEvent) -> String {
  raw_event_type(self.raw)
}

///|
/// Returns `event.target` if it is a DOM `Element`.
pub fn DomEvent::target(self : DomEvent) -> DomElement? {
  let raw = raw_event_target(self.raw)
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Returns `event.currentTarget` if it is a DOM `Element`.
pub fn DomEvent::current_target(self : DomEvent) -> DomElement? {
  let raw = raw_event_current_target(self.raw)
  if raw_element_is_null(raw) {
    None
  } else {
    Some({ raw, })
  }
}

///|
/// Invokes `event.preventDefault()`.
pub fn DomEvent::prevent_default(self : DomEvent) -> Unit {
  raw_event_prevent_default(self.raw)
}

///|
/// Invokes `event.stopPropagation()`.
pub fn DomEvent::stop_propagation(self : DomEvent) -> Unit {
  raw_event_stop_propagation(self.raw)
}

///|
/// Convenience accessor returning `event.target?.value ?? ""`.
pub fn DomEvent::target_value(self : DomEvent) -> String {
  raw_event_target_value(self.raw)
}

///|
/// Convenience accessor returning `Boolean(event.target?.checked)`.
pub fn DomEvent::target_checked(self : DomEvent) -> Bool {
  raw_event_target_checked(self.raw)
}

///|
/// Calls `range.setStartBefore(node)`.
pub fn DomRange::set_start_before(self : DomRange, node : DomNode) -> Unit {
  raw_range_set_start_before(self.raw, node.raw)
}

///|
/// Calls `range.setEndAfter(node)`.
pub fn DomRange::set_end_after(self : DomRange, node : DomNode) -> Unit {
  raw_range_set_end_after(self.raw, node.raw)
}

///|
/// Calls `range.deleteContents()`.
pub fn DomRange::delete_contents(self : DomRange) -> Unit {
  raw_range_delete_contents(self.raw)
}

///|
/// Executes `f`, catching any JS runtime abort/exception on `--target js` and
/// returning `Some(message)` on failure or `None` on normal completion.
/// On non-JS backends (`native` / `wasm-gc`), invokes `f()` directly and returns `None`.
pub fn run_catching_abort(f : () -> Unit) -> String? {
  let mut err_msg : String? = None
  let failed = raw_run_catching_abort(f, fn(msg) { err_msg = Some(msg) })
  if failed {
    match err_msg {
      Some(m) => Some(m)
      None => Some("unknown error")
    }
  } else {
    None
  }
}
