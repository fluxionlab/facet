///|
/// Element scroll metrics snapshot with value equality.
#derive(Eq, Debug)
pub(all) struct ScrollPosition {
  scroll_top : Double
  scroll_left : Double
  scroll_width : Double
  scroll_height : Double
}

///|
fn measure_element_scroll(
  el : @dom.DomElement,
  atom : @delta.Atom[ScrollPosition?],
) -> Unit {
  let raw_el = unwrap_dom_element(el)
  js_read_element_scroll(raw_el, fn(
    scroll_top,
    scroll_left,
    scroll_width,
    scroll_height,
  ) {
    set_atom_if_changed(atom, {
      scroll_top,
      scroll_left,
      scroll_width,
      scroll_height,
    })
  })
}

///|
/// Reactive scroll position tracker for a scrollable DOM element.
pub struct RxDOMScroll {
  priv base : DomStateBase[ScrollPosition]
}

///|
/// Creates a new `RxDOMScroll`. Automatically registers cleanup on the active
/// `@delta.OwnerScope` if present.
pub fn RxDOMScroll::new(
  rt : @delta.Runtime,
  value? : @delta.Atom[ScrollPosition?],
) -> RxDOMScroll {
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[ScrollPosition?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget | Window => None
      Element(el) => {
        let assign = fn() { measure_element_scroll(el, atom) }
        assign()
        Some(add_element_listener(el, "scroll", assign))
      }
    }
  }
  let refresh_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[ScrollPosition?],
  ) -> Unit {
    match target {
      NoTarget | Window => ()
      Element(el) => measure_element_scroll(el, atom)
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, }
}

///|
/// Returns the underlying reactive `@delta.Atom[ScrollPosition?]`.
pub fn RxDOMScroll::value(self : RxDOMScroll) -> @delta.Atom[ScrollPosition?] {
  self.base.value()
}

///|
/// Reads the current `ScrollPosition?` with `@delta` dependency tracking.
pub fn RxDOMScroll::get(self : RxDOMScroll) -> ScrollPosition? {
  self.base.get()
}

///|
/// Reads the current `ScrollPosition?` without `@delta` dependency tracking.
pub fn RxDOMScroll::peek(self : RxDOMScroll) -> ScrollPosition? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMScroll::target(self : RxDOMScroll) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMScroll::set_element(
  self : RxDOMScroll,
  el : @dom.DomElement?,
) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMScroll::ref_cb(self : RxDOMScroll) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMScroll::rx_ref(self : RxDOMScroll) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMScroll`.
pub fn RxDOMScroll::bind_el(
  self : RxDOMScroll,
) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Detaches any currently attached element without destroying the instance.
pub fn RxDOMScroll::detach(self : RxDOMScroll) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Forces an immediate re-measurement of the currently attached element.
pub fn RxDOMScroll::refresh(self : RxDOMScroll) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMScroll` and cleans up all resources.
pub fn RxDOMScroll::destroy(self : RxDOMScroll) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMScroll::is_destroyed(self : RxDOMScroll) -> Bool {
  self.base.is_destroyed()
}
