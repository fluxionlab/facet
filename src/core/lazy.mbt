///|
priv enum LazyState[P] {
  Pending
  Resolved((P, ComponentCtx) -> ViewNode)
  Rejected(String)
}

///|
priv struct LazyListener {
  id : Int32
  notify : () -> Unit
}

///|
/// Parameterized asynchronous on-demand component loader (`P` is the props type).
///
/// - Defining a `LazyComponentWith[P]` or building its `ViewNode` performs zero
///   DOM operations, allocates zero `@delta.Atom`s, and does NOT invoke `loader`.
/// - `loader` is invoked strictly once on the first real mount, receiving
///   `(resolve, reject)` callbacks compatible with both JS Promises and pure
///   MoonBit tests across `js` / `native` / `wasm-gc`.
/// - Pending instances subscribe via a per-instance component-scoped `@delta.Atom`
///   and unsubscribe on `on_cleanup`, so early unmounts or `root.destroy()`
///   safely ignore late `resolve`/`reject` settlements with zero DOM writes and
///   zero `@delta` / `facet` diagnostic leaks.
pub struct LazyComponentWith[P] {
  priv name : String
  priv loader : (((P, ComponentCtx) -> ViewNode) -> Unit, (String) -> Unit) -> Unit
  priv fallback : ((String?) -> ViewNode)?
  priv mut started : Bool
  priv mut state : LazyState[P]
  priv mut listeners : Array[LazyListener]
  priv mut next_listener_id : Int32
}

///|
/// Creates a parameterized asynchronous on-demand component blueprint constructor.
pub fn[P] lazy_component_with(
  name~ : String = "Lazy",
  loader : (((P, ComponentCtx) -> ViewNode) -> Unit, (String) -> Unit) -> Unit,
  fallback? : (String?) -> ViewNode,
) -> LazyComponentWith[P] {
  {
    name,
    loader,
    fallback,
    started: false,
    state: LazyState::Pending,
    listeners: [],
    next_listener_id: 1,
  }
}

///|
/// Returns `true` if `loader` has been triggered at least once.
pub fn[P] LazyComponentWith::is_started(self : LazyComponentWith[P]) -> Bool {
  self.started
}

///|
/// Returns `true` if `loader` has resolved to a target component.
pub fn[P] LazyComponentWith::is_resolved(self : LazyComponentWith[P]) -> Bool {
  match self.state {
    Resolved(_) => true
    _ => false
  }
}

///|
/// Returns `Some(err)` if `loader` rejected, or `None` otherwise.
pub fn[P] LazyComponentWith::error(self : LazyComponentWith[P]) -> String? {
  match self.state {
    Rejected(err) => Some(err)
    _ => None
  }
}

///|
/// Renders the fallback view synchronously without triggering `loader`
/// (suitable for DOM-free blueprint inspection and future SSR).
pub fn[P] LazyComponentWith::fallback_view(
  self : LazyComponentWith[P],
  err? : String?,
) -> ViewNode {
  let e = match err {
    Some(opt) => opt
    None => self.error()
  }
  match self.fallback {
    Some(fb) => fb(e)
    None => ViewNode::Empty
  }
}

///|
fn[P] LazyComponentWith::notify_all(self : LazyComponentWith[P]) -> Unit {
  if self.listeners.is_empty() {
    return
  }
  let snapshot = self.listeners
  self.listeners = []
  for entry in snapshot {
    (entry.notify)()
  }
}

///|
fn[P] LazyComponentWith::remove_listener(
  self : LazyComponentWith[P],
  id : Int32,
) -> Unit {
  if self.listeners.is_empty() {
    return
  }
  let next : Array[LazyListener] = []
  for entry in self.listeners {
    if entry.id != id {
      next.push(entry)
    }
  }
  self.listeners = next
}

///|
fn[P] LazyComponentWith::ensure_started(
  self : LazyComponentWith[P],
  rt : @delta.Runtime,
) -> Unit {
  if self.started {
    return
  }
  self.started = true
  let resolve = fn(target : (P, ComponentCtx) -> ViewNode) {
    match self.state {
      Pending => {
        self.state = LazyState::Resolved(target)
        self.notify_all()
      }
      _ => ()
    }
  }
  let reject = fn(err : String) {
    match self.state {
      Pending => {
        self.state = LazyState::Rejected(err)
        self.notify_all()
      }
      _ => ()
    }
  }
  rt.untrack(fn() { rt.without_owner(fn() { (self.loader)(resolve, reject) }) })
}

///|
fn[P] LazyComponentWith::render_current(
  self : LazyComponentWith[P],
  props : P,
) -> ViewNode {
  match self.state {
    Resolved(target) =>
      component(name=self.name + ":loaded", fn(inner_ctx) {
        target(props, inner_ctx)
      })
    Rejected(err) =>
      match self.fallback {
        Some(fb) => fb(Some(err))
        None => ViewNode::Empty
      }
    Pending =>
      match self.fallback {
        Some(fb) => fb(None)
        None => ViewNode::Empty
      }
  }
}

