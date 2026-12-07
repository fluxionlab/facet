///|
/// Target container descriptor for a host-decoupled `ViewNode::Portal`.
pub(all) enum PortalTarget {
  /// Direct DOM element container (including cross-realm / iframe / detached elements).
  Element(@dom.DomElement)
  /// Element ID resolved via `document.getElementById(id)` in CSR / Hydration.
  ElementId(String)
  /// CSS selector resolved against the document in CSR (bare `#<id>` also yields an SSR export key).
  Selector(String)
}

///|
/// Host-decoupled declarative blueprint for rendering `content` into a separate
/// DOM container while inheriting ancestor `Context[T]` and error forwarding.
pub(all) struct PortalBlueprint {
  target : PortalTarget
  content : ViewNode
  portal_key : String?
  destroy_on_unmount : Bool
  root_ref : Ref[Root]?
}

///|
/// Extracts `<id>` from a simple bare `#<id>` CSS selector (no combinators,
/// whitespace, classes, attributes, pseudo-classes, or extra punctuation).
fn extract_simple_id_selector(selector : String) -> String? {
  let len = selector.length()
  if len < 2 || selector.code_unit_at(0) != 35 {
    // 35 == '#'
    return None
  }
  let buf = StringBuilder()
  for i = 1; i < len; i = i + 1 {
    let cu = selector.code_unit_at(i)
    // Reject whitespace and CSS selector syntax metacharacters.
    if cu <= 32 ||
      cu == 34 || // '"'
      cu == 35 || // '#'
      cu == 39 || // '\''
      cu == 40 || // '('
      cu == 41 || // ')'
      cu == 42 || // '*'
      cu == 43 || // '+'
      cu == 44 || // ','
      cu == 46 || // '.'
      cu == 47 || // '/'
      cu == 58 || // ':'
      cu == 62 || // '>'
      cu == 91 || // '['
      cu == 92 || // '\\'
      cu == 93 || // ']'
      cu == 126 {
      // '~'
      return None
    }
    buf.write_char(cu.to_int().unsafe_to_char())
  }
  let id = buf.to_string()
  if id == "" {
    None
  } else {
    Some(id)
  }
}

///|
/// Single-source-of-truth SSR/Hydration export key resolution for `PortalBlueprint`.
///
/// Resolution priority (per D-01):
/// 1. Non-empty explicit `portal_key`
/// 2. Non-empty `PortalTarget::ElementId(id)`
/// 3. Non-empty `id` attribute on `PortalTarget::Element(el)`
/// 4. Bare `#<id>` identifier extracted from `PortalTarget::Selector(sel)`
/// Returns `None` if none of the above yields a valid non-empty key.
pub fn PortalBlueprint::resolve_export_key(self : PortalBlueprint) -> String? {
  match self.portal_key {
    Some(k) if k != "" => return Some(k)
    _ => ()
  }
  match self.target {
    PortalTarget::ElementId(id) => if id != "" { Some(id) } else { None }
    PortalTarget::Element(el) =>
      match el.get_attribute("id") {
        Some(id) if id != "" => Some(id)
        _ => None
      }
    PortalTarget::Selector(sel) => extract_simple_id_selector(sel)
  }
}

///|
/// Creates a host-decoupled `ViewNode::Portal` targeting `target`.
pub fn portal(
  target : PortalTarget,
  content : ViewNode,
  portal_key? : String,
  destroy_on_unmount~ : Bool = true,
  root_ref? : Ref[Root],
) -> ViewNode {
  ViewNode::Portal({
    target,
    content,
    portal_key,
    destroy_on_unmount,
    root_ref,
  })
}

///|
/// Creates a `ViewNode::Portal` targeting an explicit `DomElement`.
pub fn portal_to_element(
  el : @dom.DomElement,
  content : ViewNode,
  portal_key? : String,
  destroy_on_unmount~ : Bool = true,
  root_ref? : Ref[Root],
) -> ViewNode {
  portal(
    PortalTarget::Element(el),
    content,
    portal_key?,
    destroy_on_unmount~,
    root_ref?,
  )
}

///|
/// Creates a `ViewNode::Portal` targeting a DOM container by element ID.
pub fn portal_to_id(
  id : String,
  content : ViewNode,
  portal_key? : String,
  destroy_on_unmount~ : Bool = true,
  root_ref? : Ref[Root],
) -> ViewNode {
  portal(
    PortalTarget::ElementId(id),
    content,
    portal_key?,
    destroy_on_unmount~,
    root_ref?,
  )
}

///|
/// Creates a `ViewNode::Portal` targeting a DOM container matched by CSS selector.
pub fn portal_to_selector(
  selector : String,
  content : ViewNode,
  portal_key? : String,
  destroy_on_unmount~ : Bool = true,
  root_ref? : Ref[Root],
) -> ViewNode {
  portal(
    PortalTarget::Selector(selector),
    content,
    portal_key?,
    destroy_on_unmount~,
    root_ref?,
  )
}

