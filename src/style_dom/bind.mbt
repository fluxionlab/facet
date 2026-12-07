///|
fn is_valid_style_entry(entry : @core.StyleSheetEntry) -> Bool {
  entry.class_name != "" && entry.css_text != ""
}

///|
fn valid_entry_opt(entry : @core.StyleSheetEntry?) -> @core.StyleSheetEntry? {
  match entry {
    Some(e) => if is_valid_style_entry(e) { Some(e) } else { None }
    None => None
  }
}

///|
/// Acquires `entry` in `manager` (default `default_style_manager()`) and binds
/// its cleanup to the explicit `OwnerScope` `scope`.
///
/// - Under `@core.is_ssr_mode()`, performs zero DOM or `StyleManager` mutations,
///   emits `entry` into the active SSR style sink, and returns a no-op handle.
/// - If `scope` is already disposed, records an unscoped mount rejection and
///   returns a no-op handle without leaking an unowned reference.
pub fn use_style_in(
  scope : @delta.OwnerScope,
  entry : @core.StyleSheetEntry,
  manager? : StyleManager,
) -> StyleHandle {
  if !is_valid_style_entry(entry) {
    return StyleHandle::noop(class_name=entry.class_name)
  }
  if @core.is_ssr_mode() {
    @core.emit_ssr_style(entry)
    return StyleHandle::noop(class_name=entry.class_name)
  }
  let mgr = resolve_manager(manager)
  if !scope.is_alive() {
    mgr.record_unscoped_rejection()
    return StyleHandle::noop(class_name=entry.class_name)
  }
  let handle = mgr.acquire(entry)
  scope.on_cleanup(fn() { handle.release() })
  handle
}

///|
/// Acquires `entry` in `manager` (default `default_style_manager()`).
///
/// - Under `@core.is_ssr_mode()`, performs zero DOM or `StyleManager` mutations,
///   emits `entry` into the active SSR style sink, and returns a no-op handle.
/// - When `rt.current_scope()` is active, automatically registers
///   `handle.release()` via `rt.on_cleanup`.
/// - When `rt.current_scope()` is `None`, returns the live `StyleHandle` for
///   explicit caller-managed `handle.release()`.
pub fn use_style(
  rt : @delta.Runtime,
  entry : @core.StyleSheetEntry,
  manager? : StyleManager,
) -> StyleHandle {
  if !is_valid_style_entry(entry) {
    return StyleHandle::noop(class_name=entry.class_name)
  }
  if @core.is_ssr_mode() {
    @core.emit_ssr_style(entry)
    return StyleHandle::noop(class_name=entry.class_name)
  }
  let mgr = resolve_manager(manager)
  let handle = mgr.acquire(entry)
  if rt.current_scope() is Some(_) {
    rt.on_cleanup(fn() { handle.release() })
  }
  handle
}

///|
/// Returns an `ElementBuilder` modifier attaching static stylesheet `entry`
/// whose DOM lifecycle is bound to explicit `OwnerScope` `scope`.
pub fn apply_style_in(
  scope : @delta.OwnerScope,
  entry : @core.StyleSheetEntry,
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if !is_valid_style_entry(entry) {
      return
    }
    if @core.is_ssr_mode() {
      builder.style_sheet(entry)
      return
    }
    let mgr = resolve_manager(manager)
    if !scope.is_alive() {
      mgr.record_unscoped_rejection()
      builder.style_sheet(entry)
      return
    }
    let handle = mgr.acquire(entry)
    scope.on_cleanup(fn() { handle.release() })
    builder.style_sheet(entry)
  }
}

///|
/// Returns an `ElementBuilder` modifier attaching multiple static stylesheet
/// entries in order, bound to explicit `OwnerScope` `scope`.
pub fn apply_styles_in(
  scope : @delta.OwnerScope,
  entries : Array[@core.StyleSheetEntry],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    for entry in entries {
      apply_style_in(scope, entry, manager?)(builder)
    }
  }
}

