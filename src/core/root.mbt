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
/// Internal mounting context passed down during Host materialization.
/// Flat and lightweight: contains NO `PathContext` and NO `hostPath` ancestor chain.
priv struct MountCtx {
  rt : @delta.Runtime
  root : Root
  context_env : ContextFrame?
}

///|
/// Top-level rendering root managing a single mounted Host tree, its root
/// `@delta.OwnerScope`, deferred post-connection `attach_queue` (`ref` / layout
/// effects), error hooks, and deterministic full-tree destruction.
pub struct Root {
  priv rt : @delta.Runtime
  priv container : @dom.DomElement
  priv mut host : &Host?
  priv mut root_scope : @delta.OwnerScope?
  priv mut attached : Bool
  priv mut attach_queue : Array[AttachEntry]
  priv mut error_handlers : Array[ErrorHandlerEntry]
  priv mut next_error_handler_id : Int32
  priv mut reusable_handles : Array[ReusableHandle]?
  priv mut render_epoch : Int32
  priv mut live_render : Bool
}

///|
/// Creates a new rendering `Root` bound to `rt` and DOM `container`.
pub fn create_root(rt : @delta.Runtime, container : @dom.DomElement) -> Root {
  {
    rt,
    container,
    host: None,
    root_scope: None,
    attached: false,
    attach_queue: [],
    error_handlers: [],
    next_error_handler_id: 1,
    reusable_handles: None,
    render_epoch: 0,
    live_render: false,
  }
}

///|
fn Root::is_render_alive(self : Root, epoch : Int32) -> Bool {
  self.live_render && self.render_epoch == epoch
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
/// Dispatches an error message to registered `on_error` listeners.
/// Returns `true` if at least one listener handled the error.
pub fn Root::dispatch_error(self : Root, message : String) -> Bool {
  if self.error_handlers.is_empty() {
    return false
  }
  let snapshot = self.error_handlers.copy()
  for entry in snapshot {
    (entry.handler)(message)
  }
  true
}

///|
/// Registers a callback to execute once `node` is connected to the document.
/// Returns a cancellation closure invoked if the owning Host is destroyed early.
fn Root::defer_until_attached(
  self : Root,
  node : @dom.DomNode,
  run : () -> Unit,
) -> () -> Unit {
  let entry : AttachEntry = { node, run, cancelled: false, }
  self.attach_queue.push(entry)
  fn() { entry.cancelled = true }
}

///|
/// Flushes all pending `attach_queue` entries whose target nodes are now connected.
/// Entries whose nodes are still inside an outer detached fragment remain queued.
fn Root::flush_attach_queue(self : Root) -> Unit {
  while !self.attach_queue.is_empty() {
    let entries = self.attach_queue
    self.attach_queue = []
    let mut progressed = false
    for entry in entries {
      if entry.cancelled {
        continue
      }
      if entry.node.is_connected() {
        progressed = true
        (entry.run)()
      } else {
        self.attach_queue.push(entry)
      }
    }
    if !progressed {
      break
    }
  }
}

///|
/// Notifies the root that its container has been attached to the live document,
/// flushing any deferred ref / layout-effect callbacks.
pub fn Root::notify_attach(self : Root) -> Unit {
  if self.container.as_node().is_connected() {
    self.attached = true
    self.flush_attach_queue()
  }
}

///|
/// Renders `view` into this root's container under a dedicated root `OwnerScope`.
/// Aborts if a view is already mounted; call `destroy()` before re-rendering.
pub fn Root::render(self : Root, view : ViewNode) -> Unit {
  match self.host {
    Some(_) =>
      abort(
        "Root::render can only be called once; call destroy() before rendering again",
      )
    None => ()
  }
  self.render_epoch = self.render_epoch + 1
  let epoch = self.render_epoch
  self.live_render = true
  let scope = self.rt.create_detached_scope()
  self.root_scope = Some(scope)
  let placeholder = @dom.create_comment("root").as_node()
  let frag = @dom.create_document_fragment()
  frag.as_node().append_child(placeholder)
  let ctx : MountCtx = { rt: self.rt, root: self, context_env: None, }
  let mounted = with_context_env(None, fn() {
    self.rt.with_scope(scope, fn() { mount_view(ctx, view, placeholder) })
  })
  if !self.is_render_alive(epoch) {
    // root.destroy() was invoked synchronously during initial mount_view.
    mounted.destroy(false)
    match self.reusable_handles {
      Some(handles) => {
        self.reusable_handles = None
        for handle in handles {
          handle.destroy()
        }
      }
      None => ()
    }
    match self.root_scope {
      Some(sc) => {
        self.root_scope = None
        sc.dispose()
      }
      None => ()
    }
    self.attach_queue = []
    self.error_handlers = []
    self.attached = false
    return
  }
  self.host = Some(mounted)
  self.container.as_node().append_child(frag.as_node())
  if self.container.as_node().is_connected() {
    self.attached = true
    self.flush_attach_queue()
  }
}

///|
/// Convenience method rendering an `ElementBuilder` directly into this root.
pub fn Root::render_el(self : Root, builder : ElementBuilder) -> Unit {
  self.render(builder.to_view())
}

///|
/// Registers a standalone (non-component-owned) `ReusableHandle` so that
/// `Root::destroy` permanently cleans it up even if currently detached.
fn Root::register_reusable(self : Root, handle : ReusableHandle) -> Unit {
  match self.reusable_handles {
    Some(arr) => arr.push(handle)
    None => self.reusable_handles = Some([handle])
  }
}

///|
/// Idempotently destroys the mounted Host tree, removes all DOM nodes created by
/// this root (including `<!--root-->`), permanently destroys any standalone
/// `ReusableHandle`s mounted in this root, disposes all `@delta` bindings and
/// the root `OwnerScope`, and clears queued callbacks and error listeners.
pub fn Root::destroy(self : Root) -> Unit {
  self.live_render = false
  self.render_epoch = self.render_epoch + 1
  match self.host {
    Some(h) => {
      self.host = None
      h.destroy(false)
    }
    None => ()
  }
  match self.reusable_handles {
    Some(handles) => {
      self.reusable_handles = None
      for handle in handles {
        handle.destroy()
      }
    }
    None => ()
  }
  match self.root_scope {
    Some(sc) => {
      self.root_scope = None
      sc.dispose()
    }
    None => ()
  }
  self.attach_queue = []
  self.error_handlers = []
  self.attached = false
}
