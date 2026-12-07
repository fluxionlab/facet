///|
#external
priv type RawJsElement

///|
#external
priv type RawJsListenerHandle

///|
#external
priv type RawRafHandle

///|
#external
priv type RawIntervalHandle

///|
#external
priv type RawResizeRegistry

///|
#external
priv type RawResizeToken

///|
/// Unwraps an opaque `@dom.DomElement` into the underlying native JS `Element`.
/// Order: (1) direct native Element check for future unboxing compatibility,
/// (2) O(1) fast path `el.raw`, (3) fallback scan over `Object.keys(el)`.
extern "js" fn unwrap_dom_element(el : @dom.DomElement) -> RawJsElement =
  #|(el) => {
  #|  if (el && typeof el.getBoundingClientRect === 'function') return el;
  #|  if (el && el.raw && typeof el.raw.getBoundingClientRect === 'function') return el.raw;
  #|  if (el && typeof el === 'object') {
  #|    const keys = Object.keys(el);
  #|    for (let i = 0; i < keys.length; i++) {
  #|      const v = el[keys[i]];
  #|      if (v && typeof v.getBoundingClientRect === 'function') return v;
  #|    }
  #|  }
  #|  return el && el.raw !== undefined ? el.raw : el;
  #|}

///|
extern "js" fn js_read_element_rect(
  el : RawJsElement,
  on_rect : (Double, Double, Double, Double, Double, Double, Double, Double) -> Unit,
) -> Unit =
  #|(el, cb) => {
  #|  const r = el.getBoundingClientRect();
  #|  cb(r.top, r.left, r.right, r.bottom, r.width, r.height, r.x, r.y);
  #|}

///|
extern "js" fn js_read_window_rect(
  on_rect : (Double, Double, Double, Double, Double, Double, Double, Double) -> Unit,
) -> Unit =
  #|(cb) => {
  #|  const w = window.innerWidth;
  #|  const h = window.innerHeight;
  #|  cb(0, 0, w, h, w, h, 0, 0);
  #|}

///|
extern "js" fn js_read_window_size(
  on_size : (Double, Double, Double, Double, Double, Double) -> Unit,
) -> Unit =
  #|(cb) => {
  #|  const w = window.innerWidth;
  #|  const h = window.innerHeight;
  #|  cb(w, h, w, h, w, h);
  #|}

///|
extern "js" fn js_read_element_size(
  el : RawJsElement,
  on_size : (Double, Double, Double, Double, Double, Double) -> Unit,
) -> Unit =
  #|(el, cb) => {
  #|  const rect = el.getBoundingClientRect();
  #|  const style = getComputedStyle(el);
  #|  const horizontalExtra =
  #|    (parseFloat(style.borderLeftWidth) || 0) +
  #|    (parseFloat(style.borderRightWidth) || 0) +
  #|    (parseFloat(style.paddingLeft) || 0) +
  #|    (parseFloat(style.paddingRight) || 0);
  #|  const verticalExtra =
  #|    (parseFloat(style.borderTopWidth) || 0) +
  #|    (parseFloat(style.borderBottomWidth) || 0) +
  #|    (parseFloat(style.paddingTop) || 0) +
  #|    (parseFloat(style.paddingBottom) || 0);
  #|  const contentBoxWidth = Math.max(0, rect.width - horizontalExtra);
  #|  const contentBoxHeight = Math.max(0, rect.height - verticalExtra);
  #|  cb(
  #|    contentBoxWidth,
  #|    contentBoxHeight,
  #|    rect.width,
  #|    rect.height,
  #|    contentBoxWidth,
  #|    contentBoxHeight,
  #|  );
  #|}

///|
extern "js" fn raw_add_window_listener(
  event : String,
  callback : () -> Unit,
) -> RawJsListenerHandle =
  #|(event, cb) => {
  #|  const fn = () => cb();
  #|  window.addEventListener(event, fn);
  #|  return { target: window, event, fn };
  #|}

///|
extern "js" fn raw_add_element_listener(
  el : RawJsElement,
  event : String,
  callback : () -> Unit,
) -> RawJsListenerHandle =
  #|(el, event, cb) => {
  #|  const fn = () => cb();
  #|  el.addEventListener(event, fn);
  #|  return { target: el, event, fn };
  #|}

