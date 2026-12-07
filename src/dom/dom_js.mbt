///|
#external
priv type RawDomNode

///|
#external
priv type RawDomElement

///|
#external
priv type RawDomText

///|
#external
priv type RawDomComment

///|
#external
priv type RawDomFragment

///|
#external
priv type RawDomEvent

///|
#external
priv type RawDomRange

///|
#external
priv type RawEventListenerHandle

///|
#external
priv type RawNodeList

///|
#external
priv type RawElementList

///|
#external
priv type RawJsStrArray

///|
extern "js" fn raw_create_html_element(tag : String) -> RawDomElement =
  #|(tag) => document.createElement(tag)

///|
extern "js" fn raw_create_svg_element(
  ns : String,
  tag : String,
) -> RawDomElement =
  #|(ns, tag) => document.createElementNS(ns, tag)

///|
extern "js" fn raw_create_text_node(text : String) -> RawDomText =
  #|(text) => document.createTextNode(text)

///|
extern "js" fn raw_create_comment(text : String) -> RawDomComment =
  #|(text) => document.createComment(text)

///|
extern "js" fn raw_create_document_fragment() -> RawDomFragment =
  #|() => document.createDocumentFragment()

///|
extern "js" fn raw_create_range() -> RawDomRange =
  #|() => document.createRange()

///|
extern "js" fn raw_get_element_by_id(id : String) -> RawDomElement =
  #|(id) => document.getElementById(id)

///|
extern "js" fn raw_document_body() -> RawDomElement =
  #|() => document.body

///|
extern "js" fn raw_query_selector(
  root : RawDomElement,
  selector : String,
) -> RawDomElement =
  #|(root, selector) => root.querySelector(selector)

///|
extern "js" fn raw_query_selector_all(
  root : RawDomElement,
  selector : String,
) -> RawElementList =
  #|(root, selector) => root.querySelectorAll(selector)

///|
extern "js" fn raw_element_list_length(list : RawElementList) -> Int32 =
  #|(list) => list.length

///|
extern "js" fn raw_element_list_item(
  list : RawElementList,
  index : Int32,
) -> RawDomElement =
  #|(list, index) => list[index]

///|
extern "js" fn raw_null_node() -> RawDomNode =
  #|() => null

///|
extern "js" fn raw_node_is_null(node : RawDomNode) -> Bool =
  #|(node) => node == null

///|
extern "js" fn raw_element_is_null(el : RawDomElement) -> Bool =
  #|(el) => el == null

///|
extern "js" fn raw_element_as_node(el : RawDomElement) -> RawDomNode =
  #|(el) => el

///|
extern "js" fn raw_text_as_node(text : RawDomText) -> RawDomNode =
  #|(text) => text

///|
extern "js" fn raw_comment_as_node(comment : RawDomComment) -> RawDomNode =
  #|(comment) => comment

///|
extern "js" fn raw_fragment_as_node(frag : RawDomFragment) -> RawDomNode =
  #|(frag) => frag

///|
extern "js" fn raw_same_node(a : RawDomNode, b : RawDomNode) -> Bool =
  #|(a, b) => a === b

///|
extern "js" fn raw_same_element(a : RawDomElement, b : RawDomElement) -> Bool =
  #|(a, b) => a === b

///|
extern "js" fn raw_node_type(node : RawDomNode) -> Int32 =
  #|(node) => node ? node.nodeType : 0

///|
extern "js" fn raw_node_is_connected(node : RawDomNode) -> Bool =
  #|(node) => Boolean(node && node.isConnected)

///|
extern "js" fn raw_node_to_element_unchecked(
  node : RawDomNode,
) -> RawDomElement =
  #|(node) => node

///|
extern "js" fn raw_node_to_text_unchecked(node : RawDomNode) -> RawDomText =
  #|(node) => node

///|
extern "js" fn raw_node_to_comment_unchecked(
  node : RawDomNode,
) -> RawDomComment =
  #|(node) => node

///|
extern "js" fn raw_parent_node(node : RawDomNode) -> RawDomNode =
  #|(node) => node.parentNode

///|
extern "js" fn raw_parent_element(node : RawDomNode) -> RawDomElement =
  #|(node) => node.parentElement

///|
extern "js" fn raw_first_child(node : RawDomNode) -> RawDomNode =
  #|(node) => node.firstChild

