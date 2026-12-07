///|
/// Bounding rectangle snapshot matching DOM `DOMRect` shape with value equality.
#derive(Eq, Debug)
pub(all) struct RectObject {
  top : Double
  left : Double
  right : Double
  bottom : Double
  width : Double
  height : Double
  x : Double
  y : Double
}

///|
/// Event target source for `RectTrigger::Events`.
pub(all) enum RectEventTarget {
  PlainRef(@core.Ref[@dom.DomElement])
  ReactiveRef(@core.RxRef[@dom.DomElement])
  Element(@dom.DomElement)
  Window
}

///|
/// Single `(target, event)` recalculation trigger for `RxDOMRect`.
pub(all) struct RectEventTrigger {
  target : RectEventTarget
  event : String
}

///|
/// Constructs a `RectEventTrigger`.
pub fn RectEventTrigger::new(
  target : RectEventTarget,
  event : String,
) -> RectEventTrigger {
  { target, event, }
}

///|
/// Trigger strategy controlling when an element-bound `RxDOMRect` recalculates.
pub(all) enum RectTrigger {
  Manual
  AnimationFrame
  Interval(Int32)
  Events(Array[RectEventTrigger])
  Signal(@delta.Atom[Bool])
  SignalFn(() -> Bool)
}

///|
fn measure_element_rect(
  el : @dom.DomElement,
  atom : @delta.Atom[RectObject?],
) -> Unit {
  let raw_el = unwrap_dom_element(el)
  js_read_element_rect(raw_el, fn(
    top,
    left,
    right,
    bottom,
    width,
    height,
    x,
    y,
  ) {
    set_atom_if_changed(atom, { top, left, right, bottom, width, height, x, y, })
  })
}

///|
fn measure_window_rect(atom : @delta.Atom[RectObject?]) -> Unit {
  js_read_window_rect(fn(top, left, right, bottom, width, height, x, y) {
    set_atom_if_changed(atom, { top, left, right, bottom, width, height, x, y, })
  })
}

///|
/// Reactive bounding-rectangle tracker for a DOM element or `window`.
pub struct RxDOMRect {
  priv base : DomStateBase[RectObject]
  priv trigger : RectTrigger
}

///|
/// Creates a new `RxDOMRect` with the specified `trigger` (default `Manual`).
/// Automatically registers cleanup on the active `@delta.OwnerScope` if present.
pub fn RxDOMRect::new(
  rt : @delta.Runtime,
  trigger~ : RectTrigger = Manual,
  value? : @delta.Atom[RectObject?],
) -> RxDOMRect {
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[RectObject?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget => None
      Window => {
        let assign = fn() { measure_window_rect(atom) }
        assign()
        Some(add_window_listener("resize", assign))
      }
      Element(el) => {
        let assign = fn() { measure_element_rect(el, atom) }
        assign()
        match trigger {
          Manual => None
          AnimationFrame => Some(start_raf_loop(assign))
          Interval(duration_ms) => Some(start_interval(duration_ms, assign))
          Events(triggers) => {
            if triggers.is_empty() {
              return None
            }
            let mut cancelled = false
            let cleanups : Array[() -> Unit] = []
            for trig in triggers {
              match trig.target {
                Window => cleanups.push(add_window_listener(trig.event, assign))
                Element(target_el) =>
                  cleanups.push(
                    add_element_listener(target_el, trig.event, assign),
                  )
                PlainRef(r) =>
                  match r.get() {
                    Some(target_el) =>
                      cleanups.push(
                        add_element_listener(target_el, trig.event, assign),
                      )
                    None => {
                      let event_name = trig.event
                      let cancel_mt = schedule_microtask(fn() {
                        if cancelled {
                          return
                        }
                        match r.get() {
                          Some(target_el) =>
                            cleanups.push(
                              add_element_listener(
                                target_el, event_name, assign,
                              ),
                            )
                          None => ()
                        }
                      })
                      cleanups.push(cancel_mt)
                    }
                  }
                ReactiveRef(rx) =>
                  match rx.peek() {
                    Some(target_el) =>
                      cleanups.push(
                        add_element_listener(target_el, trig.event, assign),
                      )
                    None => {
                      let event_name = trig.event
                      let cancel_mt = schedule_microtask(fn() {
                        if cancelled {
                          return
                        }
                        match rx.peek() {
                          Some(target_el) =>
                            cleanups.push(
                              add_element_listener(
                                target_el, event_name, assign,
                              ),
                            )
                          None => ()
                        }
                      })
                      cleanups.push(cancel_mt)
                    }
                  }
              }
            }
            Some(fn() {
              if cancelled {
                return
              }
              cancelled = true
              for c in cleanups {
                c()
              }
              cleanups.clear()
            })
          }
          Signal(sig_atom) => {
            let stop = create_tracked_signal_effect(rt, fn() {
              let should_run = sig_atom.get()
              if should_run {
                rt.untrack(assign)
              }
            })
            Some(stop)
          }
          SignalFn(pred) => {
            let stop = create_tracked_signal_effect(rt, fn() {
              let should_run = pred()
              if should_run {
                rt.untrack(assign)
              }
            })
            Some(stop)
          }
        }
      }
    }
  }
  let refresh_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[RectObject?],
  ) -> Unit {
    match target {
      NoTarget => ()
      Window => measure_window_rect(atom)
      Element(el) => measure_element_rect(el, atom)
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, trigger, }
}

///|
/// Returns the configured `RectTrigger`.
pub fn RxDOMRect::trigger(self : RxDOMRect) -> RectTrigger {
  self.trigger
}

///|
/// Returns the underlying reactive `@delta.Atom[RectObject?]`.
pub fn RxDOMRect::value(self : RxDOMRect) -> @delta.Atom[RectObject?] {
  self.base.value()
}

///|
/// Reads the current `RectObject?` with `@delta` dependency tracking.
pub fn RxDOMRect::get(self : RxDOMRect) -> RectObject? {
  self.base.get()
}

///|
/// Reads the current `RectObject?` without `@delta` dependency tracking.
pub fn RxDOMRect::peek(self : RxDOMRect) -> RectObject? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMRect::target(self : RxDOMRect) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMRect::set_element(self : RxDOMRect, el : @dom.DomElement?) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMRect::ref_cb(self : RxDOMRect) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMRect::rx_ref(self : RxDOMRect) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMRect`.
pub fn RxDOMRect::bind_el(self : RxDOMRect) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Attaches this `RxDOMRect` to the browser `window` viewport.
pub fn RxDOMRect::attach_window(self : RxDOMRect) -> Unit {
  self.base.set_target(Window)
}

///|
/// Detaches any currently attached element or `window` without destroying the instance.
pub fn RxDOMRect::detach(self : RxDOMRect) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Forces an immediate re-measurement of the currently attached target.
pub fn RxDOMRect::refresh(self : RxDOMRect) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMRect` and cleans up all resources.
pub fn RxDOMRect::destroy(self : RxDOMRect) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMRect::is_destroyed(self : RxDOMRect) -> Bool {
  self.base.is_destroyed()
}
