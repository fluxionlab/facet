///|
#external
priv type RawStyleEl

///|
#external
priv type RawStyleElList

///|
extern "js" fn js_has_document() -> Bool =
  #|() => typeof document !== 'undefined' && document !== null

///|
extern "js" fn js_raw_document_head() -> RawStyleEl =
  #|() => (typeof document !== 'undefined' && document ? document.head : null)

///|
extern "js" fn js_raw_is_null(el : RawStyleEl) -> Bool =
  #|(el) => el == null

///|
extern "js" fn js_raw_same_el(a : RawStyleEl, b : RawStyleEl) -> Bool =
  #|(a, b) => a === b

///|
extern "js" fn js_raw_create_style_el(
  class_name : String,
  css_text : String,
) -> RawStyleEl =
  #|(className, cssText) => {
  #|  const el = document.createElement('style');
  #|  el.setAttribute('data-facet-style', className);
  #|  el.textContent = cssText;
  #|  return el;
  #|}

///|
extern "js" fn js_raw_insert_before(
  parent : RawStyleEl,
  child : RawStyleEl,
  ref_el : RawStyleEl,
) -> Unit =
  #|(parent, child, refEl) => { parent.insertBefore(child, refEl); }

///|
extern "js" fn js_raw_append_child(
  parent : RawStyleEl,
  child : RawStyleEl,
) -> Unit =
  #|(parent, child) => { parent.appendChild(child); }

///|
extern "js" fn js_raw_remove(el : RawStyleEl) -> Unit =
  #|(el) => { if (el && el.parentNode) el.parentNode.removeChild(el); }

///|
extern "js" fn js_raw_parent_is(el : RawStyleEl, parent : RawStyleEl) -> Bool =
  #|(el, parent) => Boolean(el && parent && el.parentNode === parent)

///|
extern "js" fn js_raw_contains(container : RawStyleEl, el : RawStyleEl) -> Bool =
  #|(container, el) => Boolean(container && el && container.contains(el))

///|
extern "js" fn js_raw_precedes(a : RawStyleEl, b : RawStyleEl) -> Bool =
  #|(a, b) => Boolean(a && b && (a.compareDocumentPosition(b) & 4))

///|
extern "js" fn js_raw_text_content(el : RawStyleEl) -> String =
  #|(el) => (el && el.textContent != null ? el.textContent : '')

///|
extern "js" fn js_raw_query_ssr_styles(
  container : RawStyleEl,
) -> RawStyleElList =
  #|(container) => container.querySelectorAll('style[data-facet-ssr]')

///|
extern "js" fn js_raw_el_list_len(list : RawStyleElList) -> Int32 =
  #|(list) => list.length

///|
extern "js" fn js_raw_el_list_item(
  list : RawStyleElList,
  idx : Int32,
) -> RawStyleEl =
  #|(list, idx) => list[idx]

///|
/// Internal representation of a `<style>` or container element handled by
/// `StyleManager`. Supports real `@dom.DomElement`, fallback `RawStyleEl`
/// (when `document.head` exists before `document.body`), and mock IDs for
/// deterministic Node.js unit tests.
priv enum StyleDomNode {
  Dom(@dom.DomElement)
  Raw(RawStyleEl)
  Mock(Int32)
}

///|
priv struct StyleDomOps {
  resolve_default_target : () -> StyleDomNode?
  create_style_el : (StyleDomNode, String, String) -> StyleDomNode
  insert_before : (StyleDomNode, StyleDomNode, StyleDomNode?) -> Unit
  remove : (StyleDomNode) -> Unit
  parent_is : (StyleDomNode, StyleDomNode) -> Bool
  contains : (StyleDomNode, StyleDomNode) -> Bool
  precedes_in_container : (StyleDomNode, StyleDomNode, StyleDomNode) -> Bool
  same_el : (StyleDomNode, StyleDomNode) -> Bool
  text_content : (StyleDomNode) -> String
  query_ssr_styles : (StyleDomNode) -> Array[StyleDomNode]
}

///|
fn dom_document_head() -> @dom.DomElement? {
  if !js_has_document() {
    return None
  }
  match @dom.document_body() {
    Some(body) =>
      match body.as_node().parent_element() {
        Some(doc_el) => doc_el.query_selector("head")
        None => None
      }
    None => None
  }
}

///|
fn dom_contains(container : @dom.DomElement, el : @dom.DomElement) -> Bool {
  let target_node = container.as_node()
  let mut cur : @dom.DomNode? = Some(el.as_node())
  while cur is Some(node) {
    if node.same_node(target_node) {
      return true
    }
    cur = node.parent_node()
  }
  false
}

///|
fn dom_direct_child_in_container(
  container : @dom.DomNode,
  node : @dom.DomNode,
) -> @dom.DomNode? {
  let mut cur : @dom.DomNode? = Some(node)
  while cur is Some(n) {
    match n.parent_node() {
      Some(p) =>
        if p.same_node(container) {
          return Some(n)
        } else {
          cur = Some(p)
        }
      None => return None
    }
  }
  None
}