///|
extern "js" fn raw_last_child(node : RawDomNode) -> RawDomNode =
  #|(node) => node.lastChild

///|
extern "js" fn raw_next_sibling(node : RawDomNode) -> RawDomNode =
  #|(node) => node.nextSibling

///|
extern "js" fn raw_previous_sibling(node : RawDomNode) -> RawDomNode =
  #|(node) => node.previousSibling

///|
extern "js" fn raw_child_count(node : RawDomNode) -> Int32 =
  #|(node) => node.childNodes.length

///|
extern "js" fn raw_child_nodes(node : RawDomNode) -> RawNodeList =
  #|(node) => node.childNodes

///|
extern "js" fn raw_node_list_length(list : RawNodeList) -> Int32 =
  #|(list) => list.length

///|
extern "js" fn raw_node_list_item(
  list : RawNodeList,
  index : Int32,
) -> RawDomNode =
  #|(list, index) => list[index]

///|
extern "js" fn raw_append_child(
  parent : RawDomNode,
  child : RawDomNode,
) -> Unit =
  #|(parent, child) => {
  #|  parent.appendChild(child);
  #|  if (parent.nodeType === 1) {
  #|    const tag = parent.tagName;
  #|    const owner = tag === 'SELECT' ? parent : (tag === 'OPTGROUP' && parent.parentElement && parent.parentElement.tagName === 'SELECT' ? parent.parentElement : null);
  #|    if (owner && owner.__facetSelectValue__ !== undefined) {
  #|      const v = owner.__facetSelectValue__;
  #|      if (Array.isArray(v)) {
  #|        for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|      } else {
  #|        owner.value = v;
  #|      }
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_insert_before(
  parent : RawDomNode,
  new_node : RawDomNode,
  ref_node : RawDomNode,
) -> Unit =
  #|(parent, newNode, refNode) => {
  #|  parent.insertBefore(newNode, refNode);
  #|  if (parent.nodeType === 1) {
  #|    const tag = parent.tagName;
  #|    const owner = tag === 'SELECT' ? parent : (tag === 'OPTGROUP' && parent.parentElement && parent.parentElement.tagName === 'SELECT' ? parent.parentElement : null);
  #|    if (owner && owner.__facetSelectValue__ !== undefined) {
  #|      const v = owner.__facetSelectValue__;
  #|      if (Array.isArray(v)) {
  #|        for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|      } else {
  #|        owner.value = v;
  #|      }
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_remove_child(
  parent : RawDomNode,
  child : RawDomNode,
) -> Unit =
  #|(parent, child) => { parent.removeChild(child); }

///|
extern "js" fn raw_remove_node(node : RawDomNode) -> Unit =
  #|(node) => { if (node && node.parentNode) node.parentNode.removeChild(node); }

///|
extern "js" fn raw_replace_children_with_node(
  parent : RawDomNode,
  node : RawDomNode,
) -> Unit =
  #|(parent, node) => { parent.replaceChildren(node); }

///|
extern "js" fn raw_clear_children(parent : RawDomNode) -> Unit =
  #|(parent) => { parent.replaceChildren(); }

///|
extern "js" fn raw_insert_range_before(
  first : RawDomNode,
  last : RawDomNode,
  ref_node : RawDomNode,
) -> Unit =
  #|(first, last, refNode) => {
  #|  if (!first || !last || !refNode) return;
  #|  const parent = refNode.parentNode;
  #|  if (!parent) return;
  #|  if (first === refNode || last.nextSibling === refNode) return;
  #|  let current = first;
  #|  while (current) {
  #|    const next = current === last ? null : current.nextSibling;
  #|    parent.insertBefore(current, refNode);
  #|    current = next;
  #|  }
  #|  if (parent.nodeType === 1) {
  #|    const tag = parent.tagName;
  #|    const owner = tag === 'SELECT' ? parent : (tag === 'OPTGROUP' && parent.parentElement && parent.parentElement.tagName === 'SELECT' ? parent.parentElement : null);
  #|    if (owner && owner.__facetSelectValue__ !== undefined) {
  #|      const v = owner.__facetSelectValue__;
  #|      if (Array.isArray(v)) {
  #|        for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|      } else {
  #|        owner.value = v;
  #|      }
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_move_range_to_fragment(
  first : RawDomNode,
  last : RawDomNode,
  fragment : RawDomFragment,
) -> Unit =
  #|(first, last, fragment) => {
  #|  if (!first || !last || !fragment) return;
  #|  let current = first;
  #|  while (current) {
  #|    const next = current === last ? null : current.nextSibling;
  #|    fragment.appendChild(current);
  #|    current = next;
  #|  }
  #|}

