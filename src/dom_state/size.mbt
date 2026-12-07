///|
/// Element or viewport size snapshot (`width`/`height` match `ResizeObserver` content box).
#derive(Eq, Debug)
pub(all) struct SizeObject {
  width : Double
  height : Double
  border_box_width : Double
  border_box_height : Double
  content_box_width : Double
  content_box_height : Double
}

///|
fn measure_element_size(
  el : @dom.DomElement,
  atom : @delta.Atom[SizeObject?],
) -> Unit {
  let raw_el = unwrap_dom_element(el)
  js_read_element_size(raw_el, fn(w, h, bw, bh, cw, ch) {
    set_atom_if_changed(atom, {
      width: w,
      height: h,
      border_box_width: bw,
      border_box_height: bh,
      content_box_width: cw,
      content_box_height: ch,
    })
  })
}

///|
fn measure_window_size(atom : @delta.Atom[SizeObject?]) -> Unit {
  js_read_window_size(fn(w, h, bw, bh, cw, ch) {
    set_atom_if_changed(atom, {
      width: w,
      height: h,
      border_box_width: bw,
      border_box_height: bh,
      content_box_width: cw,
      content_box_height: ch,
    })
  })
}

///|
/// Reactive size tracker backed by a lazily-initialized shared `ResizeObserver`
/// (supports multiple independent `RxDOMSize` observers on the same element)
/// or `window` `resize` events.
pub struct RxDOMSize {
  priv base : DomStateBase[SizeObject]
}

///|
/// Creates a new `RxDOMSize`. Automatically registers cleanup on the active
/// `@delta.OwnerScope` if present.
pub fn RxDOMSize::new(
  rt : @delta.Runtime,
  value? : @delta.Atom[SizeObject?],
) -> RxDOMSize {
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[SizeObject?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget => None
      Window => {
        let assign = fn() { measure_window_size(atom) }
        assign()
        Some(add_window_listener("resize", assign))
      }
      Element(el) => {
        measure_element_size(el, atom)
        let unobserve = observe_element_resize(el, fn(w, h, bw, bh, cw, ch) {
          set_atom_if_changed(atom, {
            width: w,
            height: h,
            border_box_width: bw,
            border_box_height: bh,
            content_box_width: cw,
            content_box_height: ch,
          })
        })
        Some(unobserve)
      }
    }
  }
  let refresh_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[SizeObject?],
  ) -> Unit {
    match target {
      NoTarget => ()
      Window => measure_window_size(atom)
      Element(el) => measure_element_size(el, atom)
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, }
}

///|
/// Returns the underlying reactive `@delta.Atom[SizeObject?]`.
pub fn RxDOMSize::value(self : RxDOMSize) -> @delta.Atom[SizeObject?] {
  self.base.value()
}

///|
/// Reads the current `SizeObject?` with `@delta` dependency tracking.
pub fn RxDOMSize::get(self : RxDOMSize) -> SizeObject? {
  self.base.get()
}

///|
/// Reads the current `SizeObject?` without `@delta` dependency tracking.
pub fn RxDOMSize::peek(self : RxDOMSize) -> SizeObject? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMSize::target(self : RxDOMSize) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMSize::set_element(self : RxDOMSize, el : @dom.DomElement?) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMSize::ref_cb(self : RxDOMSize) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMSize::rx_ref(self : RxDOMSize) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMSize`.
pub fn RxDOMSize::bind_el(self : RxDOMSize) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Attaches this `RxDOMSize` to the browser `window` viewport.
pub fn RxDOMSize::attach_window(self : RxDOMSize) -> Unit {
  self.base.set_target(Window)
}

///|
/// Detaches any currently attached element or `window` without destroying the instance.
pub fn RxDOMSize::detach(self : RxDOMSize) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Forces an immediate re-measurement of the currently attached target.
pub fn RxDOMSize::refresh(self : RxDOMSize) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMSize` and cleans up all resources.
pub fn RxDOMSize::destroy(self : RxDOMSize) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMSize::is_destroyed(self : RxDOMSize) -> Bool {
  self.base.is_destroyed()
}
