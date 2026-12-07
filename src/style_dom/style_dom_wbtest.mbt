///|
priv struct MockNode {
  kind : String // "container" | "dynamic" | "ssr"
  label : String // class_name for dynamic, tag label for ssr/container
  css_text : String
  mut parent : Int32?
  children : Array[Int32]
}

///|
priv struct MockDom {
  nodes : Map[Int32, MockNode]
  mut next_id : Int32
  head_id : Int32
  ops_log : Array[String]
}

///|
fn MockDom::new() -> MockDom {
  let nodes : Map[Int32, MockNode] = Map([])
  nodes[1] = {
    kind: "container",
    label: "head",
    css_text: "",
    parent: None,
    children: [],
  }
  { nodes, next_id: 2, head_id: 1, ops_log: [], }
}

///|
fn MockDom::create_container(self : MockDom, label : String) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  self.nodes[id] = {
    kind: "container",
    label,
    css_text: "",
    parent: None,
    children: [],
  }
  id
}

///|
fn MockDom::append_ssr_style(
  self : MockDom,
  container_id : Int32,
  label : String,
  css_text : String,
) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  self.nodes[id] = {
    kind: "ssr",
    label,
    css_text,
    parent: Some(container_id),
    children: [],
  }
  self.nodes.get(container_id).unwrap().children.push(id)
  id
}

///|
fn MockDom::child_labels(self : MockDom, container_id : Int32) -> Array[String] {
  let c = self.nodes.get(container_id).unwrap()
  let out : Array[String] = []
  for cid in c.children {
    let n = self.nodes.get(cid).unwrap()
    out.push(n.kind + ":" + n.label)
  }
  out
}

///|
fn MockDom::as_ops(self : MockDom) -> StyleDomOps {
  {
    resolve_default_target: fn() { Some(StyleDomNode::Mock(self.head_id)) },
    create_style_el: fn(_parent, class_name, css_text) {
      let id = self.next_id
      self.next_id = id + 1
      self.nodes[id] = {
        kind: "dynamic",
        label: class_name,
        css_text,
        parent: None,
        children: [],
      }
      StyleDomNode::Mock(id)
    },
    insert_before: fn(parent, child, ref_opt) {
      match (parent, child) {
        (StyleDomNode::Mock(pid), StyleDomNode::Mock(cid)) => {
          let p = self.nodes.get(pid).unwrap()
          let c = self.nodes.get(cid).unwrap()
          // Detach from old parent if any
          match c.parent {
            Some(old_pid) => {
              let old_p = self.nodes.get(old_pid).unwrap()
              for i = 0; i < old_p.children.length(); i = i + 1 {
                if old_p.children[i] == cid {
                  ignore(old_p.children.remove(i))
                  break
                }
              }
            }
            None => ()
          }
          c.parent = Some(pid)
          match ref_opt {
            Some(StyleDomNode::Mock(rid)) => {
              let mut inserted = false
              for i = 0; i < p.children.length(); i = i + 1 {
                if p.children[i] == rid {
                  p.children.insert(i, cid)
                  inserted = true
                  break
                }
              }
              if !inserted {
                p.children.push(cid)
              }
            }
            _ => p.children.push(cid)
          }
          self.ops_log.push("insert:" + p.label + ":" + c.kind + ":" + c.label)
        }
        _ => ()
      }
    },
    remove: fn(el) {
      match el {
        StyleDomNode::Mock(cid) => {
          let c = self.nodes.get(cid).unwrap()
          match c.parent {
            Some(pid) => {
              let p = self.nodes.get(pid).unwrap()
              for i = 0; i < p.children.length(); i = i + 1 {
                if p.children[i] == cid {
                  ignore(p.children.remove(i))
                  break
                }
              }
              c.parent = None
              self.ops_log.push(
                "remove:" + p.label + ":" + c.kind + ":" + c.label,
              )
            }
            None => ()
          }
        }
        _ => ()
      }
    },
    parent_is: fn(el, parent) {
      match (el, parent) {
        (StyleDomNode::Mock(cid), StyleDomNode::Mock(pid)) =>
          self.nodes.get(cid).unwrap().parent == Some(pid)
        _ => false
      }
    },
    contains: fn(container, el) {
      match (container, el) {
        (StyleDomNode::Mock(target_id), StyleDomNode::Mock(cid)) => {
          let mut cur : Int32? = Some(cid)
          while cur is Some(id) {
            if id == target_id {
              return true
            }
            cur = self.nodes.get(id).unwrap().parent
          }
          false
        }
        _ => false
      }
    },
    precedes_in_container: fn(container, a, b) {
      match (container, a, b) {
        (
          StyleDomNode::Mock(cid),
          StyleDomNode::Mock(aid),
          StyleDomNode::Mock(bid),
        ) => {
          let children = self.nodes.get(cid).unwrap().children
          let mut idx_a : Int32 = -1
          let mut idx_b : Int32 = -1
          for i = 0; i < children.length(); i = i + 1 {
            if children[i] == aid {
              idx_a = i
            }
            if children[i] == bid {
              idx_b = i
            }
          }
          idx_a >= 0 && idx_b >= 0 && idx_a < idx_b
        }
        _ => false
      }
    },
    same_el: fn(a, b) {
      match (a, b) {
        (StyleDomNode::Mock(x), StyleDomNode::Mock(y)) => x == y
        _ => false
      }
    },
    text_content: fn(el) {
      match el {
        StyleDomNode::Mock(id) => self.nodes.get(id).unwrap().css_text
        _ => ""
      }
    },
    query_ssr_styles: fn(container) {
      match container {
        StyleDomNode::Mock(cid) => {
          let out : Array[StyleDomNode] = []
          let c = self.nodes.get(cid).unwrap()
          for child_id in c.children {
            let child = self.nodes.get(child_id).unwrap()
            if child.kind == "ssr" {
              out.push(StyleDomNode::Mock(child_id))
            }
          }
          out
        }
        _ => []
      }
    },
  }
}

