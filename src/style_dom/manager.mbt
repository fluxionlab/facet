///|
/// Retained stylesheet diagnostics snapshot exposed by `StyleManager`.
/// `is_clean()` returns `true` iff all 6 retained / rejection counters are `0`.
#derive(Eq, Debug)
pub(all) struct StyleRetainedDiagnostics {
  active_entries : Int32
  total_refs : Int32
  active_dynamic_style_nodes : Int32
  active_ssr_style_nodes : Int32
  claimed_ssr_classes : Int32
  unscoped_mount_rejections : Int32
}

///|
/// Returns `true` iff every tracked stylesheet resource, SSR claim, and
/// unscoped mount rejection counter is strictly `0`.
pub fn StyleRetainedDiagnostics::is_clean(
  self : StyleRetainedDiagnostics,
) -> Bool {
  self.active_entries == 0 &&
  self.total_refs == 0 &&
  self.active_dynamic_style_nodes == 0 &&
  self.active_ssr_style_nodes == 0 &&
  self.claimed_ssr_classes == 0 &&
  self.unscoped_mount_rejections == 0
}

///|
priv struct ManagedEntry {
  entry : @core.StyleSheetEntry
  mut ref_count : Int32
  mut dom_el : StyleDomNode?
  mut ssr_claim_id : Int32?
}

///|
priv struct SsrStyleClaim {
  id : Int32
  el : StyleDomNode
  classes : Array[String]
  mut active_count : Int32
  mut handoff_completed : Bool
  mut removed : Bool
}

///|
/// Reference-counted browser stylesheet manager supporting deterministic
/// `StyleSheetOrder` `<style data-facet-style="...">` insertion, SSR
/// `<style data-facet-ssr>` zero-flicker claiming, cascade conflict promotion,
/// and strict retained diagnostics.
pub struct StyleManager {
  priv explicit_target : StyleDomNode?
  priv ops : StyleDomOps
  priv entries : Map[String, ManagedEntry]
  priv ordered_keys : Array[String]
  priv ssr_claims : Array[SsrStyleClaim]
  priv ssr_class_to_claim : Map[String, Int32]
  priv mut next_claim_id : Int32
  priv mut generation : Int32
  priv mut unscoped_mount_rejections : Int32
}

///|
/// Idempotent reference-counted handle returned by `StyleManager::acquire`,
/// `use_style`, and `use_style_in`. Calling `release()` multiple times
/// decrements the underlying reference count at most once.
pub struct StyleHandle {
  priv manager : StyleManager?
  priv class_name : String
  priv generation : Int32
  priv mut released : Bool
}

///|
/// Creates an already-released no-op `StyleHandle`.
pub fn StyleHandle::noop(class_name~ : String = "") -> StyleHandle {
  { manager: None, class_name, generation: 0, released: true, }
}

///|
/// Returns the content-addressed class name associated with this handle.
pub fn StyleHandle::class_name(self : StyleHandle) -> String {
  self.class_name
}

///|
/// Returns `true` if this handle has already been released (or is a no-op handle).
pub fn StyleHandle::is_released(self : StyleHandle) -> Bool {
  self.released
}

///|
/// Idempotently releases this handle's reference from its `StyleManager`.
pub fn StyleHandle::release(self : StyleHandle) -> Unit {
  if self.released {
    return
  }
  self.released = true
  match self.manager {
    Some(mgr) => mgr.release_internal(self.class_name, self.generation)
    None => ()
  }
}

///|
fn StyleManager::new_with_ops(
  target : StyleDomNode?,
  ops : StyleDomOps,
) -> StyleManager {
  {
    explicit_target: target,
    ops,
    entries: Map([]),
    ordered_keys: [],
    ssr_claims: [],
    ssr_class_to_claim: Map([]),
    next_claim_id: 1,
    generation: 1,
    unscoped_mount_rejections: 0,
  }
}

///|
/// Creates an isolated `StyleManager` instance. When `target` is omitted,
/// dynamic `<style>` elements are lazily injected into `document.head`.
pub fn StyleManager::new(target? : @dom.DomElement) -> StyleManager {
  let explicit_target = match target {
    Some(el) => Some(StyleDomNode::Dom(el))
    None => None
  }
  StyleManager::new_with_ops(explicit_target, browser_dom_ops())
}

///|
let global_default_style_manager : StyleManager = StyleManager::new_with_ops(
  None,
  browser_dom_ops(),
)

