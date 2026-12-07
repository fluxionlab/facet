///|
fn measure_element_hover(
  el : @dom.DomElement,
  atom : @delta.Atom[Bool?],
) -> Unit {
  let raw_el = unwrap_dom_element(el)
  set_atom_if_changed(atom, js_read_element_hover(raw_el))
}

///|
/// Reactive pointer-hover tracker for a DOM element (`:hover` initial check +
/// `mouseenter`/`mouseleave` listeners).
pub struct RxDOMHover {
  priv base : DomStateBase[Bool]
}

///|
/// Creates a new `RxDOMHover`. Automatically registers cleanup on the active
/// `@delta.OwnerScope` if present.
pub fn RxDOMHover::new(
  rt : @delta.Runtime,
  value? : @delta.Atom[Bool?],
) -> RxDOMHover {
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[Bool?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget | Window => None
      Element(el) => {
        measure_element_hover(el, atom)
        let stop_enter = add_element_listener(el, "mouseenter", fn() {
          set_atom_if_changed(atom, true)
        })
        let stop_leave = add_element_listener(el, "mouseleave", fn() {
          set_atom_if_changed(atom, false)
        })
        Some(fn() {
          stop_enter()
          stop_leave()
        })
      }
    }
  }
  let refresh_fn = fn(target : DomTarget, atom : @delta.Atom[Bool?]) -> Unit {
    match target {
      NoTarget | Window => ()
      Element(el) => measure_element_hover(el, atom)
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, }
}

///|
/// Returns the underlying reactive `@delta.Atom[Bool?]`.
pub fn RxDOMHover::value(self : RxDOMHover) -> @delta.Atom[Bool?] {
  self.base.value()
}

///|
/// Reads the current hover state (`Bool?`) with `@delta` dependency tracking.
pub fn RxDOMHover::get(self : RxDOMHover) -> Bool? {
  self.base.get()
}

///|
/// Reads the current hover state (`Bool?`) without `@delta` dependency tracking.
pub fn RxDOMHover::peek(self : RxDOMHover) -> Bool? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMHover::target(self : RxDOMHover) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMHover::set_element(
  self : RxDOMHover,
  el : @dom.DomElement?,
) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMHover::ref_cb(self : RxDOMHover) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMHover::rx_ref(self : RxDOMHover) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMHover`.
pub fn RxDOMHover::bind_el(self : RxDOMHover) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Detaches any currently attached element without destroying the instance.
pub fn RxDOMHover::detach(self : RxDOMHover) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Forces an immediate re-check of `el.matches(':hover')`.
pub fn RxDOMHover::refresh(self : RxDOMHover) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMHover` and cleans up all resources.
pub fn RxDOMHover::destroy(self : RxDOMHover) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMHover::is_destroyed(self : RxDOMHover) -> Bool {
  self.base.is_destroyed()
}
