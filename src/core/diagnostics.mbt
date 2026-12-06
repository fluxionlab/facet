///|
/// All 10 flat Host kinds tracked by `RetainedDiagnostics`.
#derive(Eq, Debug)
pub(all) enum HostKind {
  StaticHost
  CompactElementHost
  PrimitiveHost
  EmptyHost
  StaticArrayHost
  AtomHost
  FunctionHost
  ComponentHost
  ReusableHost
  RxListHost
}

///|
pub fn HostKind::name(self : HostKind) -> String {
  match self {
    StaticHost => "StaticHost"
    CompactElementHost => "CompactElementHost"
    PrimitiveHost => "PrimitiveHost"
    EmptyHost => "EmptyHost"
    StaticArrayHost => "StaticArrayHost"
    AtomHost => "AtomHost"
    FunctionHost => "FunctionHost"
    ComponentHost => "ComponentHost"
    ReusableHost => "ReusableHost"
    RxListHost => "RxListHost"
  }
}

///|
fn HostKind::index(self : HostKind) -> Int32 {
  match self {
    StaticHost => 0
    CompactElementHost => 1
    PrimitiveHost => 2
    EmptyHost => 3
    StaticArrayHost => 4
    AtomHost => 5
    FunctionHost => 6
    ComponentHost => 7
    ReusableHost => 8
    RxListHost => 9
  }
}

///|
const HOST_KIND_COUNT : Int32 = 10

///|
let host_kind_names : FixedArray[String] = [
  "StaticHost", "CompactElementHost", "PrimitiveHost", "EmptyHost", "StaticArrayHost",
  "AtomHost", "FunctionHost", "ComponentHost", "ReusableHost", "RxListHost",
]

///|
priv struct DiagState {
  mut enabled : Bool
  mut dev_enabled : Bool
  mut epoch : Int32
  hosts_created : FixedArray[Int32]
  hosts_destroyed : FixedArray[Int32]
  hosts_active : FixedArray[Int32]
  mut light_bindings_created : Int32
  mut light_bindings_destroyed : Int32
  mut light_bindings_active : Int32
  mut dom_listeners_created : Int32
  mut dom_listeners_destroyed : Int32
  mut dom_listeners_active : Int32
}

///|
let diag_state : DiagState = {
  enabled: false,
  dev_enabled: false,
  epoch: 1,
  hosts_created: FixedArray::make(HOST_KIND_COUNT, 0),
  hosts_destroyed: FixedArray::make(HOST_KIND_COUNT, 0),
  hosts_active: FixedArray::make(HOST_KIND_COUNT, 0),
  light_bindings_created: 0,
  light_bindings_destroyed: 0,
  light_bindings_active: 0,
  dom_listeners_created: 0,
  dom_listeners_destroyed: 0,
  dom_listeners_active: 0,
}

///|
/// Resets all facet retained-object diagnostic counters and bumps the tracking epoch
/// so stale objects created before reset cannot corrupt counters on late destruction.
pub fn reset_retained_diagnostics() -> Unit {
  diag_state.epoch = diag_state.epoch + 1
  if diag_state.epoch == 0 {
    diag_state.epoch = 1
  }
  for i = 0; i < HOST_KIND_COUNT; i = i + 1 {
    diag_state.hosts_created[i] = 0
    diag_state.hosts_destroyed[i] = 0
    diag_state.hosts_active[i] = 0
  }
  diag_state.light_bindings_created = 0
  diag_state.light_bindings_destroyed = 0
  diag_state.light_bindings_active = 0
  diag_state.dom_listeners_created = 0
  diag_state.dom_listeners_destroyed = 0
  diag_state.dom_listeners_active = 0
}

///|
/// Enables retained-object diagnostics (optionally resetting counters first, default `true`).
pub fn enable_retained_diagnostics(reset~ : Bool = true) -> Unit {
  if reset {
    reset_retained_diagnostics()
  }
  diag_state.enabled = true
}

///|
/// Disables retained-object diagnostics. Hot-path tracking checks pay only a single boolean load.
pub fn disable_retained_diagnostics() -> Unit {
  diag_state.enabled = false
}

///|
/// Sets the retained-object diagnostics switch directly.
pub fn set_diagnostics_enabled(enabled : Bool) -> Unit {
  diag_state.enabled = enabled
}

///|
/// Returns `true` when retained-object diagnostics tracking is active.
pub fn is_diagnostics_enabled() -> Bool {
  diag_state.enabled
}

///|
/// Enables or disables development-mode invariant checks (such as `O(N)` list DOM order checks).
pub fn set_dev_diagnostics_enabled(enabled : Bool) -> Unit {
  diag_state.dev_enabled = enabled
}

///|
/// Returns `true` when development-mode invariant checks are active.
pub fn is_dev_diagnostics_enabled() -> Bool {
  diag_state.dev_enabled
}

///|
fn track_host_created(kind : HostKind) -> Int32 {
  if !diag_state.enabled {
    return 0
  }
  let idx = kind.index()
  diag_state.hosts_created[idx] = diag_state.hosts_created[idx] + 1
  diag_state.hosts_active[idx] = diag_state.hosts_active[idx] + 1
  diag_state.epoch
}

