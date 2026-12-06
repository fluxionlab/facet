///|
priv enum BindingHandle {
  Manual(@delta.Runtime, @delta.EffectId)
  Probed(@delta.EffectHandle)
}

///|
/// Lightweight Host-owned reactive DOM binding backed directly by `@delta`
/// manual effects (`create_manual_effect` + `manual_track`) or probed autoruns
/// (`enter_dep_probe` + `attach_probed_autorun_plain`), created under
/// `rt.without_owner` and deterministically disposed by its owning `Host`.
pub struct LightBindingEffect {
  priv handle : BindingHandle
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
/// Creates a manual-tracked `LightBindingEffect` subscribed to a single `SignalId`.
pub fn LightBindingEffect::bind_signal(
  rt : @delta.Runtime,
  sig_id : @delta.SignalId,
  on_notify : () -> Unit,
) -> LightBindingEffect {
  let effect_id = rt.without_owner(fn() { rt.create_manual_effect(on_notify) })
  rt.manual_track(effect_id, sig_id)
  let diag_epoch = track_light_binding_created()
  { handle: Manual(rt, effect_id), destroyed: false, diag_epoch, }
}

///|
/// Synchronously applies the initial value of `atom` and subscribes for updates.
///
/// - For mutable `Atom`s (`atom.id() == Some(sig)`): uses direct `create_manual_effect`
///   + `manual_track` with zero re-probing overhead.
/// - For `fixed_atom` (`atom.id() == None`, 0 dependencies): writes once and returns `None`
///   (**zero effect allocation**).
/// - For `lazy_atom` (`atom.id() == None`, reading upstream signals): probes dependencies
///   and attaches a probed autorun if non-empty.
pub fn[T] LightBindingEffect::bind_atom(
  rt : @delta.Runtime,
  atom : @delta.Atom[T],
  apply : (T) -> Unit,
) -> LightBindingEffect? {
  match atom.id() {
    Some(sig_id) => {
      apply(atom.peek())
      Some(
        LightBindingEffect::bind_signal(rt, sig_id, fn() { apply(atom.peek()) }),
      )
    }
    None => LightBindingEffect::bind_fn(rt, fn() { atom.get() }, apply)
  }
}

///|
/// Synchronously evaluates `comp.get()` (activating upstream tracking), applies
/// the initial value, and subscribes via direct `create_manual_effect` + `manual_track`.
pub fn[T] LightBindingEffect::bind_computed(
  rt : @delta.Runtime,
  comp : @delta.Computed[T],
  apply : (T) -> Unit,
) -> LightBindingEffect {
  let initial = rt.untrack(fn() { comp.get() })
  apply(initial)
  LightBindingEffect::bind_signal(rt, comp.id(), fn() { apply(comp.get()) })
}

///|
/// Evaluates `getter()` once under `enter_dep_probe` / `exit_dep_probe`, applies
/// the initial value, and attaches `attach_probed_autorun_plain` under
/// `rt.without_owner` only if `deps` is non-empty (**zero effect** for pure closures).
pub fn[T] LightBindingEffect::bind_fn(
  rt : @delta.Runtime,
  getter : () -> T,
  apply : (T) -> Unit,
) -> LightBindingEffect? {
  let deps : Array[@delta.SignalId] = []
  rt.enter_dep_probe(deps)
  let initial = getter()
  rt.exit_dep_probe()
  apply(initial)
  if deps.is_empty() {
    return None
  }
  let handle = rt.without_owner(fn() {
    rt.attach_probed_autorun_plain(deps, fn() { apply(getter()) })
  })
  let diag_epoch = track_light_binding_created()
  Some({ handle: Probed(handle), destroyed: false, diag_epoch, })
}

///|
/// Returns `true` if this binding has not yet been disposed.
pub fn LightBindingEffect::is_alive(self : LightBindingEffect) -> Bool {
  !self.destroyed
}

///|
/// Idempotently disposes the underlying `@delta` effect and updates retained diagnostics.
pub fn LightBindingEffect::dispose(self : LightBindingEffect) -> Unit {
  if self.destroyed {
    return
  }
  self.destroyed = true
  match self.handle {
    Manual(rt, eid) => rt.dispose_effect(eid)
    Probed(h) => h.dispose()
  }
  track_light_binding_destroyed(self.diag_epoch)
}
