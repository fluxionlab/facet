///|
/// Host-decoupled handle for a reusable view subtree that preserves real DOM
/// nodes, `<input>` values, event listeners, and inner component state across
/// cross-parent moves and temporary unmounts.
///
/// Constructing a `ReusableHandle` performs zero DOM operations and is safe in
/// Node, `native`, `wasm-gc`, and future DOM-free SSR.
pub struct ReusableHandle {
  priv view : ViewNode
  priv mut host : ReusableHost?
  priv mut owned_by_component : Bool
  priv mut registered_on_root : Bool
  priv mut destroyed : Bool
}

///|
/// Creates a standalone host-decoupled `ReusableHandle` wrapping `view`.
///
/// If mounted into a `Root` without being owned by a `ComponentCtx::reusable`,
/// it automatically registers on that `Root` so `root.destroy()` permanently
/// cleans it up with zero retained leaks. You may also call `handle.destroy()`
/// explicitly at any time.
pub fn create_reusable(view : ViewNode) -> ReusableHandle {
  {
    view,
    host: None,
    owned_by_component: false,
    registered_on_root: false,
    destroyed: false,
  }
}

///|
/// Returns a `ViewNode::Reusable` blueprint referencing this handle.
/// Placing the returned `ViewNode` (or calling `.view()` again) in different
/// branches or parents moves the same live DOM subtree without remounting.
pub fn ReusableHandle::view(self : ReusableHandle) -> ViewNode {
  ViewNode::Reusable(self)
}

///|
/// Alias for `ReusableHandle::view`, matching `ElementBuilder::to_view`.
pub fn ReusableHandle::to_view(self : ReusableHandle) -> ViewNode {
  ViewNode::Reusable(self)
}

///|
/// Returns the wrapped declarative `ViewNode` blueprint without mounting or
/// touching DOM (usable for DOM-free blueprint traversal and SSR).
pub fn ReusableHandle::inner_view(self : ReusableHandle) -> ViewNode {
  self.view
}

///|
/// Returns `true` if this handle has been permanently destroyed.
pub fn ReusableHandle::is_destroyed(self : ReusableHandle) -> Bool {
  self.destroyed
}

///|
/// Returns `true` if this handle has been materialized into a live `ReusableHost`
/// and has not been permanently destroyed.
pub fn ReusableHandle::is_mounted(self : ReusableHandle) -> Bool {
  !self.destroyed && self.host is Some(_)
}

///|
/// Idempotently and permanently destroys the underlying `ReusableHost`, running
/// all inner component cleanups, detaching inner refs, disposing inner bindings
/// and listeners, and removing its DOM nodes (whether currently connected or
/// parked in a detached fragment).
pub fn ReusableHandle::destroy(self : ReusableHandle) -> Unit {
  if self.destroyed {
    return
  }
  self.destroyed = true
  match self.host {
    Some(h) => {
      self.host = None
      h.destroy_reusable()
    }
    None => ()
  }
}

///|
/// Flat Host owning a single materialized reusable subtree bounded by
/// `[inner_host.first_node() .. inner_placeholder]` (`<!--reusable-->`).
///
/// - `force_handle_element()` is always `true`, forcing all enclosing container
///   Hosts (`StaticHost`, `StaticArrayHost`, `FunctionHost`, `ComponentHost`)
///   to let `ReusableHost` rescue its DOM interval into a detached fragment
///   rather than deleting it when a parent branch unmounts.
/// - `detach_own_refs()` is a no-op so temporary parent unmounts never detach
///   element/component refs belonging to the preserved subtree.
/// - Permanent cleanup occurs strictly once via `destroy_reusable()` (invoked
///   by `ReusableHandle::destroy`, owning `ComponentHost::destroy`, or
///   `Root::destroy`).
pub struct ReusableHost {
  priv inner_host : &Host
  priv inner_placeholder : @dom.DomNode
  priv mut active_mount_id : Int32
  priv mut current_placeholder : @dom.DomNode?
  priv mut detached_frag : @dom.DomFragment?
  priv mut permanently_destroyed : Bool
  priv diag_epoch : Int32
}

///|
/// Rescues `[inner_host.first_node() .. inner_placeholder]` into a detached
/// `DocumentFragment` so the DOM nodes and state survive parent removal.
fn ReusableHost::detach_range(self : ReusableHost) -> Unit {
  if self.permanently_destroyed {
    return
  }
  self.current_placeholder = None
  if self.detached_frag is Some(_) {
    return
  }
  let first = self.inner_host.first_node()
  let last = self.inner_placeholder
  match (first.parent_node(), last.parent_node()) {
    (Some(p1), Some(p2)) =>
      if p1.same_node(p2) {
        let frag = @dom.create_document_fragment()
        @dom.move_range_to_fragment(first, last, frag)
        self.detached_frag = Some(frag)
      }
    _ => ()
  }
}