///|
extern "js" fn raw_delete_node_range(
  first : RawDomNode,
  last : RawDomNode,
) -> Unit =
  #|(first, last) => {
  #|  if (!first || !first.parentNode) return;
  #|  if (first === last) {
  #|    first.parentNode.removeChild(first);
  #|    return;
  #|  }
  #|  const range = document.createRange();
  #|  range.setStartBefore(first);
  #|  range.setEndAfter(last);
  #|  range.deleteContents();
  #|}

///|
extern "js" fn raw_get_text_content(node : RawDomNode) -> String =
  #|(node) => node.textContent ?? ''

///|
extern "js" fn raw_set_text_content(node : RawDomNode, text : String) -> Unit =
  #|(node, text) => { node.textContent = text; }

///|
extern "js" fn raw_get_node_value(node : RawDomNode) -> String =
  #|(node) => node.nodeValue ?? ''

///|
extern "js" fn raw_set_node_value(node : RawDomNode, value : String) -> Unit =
  #|(node, value) => { node.nodeValue = value; }

///|
extern "js" fn raw_text_set_data(text : RawDomText, value : String) -> Unit =
  #|(text, value) => {
  #|  text.nodeValue = value;
  #|  const parent = text.parentElement;
  #|  if (parent && parent.tagName === 'OPTION') {
  #|    const gp = parent.parentElement;
  #|    const owner = gp && gp.tagName === 'SELECT' ? gp : (gp && gp.tagName === 'OPTGROUP' && gp.parentElement && gp.parentElement.tagName === 'SELECT' ? gp.parentElement : null);
  #|    if (owner && owner.__facetSelectValue__ !== undefined) {
  #|      const v = owner.__facetSelectValue__;
  #|      if (Array.isArray(v)) {
  #|        for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|      } else {
  #|        owner.value = v;
  #|      }
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_tag_name(el : RawDomElement) -> String =
  #|(el) => el.tagName ?? ''

///|
extern "js" fn raw_namespace_uri(el : RawDomElement) -> String =
  #|(el) => el.namespaceURI ?? ''

///|
extern "js" fn raw_has_attribute(el : RawDomElement, name : String) -> Bool =
  #|(el, name) => el.hasAttribute(name)

///|
extern "js" fn raw_get_attribute_unchecked(
  el : RawDomElement,
  name : String,
) -> String =
  #|(el, name) => el.getAttribute(name) ?? ''

///|
extern "js" fn raw_set_attribute(
  el : RawDomElement,
  name : String,
  value : String,
) -> Unit =
  #|(el, name, value) => { el.setAttribute(name, value); }

///|
extern "js" fn raw_remove_attribute(el : RawDomElement, name : String) -> Unit =
  #|(el, name) => { el.removeAttribute(name); }

///|
extern "js" fn raw_set_attribute_ns(
  el : RawDomElement,
  ns : String,
  name : String,
  value : String,
) -> Unit =
  #|(el, ns, name, value) => { el.setAttributeNS(ns, name, value); }

///|
extern "js" fn raw_remove_attribute_ns(
  el : RawDomElement,
  ns : String,
  name : String,
) -> Unit =
  #|(el, ns, name) => { el.removeAttributeNS(ns, name); }

