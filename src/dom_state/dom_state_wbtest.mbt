///|
/// Whitebox qualification tests verifying that `DomStateDiagnostics::is_clean()`
/// rejects every non-zero diagnostic counter independently (negative probe) and
/// passes once all counters return to 0 (positive probe).
test "diagnostics qualification rejects every non-zero counter independently" {
  reset_dom_state_diagnostics()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 1. active_instances
  diag_inc_instance()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_instances, 1)
  diag_dec_instance()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 2. active_listeners
  diag_inc_listener()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_listeners, 1)
  diag_dec_listener()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 3. active_resize_targets
  diag_inc_resize_target()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_resize_targets, 1)
  diag_dec_resize_target()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 4. active_resize_observers
  diag_inc_resize_observer()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_resize_observers, 1)
  diag_dec_resize_observer()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 5. active_intersection_observers
  dom_state_diag.active_intersection_observers = 1
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_intersection_observers, 1)
  dom_state_diag.active_intersection_observers = 0
  assert_true(get_dom_state_diagnostics().is_clean())

  // 6. active_raf_loops
  diag_inc_raf_loop()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_raf_loops, 1)
  diag_dec_raf_loop()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 7. active_intervals
  diag_inc_interval()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_intervals, 1)
  diag_dec_interval()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 8. active_pending_microtasks
  diag_inc_pending_microtask()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_pending_microtasks, 1)
  diag_dec_pending_microtask()
  assert_true(get_dom_state_diagnostics().is_clean())

  // 9. active_signal_effects
  diag_inc_signal_effect()
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_signal_effects, 1)
  diag_dec_signal_effect()
  assert_true(get_dom_state_diagnostics().is_clean())
}

///|
/// Whitebox test verifying synchronous cancellation of `schedule_microtask`
/// immediately decrements `active_pending_microtasks` and prevents double-decrement.
test "schedule_microtask synchronous cancel is idempotent and clears pending count" {
  reset_dom_state_diagnostics()
  let mut ran = false
  let cancel = schedule_microtask(fn() { ran = true })
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_pending_microtasks, 1)
  cancel()
  assert_true(get_dom_state_diagnostics().is_clean())
  assert_eq(get_dom_state_diagnostics().active_pending_microtasks, 0)
  // Second cancel is idempotent
  cancel()
  assert_eq(get_dom_state_diagnostics().active_pending_microtasks, 0)
  assert_false(ran)
}

///|
/// Whitebox test verifying `create_tracked_signal_effect` isolates ownership via
/// `rt.without_owner` so disposing an ephemeral scope does not kill the effect.
test "create_tracked_signal_effect survives ephemeral scope disposal and cleans up idempotently" {
  reset_dom_state_diagnostics()
  let rt = @delta.Runtime::new()
  let sig = @delta.atom(rt, false)
  let mut runs = 0
  let ephemeral = rt.create_detached_scope()
  let stop = rt.with_scope(ephemeral, fn() {
    create_tracked_signal_effect(rt, fn() { if sig.get() { runs = runs + 1 } })
  })
  assert_eq(get_dom_state_diagnostics().active_signal_effects, 1)
  assert_false(get_dom_state_diagnostics().is_clean())
  assert_eq(runs, 0)

  // Disposing the ephemeral scope must NOT kill the signal effect!
  ephemeral.dispose()
  assert_eq(get_dom_state_diagnostics().active_signal_effects, 1)
  sig.set(true)
  assert_eq(runs, 1)

  // Explicit stop disposes cleanly and idempotently
  stop()
  stop()
  assert_eq(get_dom_state_diagnostics().active_signal_effects, 0)
  assert_true(get_dom_state_diagnostics().is_clean())
  sig.set(false)
  sig.set(true)
  assert_eq(runs, 1)
  sig.dispose()
  assert_true(rt.diagnostics().is_clean())
}