///|
test "MockDom StyleManager ordered <style> insertion, dedup refcount, re-insertion, and zero-residual removal" {
  let dom = MockDom::new()
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s0_nest = @style.css(
    [@style.nest("&:hover", [@style.prop("color", "pink")])],
    order_tier=0,
  )
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s2 = @style.css([@style.prop("color", "green")], order_tier=2)

  // Insert out of order: tier2, tier0_nest, tier1, tier0, duplicate tier0
  let h2 = mgr.acquire(s2)
  let h_nest = mgr.acquire(s0_nest)
  let h1 = mgr.acquire(s1)
  let h0_a = mgr.acquire(s0)
  let h0_b = mgr.acquire(s0)

  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0.class_name,
    "dynamic:" + s0_nest.class_name,
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])
  let diag = mgr.diagnostics()
  assert_eq(diag.active_entries, 4)
  assert_eq(diag.total_refs, 5)
  assert_eq(diag.active_dynamic_style_nodes, 4)
  assert_false(diag.is_clean())

  // Release one of two s0 refs -> node stays
  h0_a.release()
  assert_eq(dom.child_labels(dom.head_id).length(), 4)
  // Release second s0 ref -> node removed
  h0_b.release()
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0_nest.class_name,
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])
  // Re-acquire s0 -> inserted strictly before s0_nest
  let h0_c = mgr.acquire(s0)
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0.class_name,
    "dynamic:" + s0_nest.class_name,
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])

  h0_c.release()
  h_nest.release()
  h1.release()
  h2.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom SSR <style data-facet-ssr> in head: zero-duplicate claim, non-conflicting higher tier, and full cleanup" {
  let dom = MockDom::new()
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s2 = @style.css([@style.prop("color", "green")], order_tier=2)

  ignore(dom.append_ssr_style(dom.head_id, "ssr-head", s0.css_text))
  // Claiming twice is idempotent
  assert_eq(mgr.claim_ssr_nodes([]), 1)
  assert_eq(mgr.claim_ssr_nodes([]), 0)

  let d1 = mgr.diagnostics()
  assert_eq(d1.active_ssr_style_nodes, 1)
  assert_eq(d1.claimed_ssr_classes, 1)
  assert_eq(d1.active_dynamic_style_nodes, 0)
  assert_false(d1.is_clean())

  // Hydrate acquires s0 -> hits SSR claim, ZERO dynamic <style> nodes injected!
  let h0 = mgr.acquire(s0)
  assert_eq(mgr.diagnostics().active_dynamic_style_nodes, 0)
  assert_eq(mgr.diagnostics().active_entries, 1)
  assert_eq(dom.child_labels(dom.head_id), ["ssr:ssr-head"])

  // Handoff keeps active SSR claim alive
  assert_eq(mgr.finish_ssr_handoff(), 0)
  assert_eq(dom.child_labels(dom.head_id), ["ssr:ssr-head"])

  // Adding higher-tier s2 does NOT promote head SSR claim (s2 > s0)
  let h2 = mgr.acquire(s2)
  assert_eq(mgr.diagnostics().active_ssr_style_nodes, 1)
  assert_eq(mgr.diagnostics().active_dynamic_style_nodes, 1)
  assert_eq(dom.child_labels(dom.head_id), [
    "ssr:ssr-head",
    "dynamic:" + s2.class_name,
  ])

  // Adding s1 (between s0 and s2) inserts before s2 without promoting s0!
  let h1 = mgr.acquire(s1)
  assert_eq(mgr.diagnostics().active_ssr_style_nodes, 1)
  assert_eq(dom.child_labels(dom.head_id), [
    "ssr:ssr-head",
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])

  // Unmount all -> both dynamic and SSR <style> nodes removed; diagnostics clean
  h1.release()
  h2.release()
  assert_eq(dom.child_labels(dom.head_id), ["ssr:ssr-head"])
  h0.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom SSR cascade promotion Condition (a): body/portal <style data-facet-ssr> promotes zero-flicker before head dynamic tier" {
  let dom = MockDom::new()
  let body_root = dom.create_container("root")
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)

  ignore(dom.append_ssr_style(body_root, "ssr-body", s0.css_text))
  assert_eq(mgr.claim_ssr_nodes([StyleDomNode::Mock(body_root)]), 1)

  let h0 = mgr.acquire(s0)
  assert_eq(mgr.finish_ssr_handoff(), 0)
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_eq(dom.child_labels(body_root), ["ssr:ssr-body"])
  dom.ops_log.clear()

  // Acquiring dynamic s1 into head must promote ssr-body FIRST (insert s0 -> remove ssr-body -> insert s1)
  let h1 = mgr.acquire(s1)
  assert_eq(dom.ops_log, [
    "insert:head:dynamic:" + s0.class_name,
    "remove:root:ssr:ssr-body",
    "insert:head:dynamic:" + s1.class_name,
  ])
  assert_eq(dom.child_labels(body_root), [])
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0.class_name,
    "dynamic:" + s1.class_name,
  ])
  let d = mgr.diagnostics()
  assert_eq(d.active_ssr_style_nodes, 0)
  assert_eq(d.claimed_ssr_classes, 0)
  assert_eq(d.active_dynamic_style_nodes, 2)

  h0.release()
  h1.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom SSR cascade promotion Condition (b): head monolithic SSR [tier0, tier2] promotes when tier1 arrives" {
  let dom = MockDom::new()
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s2 = @style.css([@style.prop("color", "green")], order_tier=2)

  ignore(
    dom.append_ssr_style(
      dom.head_id,
      "ssr-multi",
      s0.css_text + "\n" + s2.css_text,
    ),
  )
  assert_eq(mgr.claim_ssr_nodes([]), 1)
  let h0 = mgr.acquire(s0)
  let h2 = mgr.acquire(s2)
  assert_eq(mgr.finish_ssr_handoff(), 0)
  assert_eq(dom.child_labels(dom.head_id), ["ssr:ssr-multi"])
  dom.ops_log.clear()

  // New dynamic tier1 sorts before tier2 -> promotes monolithic SSR style cleanly
  let h1 = mgr.acquire(s1)
  assert_eq(dom.ops_log, [
    "insert:head:dynamic:" + s0.class_name,
    "insert:head:dynamic:" + s2.class_name,
    "remove:head:ssr:ssr-multi",
    "insert:head:dynamic:" + s1.class_name,
  ])
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0.class_name,
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])

  h0.release()
  h1.release()
  h2.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom mid-hydration reverse conflict (Case B) and idle/overlapping portal SSR cleanup" {
  let dom = MockDom::new()
  let portal = dom.create_container("portal")
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)
  let s2 = @style.css([@style.prop("color", "green")], order_tier=2)

  // Head has s0 + s2; Portal redundantly also has s0 (same class)
  ignore(
    dom.append_ssr_style(
      dom.head_id,
      "ssr-head",
      s0.css_text + "\n" + s2.css_text,
    ),
  )
  ignore(dom.append_ssr_style(portal, "ssr-portal-dup", s0.css_text))
  assert_eq(mgr.claim_ssr_nodes([StyleDomNode::Mock(portal)]), 2)

  // Dynamic s1 arrives BEFORE s2 is hydrated
  let h1 = mgr.acquire(s1)
  assert_eq(dom.child_labels(dom.head_id), [
    "ssr:ssr-head",
    "dynamic:" + s1.class_name,
  ])

  // Now s2 hydrates from ssr-head: s1 < s2 triggers Case B promotion!
  let h2 = mgr.acquire(s2)
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s1.class_name,
    "dynamic:" + s2.class_name,
  ])
  // s0 was also covered by ssr-portal-dup, which is still alive -> s0 can attach or stay idle
  let removed_idle = mgr.finish_ssr_handoff()
  assert_eq(removed_idle, 1)
  assert_eq(dom.child_labels(portal), [])

  h1.release()
  h2.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom reactive swap enforces zero-flicker order: insert new before remove old, no-op on same class" {
  let rt = @delta.Runtime::new()
  let dom = MockDom::new()
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s_a = @style.css([@style.prop("color", "red")], order_tier=0)
  let s_b = @style.css([@style.prop("color", "blue")], order_tier=0)
  let atom : @delta.Atom[@core.StyleSheetEntry?] = @delta.Atom::new(
    rt,
    Some(s_a),
  )

  let scope = rt.create_detached_scope()
  let builder = @core.div()
  scope.with_scope(fn() { apply_rx_style_atom(rt, atom, manager=mgr)(builder) })
  let rx_fn = match builder.blueprint().style_sheets[0] {
    @core.StyleSheetBinding::RxFn(f) => f
    _ => fail("expected RxFn")
  }

  // Initial mount
  assert_eq(rx_fn(), Some(s_a))
  assert_eq(dom.ops_log, ["insert:head:dynamic:" + s_a.class_name])
  dom.ops_log.clear()

  // Same class re-eval: ZERO DOM operations
  assert_eq(rx_fn(), Some(s_a))
  assert_eq(dom.ops_log, [])

  // Swap to s_b: strictly insert s_b FIRST, then remove s_a SECOND (zero flicker!)
  atom.set(Some(s_b))
  assert_eq(rx_fn(), Some(s_b))
  assert_eq(dom.ops_log, [
    "insert:head:dynamic:" + s_b.class_name,
    "remove:head:dynamic:" + s_a.class_name,
  ])
  dom.ops_log.clear()

  // Dispose scope -> removes s_b cleanly
  scope.dispose()
  assert_eq(dom.ops_log, ["remove:head:dynamic:" + s_b.class_name])
  assert_eq(dom.child_labels(dom.head_id), [])
  atom.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(mgr.diagnostics().is_clean())
}