///|
/// Returns the process-wide default `StyleManager` targeting `document.head`.
pub fn default_style_manager() -> StyleManager {
  global_default_style_manager
}

///|
fn resolve_manager(manager : StyleManager?) -> StyleManager {
  match manager {
    Some(m) => m
    None => global_default_style_manager
  }
}

///|
fn StyleManager::resolve_target(self : StyleManager) -> StyleDomNode? {
  match self.explicit_target {
    Some(t) => Some(t)
    None => (self.ops.resolve_default_target)()
  }
}

///|
fn StyleManager::record_unscoped_rejection(self : StyleManager) -> Unit {
  self.unscoped_mount_rejections = self.unscoped_mount_rejections + 1
}

///|
fn StyleManager::find_insert_index(
  self : StyleManager,
  entry : @core.StyleSheetEntry,
) -> Int32 {
  let mut lo : Int32 = 0
  let mut hi : Int32 = self.ordered_keys.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let mid_key = self.ordered_keys[mid]
    match self.entries.get(mid_key) {
      Some(other) =>
        if @style.compare_entries(other.entry, entry) < 0 {
          lo = mid + 1
        } else {
          hi = mid
        }
      None => lo = mid + 1
    }
  }
  lo
}

///|
fn StyleManager::remove_ordered_key(
  self : StyleManager,
  class_name : String,
) -> Unit {
  let len = self.ordered_keys.length()
  for i = 0; i < len; i = i + 1 {
    if self.ordered_keys[i] == class_name {
      ignore(self.ordered_keys.remove(i))
      return
    }
  }
}