///|
/// Returns an `ElementBuilder` modifier attaching static stylesheet `entry`
/// bound to the active `@delta.OwnerScope`.
///
/// - Under `@core.is_ssr_mode()`: zero DOM/Manager mutations; attaches `style_sheet(entry)`.
/// - When `rt.current_scope()` is active (render closure of `ComponentHost`,
///   `FunctionHost`, `RxListHost`, `scope.with_scope`): acquires immediately,
///   registers `rt.on_cleanup`, and hits `StaticHost` pure static fast path
///   (`0` `ClassComposer`, `0` `LightBindingEffect`).
/// - When `rt.current_scope()` is `None` (pre-built blueprint): defers acquire
///   to mount via 0-dep `rx_style_sheet` (`0` `LightBindingEffect`), supporting
///   SSR->Hydrate reuse on `Root`/`Portal` and recording `unscoped_mount_rejections`
///   without leaking if mistakenly mounted inside a `without_owner` subhost.
pub fn apply_style(
  rt : @delta.Runtime,
  entry : @core.StyleSheetEntry,
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if !is_valid_style_entry(entry) {
      return
    }
    if @core.is_ssr_mode() {
      builder.style_sheet(entry)
      return
    }
    let mgr = resolve_manager(manager)
    if rt.current_scope() is Some(_) {
      let handle = mgr.acquire(entry)
      rt.on_cleanup(fn() { handle.release() })
      builder.style_sheet(entry)
      return
    }
    // Pre-built blueprint outside any active OwnerScope: defer to mount time.
    let mut current_handle : StyleHandle? = None
    let mut cleanup_registered = false
    let release_current = fn() {
      match current_handle {
        Some(h) => {
          current_handle = None
          h.release()
        }
        None => ()
      }
    }
    builder.rx_style_sheet(fn() {
      if @core.is_ssr_mode() {
        return Some(entry)
      }
      if !cleanup_registered {
        if rt.current_scope() is Some(_) {
          cleanup_registered = true
          rt.on_cleanup(fn() {
            release_current()
            cleanup_registered = false
          })
        } else {
          mgr.record_unscoped_rejection()
          return Some(entry)
        }
      }
      if current_handle is None {
        current_handle = Some(rt.untrack(fn() { mgr.acquire(entry) }))
      }
      Some(entry)
    })
  }
}

///|
/// Returns an `ElementBuilder` modifier attaching multiple static stylesheet
/// entries in order, bound to the active `@delta.OwnerScope`.
pub fn apply_styles(
  rt : @delta.Runtime,
  entries : Array[@core.StyleSheetEntry],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    for entry in entries {
      apply_style(rt, entry, manager?)(builder)
    }
  }
}

///|
/// Returns an `ElementBuilder` modifier binding a reactive `() -> StyleSheetEntry?`
/// slot whose DOM `<style>` lifecycle is bound to explicit `OwnerScope` `scope`.
///
/// Updates execute in the same synchronous JS turn with zero flicker:
/// acquire new style first, release old style second, then return the next entry
/// so `StaticHost` flushes `el.className` immediately.
pub fn apply_rx_style_in(
  rt : @delta.Runtime,
  scope : @delta.OwnerScope,
  getter : () -> @core.StyleSheetEntry?,
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet(getter)
      return
    }
    let mgr = resolve_manager(manager)
    let mut current_handle : StyleHandle? = None
    let mut current_class = ""
    let mut disposed = false
    let release_current = fn() {
      match current_handle {
        Some(h) => {
          current_handle = None
          current_class = ""
          h.release()
        }
        None => current_class = ""
      }
    }
    let scope_was_alive = scope.is_alive()
    if scope_was_alive {
      scope.on_cleanup(fn() {
        disposed = true
        release_current()
      })
    }
    builder.rx_style_sheet(fn() {
      if @core.is_ssr_mode() {
        return getter()
      }
      let next = getter()
      if disposed {
        release_current()
        return next
      }
      if !scope_was_alive || !scope.is_alive() {
        release_current()
        mgr.record_unscoped_rejection()
        return next
      }
      let valid = valid_entry_opt(next)
      let next_class = match valid {
        Some(e) => e.class_name
        None => ""
      }
      if next_class == current_class {
        return next
      }
      rt.untrack(fn() {
        let next_handle = match valid {
          Some(e) => Some(mgr.acquire(e))
          None => None
        }
        release_current()
        current_handle = next_handle
        current_class = next_class
      })
      next
    })
  }
}

///|
/// Reactive `@delta.Atom[StyleSheetEntry?]` variant of `apply_rx_style_in`.
pub fn apply_rx_style_atom_in(
  rt : @delta.Runtime,
  scope : @delta.OwnerScope,
  atom : @delta.Atom[@core.StyleSheetEntry?],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet_atom(atom)
      return
    }
    apply_rx_style_in(rt, scope, fn() { atom.get() }, manager?)(builder)
  }
}