///|
extern "js" fn raw_set_attr_only_prop(
  el : RawDomElement,
  name : String,
  value : String,
) -> Unit =
  #|(el, name, value) => {
  #|  el.setAttribute(name, value);
  #|  if (name === 'type' && el.tagName === 'INPUT' && (value === 'checkbox' || value === 'radio' || value === 'range')) {
  #|    if (el.__facetInputValue__ !== undefined) {
  #|      const sv = el.__facetInputValue__;
  #|      el.value = sv;
  #|      if (value === 'range') el.__facetInputAppliedValue__ = el.value;
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_set_html_prop_or_attr(
  el : RawDomElement,
  name : String,
  value : String,
) -> Unit =
  #|(el, name, value) => {
  #|  if (name in el) {
  #|    let replayRange = false;
  #|    if ((name === 'min' || name === 'max' || name === 'step') && el.tagName === 'INPUT' && el.type === 'range') {
  #|      replayRange = el.__facetInputAppliedValue__ !== undefined && el.value === el.__facetInputAppliedValue__;
  #|    }
  #|    try {
  #|      el[name] = value;
  #|    } catch {
  #|      el.setAttribute(name, value);
  #|    }
  #|    if (replayRange && el.__facetInputValue__ !== undefined) {
  #|      el.value = el.__facetInputValue__;
  #|      el.__facetInputAppliedValue__ = el.value;
  #|    }
  #|  } else {
  #|    el.setAttribute(name, value);
  #|  }
  #|}

///|
extern "js" fn raw_remove_html_prop_or_attr(
  el : RawDomElement,
  name : String,
) -> Unit =
  #|(el, name) => {
  #|  let replayRange = false;
  #|  if ((name === 'min' || name === 'max' || name === 'step') && el.tagName === 'INPUT' && el.type === 'range') {
  #|    replayRange = el.__facetInputAppliedValue__ !== undefined && el.value === el.__facetInputAppliedValue__;
  #|  }
  #|  if (name in el) {
  #|    try { el[name] = ''; } catch {}
  #|  }
  #|  el.removeAttribute(name);
  #|  if (replayRange && el.__facetInputValue__ !== undefined) {
  #|    el.value = el.__facetInputValue__;
  #|    el.__facetInputAppliedValue__ = el.value;
  #|  }
  #|}

///|
extern "js" fn raw_set_disabled(el : RawDomElement, value : Bool) -> Unit =
  #|(el, value) => {
  #|  try { el.disabled = value; } catch {}
  #|  if (value) {
  #|    el.setAttribute('disabled', 'true');
  #|  } else {
  #|    el.removeAttribute('disabled');
  #|  }
  #|}

///|
extern "js" fn raw_clear_bool_attr(
  el : RawDomElement,
  name : String,
  is_svg : Bool,
) -> Unit =
  #|(el, name, isSvg) => {
  #|  if (!isSvg && name in el) {
  #|    try { el[name] = false; } catch {}
  #|  }
  #|  el.removeAttribute(name);
  #|}

///|
extern "js" fn raw_set_class_name(el : RawDomElement, value : String) -> Unit =
  #|(el, value) => { el.className = value; }

///|
extern "js" fn raw_get_class_name(el : RawDomElement) -> String =
  #|(el) => typeof el.className === 'string' ? el.className : (el.getAttribute('class') ?? '')

///|
extern "js" fn raw_set_style_css_text(
  el : RawDomElement,
  css_text : String,
) -> Unit =
  #|(el, cssText) => { el.style.cssText = cssText; }

///|
extern "js" fn raw_set_style_property(
  el : RawDomElement,
  prop : String,
  value : String,
) -> Unit =
  #|(el, prop, value) => {
  #|  if (value === '') {
  #|    el.style.removeProperty(prop);
  #|  } else {
  #|    el.style.setProperty(prop, value);
  #|  }
  #|}

///|
extern "js" fn raw_get_style_property(
  el : RawDomElement,
  prop : String,
) -> String =
  #|(el, prop) => el.style.getPropertyValue(prop) ?? ''

///|
extern "js" fn raw_get_inner_html(el : RawDomElement) -> String =
  #|(el) => el.innerHTML ?? ''

///|
extern "js" fn raw_set_inner_html(el : RawDomElement, html : String) -> Unit =
  #|(el, html) => { el.innerHTML = html; }

///|
extern "js" fn raw_get_outer_html(el : RawDomElement) -> String =
  #|(el) => el.outerHTML ?? ''

///|
extern "js" fn raw_focus(el : RawDomElement) -> Unit =
  #|(el) => { if (typeof el.focus === 'function') el.focus(); }

///|
extern "js" fn raw_blur(el : RawDomElement) -> Unit =
  #|(el) => { if (typeof el.blur === 'function') el.blur(); }

