///|
/// Snapshot of live DOM state resources tracked by `fluxionlab/facet/dom_state`.
/// Every counter must return to `0` (`is_clean() == true`) after all DOM state
/// instances are destroyed or their owning `@delta.OwnerScope` is disposed.
#derive(Eq, Debug)
pub(all) struct DomStateDiagnostics {
  active_instances : Int32
  active_listeners : Int32
  active_resize_targets : Int32
  active_resize_observers : Int32
  active_intersection_observers : Int32
  active_raf_loops : Int32
  active_intervals : Int32
  active_pending_microtasks : Int32
  active_signal_effects : Int32
}

///|
/// Returns `true` iff every tracked DOM state resource counter is strictly `0`.
pub fn DomStateDiagnostics::is_clean(self : DomStateDiagnostics) -> Bool {
  self.active_instances == 0 &&
  self.active_listeners == 0 &&
  self.active_resize_targets == 0 &&
  self.active_resize_observers == 0 &&
  self.active_intersection_observers == 0 &&
  self.active_raf_loops == 0 &&
  self.active_intervals == 0 &&
  self.active_pending_microtasks == 0 &&
  self.active_signal_effects == 0
}

///|
priv struct DomStateDiagCounters {
  mut active_instances : Int32
  mut active_listeners : Int32
  mut active_resize_targets : Int32
  mut active_resize_observers : Int32
  mut active_intersection_observers : Int32
  mut active_raf_loops : Int32
  mut active_intervals : Int32
  mut active_pending_microtasks : Int32
  mut active_signal_effects : Int32
}

///|
let dom_state_diag : DomStateDiagCounters = {
  active_instances: 0,
  active_listeners: 0,
  active_resize_targets: 0,
  active_resize_observers: 0,
  active_intersection_observers: 0,
  active_raf_loops: 0,
  active_intervals: 0,
  active_pending_microtasks: 0,
  active_signal_effects: 0,
}

///|
/// Returns a point-in-time snapshot of all live `dom_state` diagnostic counters.
pub fn get_dom_state_diagnostics() -> DomStateDiagnostics {
  {
    active_instances: dom_state_diag.active_instances,
    active_listeners: dom_state_diag.active_listeners,
    active_resize_targets: dom_state_diag.active_resize_targets,
    active_resize_observers: dom_state_diag.active_resize_observers,
    active_intersection_observers: dom_state_diag.active_intersection_observers,
    active_raf_loops: dom_state_diag.active_raf_loops,
    active_intervals: dom_state_diag.active_intervals,
    active_pending_microtasks: dom_state_diag.active_pending_microtasks,
    active_signal_effects: dom_state_diag.active_signal_effects,
  }
}

///|
/// Resets all `dom_state` diagnostic counters to `0`. Intended for test setup.
pub fn reset_dom_state_diagnostics() -> Unit {
  dom_state_diag.active_instances = 0
  dom_state_diag.active_listeners = 0
  dom_state_diag.active_resize_targets = 0
  dom_state_diag.active_resize_observers = 0
  dom_state_diag.active_intersection_observers = 0
  dom_state_diag.active_raf_loops = 0
  dom_state_diag.active_intervals = 0
  dom_state_diag.active_pending_microtasks = 0
  dom_state_diag.active_signal_effects = 0
}

///|
fn diag_inc_instance() -> Unit {
  dom_state_diag.active_instances = dom_state_diag.active_instances + 1
}

///|
fn diag_dec_instance() -> Unit {
  dom_state_diag.active_instances = dom_state_diag.active_instances - 1
}

///|
fn diag_inc_listener() -> Unit {
  dom_state_diag.active_listeners = dom_state_diag.active_listeners + 1
}

///|
fn diag_dec_listener() -> Unit {
  dom_state_diag.active_listeners = dom_state_diag.active_listeners - 1
}

///|
fn diag_inc_resize_target() -> Unit {
  dom_state_diag.active_resize_targets = dom_state_diag.active_resize_targets +
    1
}

///|
fn diag_dec_resize_target() -> Unit {
  dom_state_diag.active_resize_targets = dom_state_diag.active_resize_targets -
    1
}

///|
fn diag_inc_resize_observer() -> Unit {
  dom_state_diag.active_resize_observers = dom_state_diag.active_resize_observers +
    1
}

///|
fn diag_dec_resize_observer() -> Unit {
  dom_state_diag.active_resize_observers = dom_state_diag.active_resize_observers -
    1
}

///|
fn diag_inc_intersection_observer() -> Unit {
  dom_state_diag.active_intersection_observers = dom_state_diag.active_intersection_observers +
    1
}

///|
fn diag_dec_intersection_observer() -> Unit {
  dom_state_diag.active_intersection_observers = dom_state_diag.active_intersection_observers -
    1
}

///|
fn diag_inc_raf_loop() -> Unit {
  dom_state_diag.active_raf_loops = dom_state_diag.active_raf_loops + 1
}

///|
fn diag_dec_raf_loop() -> Unit {
  dom_state_diag.active_raf_loops = dom_state_diag.active_raf_loops - 1
}

///|
fn diag_inc_interval() -> Unit {
  dom_state_diag.active_intervals = dom_state_diag.active_intervals + 1
}

///|
fn diag_dec_interval() -> Unit {
  dom_state_diag.active_intervals = dom_state_diag.active_intervals - 1
}

///|
fn diag_inc_pending_microtask() -> Unit {
  dom_state_diag.active_pending_microtasks = dom_state_diag.active_pending_microtasks +
    1
}

///|
fn diag_dec_pending_microtask() -> Unit {
  dom_state_diag.active_pending_microtasks = dom_state_diag.active_pending_microtasks -
    1
}

///|
fn diag_inc_signal_effect() -> Unit {
  dom_state_diag.active_signal_effects = dom_state_diag.active_signal_effects +
    1
}

///|
fn diag_dec_signal_effect() -> Unit {
  dom_state_diag.active_signal_effects = dom_state_diag.active_signal_effects -
    1
}
