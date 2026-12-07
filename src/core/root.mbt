///|
priv struct AttachEntry {
  node : @dom.DomNode
  run : () -> Unit
  mut cancelled : Bool
}

///|
priv struct ErrorHandlerEntry {
  id : Int32
  handler : (String) -> Unit
}

///|
/// Per-render generation state owned strictly by one `Root::render(view)` call.
/// Isolates `root_scope`, standalone `ReusableHandle` registrations, deferred
/// `attach_queue`, and liveness across re-entrant `root.destroy(); root.render(v2)`
/// transitions so rolling back a superseded render never mutates a live successor.
priv struct RenderGeneration {
  scope : @delta.OwnerScope
  mut reusables : Array[ReusableHandle]?
  mut attach_queue : Array[AttachEntry]
  mut alive : Bool
}

///|
fn RenderGeneration::register_reusable(
  self : RenderGeneration,
  handle : ReusableHandle,
) -> Unit {
  match self.reusables {
    Some(arr) => arr.push(handle)
    None => self.reusables = Some([handle])
  }
}

///|
fn RenderGeneration::defer_until_attached(
  self : RenderGeneration,
  node : @dom.DomNode,
  run : () -> Unit,
) -> () -> Unit {
  let entry : AttachEntry = { node, run, cancelled: false, }
  self.attach_queue.push(entry)
  fn() { entry.cancelled = true }
}