///|
/// Resolves a `PortalTarget` to a live `@dom.DomElement` on the client.
pub fn resolve_csr_portal_target(
  target : PortalTarget,
) -> Result[@dom.DomElement, String] {
  match target {
    PortalTarget::Element(el) => Ok(el)
    PortalTarget::ElementId(id) => {
      if id == "" {
        return Err("[facet] Portal target ElementId must be non-empty")
      }
      match @dom.get_element_by_id(id) {
        Some(el) => Ok(el)
        None => Err("[facet] Portal container \"#" + id + "\" not found")
      }
    }
    PortalTarget::Selector(sel) => {
      if sel == "" {
        return Err("[facet] Portal target Selector must be non-empty")
      }
      let trimmed_lower = ascii_lower_tag(sel)
      if trimmed_lower == "body" {
        return match @dom.document_body() {
          Some(body) => Ok(body)
          None => Err("[facet] Portal container \"body\" not found")
        }
      }
      match @dom.document_body() {
        Some(body) => {
          let search_root = match body.as_node().parent_element() {
            Some(doc_el) => doc_el
            None => body
          }
          match search_root.query_selector(sel) {
            Some(el) => Ok(el)
            None =>
              match body.query_selector(sel) {
                Some(el) => Ok(el)
                None =>
                  Err(
                    "[facet] Portal container matching selector \"" +
                    sel +
                    "\" not found",
                  )
              }
          }
        }
        None =>
          Err(
            "[facet] Portal container matching selector \"" +
            sel +
            "\" not found",
          )
      }
    }
  }
}

///|
/// Flat Host managing a mounted `ViewNode::Portal`.
///
/// - Leaves a single `<!--empty-->` comment anchor in the main tree (tracked
///   under `HostKind::EmptyHost` so `HostKind`'s 10 variants remain unchanged).
/// - Owns an independent inner `Root` rendered into the portal container with
///   ancestor `Context[T]` inheritance and error forwarding to the outer `Root`.
/// - Bridges `attach` notifications via the outer `RenderGeneration::defer_until_attached`
///   whenever the portal container is not yet connected at mount time.
/// - `has_lifecycle_cleanup()` returns `true` so list/branch teardown always
///   destroys `inner_root` (unless `destroy_on_unmount == false`).
pub struct PortalHost {
  priv empty_node : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv mut inner_root : Root?
  priv destroy_on_unmount : Bool
  priv root_ref : Ref[Root]?
  priv mut attach_cancel : (() -> Unit)?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn attach_portal_root_bridge(
  ctx : MountCtx,
  host : PortalHost,
  portal_el : @dom.DomElement,
  inner_root : Root,
) -> Unit {
  if !portal_el.as_node().is_connected() {
    let gen = ctx.gen
    let cancel = gen.defer_until_attached(portal_el.as_node(), fn() {
      if !host.destroyed && gen.alive && !inner_root.is_attached() {
        inner_root.notify_attach()
      }
    })
    host.attach_cancel = Some(cancel)
  }
}

///|
fn mount_portal_host(
  ctx : MountCtx,
  bp : PortalBlueprint,
  placeholder : @dom.DomNode,
  direct_empty_node : @dom.DomNode?,
) -> PortalHost {
  let diag_epoch = track_host_created(HostKind::EmptyHost)
  let (empty_node, ph) = match direct_empty_node {
    Some(node) => (node, node)
    None => {
      let node = @dom.create_comment("empty").as_node()
      insert_node_before_placeholder(node, placeholder)
      (node, placeholder)
    }
  }
  let host : PortalHost = {
    empty_node,
    placeholder: ph,
    inner_root: None,
    destroy_on_unmount: bp.destroy_on_unmount,
    root_ref: bp.root_ref,
    attach_cancel: None,
    destroyed: false,
    diag_epoch,
  }
  if !ctx.gen.alive {
    return host
  }
  match resolve_csr_portal_target(bp.target) {
    Err(msg) => {
      if !ctx.root.dispatch_error(msg) {
        Host::destroy(host, direct_empty_node is Some(_))
        abort(msg)
      }
      return host
    }
    Ok(portal_el) => {
      let inner_root = create_root(ctx.rt, portal_el)
      inner_root.parent_error_root = Some(ctx.root)
      host.inner_root = Some(inner_root)
      match bp.root_ref {
        Some(r) => r.set(Some(inner_root))
        None => ()
      }
      let render_err = ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          inner_root.render_with_context(bp.content, ctx.context_env)
        })
      })
      match render_err {
        Some(msg) => {
          ignore(
            @dom.run_catching_abort(fn() {
              Host::destroy(host, direct_empty_node is Some(_))
            }),
          )
          abort(msg)
        }
        None => ()
      }
      if !ctx.gen.alive || host.destroyed {
        if bp.destroy_on_unmount {
          host.inner_root = None
          inner_root.destroy()
          match bp.root_ref {
            Some(r) => r.set(None)
            None => ()
          }
        } else {
          inner_root.parent_error_root = None
        }
        return host
      }
      attach_portal_root_bridge(ctx, host, portal_el, inner_root)
      host
    }
  }
}