///|
extern "js" fn raw_set_input_value(
  el : RawDomElement,
  has_value : Bool,
  value : String,
) -> Unit =
  #|(el, hasValue, value) => {
  #|  const tag = el.tagName;
  #|  if (tag === 'SELECT') {
  #|    const stored = hasValue ? value : '';
  #|    el.__facetSelectValue__ = stored;
  #|    el.value = stored;
  #|    return;
  #|  }
  #|  if (!hasValue && tag !== 'INPUT' && tag !== 'TEXTAREA') {
  #|    el.removeAttribute('value');
  #|    if (tag === 'OPTION') {
  #|      const p = el.parentElement;
  #|      const owner = p && p.tagName === 'SELECT' ? p : (p && p.tagName === 'OPTGROUP' && p.parentElement && p.parentElement.tagName === 'SELECT' ? p.parentElement : null);
  #|      if (owner && owner.__facetSelectValue__ !== undefined) {
  #|        const v = owner.__facetSelectValue__;
  #|        if (Array.isArray(v)) {
  #|          for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|        } else {
  #|          owner.value = v;
  #|        }
  #|      }
  #|    }
  #|    return;
  #|  }
  #|  const next = hasValue ? value : '';
  #|  try {
  #|    el.value = next;
  #|  } catch {
  #|    el.setAttribute('value', next);
  #|  }
  #|  if (tag === 'INPUT') {
  #|    el.__facetInputValue__ = next;
  #|    if (el.type === 'range') {
  #|      el.__facetInputAppliedValue__ = el.value;
  #|    }
  #|  } else if (tag === 'OPTION') {
  #|    const p = el.parentElement;
  #|    const owner = p && p.tagName === 'SELECT' ? p : (p && p.tagName === 'OPTGROUP' && p.parentElement && p.parentElement.tagName === 'SELECT' ? p.parentElement : null);
  #|    if (owner && owner.__facetSelectValue__ !== undefined) {
  #|      const v = owner.__facetSelectValue__;
  #|      if (Array.isArray(v)) {
  #|        for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|      } else {
  #|        owner.value = v;
  #|      }
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_str_array_new() -> RawJsStrArray =
  #|() => []

///|
extern "js" fn raw_str_array_push(arr : RawJsStrArray, s : String) -> Unit =
  #|(arr, s) => { arr.push(s); }

///|
extern "js" fn raw_set_select_values(
  el : RawDomElement,
  values : RawJsStrArray,
) -> Unit =
  #|(el, values) => {
  #|  el.__facetSelectValue__ = values;
  #|  if (el.tagName === 'SELECT') {
  #|    for (const opt of el.options) {
  #|      opt.selected = values.includes(opt.value);
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_replay_owner_select_value(el : RawDomElement) -> Unit =
  #|(el) => {
  #|  let owner = null;
  #|  if (el.tagName === 'SELECT') {
  #|    owner = el;
  #|  } else if (el.tagName === 'OPTGROUP' && el.parentElement && el.parentElement.tagName === 'SELECT') {
  #|    owner = el.parentElement;
  #|  } else if (el.tagName === 'OPTION') {
  #|    const p = el.parentElement;
  #|    if (p && p.tagName === 'SELECT') owner = p;
  #|    else if (p && p.tagName === 'OPTGROUP' && p.parentElement && p.parentElement.tagName === 'SELECT') owner = p.parentElement;
  #|  }
  #|  if (owner && owner.__facetSelectValue__ !== undefined) {
  #|    const v = owner.__facetSelectValue__;
  #|    if (Array.isArray(v)) {
  #|      for (const opt of owner.options) opt.selected = v.includes(opt.value);
  #|    } else {
  #|      owner.value = v;
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_get_input_value(el : RawDomElement) -> String =
  #|(el) => el.value == null ? '' : String(el.value)

///|
extern "js" fn raw_set_checked(el : RawDomElement, checked : Bool) -> Unit =
  #|(el, checked) => {
  #|  el.checked = checked;
  #|  if (checked) {
  #|    el.setAttribute('checked', 'true');
  #|  } else {
  #|    el.removeAttribute('checked');
  #|  }
  #|}

///|
extern "js" fn raw_get_checked(el : RawDomElement) -> Bool =
  #|(el) => Boolean(el.checked)

