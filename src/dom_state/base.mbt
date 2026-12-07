///|
/// Target currently attached to a reactive DOM state instance.
pub(all) enum DomTarget {
  NoTarget
  Element(@dom.DomElement)
  Window
}

///|
/// Returns `true` iff two `DomTarget` values denote the exact same target.
pub fn same_dom_target(a : DomTarget, b : DomTarget) -> Bool {
  match (a, b) {
    (NoTarget, NoTarget) => true
    (Window, Window) => true
    (Element(x), Element(y)) => x.same_element(y)
    _ => false
  }
}

///|
/// Value-equality-short-circuited setter that avoids redundant writes even when
/// callers pass a custom-eq external `@delta.Atom[T?]`.
fn[T : Eq] set_atom_if_changed(atom : @delta.Atom[T?], next : T) -> Unit {
  let wrapped : T? = Some(next)
  if atom.peek() != wrapped {
    atom.set(wrapped)
  }
}

///|
/// Shared lifecycle and target-switching state machine for all reactive DOM states.
///
/// Ownership invariant (D-02):
/// - All internal `@delta` resources (default `value` atom, lazy `RxRef`, and
///   its `on_change` subscription) as well as any `@delta` subscription created
///   inside `listen_fn` are allocated inside `rt.without_owner(...)` so ephemeral
///   scopes (such as `FunctionHost::eval_scope`) cannot prematurely dispose them.
/// - If an `@delta.OwnerScope` is active at construction time, a single cleanup
///   hook calling `self.destroy()` is registered on that scope.
pub struct DomStateBase[T] {
  priv rt : @delta.Runtime
  priv value : @delta.Atom[T?]
  priv owns_value : Bool
  priv mut target : DomTarget
  priv mut abort_fn : (() -> Unit)?
  priv mut lazy_rx_ref : @core.RxRef[@dom.DomElement]?
  priv mut lazy_rx_ref_effect : @delta.EffectHandle?
  priv mut destroyed : Bool
  priv listen_fn : (DomTarget, @delta.Atom[T?]) -> (() -> Unit)?
  priv refresh_fn : (DomTarget, @delta.Atom[T?]) -> Unit
}

///|
/// Creates a new `DomStateBase[T]`, optionally backed by an external `value` atom.
/// When constructed inside an active `@delta.OwnerScope`, automatically registers
/// `destroy()` on scope cleanup.
pub fn[T : Eq] DomStateBase::new(
  rt : @delta.Runtime,
  value? : @delta.Atom[T?],
  listen_fn : (DomTarget, @delta.Atom[T?]) -> (() -> Unit)?,
  refresh_fn : (DomTarget, @delta.Atom[T?]) -> Unit,
) -> DomStateBase[T] {
  let (atom, owns_value) = match value {
    Some(ext) => (ext, false)
    None => {
      let created = rt.without_owner(fn() { @delta.atom(rt, (None : T?)) })
      (created, true)
    }
  }
  diag_inc_instance()
  let base : DomStateBase[T] = {
    rt,
    value: atom,
    owns_value,
    target: NoTarget,
    abort_fn: None,
    lazy_rx_ref: None,
    lazy_rx_ref_effect: None,
    destroyed: false,
    listen_fn,
    refresh_fn,
  }
  match rt.current_scope() {
    Some(_) => rt.on_cleanup(fn() { base.destroy() })
    None => ()
  }
  base
}

///|
/// Returns the underlying `@delta.Runtime`.
pub fn[T] DomStateBase::runtime(self : DomStateBase[T]) -> @delta.Runtime {
  self.rt
}

///|
/// Returns the underlying reactive `@delta.Atom[T?]`.
pub fn[T] DomStateBase::value(self : DomStateBase[T]) -> @delta.Atom[T?] {
  self.value
}

///|
/// Reads the current value with `@delta` dependency tracking.
pub fn[T] DomStateBase::get(self : DomStateBase[T]) -> T? {
  self.value.get()
}

