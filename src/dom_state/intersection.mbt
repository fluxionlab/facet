///|
/// Configuration options for `RxDOMIntersection` (`IntersectionObserverInit`).
pub(all) struct IntersectionOptions {
  root : @dom.DomElement?
  root_margin : String
  thresholds : Array[Double]
}

///|
/// Default `IntersectionOptions`: viewport root (`None`), `"0px"` margin, `[0.0]` threshold.
pub fn IntersectionOptions::default() -> IntersectionOptions {
  { root: None, root_margin: "0px", thresholds: [0.0], }
}

///|
/// Constructs an `IntersectionOptions` with optional named overrides.
pub fn IntersectionOptions::new(
  root? : @dom.DomElement,
  root_margin~ : String = "0px",
  thresholds~ : Array[Double] = [0.0],
) -> IntersectionOptions {
  { root, root_margin, thresholds, }
}

///|
/// Structured intersection observation snapshot matching `IntersectionObserverEntry`.
#derive(Eq, Debug)
pub(all) struct IntersectionState {
  is_intersecting : Bool
  intersection_ratio : Double
  bounding_client_rect : RectObject
  intersection_rect : RectObject
  root_bounds : RectObject?
}

///|
/// Optional auxiliary re-observation trigger strategy for `RxDOMIntersection`.
pub(all) enum IntersectionTrigger {
  ObserverOnly
  Events(Array[RectEventTrigger])
  Signal(@delta.Atom[Bool])
  SignalFn(() -> Bool)
}

///|
fn zero_rect() -> RectObject {
  {
    top: 0.0,
    left: 0.0,
    right: 0.0,
    bottom: 0.0,
    width: 0.0,
    height: 0.0,
    x: 0.0,
    y: 0.0,
  }
}

///|
fn read_intersection_entry(entry : RawIntersectionEntry) -> IntersectionState {
  let is_intersecting = js_entry_is_intersecting(entry)
  let intersection_ratio = js_entry_intersection_ratio(entry)
  let mut bounding_client_rect = zero_rect()
  js_entry_read_bounding_rect(entry, fn(
    top,
    left,
    right,
    bottom,
    width,
    height,
    x,
    y,
  ) {
    bounding_client_rect = { top, left, right, bottom, width, height, x, y, }
  })
  let mut intersection_rect = zero_rect()
  js_entry_read_intersection_rect(entry, fn(
    top,
    left,
    right,
    bottom,
    width,
    height,
    x,
    y,
  ) {
    intersection_rect = { top, left, right, bottom, width, height, x, y, }
  })
  let root_bounds : RectObject? = if js_entry_has_root_bounds(entry) {
    let mut rb = zero_rect()
    js_entry_read_root_bounds(entry, fn(
      top,
      left,
      right,
      bottom,
      width,
      height,
      x,
      y,
    ) {
      rb = { top, left, right, bottom, width, height, x, y, }
    })
    Some(rb)
  } else {
    None
  }
  {
    is_intersecting,
    intersection_ratio,
    bounding_client_rect,
    intersection_rect,
    root_bounds,
  }
}

///|
/// Reactive visibility/intersection tracker backed by a lazily created
/// `IntersectionObserver`, supporting custom `root`/`root_margin`/`thresholds`,
/// explicit `refresh()`, and optional event/signal re-observation triggers.
pub struct RxDOMIntersection {
  priv base : DomStateBase[IntersectionState]
  priv options : IntersectionOptions
  priv trigger : IntersectionTrigger
}