///|
test "MockDom SSR <style data-facet-ssr> appended AFTER higher-tier dynamic <style> in head promotes on acquire" {
  let dom = MockDom::new()
  let mgr = StyleManager::new_with_ops(None, dom.as_ops())

  let s0 = @style.css([@style.prop("color", "red")], order_tier=0)
  let s1 = @style.css([@style.prop("color", "blue")], order_tier=1)

  // Dynamic tier 1 already mounted in <head>
  let h1 = mgr.acquire(s1)
  // SSR tier 0 <style data-facet-ssr> later appended at the END of <head> (after s1!)
  ignore(dom.append_ssr_style(dom.head_id, "ssr-late-t0", s0.css_text))
  assert_eq(mgr.claim_ssr_nodes([]), 1)
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s1.class_name,
    "ssr:ssr-late-t0",
  ])

  // Acquiring s0 detects that ssr-late-t0 is AFTER s1 despite s0 < s1, and promotes s0 before s1!
  let h0 = mgr.acquire(s0)
  assert_eq(mgr.finish_ssr_handoff(), 0)
  assert_eq(dom.child_labels(dom.head_id), [
    "dynamic:" + s0.class_name,
    "dynamic:" + s1.class_name,
  ])
  assert_eq(mgr.diagnostics().active_ssr_style_nodes, 0)

  h0.release()
  h1.release()
  assert_eq(dom.child_labels(dom.head_id), [])
  assert_true(mgr.diagnostics().is_clean())
}