///|
extern "js" fn raw_set_selected(el : RawDomElement, selected : Bool) -> Unit =
  #|(el, selected) => {
  #|  el.selected = selected;
  #|  if (selected) {
  #|    el.setAttribute('selected', 'true');
  #|  } else {
  #|    el.removeAttribute('selected');
  #|  }
  #|}

///|
extern "js" fn raw_get_selected(el : RawDomElement) -> Bool =
  #|(el) => Boolean(el.selected)

///|
extern "js" fn raw_set_multiple(el : RawDomElement, multiple : Bool) -> Unit =
  #|(el, multiple) => {
  #|  el.multiple = multiple;
  #|  if (multiple) {
  #|    el.setAttribute('multiple', 'true');
  #|  } else {
  #|    el.removeAttribute('multiple');
  #|  }
  #|  if (el.tagName === 'SELECT' && el.__facetSelectValue__ !== undefined) {
  #|    const v = el.__facetSelectValue__;
  #|    if (Array.isArray(v)) {
  #|      for (const opt of el.options) opt.selected = v.includes(opt.value);
  #|    } else {
  #|      el.value = v;
  #|    }
  #|  }
  #|}

///|
extern "js" fn raw_add_event_listener(
  el : RawDomElement,
  event_name : String,
  capture : Bool,
  handler : (RawDomEvent) -> Unit,
) -> RawEventListenerHandle =
  #|(el, eventName, capture, handler) => {
  #|  const fn = (e) => handler(e);
  #|  el.addEventListener(eventName, fn, capture);
  #|  return fn;
  #|}

///|
extern "js" fn raw_remove_event_listener(
  el : RawDomElement,
  event_name : String,
  capture : Bool,
  handle : RawEventListenerHandle,
) -> Unit =
  #|(el, eventName, capture, handle) => {
  #|  el.removeEventListener(eventName, handle, capture);
  #|}

///|
extern "js" fn raw_dispatch_simple_event(
  el : RawDomElement,
  event_name : String,
  bubbles : Bool,
) -> Bool =
  #|(el, eventName, bubbles) => el.dispatchEvent(new Event(eventName, { bubbles, cancelable: true }))

///|
extern "js" fn raw_click(el : RawDomElement) -> Unit =
  #|(el) => { el.click(); }

///|
extern "js" fn raw_event_type(evt : RawDomEvent) -> String =
  #|(evt) => evt.type ?? ''

///|
extern "js" fn raw_event_target(evt : RawDomEvent) -> RawDomElement =
  #|(evt) => evt.target && evt.target.nodeType === 1 ? evt.target : null

///|
extern "js" fn raw_event_current_target(evt : RawDomEvent) -> RawDomElement =
  #|(evt) => evt.currentTarget && evt.currentTarget.nodeType === 1 ? evt.currentTarget : null

///|
extern "js" fn raw_event_prevent_default(evt : RawDomEvent) -> Unit =
  #|(evt) => { evt.preventDefault(); }

///|
extern "js" fn raw_event_stop_propagation(evt : RawDomEvent) -> Unit =
  #|(evt) => { evt.stopPropagation(); }

///|
extern "js" fn raw_event_target_value(evt : RawDomEvent) -> String =
  #|(evt) => evt.target && evt.target.value != null ? String(evt.target.value) : ''

///|
extern "js" fn raw_event_target_checked(evt : RawDomEvent) -> Bool =
  #|(evt) => Boolean(evt.target && evt.target.checked)

///|
extern "js" fn raw_range_set_start_before(
  range : RawDomRange,
  node : RawDomNode,
) -> Unit =
  #|(range, node) => { range.setStartBefore(node); }

///|
extern "js" fn raw_range_set_end_after(
  range : RawDomRange,
  node : RawDomNode,
) -> Unit =
  #|(range, node) => { range.setEndAfter(node); }

///|
extern "js" fn raw_range_delete_contents(range : RawDomRange) -> Unit =
  #|(range) => { range.deleteContents(); }

///|
extern "js" fn raw_run_catching_abort(
  f : () -> Unit,
  on_error : (String) -> Unit,
) -> Bool =
  #|(f, onError) => {
  #|  try {
  #|    f();
  #|    return false;
  #|  } catch (err) {
  #|    const msg = err && typeof err === 'object' && 'message' in err ? String(err.message) : String(err);
  #|    onError(msg);
  #|    return true;
  #|  }
  #|}