///|
/// Creates a new `RxDOMIntersection`. Automatically registers cleanup on the
/// active `@delta.OwnerScope` if present. Safe to construct outside a browser
/// (never instantiates `IntersectionObserver` until an element is attached).
pub fn RxDOMIntersection::new(
  rt : @delta.Runtime,
  options~ : IntersectionOptions = IntersectionOptions::default(),
  trigger~ : IntersectionTrigger = ObserverOnly,
  value? : @delta.Atom[IntersectionState?],
) -> RxDOMIntersection {
  let active_handle : Ref[RawIntersectionHandle?] = { val: None, }
  let listen_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[IntersectionState?],
  ) -> (() -> Unit)? {
    match target {
      NoTarget | Window => None
      Element(el) => {
        let on_entry = fn(entry : RawIntersectionEntry) {
          set_atom_if_changed(atom, read_intersection_entry(entry))
        }
        let (handle, stop_obs) = observe_element_intersection(
          el,
          options.root,
          options.root_margin,
          options.thresholds,
          on_entry,
        )
        active_handle.val = Some(handle)
        let do_refresh = fn() { raw_intersection_refresh(handle, on_entry) }
        let stop_aux : (() -> Unit)? = match trigger {
          ObserverOnly => None
          Events(triggers) => attach_event_triggers(triggers, do_refresh)
          Signal(sig_atom) => {
            let mut initialized = false
            let stop = create_tracked_signal_effect(rt, fn() {
              let should_run = sig_atom.get()
              if initialized && should_run {
                rt.untrack(do_refresh)
              }
              initialized = true
            })
            Some(stop)
          }
          SignalFn(pred) => {
            let mut initialized = false
            let stop = create_tracked_signal_effect(rt, fn() {
              let should_run = pred()
              if initialized && should_run {
                rt.untrack(do_refresh)
              }
              initialized = true
            })
            Some(stop)
          }
        }
        Some(fn() {
          active_handle.val = None
          match stop_aux {
            Some(f) => f()
            None => ()
          }
          stop_obs()
        })
      }
    }
  }
  let refresh_fn = fn(
    target : DomTarget,
    atom : @delta.Atom[IntersectionState?],
  ) -> Unit {
    match target {
      NoTarget | Window => ()
      Element(_) =>
        match active_handle.val {
          Some(handle) =>
            raw_intersection_refresh(handle, fn(entry) {
              set_atom_if_changed(atom, read_intersection_entry(entry))
            })
          None => ()
        }
    }
  }
  let base = DomStateBase::new(rt, value?, listen_fn, refresh_fn)
  { base, options, trigger, }
}

///|
/// Returns the configured `IntersectionOptions`.
pub fn RxDOMIntersection::options(
  self : RxDOMIntersection,
) -> IntersectionOptions {
  self.options
}

///|
/// Returns the configured `IntersectionTrigger`.
pub fn RxDOMIntersection::trigger(
  self : RxDOMIntersection,
) -> IntersectionTrigger {
  self.trigger
}

///|
/// Returns the underlying reactive `@delta.Atom[IntersectionState?]`.
pub fn RxDOMIntersection::value(
  self : RxDOMIntersection,
) -> @delta.Atom[IntersectionState?] {
  self.base.value()
}

///|
/// Reads the current `IntersectionState?` with `@delta` dependency tracking.
pub fn RxDOMIntersection::get(self : RxDOMIntersection) -> IntersectionState? {
  self.base.get()
}

///|
/// Reads the current `IntersectionState?` without `@delta` dependency tracking.
pub fn RxDOMIntersection::peek(self : RxDOMIntersection) -> IntersectionState? {
  self.base.peek()
}

///|
/// Returns the currently attached `DomTarget`.
pub fn RxDOMIntersection::target(self : RxDOMIntersection) -> DomTarget {
  self.base.target()
}

///|
/// Imperatively attaches or detaches a DOM element.
pub fn RxDOMIntersection::set_element(
  self : RxDOMIntersection,
  el : @dom.DomElement?,
) -> Unit {
  self.base.set_element(el)
}

///|
/// Returns an imperative `ref` callback.
pub fn RxDOMIntersection::ref_cb(
  self : RxDOMIntersection,
) -> (@dom.DomElement?) -> Unit {
  self.base.ref_cb()
}

///|
/// Returns the lazily created `@core.RxRef[@dom.DomElement]`.
pub fn RxDOMIntersection::rx_ref(
  self : RxDOMIntersection,
) -> @core.RxRef[@dom.DomElement] {
  self.base.rx_ref()
}

///|
/// Returns an `@core.ElementBuilder` modifier attaching this `RxDOMIntersection`.
pub fn RxDOMIntersection::bind_el(
  self : RxDOMIntersection,
) -> (@core.ElementBuilder) -> Unit {
  self.base.bind_el()
}

///|
/// Detaches any currently attached element without destroying the instance.
pub fn RxDOMIntersection::detach(self : RxDOMIntersection) -> Unit {
  self.base.set_target(NoTarget)
}

///|
/// Flushes pending `IntersectionObserver` records and forces a fresh observation pass.
pub fn RxDOMIntersection::refresh(self : RxDOMIntersection) -> Unit {
  self.base.refresh()
}

///|
/// Idempotently destroys this `RxDOMIntersection` and disconnects its observer.
pub fn RxDOMIntersection::destroy(self : RxDOMIntersection) -> Unit {
  self.base.destroy()
}

///|
/// Returns `true` if `destroy()` has been called.
pub fn RxDOMIntersection::is_destroyed(self : RxDOMIntersection) -> Bool {
  self.base.is_destroyed()
}