///|
extern "js" fn raw_remove_listener(handle : RawJsListenerHandle) -> Unit =
  #|(h) => {
  #|  if (h && h.target && h.fn) {
  #|    h.target.removeEventListener(h.event, h.fn);
  #|  }
  #|}

///|
extern "js" fn raw_start_raf_loop(tick : () -> Unit) -> RawRafHandle =
  #|(tick) => {
  #|  const state = { stopped: false, id: 0 };
  #|  const loop = () => {
  #|    if (state.stopped) return;
  #|    tick();
  #|    if (!state.stopped) {
  #|      state.id = window.requestAnimationFrame(loop);
  #|    }
  #|  };
  #|  state.id = window.requestAnimationFrame(loop);
  #|  return state;
  #|}

///|
extern "js" fn raw_stop_raf_loop(handle : RawRafHandle) -> Unit =
  #|(state) => {
  #|  if (state && !state.stopped) {
  #|    state.stopped = true;
  #|    window.cancelAnimationFrame(state.id);
  #|  }
  #|}

///|
extern "js" fn raw_start_interval(
  duration_ms : Int32,
  tick : () -> Unit,
) -> RawIntervalHandle =
  #|(durationMs, tick) => {
  #|  const ms = durationMs > 0 ? durationMs : 1000;
  #|  const state = { stopped: false, id: 0 };
  #|  state.id = window.setInterval(() => {
  #|    if (!state.stopped) tick();
  #|  }, ms);
  #|  return state;
  #|}

///|
extern "js" fn raw_stop_interval(handle : RawIntervalHandle) -> Unit =
  #|(state) => {
  #|  if (state && !state.stopped) {
  #|    state.stopped = true;
  #|    window.clearInterval(state.id);
  #|  }
  #|}

///|
extern "js" fn raw_queue_microtask(f : () -> Unit) -> Unit =
  #|(f) => queueMicrotask(f)

///|
extern "js" fn raw_create_resize_registry() -> RawResizeRegistry =
  #|() => {
  #|  const targetToEntries = new WeakMap();
  #|  const observer = new ResizeObserver((entries) => {
  #|    for (let i = 0; i < entries.length; i++) {
  #|      const entry = entries[i];
  #|      const set = targetToEntries.get(entry.target);
  #|      if (!set || set.size === 0) continue;
  #|      const cr = entry.contentRect;
  #|      const bbs = Array.isArray(entry.borderBoxSize)
  #|        ? entry.borderBoxSize[0]
  #|        : entry.borderBoxSize;
  #|      const cbs = Array.isArray(entry.contentBoxSize)
  #|        ? entry.contentBoxSize[0]
  #|        : entry.contentBoxSize;
  #|      const width = cr.width;
  #|      const height = cr.height;
  #|      const bw = bbs ? bbs.inlineSize : width;
  #|      const bh = bbs ? bbs.blockSize : height;
  #|      const cw = cbs ? cbs.inlineSize : width;
  #|      const ch = cbs ? cbs.blockSize : height;
  #|      const snapshot = Array.from(set);
  #|      for (let j = 0; j < snapshot.length; j++) {
  #|        const item = snapshot[j];
  #|        if (set.has(item)) {
  #|          item.cb(width, height, bw, bh, cw, ch);
  #|        }
  #|      }
  #|    }
  #|  });
  #|  return { observer, targetToEntries };
  #|}

///|
extern "js" fn raw_resize_observe(
  reg : RawResizeRegistry,
  el : RawJsElement,
  cb : (Double, Double, Double, Double, Double, Double) -> Unit,
) -> RawResizeToken =
  #|(reg, el, cb) => {
  #|  let set = reg.targetToEntries.get(el);
  #|  let addedTarget = false;
  #|  if (!set) {
  #|    set = new Set();
  #|    reg.targetToEntries.set(el, set);
  #|    reg.observer.observe(el);
  #|    addedTarget = true;
  #|  }
  #|  const item = { cb };
  #|  set.add(item);
  #|  return { el, item, addedTarget };
  #|}

///|
extern "js" fn raw_resize_token_added_target(token : RawResizeToken) -> Bool =
  #|(token) => Boolean(token && token.addedTarget)