///|
fn track_host_destroyed(kind : HostKind, epoch : Int32) -> Unit {
  if epoch == 0 || epoch != diag_state.epoch {
    return
  }
  let idx = kind.index()
  diag_state.hosts_destroyed[idx] = diag_state.hosts_destroyed[idx] + 1
  diag_state.hosts_active[idx] = diag_state.hosts_active[idx] - 1
}

///|
fn track_light_binding_created() -> Int32 {
  if !diag_state.enabled {
    return 0
  }
  diag_state.light_bindings_created = diag_state.light_bindings_created + 1
  diag_state.light_bindings_active = diag_state.light_bindings_active + 1
  diag_state.epoch
}

///|
fn track_light_binding_destroyed(epoch : Int32) -> Unit {
  if epoch == 0 || epoch != diag_state.epoch {
    return
  }
  diag_state.light_bindings_destroyed = diag_state.light_bindings_destroyed + 1
  diag_state.light_bindings_active = diag_state.light_bindings_active - 1
}

///|
fn track_dom_listener_created() -> Int32 {
  if !diag_state.enabled {
    return 0
  }
  diag_state.dom_listeners_created = diag_state.dom_listeners_created + 1
  diag_state.dom_listeners_active = diag_state.dom_listeners_active + 1
  diag_state.epoch
}

///|
fn track_dom_listener_destroyed(epoch : Int32) -> Unit {
  if epoch == 0 || epoch != diag_state.epoch {
    return
  }
  diag_state.dom_listeners_destroyed = diag_state.dom_listeners_destroyed + 1
  diag_state.dom_listeners_active = diag_state.dom_listeners_active - 1
}

///|
/// Combined two-layer retained diagnostics snapshot covering both `facet`
/// (hosts, compact hosts, light bindings, DOM listeners) and `@delta` runtime.
pub(all) struct RetainedDiagnosticsSnapshot {
  enabled : Bool
  total_active_hosts : Int32
  hosts_created : Map[String, Int32]
  hosts_destroyed : Map[String, Int32]
  hosts_active : Map[String, Int32]
  compact_hosts_active : Int32
  light_bindings_created : Int32
  light_bindings_destroyed : Int32
  total_active_light_bindings : Int32
  dom_listeners_created : Int32
  dom_listeners_destroyed : Int32
  dom_listeners_active : Int32
  delta : @delta.RetainedDiagnostics
}

///|
/// Returns `true` iff every facet counter and every `@delta` runtime active counter is strictly `0`.
pub fn RetainedDiagnosticsSnapshot::is_clean(
  self : RetainedDiagnosticsSnapshot,
) -> Bool {
  if self.total_active_hosts != 0 ||
    self.compact_hosts_active != 0 ||
    self.total_active_light_bindings != 0 ||
    self.dom_listeners_active != 0 {
    return false
  }
  for _, v in self.hosts_active {
    if v != 0 {
      return false
    }
  }
  self.delta.is_clean()
}

///|
/// Returns the active count for a given `HostKind` in this snapshot.
pub fn RetainedDiagnosticsSnapshot::active_hosts_of(
  self : RetainedDiagnosticsSnapshot,
  kind : HostKind,
) -> Int32 {
  match self.hosts_active.get(kind.name()) {
    Some(v) => v
    None => 0
  }
}

///|
/// Captures a point-in-time snapshot combining `facet` retained counters and `rt.diagnostics()`.
pub fn get_retained_diagnostics(
  rt : @delta.Runtime,
) -> RetainedDiagnosticsSnapshot {
  let hosts_created : Map[String, Int32] = Map([])
  let hosts_destroyed : Map[String, Int32] = Map([])
  let hosts_active : Map[String, Int32] = Map([])
  let mut total_active : Int32 = 0
  for i = 0; i < HOST_KIND_COUNT; i = i + 1 {
    let name = host_kind_names[i]
    let c = diag_state.hosts_created[i]
    let d = diag_state.hosts_destroyed[i]
    let a = diag_state.hosts_active[i]
    if c != 0 {
      hosts_created[name] = c
    }
    if d != 0 {
      hosts_destroyed[name] = d
    }
    if a != 0 {
      hosts_active[name] = a
    }
    total_active = total_active + a
  }
  {
    enabled: diag_state.enabled,
    total_active_hosts: total_active,
    hosts_created,
    hosts_destroyed,
    hosts_active,
    compact_hosts_active: diag_state.hosts_active[HostKind::CompactElementHost.index()],
    light_bindings_created: diag_state.light_bindings_created,
    light_bindings_destroyed: diag_state.light_bindings_destroyed,
    total_active_light_bindings: diag_state.light_bindings_active,
    dom_listeners_created: diag_state.dom_listeners_created,
    dom_listeners_destroyed: diag_state.dom_listeners_destroyed,
    dom_listeners_active: diag_state.dom_listeners_active,
    delta: rt.diagnostics(),
  }
}