///|
fn StyleManager::find_next_dynamic_node(
  self : StyleManager,
  start_idx : Int32,
  container : StyleDomNode,
) -> StyleDomNode? {
  let len = self.ordered_keys.length()
  for j = start_idx + 1; j < len; j = j + 1 {
    match self.entries.get(self.ordered_keys[j]) {
      Some(other) =>
        match other.dom_el {
          Some(el) => if (self.ops.parent_is)(el, container) { return Some(el) }
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
fn StyleManager::find_claim_by_id(
  self : StyleManager,
  claim_id : Int32,
) -> SsrStyleClaim? {
  for claim in self.ssr_claims {
    if claim.id == claim_id && !claim.removed {
      return Some(claim)
    }
  }
  None
}

///|
fn StyleManager::remove_claim_record(
  self : StyleManager,
  claim_id : Int32,
) -> Unit {
  let len = self.ssr_claims.length()
  for i = 0; i < len; i = i + 1 {
    if self.ssr_claims[i].id == claim_id {
      ignore(self.ssr_claims.remove(i))
      break
    }
  }
  self.rebuild_ssr_class_index()
}

///|
fn StyleManager::rebuild_ssr_class_index(self : StyleManager) -> Unit {
  self.ssr_class_to_claim.clear()
  for claim in self.ssr_claims {
    if !claim.removed {
      for cls in claim.classes {
        if !self.ssr_class_to_claim.contains(cls) {
          self.ssr_class_to_claim[cls] = claim.id
        }
      }
    }
  }
}

///|
fn StyleManager::has_any_active_dynamic_node(self : StyleManager) -> Bool {
  for key in self.ordered_keys {
    match self.entries.get(key) {
      Some(m) => if m.dom_el is Some(_) { return true }
      None => ()
    }
  }
  false
}

///|
fn StyleManager::claim_conflicts_with_dynamic_entry(
  self : StyleManager,
  claim : SsrStyleClaim,
  dynamic_entry : @core.StyleSheetEntry,
  container : StyleDomNode,
) -> Bool {
  if claim.removed || claim.active_count <= 0 {
    return false
  }
  // Condition (a): SSR <style> lives outside target_container (e.g. in <body>
  // or a Portal container), so its document order would override <head> styles.
  if !(self.ops.contains)(container, claim.el) {
    return true
  }
  // Condition (b): dynamic_entry must sort before at least one active entry
  // currently backed by this monolithic SSR <style> tag.
  for key in self.ordered_keys {
    match self.entries.get(key) {
      Some(m) =>
        match m.ssr_claim_id {
          Some(cid) if cid == claim.id =>
            if @style.compare_entries(dynamic_entry, m.entry) < 0 {
              return true
            }
          _ => ()
        }
      None => ()
    }
  }
  false
}

///|
/// Synchronously promotes all active entries owned by `claim_id` into ordered
/// individual `<style data-facet-style="...">` elements inside `target_container`,
/// and only afterwards removes the original `<style data-facet-ssr>` element.
fn StyleManager::promote_claim(self : StyleManager, claim_id : Int32) -> Unit {
  let claim = match self.find_claim_by_id(claim_id) {
    Some(c) => c
    None => return
  }
  claim.removed = true
  claim.active_count = 0
  self.remove_claim_record(claim_id)
  let target = self.resolve_target()
  let len = self.ordered_keys.length()
  for i = 0; i < len; i = i + 1 {
    let key = self.ordered_keys[i]
    match self.entries.get(key) {
      Some(m) =>
        match m.ssr_claim_id {
          Some(cid) if cid == claim_id => {
            m.ssr_claim_id = None
            match target {
              Some(container) =>
                if m.dom_el is None {
                  let el = (self.ops.create_style_el)(
                    container,
                    m.entry.class_name,
                    m.entry.css_text,
                  )
                  let ref_el = self.find_next_dynamic_node(i, container)
                  (self.ops.insert_before)(container, el, ref_el)
                  m.dom_el = Some(el)
                }
              None => ()
            }
          }
          _ => ()
        }
      None => ()
    }
  }
  (self.ops.remove)(claim.el)
}

///|
fn StyleManager::promote_conflicting_claims_for(
  self : StyleManager,
  new_entry : @core.StyleSheetEntry,
  container : StyleDomNode,
) -> Unit {
  let to_promote : Array[Int32] = []
  for claim in self.ssr_claims {
    if self.claim_conflicts_with_dynamic_entry(claim, new_entry, container) {
      to_promote.push(claim.id)
    }
  }
  for cid in to_promote {
    self.promote_claim(cid)
  }
}

///|
/// Acquires a reference-counted handle for `entry`.
///
/// - Empty `class_name` or empty `css_text` is a harmless no-op.
/// - Repeated acquires for the same `class_name` increment ref count with zero
///   duplicate `<style>` injection.
/// - If `class_name` is covered by a claimed `<style data-facet-ssr>`, attaches
///   without injecting a duplicate `<style>` (promoting on cascade conflict).
/// - Otherwise inserts a `<style data-facet-style="<class_name>">` into the
///   target container at its exact `@style.compare_entries` sorted position.
pub fn StyleManager::acquire(
  self : StyleManager,
  entry : @core.StyleSheetEntry,
) -> StyleHandle {
  if entry.class_name == "" || entry.css_text == "" {
    return StyleHandle::noop(class_name=entry.class_name)
  }
  let cls = entry.class_name
  // Case A: already active — increment ref count without DOM mutation.
  match self.entries.get(cls) {
    Some(managed) => {
      managed.ref_count = managed.ref_count + 1
      return {
        manager: Some(self),
        class_name: cls,
        generation: self.generation,
        released: false,
      }
    }
    None => ()
  }
  // Case B: covered by a live claimed SSR <style data-facet-ssr>.
  match self.ssr_class_to_claim.get(cls) {
    Some(claim_id) =>
      match self.find_claim_by_id(claim_id) {
        Some(claim) => {
          let idx = self.find_insert_index(entry)
          let managed : ManagedEntry = {
            entry,
            ref_count: 1,
            dom_el: None,
            ssr_claim_id: Some(claim.id),
          }
          self.entries[cls] = managed
          self.ordered_keys.insert(idx, cls)
          claim.active_count = claim.active_count + 1
          // Check whether pre-existing dynamic <style> nodes conflict with this SSR claim.
          if self.has_any_active_dynamic_node() {
            match self.resolve_target() {
              Some(container) => {
                let mut conflict = !(self.ops.contains)(container, claim.el)
                if !conflict {
                  for key in self.ordered_keys {
                    match self.entries.get(key) {
                      Some(other) =>
                        match other.dom_el {
                          Some(dyn_el) => {
                            let cmp = @style.compare_entries(other.entry, entry)
                            if (
                                cmp < 0 &&
                                !(self.ops.precedes_in_container)(
                                  container,
                                  dyn_el,
                                  claim.el,
                                )
                              ) ||
                              (
                                cmp > 0 &&
                                !(self.ops.precedes_in_container)(
                                  container,
                                  claim.el,
                                  dyn_el,
                                )
                              ) {
                              conflict = true
                              break
                            }
                          }
                          None => ()
                        }
                      None => ()
                    }
                  }
                }
                if conflict {
                  self.promote_claim(claim.id)
                }
              }
              None => ()
            }
          }
          return {
            manager: Some(self),
            class_name: cls,
            generation: self.generation,
            released: false,
          }
        }
        None => ()
      }
    None => ()
  }
  // Case C: new dynamic stylesheet rule.
  let target = self.resolve_target()
  match target {
    Some(container) => self.promote_conflicting_claims_for(entry, container)
    None => ()
  }
  let idx = self.find_insert_index(entry)
  let dom_el = match target {
    Some(container) => {
      let el = (self.ops.create_style_el)(container, cls, entry.css_text)
      let ref_el = self.find_next_dynamic_node(idx - 1, container)
      (self.ops.insert_before)(container, el, ref_el)
      Some(el)
    }
    None => None
  }
  let managed : ManagedEntry = {
    entry,
    ref_count: 1,
    dom_el,
    ssr_claim_id: None,
  }
  self.entries[cls] = managed
  self.ordered_keys.insert(idx, cls)
  {
    manager: Some(self),
    class_name: cls,
    generation: self.generation,
    released: false,
  }
}

///|
fn StyleManager::release_internal(
  self : StyleManager,
  class_name : String,
  handle_generation : Int32,
) -> Unit {
  if handle_generation != self.generation {
    return
  }
  match self.entries.get(class_name) {
    Some(managed) => {
      if managed.ref_count > 1 {
        managed.ref_count = managed.ref_count - 1
        return
      }
      // Last reference released: remove entry and clean up DOM / SSR claim.
      self.entries.remove(class_name)
      self.remove_ordered_key(class_name)
      match managed.dom_el {
        Some(el) => {
          managed.dom_el = None
          (self.ops.remove)(el)
        }
        None => ()
      }
      match managed.ssr_claim_id {
        Some(claim_id) => {
          managed.ssr_claim_id = None
          match self.find_claim_by_id(claim_id) {
            Some(claim) => {
              if claim.active_count > 0 {
                claim.active_count = claim.active_count - 1
              }
              if claim.handoff_completed && claim.active_count == 0 {
                claim.removed = true
                self.remove_claim_record(claim_id)
                (self.ops.remove)(claim.el)
              }
            }
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }
}

///|
/// Returns the current active reference count for `class_name` (`0` if absent).
pub fn StyleManager::ref_count(
  self : StyleManager,
  class_name : String,
) -> Int32 {
  match self.entries.get(class_name) {
    Some(m) => m.ref_count
    None => 0
  }
}

///|
/// Returns `true` if `class_name` currently has at least one active reference.
pub fn StyleManager::has_class(
  self : StyleManager,
  class_name : String,
) -> Bool {
  self.entries.contains(class_name)
}

///|
/// Returns a snapshot of currently active class names in deterministic
/// `@style.compare_entries` cascade order.
pub fn StyleManager::ordered_classes(self : StyleManager) -> Array[String] {
  self.ordered_keys.copy()
}

///|
/// Returns a live `StyleRetainedDiagnostics` snapshot for this manager.
pub fn StyleManager::diagnostics(
  self : StyleManager,
) -> StyleRetainedDiagnostics {
  let mut total_refs : Int32 = 0
  let mut active_dynamic : Int32 = 0
  for key in self.ordered_keys {
    match self.entries.get(key) {
      Some(m) => {
        total_refs = total_refs + m.ref_count
        if m.dom_el is Some(_) {
          active_dynamic = active_dynamic + 1
        }
      }
      None => ()
    }
  }
  let mut active_ssr : Int32 = 0
  for claim in self.ssr_claims {
    if !claim.removed {
      active_ssr = active_ssr + 1
    }
  }
  {
    active_entries: self.entries.length(),
    total_refs,
    active_dynamic_style_nodes: active_dynamic,
    active_ssr_style_nodes: active_ssr,
    claimed_ssr_classes: self.ssr_class_to_claim.length(),
    unscoped_mount_rejections: self.unscoped_mount_rejections,
  }
}

///|
fn StyleManager::claim_ssr_nodes(
  self : StyleManager,
  containers : Array[StyleDomNode],
) -> Int32 {
  if @core.is_ssr_mode() {
    return 0
  }
  let scan_list : Array[StyleDomNode] = []
  match self.resolve_target() {
    Some(t) => scan_list.push(t)
    None => ()
  }
  for c in containers {
    let mut dup = false
    for existing in scan_list {
      if (self.ops.same_el)(existing, c) {
        dup = true
        break
      }
    }
    if !dup {
      scan_list.push(c)
    }
  }
  let mut newly_claimed : Int32 = 0
  for container in scan_list {
    let found = (self.ops.query_ssr_styles)(container)
    for style_el in found {
      let mut already_claimed = false
      for existing in self.ssr_claims {
        if !existing.removed && (self.ops.same_el)(existing.el, style_el) {
          already_claimed = true
          break
        }
      }
      if already_claimed {
        continue
      }
      let css_text = (self.ops.text_content)(style_el)
      let classes = scan_ssr_style_classes(css_text)
      let id = self.next_claim_id
      self.next_claim_id = id + 1
      let claim : SsrStyleClaim = {
        id,
        el: style_el,
        classes,
        active_count: 0,
        handoff_completed: false,
        removed: false,
      }
      self.ssr_claims.push(claim)
      for cls in classes {
        if !self.ssr_class_to_claim.contains(cls) {
          self.ssr_class_to_claim[cls] = id
        }
      }
      newly_claimed = newly_claimed + 1
    }
  }
  newly_claimed
}

///|
/// Scans this manager's target container (default `document.head`) plus any
/// extra `containers` for unclaimed `<style data-facet-ssr>` elements and
/// registers their `axs-*` classes for zero-duplicate hydration claiming.
/// Returns the number of newly claimed `<style data-facet-ssr>` elements.
pub fn StyleManager::claim_ssr_styles(
  self : StyleManager,
  containers? : Array[@dom.DomElement],
) -> Int32 {
  let nodes : Array[StyleDomNode] = []
  match containers {
    Some(list) =>
      for el in list {
        nodes.push(StyleDomNode::Dom(el))
      }
    None => ()
  }
  self.claim_ssr_nodes(nodes)
}

///|
/// Completes SSR style handoff: marks all currently claimed `<style data-facet-ssr>`
/// elements as handed off and immediately removes any idle (`active_count == 0`)
/// SSR `<style>` elements from the DOM.
/// Returns the number of idle `<style data-facet-ssr>` elements removed.
pub fn StyleManager::finish_ssr_handoff(self : StyleManager) -> Int32 {
  let to_remove : Array[(Int32, StyleDomNode)] = []
  for claim in self.ssr_claims {
    if !claim.removed {
      claim.handoff_completed = true
      if claim.active_count == 0 {
        claim.removed = true
        to_remove.push((claim.id, claim.el))
      }
    }
  }
  for pair in to_remove {
    let (cid, el) = pair
    self.remove_claim_record(cid)
    (self.ops.remove)(el)
  }
  to_remove.length()
}

///|
/// Removes all managed dynamic `<style>` and tracked SSR `<style data-facet-ssr>`
/// nodes from the DOM, invalidates existing `StyleHandle`s, and resets all
/// internal state and diagnostic counters to zero.
pub fn StyleManager::clear(self : StyleManager) -> Unit {
  self.generation = self.generation + 1
  for key in self.ordered_keys {
    match self.entries.get(key) {
      Some(m) =>
        match m.dom_el {
          Some(el) => {
            m.dom_el = None
            (self.ops.remove)(el)
          }
          None => ()
        }
      None => ()
    }
  }
  for claim in self.ssr_claims {
    if !claim.removed {
      claim.removed = true
      (self.ops.remove)(claim.el)
    }
  }
  self.entries.clear()
  self.ordered_keys.clear()
  self.ssr_claims.clear()
  self.ssr_class_to_claim.clear()
  self.unscoped_mount_rejections = 0
}

///|
/// Returns the live `StyleRetainedDiagnostics` snapshot for `manager`
/// (or `default_style_manager()` when omitted).
pub fn get_style_diagnostics(
  manager? : StyleManager,
) -> StyleRetainedDiagnostics {
  resolve_manager(manager).diagnostics()
}

///|
/// Convenience top-level wrapper for `StyleManager::claim_ssr_styles`.
pub fn claim_ssr_styles(
  containers? : Array[@dom.DomElement],
  manager? : StyleManager,
) -> Int32 {
  resolve_manager(manager).claim_ssr_styles(containers?)
}

///|
/// Convenience top-level wrapper for `StyleManager::finish_ssr_handoff`.
pub fn finish_ssr_handoff(manager? : StyleManager) -> Int32 {
  resolve_manager(manager).finish_ssr_handoff()
}
