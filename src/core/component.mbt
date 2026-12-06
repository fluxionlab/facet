///|
/// Per-component lifecycle and typed-exposure context passed to Run-Once
/// component functions (`ViewNode::Component`).
///
/// All lifecycle and ref containers are lazily allocated (`None` by default)
/// so side-effect-free components pay zero heap overhead for unused hooks.
pub struct ComponentCtx {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv mut effects : Array[() -> (() -> Unit)?]?
  priv mut layout_effects : Array[() -> (() -> Unit)?]?
  priv mut cleanups : Array[() -> Unit]?
  priv mut attach_refs : Array[() -> Unit]?
  priv mut detach_refs : Array[() -> Unit]?
  priv mut reusable_handles : Array[ReusableHandle]?
}

///|
/// Creates a fresh `ComponentCtx` bound to `rt` and `scope` with all optional
/// hook containers unallocated (`None`).
pub fn ComponentCtx::new(
  rt : @delta.Runtime,
  scope : @delta.OwnerScope,
) -> ComponentCtx {
  {
    rt,
    scope,
    effects: None,
    layout_effects: None,
    cleanups: None,
    attach_refs: None,
    detach_refs: None,
    reusable_handles: None,
  }
}

///|
/// Returns the `@delta.Runtime` associated with this component instance.
pub fn ComponentCtx::runtime(self : ComponentCtx) -> @delta.Runtime {
  self.rt
}

///|
/// Returns this component instance's dedicated child `@delta.OwnerScope`.
pub fn ComponentCtx::scope(self : ComponentCtx) -> @delta.OwnerScope {
  self.scope
}

///|
/// Reads the nearest enclosing value of `ctx` in O(1).
pub fn[T] ComponentCtx::use_context(self : ComponentCtx, ctx : Context[T]) -> T {
  ignore(self)
  ctx.get()
}

///|
/// Registers an effect callback executed once after this component's inner
/// view mounts. Returning `Some(cleanup)` schedules `cleanup` to run before
/// `detach_refs`, `OwnerScope` disposal, and DOM removal on unmount.
pub fn ComponentCtx::use_effect(
  self : ComponentCtx,
  effect : () -> (() -> Unit)?,
) -> Unit {
  match self.effects {
    Some(arr) => arr.push(effect)
    None => self.effects = Some([effect])
  }
}

///|
/// Registers a layout effect executed once the component's DOM nodes are
/// connected to the live document (via `Root` `attach_queue`). Returning
/// `Some(cleanup)` schedules `cleanup` to run first during unmount.
pub fn ComponentCtx::use_layout_effect(
  self : ComponentCtx,
  effect : () -> (() -> Unit)?,
) -> Unit {
  match self.layout_effects {
    Some(arr) => arr.push(effect)
    None => self.layout_effects = Some([effect])
  }
}

///|
/// Registers a cleanup callback executed during unmount before `detach_refs`,
/// `OwnerScope` disposal, and DOM removal.
pub fn ComponentCtx::on_cleanup(
  self : ComponentCtx,
  cleanup : () -> Unit,
) -> Unit {
  match self.cleanups {
    Some(arr) => arr.push(cleanup)
    None => self.cleanups = Some([cleanup])
  }
}

///|
/// Exposes a strongly-typed handle `value : H` to `target : Ref[H]`.
/// Populated once the component's DOM is connected to the document (before
/// `use_layout_effect`), and reset to `None` after cleanups and before
/// `OwnerScope` disposal on unmount.
pub fn[H] ComponentCtx::expose_to(
  self : ComponentCtx,
  target : Ref[H],
  value : H,
) -> Unit {
  let attach = fn() { target.set(Some(value)) }
  let detach = fn() { target.set(None) }
  match self.attach_refs {
    Some(arr) => arr.push(attach)
    None => self.attach_refs = Some([attach])
  }
  match self.detach_refs {
    Some(arr) => arr.push(detach)
    None => self.detach_refs = Some([detach])
  }
}

///|
/// Optional variant of `expose_to`: allocates nothing when `target` is `None`.
pub fn[H] ComponentCtx::expose_to_opt(
  self : ComponentCtx,
  target : Ref[H]?,
  value : H,
) -> Unit {
  match target {
    Some(r) => self.expose_to(r, value)
    None => ()
  }
}

///|
/// Exposes a strongly-typed handle `value : H` to a reactive `RxRef[H]`.
pub fn[H] ComponentCtx::expose_to_rx(
  self : ComponentCtx,
  target : RxRef[H],
  value : H,
) -> Unit {
  let attach = fn() { target.set(Some(value)) }
  let detach = fn() { target.set(None) }
  match self.attach_refs {
    Some(arr) => arr.push(attach)
    None => self.attach_refs = Some([attach])
  }
  match self.detach_refs {
    Some(arr) => arr.push(detach)
    None => self.detach_refs = Some([detach])
  }
}

///|
/// Optional variant of `expose_to_rx`: allocates nothing when `target` is `None`.
pub fn[H] ComponentCtx::expose_to_rx_opt(
  self : ComponentCtx,
  target : RxRef[H]?,
  value : H,
) -> Unit {
  match target {
    Some(r) => self.expose_to_rx(r, value)
    None => ()
  }
}

///|
/// Creates a component-owned `ReusableHandle` whose DOM subtree survives
/// cross-parent moves and temporary unmounts, and is permanently destroyed
/// when this component unmounts (or earlier if `handle.destroy()` is called).
///
/// Lazily allocates `reusable_handles` only when invoked.
pub fn ComponentCtx::reusable(
  self : ComponentCtx,
  view : ViewNode,
) -> ReusableHandle {
  let handle = create_reusable(view)
  handle.owned_by_component = true
  match self.reusable_handles {
    Some(arr) => arr.push(handle)
    None => self.reusable_handles = Some([handle])
  }
  handle
}

///|
/// Returns `true` if any optional lifecycle, ref, or reusable container has been allocated.
pub fn ComponentCtx::has_allocated_hooks(self : ComponentCtx) -> Bool {
  self.effects is Some(_) ||
  self.layout_effects is Some(_) ||
  self.cleanups is Some(_) ||
  self.attach_refs is Some(_) ||
  self.detach_refs is Some(_) ||
  self.reusable_handles is Some(_)
}

///|
/// Host-decoupled blueprint for a Run-Once component materialized by `ComponentHost`.
pub(all) struct ComponentBlueprint {
  name : String
  render : (ComponentCtx) -> ViewNode
}

///|
/// Creates a host-decoupled `ViewNode::Component` blueprint whose `render`
/// function executes strictly once inside an independent child `@delta.OwnerScope`.
pub fn component(
  name~ : String = "Component",
  render : (ComponentCtx) -> ViewNode,
) -> ViewNode {
  ViewNode::Component({ name, render, })
}