///|
/// Moves `[inner_host.first_node() .. inner_placeholder]` from either the
/// parked `detached_frag` or its previous live parent to right before
/// `new_placeholder`, returning a fresh mount generation id.
fn ReusableHost::move_to(
  self : ReusableHost,
  new_placeholder : @dom.DomNode,
) -> Int32 {
  self.active_mount_id = self.active_mount_id + 1
  let mount_id = self.active_mount_id
  match self.detached_frag {
    Some(frag) => {
      self.detached_frag = None
      insert_node_before_placeholder(frag.as_node(), new_placeholder)
    }
    None => {
      let first = self.inner_host.first_node()
      let last = self.inner_placeholder
      match (first.parent_node(), last.parent_node()) {
        (Some(p1), Some(p2)) =>
          if p1.same_node(p2) {
            let frag = @dom.create_document_fragment()
            @dom.move_range_to_fragment(first, last, frag)
            insert_node_before_placeholder(frag.as_node(), new_placeholder)
          }
        _ => ()
      }
    }
  }
  self.current_placeholder = Some(new_placeholder)
  mount_id
}

///|
/// Permanently destroys this `ReusableHost` and its inner subtree.
pub fn ReusableHost::destroy_reusable(self : ReusableHost) -> Unit {
  if self.permanently_destroyed {
    return
  }
  self.permanently_destroyed = true
  self.current_placeholder = None
  track_host_destroyed(HostKind::ReusableHost, self.diag_epoch)
  self.inner_host.destroy(false)
  self.detached_frag = None
}

///|
pub impl Host for ReusableHost with fn first_node(self) {
  if self.permanently_destroyed {
    self.inner_placeholder
  } else {
    self.inner_host.first_node()
  }
}

///|
pub impl Host for ReusableHost with fn last_node(self) {
  match self.current_placeholder {
    Some(p) => p
    None => self.inner_placeholder
  }
}

///|
pub impl Host for ReusableHost with fn force_handle_element(_self) {
  true
}

///|
pub impl Host for ReusableHost with fn detach_own_refs(_self) {
  ()
}

///|
pub impl Host for ReusableHost with fn destroy(self, parent_handle) {
  let ph = self.current_placeholder
  self.detach_range()
  if !parent_handle {
    match ph {
      Some(p) => p.remove()
      None => ()
    }
  }
}

///|
/// Per-mount-site slot binding a parent's `placeholder` to a shared
/// `ReusableHost` with a monotonic `mount_id` guard so an older parent
/// unmounting after the reusable subtree has already moved elsewhere never
/// detaches the new location's live DOM.
priv struct ReusableMountSlot {
  host : ReusableHost
  placeholder : @dom.DomNode
  mount_id : Int32
  mut unmounted : Bool
}

///|
impl Host for ReusableMountSlot with fn first_node(self) {
  if !self.unmounted &&
    !self.host.permanently_destroyed &&
    self.host.active_mount_id == self.mount_id {
    self.host.inner_host.first_node()
  } else {
    self.placeholder
  }
}

///|
impl Host for ReusableMountSlot with fn last_node(self) {
  self.placeholder
}

///|
impl Host for ReusableMountSlot with fn force_handle_element(_self) {
  true
}

///|
/// Temporary parent unmounts must NOT detach refs inside a preserved reusable subtree.
impl Host for ReusableMountSlot with fn detach_own_refs(_self) {
  ()
}

///|
impl Host for ReusableMountSlot with fn destroy(self, parent_handle) {
  if self.unmounted {
    return
  }
  self.unmounted = true
  if !self.host.permanently_destroyed &&
    self.host.active_mount_id == self.mount_id {
    self.host.detach_range()
  }
  if !parent_handle {
    self.placeholder.remove()
  }
}