///|
extern "js" fn raw_resize_unobserve(
  reg : RawResizeRegistry,
  token : RawResizeToken,
) -> Bool =
  #|(reg, token) => {
  #|  const set = reg.targetToEntries.get(token.el);
  #|  if (!set) return false;
  #|  set.delete(token.item);
  #|  if (set.size === 0) {
  #|    reg.observer.unobserve(token.el);
  #|    reg.targetToEntries.delete(token.el);
  #|    return true;
  #|  }
  #|  return false;
  #|}

///|
/// Lazily-initialized singleton registry slot; never touches browser globals at module load.
let resize_registry_slot : Ref[RawResizeRegistry?] = { val: None, }

///|
fn get_resize_registry() -> RawResizeRegistry {
  match resize_registry_slot.val {
    Some(reg) => reg
    None => {
      let reg = raw_create_resize_registry()
      resize_registry_slot.val = Some(reg)
      reg
    }
  }
}

///|
/// Single-source tracked window event listener with idempotent remover.
fn add_window_listener(event : String, callback : () -> Unit) -> () -> Unit {
  let handle = raw_add_window_listener(event, callback)
  diag_inc_listener()
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    raw_remove_listener(handle)
    diag_dec_listener()
  }
}

///|
/// Single-source tracked DOM element event listener with idempotent remover.
fn add_element_listener(
  el : @dom.DomElement,
  event : String,
  callback : () -> Unit,
) -> () -> Unit {
  let raw_el = unwrap_dom_element(el)
  let handle = raw_add_element_listener(raw_el, event, callback)
  diag_inc_listener()
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    raw_remove_listener(handle)
    diag_dec_listener()
  }
}

///|
/// Single-source tracked `requestAnimationFrame` loop with idempotent stopper.
fn start_raf_loop(tick : () -> Unit) -> () -> Unit {
  let handle = raw_start_raf_loop(tick)
  diag_inc_raf_loop()
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    raw_stop_raf_loop(handle)
    diag_dec_raf_loop()
  }
}

///|
/// Single-source tracked `setInterval` loop with idempotent stopper.
fn start_interval(duration_ms : Int32, tick : () -> Unit) -> () -> Unit {
  let handle = raw_start_interval(duration_ms, tick)
  diag_inc_interval()
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    raw_stop_interval(handle)
    diag_dec_interval()
  }
}

///|
/// Single-source tracked microtask with race-free synchronous cancellation.
/// Cancelling before delivery immediately settles and decrements `active_pending_microtasks`
/// so synchronous post-destroy diagnostics see `0` and the queued callback becomes a no-op.
fn schedule_microtask(body : () -> Unit) -> () -> Unit {
  diag_inc_pending_microtask()
  let mut settled = false
  raw_queue_microtask(fn() {
    if settled {
      return
    }
    settled = true
    diag_dec_pending_microtask()
    body()
  })
  fn() {
    if settled {
      return
    }
    settled = true
    diag_dec_pending_microtask()
  }
}

///|
/// Single-source tracked shared `ResizeObserver` subscription with idempotent unobserve.
fn observe_element_resize(
  el : @dom.DomElement,
  on_resize : (Double, Double, Double, Double, Double, Double) -> Unit,
) -> () -> Unit {
  let reg = get_resize_registry()
  let raw_el = unwrap_dom_element(el)
  let token = raw_resize_observe(reg, raw_el, on_resize)
  diag_inc_resize_observer()
  if raw_resize_token_added_target(token) {
    diag_inc_resize_target()
  }
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    let removed_target = raw_resize_unobserve(reg, token)
    diag_dec_resize_observer()
    if removed_target {
      diag_dec_resize_target()
    }
  }
}

///|
/// Single-source tracked `@delta.autorun` created inside `rt.without_owner(...)`
/// so ephemeral scopes (such as `FunctionHost::eval_scope`) cannot prematurely kill it.
fn create_tracked_signal_effect(
  rt : @delta.Runtime,
  body : () -> Unit,
) -> () -> Unit {
  let eff = rt.without_owner(fn() { @delta.autorun(rt, body) })
  diag_inc_signal_effect()
  let mut disposed = false
  fn() {
    if disposed {
      return
    }
    disposed = true
    eff.dispose()
    diag_dec_signal_effect()
  }
}