///|
/// Produces a host-decoupled `ViewNode::Component` blueprint for this lazy
/// component bound to `props`. Calling `.view(props)` does NOT trigger `loader`;
/// `loader` runs only on first real mount.
pub fn[P] LazyComponentWith::view(
  self : LazyComponentWith[P],
  props : P,
) -> ViewNode {
  component(name=self.name, fn(ctx) {
    if is_ssr_mode() {
      // SSR synchronous fallback protocol (D-04): never invoke loader or allocate
      // tick Atom/listeners, while preserving the exact Component -> Dynamic host
      // boundary structure expected by client-side Hydration.
      return dynamic(fn() { self.fallback_view(err=None) })
    }
    self.ensure_started(ctx.runtime())
    // Fast path: already settled (either from a prior mount or synchronously inside loader).
    match self.state {
      Resolved(_) | Rejected(_) => return self.render_current(props)
      Pending => ()
    }
    // Pending async path: drive transition with a component-scoped Atom that
    // disposes automatically when this Lazy wrapper unmounts.
    let tick = @delta.atom(ctx.runtime(), 0)
    let alive = Ref(true)
    let id = self.next_listener_id
    self.next_listener_id = id + 1
    self.listeners.push({
      id,
      notify: fn() { if alive.val { tick.set(tick.peek() + 1) } },
    })
    ctx.on_cleanup(fn() {
      alive.val = false
      self.remove_listener(id)
    })
    dynamic(fn() {
      let _ = tick.get()
      self.render_current(props)
    })
  })
}

///|
/// Alias for `LazyComponentWith::view`.
pub fn[P] LazyComponentWith::to_view(
  self : LazyComponentWith[P],
  props : P,
) -> ViewNode {
  self.view(props)
}

///|
/// Zero-props asynchronous on-demand component blueprint constructor.
///
/// Thin wrapper around `LazyComponentWith[Unit]` sharing the exact same
/// single-start, early-unmount-safe, zero-leak state machine.
pub struct LazyComponent {
  priv inner : LazyComponentWith[Unit]
}

///|
/// Creates a zero-props asynchronous on-demand component.
///
/// `loader` is deferred until the first real mount and invoked at most once.
/// While pending, renders `fallback(None)` (or `ViewNode::Empty` when omitted).
/// On `reject(err)`, renders `fallback(Some(err))` (or `ViewNode::Empty`).
/// On `resolve(render)`, mounts the resolved component strictly once with full
/// ancestor `Context[T]` replay and lifecycle support.
pub fn lazy_component(
  name~ : String = "Lazy",
  loader : (((ComponentCtx) -> ViewNode) -> Unit, (String) -> Unit) -> Unit,
  fallback? : (String?) -> ViewNode,
) -> LazyComponent {
  let wrapped_loader = fn(
    resolve : ((Unit, ComponentCtx) -> ViewNode) -> Unit,
    reject : (String) -> Unit,
  ) {
    loader(fn(comp) { resolve(fn(_, ctx) { comp(ctx) }) }, reject)
  }
  let inner = match fallback {
    Some(fb) => lazy_component_with(name~, wrapped_loader, fallback=fb)
    None => lazy_component_with(name~, wrapped_loader)
  }
  { inner, }
}

///|
/// Produces a host-decoupled `ViewNode::Component` blueprint for this lazy
/// component. Does NOT trigger `loader` until mounted.
pub fn LazyComponent::view(self : LazyComponent) -> ViewNode {
  self.inner.view(())
}

///|
/// Alias for `LazyComponent::view`.
pub fn LazyComponent::to_view(self : LazyComponent) -> ViewNode {
  self.inner.view(())
}

///|
/// Renders the fallback view synchronously without triggering `loader`.
pub fn LazyComponent::fallback_view(
  self : LazyComponent,
  err? : String?,
) -> ViewNode {
  match err {
    Some(opt) => self.inner.fallback_view(err=opt)
    None => self.inner.fallback_view()
  }
}

///|
/// Returns `true` if `loader` has been triggered at least once.
pub fn LazyComponent::is_started(self : LazyComponent) -> Bool {
  self.inner.is_started()
}

///|
/// Returns `true` if `loader` has resolved to a target component.
pub fn LazyComponent::is_resolved(self : LazyComponent) -> Bool {
  self.inner.is_resolved()
}

///|
/// Returns `Some(err)` if `loader` rejected, or `None` otherwise.
pub fn LazyComponent::error(self : LazyComponent) -> String? {
  self.inner.error()
}