///|
fn mount_reusable_host(
  ctx : MountCtx,
  handle : ReusableHandle,
  placeholder : @dom.DomNode,
) -> &Host {
  if handle.destroyed || !ctx.gen.alive {
    return mount_empty_host(placeholder, None) as &Host
  }
  match handle.host {
    Some(existing) => {
      let mount_id = existing.move_to(placeholder)
      if placeholder.is_connected() {
        ctx.gen.flush_attach_queue()
      }
      let slot : ReusableMountSlot = {
        host: existing,
        placeholder,
        mount_id,
        unmounted: false,
      }
      slot as &Host
    }
    None => {
      if !handle.owned_by_component && !handle.registered_on_root {
        handle.registered_on_root = true
        ctx.gen.register_reusable(handle)
      }
      let diag_epoch = track_host_created(HostKind::ReusableHost)
      let inner_placeholder = @dom.create_comment("reusable").as_node()
      insert_node_before_placeholder(inner_placeholder, placeholder)
      let mut inner_host_opt : &Host? = None
      let inner_err = ctx.rt.without_owner(fn() {
        @dom.run_catching_abort(fn() {
          inner_host_opt = Some(mount_view(ctx, handle.view, inner_placeholder))
        })
      })
      match inner_err {
        Some(msg) => {
          inner_placeholder.remove()
          track_host_destroyed(HostKind::ReusableHost, diag_epoch)
          abort(msg)
        }
        None => ()
      }
      let inner_host = inner_host_opt.unwrap()
      let reusable_host : ReusableHost = {
        inner_host,
        inner_placeholder,
        active_mount_id: 1,
        current_placeholder: Some(placeholder),
        detached_frag: None,
        permanently_destroyed: false,
        diag_epoch,
      }
      if handle.destroyed {
        reusable_host.destroy_reusable()
        return mount_empty_host(placeholder, None) as &Host
      }
      handle.host = Some(reusable_host)
      if placeholder.is_connected() {
        ctx.gen.flush_attach_queue()
      }
      let slot : ReusableMountSlot = {
        host: reusable_host,
        placeholder,
        mount_id: 1,
        unmounted: false,
      }
      slot as &Host
    }
  }
}

///|
fn mount_reusable_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  handle : ReusableHandle,
  anchor_label : String,
) -> (&Host, @dom.DomNode) {
  if handle.destroyed || !ctx.gen.alive {
    let empty_node = adapter.claim_comment("empty")
    let ph = adapter.claim_comment(anchor_label)
    let diag_epoch = track_host_created(HostKind::EmptyHost)
    let h : EmptyHost = {
      empty_node,
      placeholder: ph,
      destroyed: false,
      diag_epoch,
    }
    return (h as &Host, ph)
  }
  match handle.host {
    Some(existing) => {
      let placeholder = adapter.claim_comment(anchor_label)
      let mount_id = existing.move_to(placeholder)
      let slot : ReusableMountSlot = {
        host: existing,
        placeholder,
        mount_id,
        unmounted: false,
      }
      (slot as &Host, placeholder)
    }
    None => {
      if !handle.owned_by_component && !handle.registered_on_root {
        handle.registered_on_root = true
        ctx.gen.register_reusable(handle)
      }
      let diag_epoch = track_host_created(HostKind::ReusableHost)
      let mut inner_pair_opt : (&Host, @dom.DomNode)? = None
      let inner_err : String? = match adapter.enter_slot("reusable") {
        SlotEnter::FallbackCsr(parent, ref_node) => {
          let csr_ctx : MountCtx = {
            rt: ctx.rt,
            root: ctx.root,
            gen: ctx.gen,
            context_env: ctx.context_env,
            hydrate: None,
            in_controlled_select: ctx.in_controlled_select,
          }
          let frag = @dom.create_document_fragment()
          let inner_ph = @dom.create_comment("reusable").as_node()
          frag.as_node().append_child(inner_ph)
          let err = ctx.rt.without_owner(fn() {
            @dom.run_catching_abort(fn() {
              let inner = mount_view(csr_ctx, handle.view, inner_ph)
              inner_pair_opt = Some((inner, inner_ph))
            })
          })
          if err is None && ctx.gen.alive {
            parent.insert_before(frag.as_node(), ref_node)
          }
          err
        }
        SlotEnter::Hydrate(mark) => {
          defer adapter.exit_slot(mark)
          ctx.rt.without_owner(fn() {
            @dom.run_catching_abort(fn() {
              inner_pair_opt = Some(
                mount_view_hydrate(ctx, adapter, handle.view, "reusable"),
              )
            })
          })
        }
      }
      match inner_err {
        Some(msg) => {
          track_host_destroyed(HostKind::ReusableHost, diag_epoch)
          abort(msg)
        }
        None => ()
      }
      let (inner_host, inner_placeholder) = inner_pair_opt.unwrap()
      let placeholder = if ctx.gen.alive {
        adapter.claim_comment(anchor_label)
      } else {
        @dom.create_comment(anchor_label).as_node()
      }
      let reusable_host : ReusableHost = {
        inner_host,
        inner_placeholder,
        active_mount_id: 1,
        current_placeholder: Some(placeholder),
        detached_frag: None,
        permanently_destroyed: false,
        diag_epoch,
      }
      if handle.destroyed {
        reusable_host.destroy_reusable()
        let empty_epoch = track_host_created(HostKind::EmptyHost)
        let h : EmptyHost = {
          empty_node: placeholder,
          placeholder,
          destroyed: false,
          diag_epoch: empty_epoch,
        }
        return (h as &Host, placeholder)
      }
      handle.host = Some(reusable_host)
      let slot : ReusableMountSlot = {
        host: reusable_host,
        placeholder,
        mount_id: 1,
        unmounted: false,
      }
      (slot as &Host, placeholder)
    }
  }
}