///|
/// Reads the current value without `@delta` dependency tracking.
pub fn[T] DomStateBase::peek(self : DomStateBase[T]) -> T? {
  self.value.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn[T] DomStateBase::target(self : DomStateBase[T]) -> DomTarget {
  self.target
}

///|
/// Returns `true` after `destroy()` has been executed.
pub fn[T] DomStateBase::is_destroyed(self : DomStateBase[T]) -> Bool {
  self.destroyed
}

///|
fn[T] DomStateBase::unlisten_current(self : DomStateBase[T]) -> Unit {
  let prev_abort = self.abort_fn
  self.abort_fn = None
  self.target = NoTarget
  match prev_abort {
    Some(f) => f()
    None => ()
  }
  self.value.set(None)
}

///|
/// Transitions the attached target.
/// - Ignored after `destroy()`.
/// - Idempotent when `next` equals the currently active target.
/// - Strictly runs old `unlisten` before new `listen` when switching directly
///   between two non-empty targets without passing through `NoTarget`.
pub fn[T] DomStateBase::set_target(
  self : DomStateBase[T],
  next : DomTarget,
) -> Unit {
  if self.destroyed {
    return
  }
  if same_dom_target(self.target, next) {
    return
  }
  self.rt.untrack(fn() {
    self.rt.batch(fn() {
      self.unlisten_current()
      match next {
        NoTarget => {
          self.target = NoTarget
          self.value.set(None)
        }
        Element(_) | Window => {
          self.target = next
          let cleanup = self.rt.without_owner(fn() {
            (self.listen_fn)(next, self.value)
          })
          if self.destroyed || !same_dom_target(self.target, next) {
            match cleanup {
              Some(f) => f()
              None => ()
            }
          } else {
            self.abort_fn = cleanup
          }
        }
      }
    })
  })
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn[T] DomStateBase::set_element(
  self : DomStateBase[T],
  el : @dom.DomElement?,
) -> Unit {
  match el {
    Some(e) => self.set_target(Element(e))
    None => self.set_target(NoTarget)
  }
}

///|
/// Returns a callback compatible with imperative `ref` attachment.
pub fn[T] DomStateBase::ref_cb(
  self : DomStateBase[T],
) -> (@dom.DomElement?) -> Unit {
  fn(el) { self.set_element(el) }
}

///|
/// Returns (lazily creating in `rt.without_owner`) an `@core.RxRef[@dom.DomElement]`
/// synchronized to this state via `@delta.on_change`.
pub fn[T] DomStateBase::rx_ref(
  self : DomStateBase[T],
) -> @core.RxRef[@dom.DomElement] {
  match self.lazy_rx_ref {
    Some(rx) => rx
    None =>
      if self.destroyed {
        let dead = self.rt.without_owner(fn() { @core.create_rx_ref(self.rt) })
        dead.dispose()
        dead
      } else {
        let rx : @core.RxRef[@dom.DomElement] = self.rt.without_owner(fn() {
          @core.create_rx_ref(self.rt)
        })
        let eff = self.rt.without_owner(fn() {
          @delta.on_change(self.rt, rx.atom, fn(_prev, next) {
            self.set_element(next)
          })
        })
        self.lazy_rx_ref = Some(rx)
        self.lazy_rx_ref_effect = Some(eff)
        rx
      }
  }
}

///|
/// Returns an `@core.ElementBuilder` modifier that binds the element via `rx_ref_el`.
pub fn[T] DomStateBase::bind_el(
  self : DomStateBase[T],
) -> (@core.ElementBuilder) -> Unit {
  let rx = self.rx_ref()
  fn(builder) { builder.rx_ref_el(rx) }
}

///|
/// Re-measures the currently attached target (no-op if detached or destroyed).
pub fn[T] DomStateBase::refresh(self : DomStateBase[T]) -> Unit {
  if self.destroyed {
    return
  }
  match self.target {
    NoTarget => ()
    t => self.rt.untrack(fn() { (self.refresh_fn)(t, self.value) })
  }
}

///|
/// Idempotently unbinds the active target, resets `value` to `None`, and disposes
/// all internally owned `@delta` nodes (leaving external `value` atoms alive).
pub fn[T] DomStateBase::destroy(self : DomStateBase[T]) -> Unit {
  if self.destroyed {
    return
  }
  self.destroyed = true
  self.rt.untrack(fn() {
    self.rt.batch(fn() {
      self.unlisten_current()
      match self.lazy_rx_ref_effect {
        Some(eff) => {
          self.lazy_rx_ref_effect = None
          eff.dispose()
        }
        None => ()
      }
      match self.lazy_rx_ref {
        Some(rx) => {
          self.lazy_rx_ref = None
          rx.dispose()
        }
        None => ()
      }
      self.value.set(None)
      if self.owns_value {
        self.value.dispose()
      }
    })
  })
  diag_dec_instance()
}