///|
fn attach_portal_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : PortalBlueprint,
  empty_node : @dom.DomNode,
  ph : @dom.DomNode,
) -> (PortalHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::EmptyHost)
  let host : PortalHost = {
    empty_node,
    placeholder: ph,
    inner_root: None,
    destroy_on_unmount: bp.destroy_on_unmount,
    root_ref: bp.root_ref,
    attach_cancel: None,
    destroyed: false,
    diag_epoch,
  }
  if !ctx.gen.alive {
    return (host, ph)
  }
  let export_key = bp.resolve_export_key()
  match adapter.resolve_portal_container(export_key, bp.target) {
    PortalHydrateTarget::Missing(_) => (host, ph)
    PortalHydrateTarget::Claim(portal_el, portal_adapter) => {
      let inner_root = create_root(ctx.rt, portal_el)
      inner_root.parent_error_root = Some(ctx.root)
      host.inner_root = Some(inner_root)
      match bp.root_ref {
        Some(r) => r.set(Some(inner_root))
        None => ()
      }
      let hyd_err = ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          inner_root.hydrate_with_context(
            bp.content,
            portal_adapter,
            ctx.context_env,
          )
        })
      })
      match hyd_err {
        Some(msg) => {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, true) }))
          abort(msg)
        }
        None => ()
      }
      if !ctx.gen.alive || host.destroyed {
        if bp.destroy_on_unmount {
          host.inner_root = None
          inner_root.destroy()
          match bp.root_ref {
            Some(r) => r.set(None)
            None => ()
          }
        } else {
          inner_root.parent_error_root = None
        }
        return (host, ph)
      }
      attach_portal_root_bridge(ctx, host, portal_el, inner_root)
      (host, ph)
    }
    PortalHydrateTarget::FallbackCsr(portal_el) => {
      let inner_root = create_root(ctx.rt, portal_el)
      inner_root.parent_error_root = Some(ctx.root)
      host.inner_root = Some(inner_root)
      match bp.root_ref {
        Some(r) => r.set(Some(inner_root))
        None => ()
      }
      let fb_err = ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          inner_root.render_with_context(bp.content, ctx.context_env)
        })
      })
      match fb_err {
        Some(msg) => {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, true) }))
          abort(msg)
        }
        None => ()
      }
      if !ctx.gen.alive || host.destroyed {
        if bp.destroy_on_unmount {
          host.inner_root = None
          inner_root.destroy()
          match bp.root_ref {
            Some(r) => r.set(None)
            None => ()
          }
        } else {
          inner_root.parent_error_root = None
        }
        return (host, ph)
      }
      attach_portal_root_bridge(ctx, host, portal_el, inner_root)
      (host, ph)
    }
  }
}

///|
fn mount_portal_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : PortalBlueprint,
  anchor_label : String?,
) -> (PortalHost, @dom.DomNode) {
  let empty_node = adapter.claim_comment("empty")
  let ph = match anchor_label {
    Some(lbl) => adapter.claim_comment(lbl)
    None => empty_node
  }
  attach_portal_host_hydrate(ctx, adapter, bp, empty_node, ph)
}

///|
fn mount_portal_host_hydrate_fallback(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : PortalBlueprint,
  parent : @dom.DomNode,
  ref_node : @dom.DomNode?,
  anchor_label : String,
) -> (PortalHost, @dom.DomNode) {
  let empty_node = @dom.create_comment("empty").as_node()
  let ph = @dom.create_comment(anchor_label).as_node()
  if ctx.gen.alive {
    parent.insert_before(empty_node, ref_node)
    parent.insert_before(ph, ref_node)
  }
  attach_portal_host_hydrate(ctx, adapter, bp, empty_node, ph)
}

///|
pub impl Host for PortalHost with fn first_node(self) {
  self.empty_node
}

///|
pub impl Host for PortalHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for PortalHost with fn force_handle_element(_self) {
  false
}

///|
pub impl Host for PortalHost with fn has_lifecycle_cleanup(_self) {
  true
}

///|
pub impl Host for PortalHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::EmptyHost, self.diag_epoch)
  match self.attach_cancel {
    Some(cancel) => {
      self.attach_cancel = None
      cancel()
    }
    None => ()
  }
  match self.inner_root {
    Some(root) => {
      self.inner_root = None
      if self.destroy_on_unmount {
        root.destroy()
        match self.root_ref {
          Some(r) => r.set(None)
          None => ()
        }
      } else {
        root.parent_error_root = None
      }
    }
    None => ()
  }
  if !parent_handle {
    if !self.empty_node.same_node(self.placeholder) {
      self.empty_node.remove()
    }
    self.placeholder.remove()
  }
}
