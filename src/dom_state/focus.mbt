///|
fn measure_element_focus(
  el : @dom.DomElement,
  atom : @delta.Atom[Bool?],
) -> Unit {
  let raw_el = unwrap_dom_element(el)
  set_atom_if_changed(atom, js_read_element_focus(raw_el))
}

///|
/// Reactive focus tracker for a DOM element (including focused descendants via
/// `focusin`/`focusout` bubbling and `document.activeElement` containment).
pub struct RxDOMFocus {
  priv base : DomStateBase[Bool]
}

///|
/// Creates a new `RxDOMFocus`. Automatically registers cleanup on the active
/// `@delta.OwnerScope` if present.
pub fn RxDOMFocus::new(
  rt : @delta.Runtime,
  value? : @delta.Atom[Bool?],
) -> RxDOMFocus {
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[Bool?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget | Window => None
      Element(el) => {
        measure_element_focus(el, atom)
        let stop_in = add_element_listener(el, "focusin", fn() {
          set_atom_if_changed(atom, true)
        })
        let stop_out = add_element_focusout_outside_listener(el, fn() {
          set_atom_if_changed(atom, false)
        })
        Some(fn() {
          stop_in()
          stop_out()
        })
      }
    }
  }
  let refresh_fn = fn(target : DomTarget, atom : @delta.Atom[Bool?]) -> Unit {
    match target {
      NoTarget | Window => ()
      Element(el) => measure_element_focus(el, atom)
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, }
}

///|
/// Returns the underlying reactive `@delta.Atom[Bool?]`.
pub fn RxDOMFocus::value(self : RxDOMFocus) -> @delta.Atom[Bool?] {
  self.base.value()
}

///|
/// Reads the current focus state (`Bool?`) with `@delta` dependency tracking.
pub fn RxDOMFocus::get(self : RxDOMFocus) -> Bool? {
  self.base.get()
}

///|
/// Reads the current focus state (`Bool?`) without `@delta` dependency tracking.
pub fn RxDOMFocus::peek(self : RxDOMFocus) -> Bool? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMFocus::target(self : RxDOMFocus) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMFocus::set_element(
  self : RxDOMFocus,
  el : @dom.DomElement?,
) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMFocus::ref_cb(self : RxDOMFocus) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMFocus::rx_ref(self : RxDOMFocus) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMFocus`.
pub fn RxDOMFocus::bind_el(self : RxDOMFocus) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Detaches any currently attached element without destroying the instance.
pub fn RxDOMFocus::detach(self : RxDOMFocus) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Forces an immediate re-check of `document.activeElement` containment.
pub fn RxDOMFocus::refresh(self : RxDOMFocus) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMFocus` and cleans up all resources.
pub fn RxDOMFocus::destroy(self : RxDOMFocus) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMFocus::is_destroyed(self : RxDOMFocus) -> Bool {
  self.base.is_destroyed()
}