///|
/// Reactive `@delta.Computed[StyleSheetEntry?]` variant of `apply_rx_style_in`.
pub fn apply_rx_style_computed_in(
  rt : @delta.Runtime,
  scope : @delta.OwnerScope,
  computed : @delta.Computed[@core.StyleSheetEntry?],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet_computed(computed)
      return
    }
    apply_rx_style_in(rt, scope, fn() { computed.get() }, manager?)(builder)
  }
}

///|
/// Returns an `ElementBuilder` modifier binding a reactive `() -> StyleSheetEntry?`
/// slot whose DOM `<style>` lifecycle is bound to the active `@delta.OwnerScope`.
///
/// - Registers `rt.on_cleanup` at call time when `rt.current_scope()` is active
///   (required because `mount_view` runs inside `rt.without_owner` and `RxListHost`
///   disposes empty `row_scope`s before mount).
/// - Pre-built blueprints (`rt.current_scope() is None`) lazily register on
///   first mount under `Root`/`Portal` scope (checking `rt.current_scope()` only
///   while `!cleanup_registered`, so subsequent reactive recomputations inside
///   `attach_probed_autorun_plain` never trigger false rejections) and record
///   `unscoped_mount_rejections` without leaking if embedded in a `without_owner`
///   subhost.
pub fn apply_rx_style(
  rt : @delta.Runtime,
  getter : () -> @core.StyleSheetEntry?,
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet(getter)
      return
    }
    let mgr = resolve_manager(manager)
    let mut current_handle : StyleHandle? = None
    let mut current_class = ""
    let mut cleanup_registered = false
    let mut disposed = false
    let release_current = fn() {
      match current_handle {
        Some(h) => {
          current_handle = None
          current_class = ""
          h.release()
        }
        None => current_class = ""
      }
    }
    if rt.current_scope() is Some(_) {
      cleanup_registered = true
      rt.on_cleanup(fn() {
        disposed = true
        release_current()
      })
    }
    builder.rx_style_sheet(fn() {
      if @core.is_ssr_mode() {
        return getter()
      }
      let next = getter()
      if disposed {
        release_current()
        return next
      }
      if !cleanup_registered {
        if rt.current_scope() is Some(_) {
          cleanup_registered = true
          rt.on_cleanup(fn() {
            release_current()
            cleanup_registered = false
          })
        } else {
          mgr.record_unscoped_rejection()
          return next
        }
      }
      let valid = valid_entry_opt(next)
      let next_class = match valid {
        Some(e) => e.class_name
        None => ""
      }
      if next_class == current_class {
        return next
      }
      rt.untrack(fn() {
        let next_handle = match valid {
          Some(e) => Some(mgr.acquire(e))
          None => None
        }
        release_current()
        current_handle = next_handle
        current_class = next_class
      })
      next
    })
  }
}

///|
/// Reactive `@delta.Atom[StyleSheetEntry?]` variant of `apply_rx_style`.
pub fn apply_rx_style_atom(
  rt : @delta.Runtime,
  atom : @delta.Atom[@core.StyleSheetEntry?],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet_atom(atom)
      return
    }
    apply_rx_style(rt, fn() { atom.get() }, manager?)(builder)
  }
}

///|
/// Reactive `@delta.Computed[StyleSheetEntry?]` variant of `apply_rx_style`.
pub fn apply_rx_style_computed(
  rt : @delta.Runtime,
  computed : @delta.Computed[@core.StyleSheetEntry?],
  manager? : StyleManager,
) -> (@core.ElementBuilder) -> Unit {
  fn(builder : @core.ElementBuilder) {
    if @core.is_ssr_mode() {
      builder.rx_style_sheet_computed(computed)
      return
    }
    apply_rx_style(rt, fn() { computed.get() }, manager?)(builder)
  }
}

///|
fn push_unique_dom_el(
  out : Array[@dom.DomElement],
  el : @dom.DomElement,
) -> Unit {
  for existing in out {
    if existing.same_element(el) {
      return
    }
  }
  out.push(el)
}