///|
fn dom_precedes_in_container(
  container : @dom.DomElement,
  a : @dom.DomElement,
  b : @dom.DomElement,
) -> Bool {
  let c_node = container.as_node()
  let a_top = match dom_direct_child_in_container(c_node, a.as_node()) {
    Some(n) => n
    None => return false
  }
  let b_top = match dom_direct_child_in_container(c_node, b.as_node()) {
    Some(n) => n
    None => return false
  }
  if a_top.same_node(b_top) {
    return false
  }
  let mut cur = a_top.next_sibling()
  while cur is Some(n) {
    if n.same_node(b_top) {
      return true
    }
    cur = n.next_sibling()
  }
  false
}

///|
fn browser_dom_ops() -> StyleDomOps {
  {
    resolve_default_target: fn() {
      if !js_has_document() {
        return None
      }
      match dom_document_head() {
        Some(head) => Some(StyleDomNode::Dom(head))
        None => {
          let raw = js_raw_document_head()
          if js_raw_is_null(raw) {
            None
          } else {
            Some(StyleDomNode::Raw(raw))
          }
        }
      }
    },
    create_style_el: fn(parent, class_name, css_text) {
      match parent {
        StyleDomNode::Dom(_) => {
          let el = @dom.create_html_element("style")
          el.set_attribute("data-facet-style", class_name)
          el.as_node().set_text_content(css_text)
          StyleDomNode::Dom(el)
        }
        StyleDomNode::Raw(_) =>
          StyleDomNode::Raw(js_raw_create_style_el(class_name, css_text))
        StyleDomNode::Mock(_) => StyleDomNode::Mock(-1)
      }
    },
    insert_before: fn(parent, child, ref_opt) {
      match (parent, child) {
        (StyleDomNode::Dom(p), StyleDomNode::Dom(c)) => {
          let ref_node = match ref_opt {
            Some(StyleDomNode::Dom(r)) => Some(r.as_node())
            _ => None
          }
          p.as_node().insert_before(c.as_node(), ref_node)
        }
        (StyleDomNode::Raw(p), StyleDomNode::Raw(c)) =>
          match ref_opt {
            Some(StyleDomNode::Raw(r)) => js_raw_insert_before(p, c, r)
            _ => js_raw_append_child(p, c)
          }
        _ => ()
      }
    },
    remove: fn(el) {
      match el {
        StyleDomNode::Dom(e) => e.as_node().remove()
        StyleDomNode::Raw(e) => js_raw_remove(e)
        StyleDomNode::Mock(_) => ()
      }
    },
    parent_is: fn(el, parent) {
      match (el, parent) {
        (StyleDomNode::Dom(e), StyleDomNode::Dom(p)) =>
          match e.as_node().parent_node() {
            Some(pn) => pn.same_node(p.as_node())
            None => false
          }
        (StyleDomNode::Raw(e), StyleDomNode::Raw(p)) => js_raw_parent_is(e, p)
        _ => false
      }
    },
    contains: fn(container, el) {
      match (container, el) {
        (StyleDomNode::Dom(c), StyleDomNode::Dom(e)) => dom_contains(c, e)
        (StyleDomNode::Raw(c), StyleDomNode::Raw(e)) => js_raw_contains(c, e)
        _ => false
      }
    },
    precedes_in_container: fn(container, a, b) {
      match (container, a, b) {
        (StyleDomNode::Dom(c), StyleDomNode::Dom(x), StyleDomNode::Dom(y)) =>
          dom_precedes_in_container(c, x, y)
        (StyleDomNode::Raw(_), StyleDomNode::Raw(x), StyleDomNode::Raw(y)) =>
          js_raw_precedes(x, y)
        _ => false
      }
    },
    same_el: fn(a, b) {
      match (a, b) {
        (StyleDomNode::Dom(x), StyleDomNode::Dom(y)) => x.same_element(y)
        (StyleDomNode::Raw(x), StyleDomNode::Raw(y)) => js_raw_same_el(x, y)
        (StyleDomNode::Mock(x), StyleDomNode::Mock(y)) => x == y
        _ => false
      }
    },
    text_content: fn(el) {
      match el {
        StyleDomNode::Dom(e) => e.as_node().text_content()
        StyleDomNode::Raw(e) => js_raw_text_content(e)
        StyleDomNode::Mock(_) => ""
      }
    },
    query_ssr_styles: fn(container) {
      match container {
        StyleDomNode::Dom(c) => {
          let list = c.query_selector_all("style[data-facet-ssr]")
          let out : Array[StyleDomNode] = Array(capacity=list.length())
          for el in list {
            out.push(StyleDomNode::Dom(el))
          }
          out
        }
        StyleDomNode::Raw(c) => {
          let list = js_raw_query_ssr_styles(c)
          let len = js_raw_el_list_len(list)
          let out : Array[StyleDomNode] = Array(capacity=len)
          for i = 0; i < len; i = i + 1 {
            out.push(StyleDomNode::Raw(js_raw_el_list_item(list, i)))
          }
          out
        }
        StyleDomNode::Mock(_) => []
      }
    },
  }
}