///|
fn RenderGeneration::flush_attach_queue(self : RenderGeneration) -> Unit {
  let mut unhandled_error : String? = None
  while self.alive && !self.attach_queue.is_empty() {
    let entries = self.attach_queue
    self.attach_queue = []
    let mut progressed = false
    for entry in entries {
      if !self.alive {
        self.attach_queue = []
        break
      }
      if entry.cancelled {
        continue
      }
      if entry.node.is_connected() {
        progressed = true
        match @dom.run_catching_abort(fn() { (entry.run)() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      } else {
        self.attach_queue.push(entry)
      }
    }
    if !progressed {
      break
    }
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

///|
fn RenderGeneration::dispose(self : RenderGeneration) -> Unit {
  self.alive = false
  match self.reusables {
    Some(handles) => {
      self.reusables = None
      for handle in handles {
        handle.destroy()
      }
    }
    None => ()
  }
  self.scope.dispose()
  self.attach_queue = []
}

///|
/// Internal mounting context passed down during Host materialization.
/// Flat and lightweight: contains NO `PathContext` and NO `hostPath` ancestor chain.
priv struct MountCtx {
  rt : @delta.Runtime
  root : Root
  gen : RenderGeneration
  context_env : ContextFrame?
  hydrate : &HydrateAdapter?
  in_controlled_select : Bool
}

///|
/// Top-level rendering root managing a single mounted Host tree, its active
/// `RenderGeneration` (`OwnerScope`, deferred post-connection `attach_queue`,
/// standalone `ReusableHandle`s), error hooks, and deterministic full-tree
/// destruction.
pub struct Root {
  priv rt : @delta.Runtime
  priv container : @dom.DomElement
  priv mut host : &Host?
  priv mut active_gen : RenderGeneration?
  priv mut attached : Bool
  priv mut error_handlers : Array[ErrorHandlerEntry]
  priv mut next_error_handler_id : Int32
  priv mut parent_error_root : Root?
}

///|
/// Creates a new rendering `Root` bound to `rt` and DOM `container`.
pub fn create_root(rt : @delta.Runtime, container : @dom.DomElement) -> Root {
  {
    rt,
    container,
    host: None,
    active_gen: None,
    attached: false,
    error_handlers: [],
    next_error_handler_id: 1,
    parent_error_root: None,
  }
}

///|
/// Returns the `@delta.Runtime` associated with this root.
pub fn Root::runtime(self : Root) -> @delta.Runtime {
  self.rt
}

///|
/// Returns the DOM container element of this root.
pub fn Root::container(self : Root) -> @dom.DomElement {
  self.container
}

///|
/// Returns `true` if this root has been rendered and connected to a document.
pub fn Root::is_attached(self : Root) -> Bool {
  self.attached
}

///|
/// Returns `true` if the currently mounted root Host propagates
/// `force_handle_element()` (e.g. contains a live `ReusableHost` descendant).
pub fn Root::force_handle_element(self : Root) -> Bool {
  match self.host {
    Some(h) => h.force_handle_element()
    None => false
  }
}

///|
/// Registers an error listener on this root and returns an unsubscribe closure.
pub fn Root::on_error(self : Root, handler : (String) -> Unit) -> () -> Unit {
  let id = self.next_error_handler_id
  self.next_error_handler_id = id + 1
  self.error_handlers.push({ id, handler, })
  fn() {
    let next : Array[ErrorHandlerEntry] = []
    for entry in self.error_handlers {
      if entry.id != id {
        next.push(entry)
      }
    }
    self.error_handlers = next
  }
}

///|
/// Dispatches an error message to registered `on_error` listeners (and forwards
/// to any enclosing portal parent `Root`).
/// Isolates any abort thrown by an individual listener so it neither masks the
/// original error nor blocks subsequent listeners or parent forwarding.
/// Returns `true` if at least one listener handled the error.
pub fn Root::dispatch_error(self : Root, message : String) -> Bool {
  let mut handled = false
  if !self.error_handlers.is_empty() {
    let snapshot = self.error_handlers.copy()
    for entry in snapshot {
      ignore(@dom.run_catching_abort(fn() { (entry.handler)(message) }))
    }
    handled = true
  }
  match self.parent_error_root {
    Some(parent) => if parent.dispatch_error(message) { handled = true }
    None => ()
  }
  handled
}

///|
/// Notifies the root that its container has been attached to the live document,
/// flushing any deferred ref / layout-effect callbacks for the active generation.
pub fn Root::notify_attach(self : Root) -> Unit {
  if self.container.as_node().is_connected() {
    self.attached = true
    match self.active_gen {
      Some(gen) => gen.flush_attach_queue()
      None => ()
    }
  }
}

///|
fn Root::render_with_context(
  self : Root,
  view : ViewNode,
  context_env : ContextFrame?,
) -> Unit {
  if self.host is Some(_) || self.active_gen is Some(_) {
    abort(
      "Root::render can only be called once; call destroy() before rendering again",
    )
  }
  let scope = self.rt.create_detached_scope()
  let gen : RenderGeneration = {
    scope,
    reusables: None,
    attach_queue: [],
    alive: true,
  }
  self.active_gen = Some(gen)
  let placeholder = @dom.create_comment("root").as_node()
  let frag = @dom.create_document_fragment()
  frag.as_node().append_child(placeholder)
  let ctx : MountCtx = {
    rt: self.rt,
    root: self,
    gen,
    context_env,
    hydrate: None,
    in_controlled_select: false,
  }
  let mut mounted_opt : &Host? = None
  let mount_err = with_context_env(context_env, fn() {
    self.rt.with_scope(scope, fn() {
      @dom.run_catching_abort(fn() {
        mounted_opt = Some(mount_view(ctx, view, placeholder))
      })
    })
  })
  match mount_err {
    Some(msg) => {
      if self.active_gen is Some(cur) && cur.scope.id() == gen.scope.id() {
        self.active_gen = None
      }
      gen.dispose()
      abort(msg)
    }
    None => ()
  }
  let mounted = mounted_opt.unwrap()
  if !gen.alive {
    // This render generation was destroyed (and possibly superseded by a newer
    // live Root::render) synchronously during initial mount_view. Clean up ONLY
    // this superseded generation without touching any live successor state.
    mounted.destroy(false)
    gen.dispose()
    return
  }
  self.host = Some(mounted)
  self.container.as_node().append_child(frag.as_node())
  if self.container.as_node().is_connected() {
    self.attached = true
    gen.flush_attach_queue()
  }
}

///|
fn Root::hydrate_with_context(
  self : Root,
  view : ViewNode,
  adapter : &HydrateAdapter,
  context_env : ContextFrame?,
) -> Unit {
  if self.host is Some(_) || self.active_gen is Some(_) {
    abort(
      "Root::hydrate_with can only be called once; call destroy() before hydrating again",
    )
  }
  let scope = self.rt.create_detached_scope()
  let gen : RenderGeneration = {
    scope,
    reusables: None,
    attach_queue: [],
    alive: true,
  }
  self.active_gen = Some(gen)
  let ctx : MountCtx = {
    rt: self.rt,
    root: self,
    gen,
    context_env,
    hydrate: Some(adapter),
    in_controlled_select: false,
  }
  let mut hydrated_opt : (&Host, @dom.DomNode)? = None
  let hydrate_err = with_context_env(context_env, fn() {
    self.rt.with_scope(scope, fn() {
      @dom.run_catching_abort(fn() {
        hydrated_opt = Some(mount_view_hydrate(ctx, adapter, view, "root"))
      })
    })
  })
  match hydrate_err {
    Some(msg) => {
      if self.active_gen is Some(cur) && cur.scope.id() == gen.scope.id() {
        self.active_gen = None
      }
      gen.dispose()
      abort(msg)
    }
    None => ()
  }
  let (mounted, root_placeholder) = hydrated_opt.unwrap()
  if !gen.alive {
    mounted.destroy(false)
    gen.dispose()
    return
  }
  adapter.finish_root(mounted.first_node(), root_placeholder)
  self.host = Some(mounted)
  if self.container.as_node().is_connected() {
    self.attached = true
    gen.flush_attach_queue()
  }
}

///|
/// Renders `view` into this root's container under a dedicated root `OwnerScope`.
/// Aborts if a view is already mounted; call `destroy()` before re-rendering.
pub fn Root::render(self : Root, view : ViewNode) -> Unit {
  self.render_with_context(view, None)
}

///|
/// Convenience method rendering an `ElementBuilder` directly into this root.
pub fn Root::render_el(self : Root, builder : ElementBuilder) -> Unit {
  self.render(builder.to_view())
}

///|
/// Hydrates `view` against existing SSR DOM inside this root's container using
/// `adapter`, reusing the exact same flat Host implementations and diagnostics
/// accounting as `Root::render`.
pub fn Root::hydrate_with(
  self : Root,
  view : ViewNode,
  adapter : &HydrateAdapter,
) -> Unit {
  self.hydrate_with_context(view, adapter, None)
}

///|
/// Convenience method hydrating an `ElementBuilder` directly into this root.
pub fn Root::hydrate_el_with(
  self : Root,
  builder : ElementBuilder,
  adapter : &HydrateAdapter,
) -> Unit {
  self.hydrate_with(builder.to_view(), adapter)
}

///|
/// Idempotently destroys the mounted Host tree, removes all DOM nodes created by
/// this root (including `<!--root-->`), permanently destroys any standalone
/// `ReusableHandle`s owned by this render generation, disposes all `@delta`
/// bindings and the root `OwnerScope`, and clears queued callbacks and error listeners.
pub fn Root::destroy(self : Root) -> Unit {
  let gen_opt = self.active_gen
  self.active_gen = None
  match gen_opt {
    Some(gen) => gen.alive = false
    None => ()
  }
  self.attached = false
  let mut unhandled_error : String? = None
  match self.host {
    Some(h) => {
      self.host = None
      if is_dev_diagnostics_enabled() {
        let first = h.first_node()
        let last = h.last_node()
        if !is_range_reachable(first, last) {
          let msg = "DOM boundary broken during destroy: start node cannot reach end placeholder via nextSibling"
          if !self.dispatch_error(msg) {
            unhandled_error = Some(msg)
          }
        }
      }
      match @dom.run_catching_abort(fn() { h.destroy(false) }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    }
    None => ()
  }
  match gen_opt {
    Some(gen) =>
      match @dom.run_catching_abort(fn() { gen.dispose() }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    None => ()
  }
  if self.active_gen is None && self.host is None {
    self.error_handlers = []
    self.parent_error_root = None
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}