///|
fn collect_static_portal_containers(
  view : @core.ViewNode,
  out : Array[@dom.DomElement],
) -> Unit {
  match view {
    @core.ViewNode::Element(bp) =>
      for child in bp.children {
        collect_static_portal_containers(child, out)
      }
    @core.ViewNode::Fragment(children)
    | @core.ViewNode::StaticArray(children) =>
      for child in children {
        collect_static_portal_containers(child, out)
      }
    @core.ViewNode::ContextProvider(cp) =>
      collect_static_portal_containers(cp.child, out)
    @core.ViewNode::Reusable(handle) =>
      collect_static_portal_containers(handle.inner_view(), out)
    @core.ViewNode::Portal(pb) => {
      if js_has_document() {
        match pb.resolve_export_key() {
          Some(key) =>
            match @dom.get_element_by_id(key) {
              Some(el) => push_unique_dom_el(out, el)
              None => ()
            }
          None => ()
        }
        match pb.target {
          @core.PortalTarget::Element(el) => push_unique_dom_el(out, el)
          @core.PortalTarget::ElementId(id) =>
            match @dom.get_element_by_id(id) {
              Some(el) => push_unique_dom_el(out, el)
              None => ()
            }
          @core.PortalTarget::Selector(_) =>
            match @core.resolve_csr_portal_target(pb.target) {
              Ok(el) => push_unique_dom_el(out, el)
              Err(_) => ()
            }
        }
      }
      collect_static_portal_containers(pb.content, out)
    }
    _ => ()
  }
}

///|
fn collect_hydrate_scan_containers(
  container : @dom.DomElement,
  view : @core.ViewNode,
  options : @hydration.HydrateOptions?,
  extra_containers : Array[@dom.DomElement]?,
) -> Array[@dom.DomElement] {
  let out : Array[@dom.DomElement] = [container]
  match options {
    Some(opts) =>
      match opts.portals {
        Some(map) => map.each(fn(_k, el) { push_unique_dom_el(out, el) })
        None => ()
      }
    None => ()
  }
  match extra_containers {
    Some(list) =>
      for el in list {
        push_unique_dom_el(out, el)
      }
    None => ()
  }
  collect_static_portal_containers(view, out)
  out
}

///|
/// One-stop SSR hydration helper with zero-flicker `<style data-facet-ssr>`
/// claiming and handoff.
///
/// 1. Scans `document.head` (or `manager`'s target), `container`, `options.portals`,
///    `extra_containers`, and static `Portal` targets (including `portal_to_id`)
///    for `<style data-facet-ssr>` elements.
/// 2. Runs `@hydration.hydrate_root(rt, container, view, options?)`.
/// 3. Completes SSR style handoff (`finish_ssr_handoff`), removing any idle
///    unclaimed `<style data-facet-ssr>` nodes.
pub fn hydrate_root_with_styles(
  rt : @delta.Runtime,
  container : @dom.DomElement,
  view : @core.ViewNode,
  options? : @hydration.HydrateOptions,
  extra_containers? : Array[@dom.DomElement],
  manager? : StyleManager,
) -> @core.Root {
  let mgr = resolve_manager(manager)
  let scan_containers = collect_hydrate_scan_containers(
    container, view, options, extra_containers,
  )
  ignore(mgr.claim_ssr_styles(containers=scan_containers))
  defer ignore(mgr.finish_ssr_handoff())
  @hydration.hydrate_root(rt, container, view, options?)
}

///|
/// Convenience `ElementBuilder` overload of `hydrate_root_with_styles`.
pub fn hydrate_root_el_with_styles(
  rt : @delta.Runtime,
  container : @dom.DomElement,
  builder : @core.ElementBuilder,
  options? : @hydration.HydrateOptions,
  extra_containers? : Array[@dom.DomElement],
  manager? : StyleManager,
) -> @core.Root {
  hydrate_root_with_styles(
    rt,
    container,
    builder.to_view(),
    options?,
    extra_containers?,
    manager?,
  )
}

///|
/// Hydrates server-rendered DOM inside an existing `@core.Root` with SSR
/// `<style data-facet-ssr>` zero-flicker claiming and handoff.
pub fn hydrate_into_root_with_styles(
  root : @core.Root,
  view : @core.ViewNode,
  options? : @hydration.HydrateOptions,
  extra_containers? : Array[@dom.DomElement],
  manager? : StyleManager,
) -> Unit {
  let mgr = resolve_manager(manager)
  let scan_containers = collect_hydrate_scan_containers(
    root.container(),
    view,
    options,
    extra_containers,
  )
  ignore(mgr.claim_ssr_styles(containers=scan_containers))
  defer ignore(mgr.finish_ssr_handoff())
  @hydration.hydrate_into_root(root, view, options?)
}
