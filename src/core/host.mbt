///|
/// Flat, zero-`PathContext` Host interface governing a contiguous DOM interval
/// `[first_node() .. last_node()]`.
pub(open) trait Host {
  fn first_node(Self) -> @dom.DomNode
  fn last_node(Self) -> @dom.DomNode
  fn force_handle_element(Self) -> Bool
  fn destroy(Self, Bool) -> Unit
  fn detach_own_refs(Self) -> Unit = _
  fn has_lifecycle_cleanup(Self) -> Bool = _
}

///|
impl Host with fn detach_own_refs(_self) {
  ()
}

///|
impl Host with fn has_lifecycle_cleanup(_self) {
  false
}

///|
/// Returns `true` iff `first` equals `last`, both are already detached, or
/// `first` and `last` share the same parent and `last` is reachable from
/// `first` by walking `next_sibling`.
fn is_range_reachable(first : @dom.DomNode, last : @dom.DomNode) -> Bool {
  if first.same_node(last) {
    return true
  }
  match (first.parent_node(), last.parent_node()) {
    (Some(p1), Some(p2)) =>
      if p1.same_node(p2) {
        let mut cur = first.next_sibling()
        while cur is Some(n) {
          if n.same_node(last) {
            return true
          }
          cur = n.next_sibling()
        }
        false
      } else {
        false
      }
    (None, None) => true
    _ => false
  }
}

///|
fn safe_delete_range(first : @dom.DomNode, last : @dom.DomNode) -> Unit {
  if first.same_node(last) {
    first.remove()
    return
  }
  match (first.parent_node(), last.parent_node()) {
    (Some(p1), Some(p2)) =>
      if p1.same_node(p2) {
        if is_range_reachable(first, last) {
          @dom.delete_node_range(first, last)
        } else {
          // Inverted range (`last` moved before `first`): Range.deleteContents()
          // would collapse and silently leave both endpoints as orphans.
          first.remove()
          last.remove()
        }
      } else {
        first.remove()
        last.remove()
      }
    (Some(_), None) => first.remove()
    (None, Some(_)) => last.remove()
    (None, None) => ()
  }
}

///|
fn insert_node_before_placeholder(
  node : @dom.DomNode,
  placeholder : @dom.DomNode,
) -> Unit {
  match placeholder.parent_node() {
    Some(parent) => parent.insert_before(node, Some(placeholder))
    None => ()
  }
}

// ---------------------------------------------------------------------------
// EmptyHost
// ---------------------------------------------------------------------------

///|
/// Flat Host representing an empty view (`<!--empty-->` comment anchor).
pub struct EmptyHost {
  priv empty_node : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn mount_empty_host(
  placeholder : @dom.DomNode,
  direct_empty_node : @dom.DomNode?,
) -> EmptyHost {
  let diag_epoch = track_host_created(HostKind::EmptyHost)
  match direct_empty_node {
    Some(node) =>
      { empty_node: node, placeholder: node, destroyed: false, diag_epoch, }
    None => {
      let empty_node = @dom.create_comment("empty").as_node()
      insert_node_before_placeholder(empty_node, placeholder)
      { empty_node, placeholder, destroyed: false, diag_epoch, }
    }
  }
}

///|
pub impl Host for EmptyHost with fn first_node(self) {
  self.empty_node
}

///|
pub impl Host for EmptyHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for EmptyHost with fn force_handle_element(_self) {
  false
}

///|
pub impl Host for EmptyHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::EmptyHost, self.diag_epoch)
  if !parent_handle {
    if !self.empty_node.same_node(self.placeholder) {
      self.empty_node.remove()
    }
    self.placeholder.remove()
  }
}

// ---------------------------------------------------------------------------
// PrimitiveHost
// ---------------------------------------------------------------------------

///|
/// Flat Host representing a static primitive text node (booleans normalize to `""`).
pub struct PrimitiveHost {
  priv text_node : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn mount_primitive_host(
  text : String,
  placeholder : @dom.DomNode,
) -> PrimitiveHost {
  let diag_epoch = track_host_created(HostKind::PrimitiveHost)
  let text_node = @dom.create_text_node(text).as_node()
  insert_node_before_placeholder(text_node, placeholder)
  { text_node, placeholder, destroyed: false, diag_epoch, }
}

///|
pub impl Host for PrimitiveHost with fn first_node(self) {
  self.text_node
}

///|
pub impl Host for PrimitiveHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for PrimitiveHost with fn force_handle_element(_self) {
  false
}

///|
pub impl Host for PrimitiveHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::PrimitiveHost, self.diag_epoch)
  if !parent_handle {
    self.text_node.remove()
    self.placeholder.remove()
  }
}

// ---------------------------------------------------------------------------
// AtomHost
// ---------------------------------------------------------------------------

///|
/// Flat Host binding an `AtomTextSource` (`Atom`, `Computed`, or reactive text
/// closure) directly to a `DomText` node.
///
/// - When mounted inside an element, reuses an optimistic `DomText` placeholder
///   (zero comment nodes).
/// - When mounted at a comment anchor (`<!--root-->`, `<!--array item-->`, etc.),
///   inserts a `DomText` node before the anchor and preserves the anchor in place.
/// - Creates zero `LightBindingEffect`s for `fixed_atom` or pure 0-dep closures.
pub struct AtomHost {
  priv element : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv binding : LightBindingEffect?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn bind_atom_text_source(
  rt : @delta.Runtime,
  source : AtomTextSource,
  apply : (String) -> Unit,
) -> LightBindingEffect? {
  match source {
    StrAtom(a) => LightBindingEffect::bind_atom(rt, a, apply)
    OptStrAtom(a) =>
      LightBindingEffect::bind_atom(rt, a, fn(v) {
        apply(@dom.normalize_optional_text(v))
      })
    StrComputed(c) => Some(LightBindingEffect::bind_computed(rt, c, apply))
    OptStrComputed(c) =>
      Some(
        LightBindingEffect::bind_computed(rt, c, fn(v) {
          apply(@dom.normalize_optional_text(v))
        }),
      )
    IntAtom(a) =>
      LightBindingEffect::bind_atom(rt, a, fn(v) { apply(v.to_string()) })
    IntComputed(c) =>
      Some(
        LightBindingEffect::bind_computed(rt, c, fn(v) { apply(v.to_string()) }),
      )
    BoolAtom(a) =>
      LightBindingEffect::bind_atom(rt, a, fn(v) {
        apply(@dom.normalize_bool_text(v))
      })
    BoolComputed(c) =>
      Some(
        LightBindingEffect::bind_computed(rt, c, fn(v) {
          apply(@dom.normalize_bool_text(v))
        }),
      )
    FnStr(f) => LightBindingEffect::bind_fn(rt, f, apply)
    FnOptStr(f) =>
      LightBindingEffect::bind_fn(rt, f, fn(v) {
        apply(@dom.normalize_optional_text(v))
      })
  }
}

///|
fn mount_atom_host(
  ctx : MountCtx,
  source : AtomTextSource,
  placeholder : @dom.DomNode,
  optimistic_text : @dom.DomText?,
) -> AtomHost {
  let diag_epoch = track_host_created(HostKind::AtomHost)
  let (text_node, element) = match optimistic_text {
    Some(t) => (t, t.as_node())
    None => {
      let t = @dom.create_text_node("")
      let n = t.as_node()
      insert_node_before_placeholder(n, placeholder)
      (t, n)
    }
  }
  let binding = bind_atom_text_source(ctx.rt, source, fn(s) {
    text_node.set_data(s)
  })
  { element, placeholder, binding, destroyed: false, diag_epoch, }
}

///|
pub impl Host for AtomHost with fn first_node(self) {
  self.element
}

///|
pub impl Host for AtomHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for AtomHost with fn force_handle_element(_self) {
  false
}

///|
pub impl Host for AtomHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::AtomHost, self.diag_epoch)
  match self.binding {
    Some(b) => b.dispose()
    None => ()
  }
  if !parent_handle {
    if !self.element.same_node(self.placeholder) {
      self.element.remove()
    }
    self.placeholder.remove()
  }
}

// ---------------------------------------------------------------------------
// StaticArrayHost
// ---------------------------------------------------------------------------

///|
priv enum FirstArrayChild {
  DirectNode(@dom.DomNode)
  ChildHost(&Host)
}

///|
/// Flat Host mounting a fixed-length array of heterogeneous `ViewNode`s.
/// Static text items attach directly; complex items receive `<!--array item-->` anchors.
/// Propagates `force_handle_element()` from any child host.
pub struct StaticArrayHost {
  priv placeholder : @dom.DomNode
  priv first_child : FirstArrayChild?
  priv child_hosts : Array[&Host]
  priv direct_nodes : Array[@dom.DomNode]?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn mount_static_array_host(
  ctx : MountCtx,
  items : Array[ViewNode],
  placeholder : @dom.DomNode,
) -> StaticArrayHost {
  let diag_epoch = track_host_created(HostKind::StaticArrayHost)
  let frag = @dom.create_document_fragment()
  let child_hosts : Array[&Host] = []
  let mut direct_nodes : Array[@dom.DomNode]? = None
  let mut first_child : FirstArrayChild? = None
  let mount_err = @dom.run_catching_abort(fn() {
    for item in items {
      if !ctx.gen.alive {
        break
      }
      match item {
        ViewNode::Text(s) => {
          let tn = @dom.create_text_node(s).as_node()
          frag.as_node().append_child(tn)
          match direct_nodes {
            Some(arr) => arr.push(tn)
            None => direct_nodes = Some([tn])
          }
          if first_child is None {
            first_child = Some(FirstArrayChild::DirectNode(tn))
          }
        }
        ViewNode::BoolText(b) => {
          let tn = @dom.create_text_node(@dom.normalize_bool_text(b)).as_node()
          frag.as_node().append_child(tn)
          match direct_nodes {
            Some(arr) => arr.push(tn)
            None => direct_nodes = Some([tn])
          }
          if first_child is None {
            first_child = Some(FirstArrayChild::DirectNode(tn))
          }
        }
        _ => {
          let item_ph = @dom.create_comment("array item").as_node()
          frag.as_node().append_child(item_ph)
          let h = mount_view(ctx, item, item_ph)
          child_hosts.push(h)
          if first_child is None {
            first_child = Some(FirstArrayChild::ChildHost(h))
          }
        }
      }
    }
  })
  match mount_err {
    Some(msg) => {
      for h in child_hosts {
        ignore(@dom.run_catching_abort(fn() { h.destroy(false) }))
      }
      match direct_nodes {
        Some(nodes) =>
          for n in nodes {
            n.remove()
          }
        None => ()
      }
      track_host_destroyed(HostKind::StaticArrayHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  insert_node_before_placeholder(frag.as_node(), placeholder)
  if ctx.gen.alive && placeholder.is_connected() {
    match @dom.run_catching_abort(fn() { ctx.gen.flush_attach_queue() }) {
      Some(msg) => {
        for h in child_hosts {
          ignore(@dom.run_catching_abort(fn() { h.destroy(false) }))
        }
        match direct_nodes {
          Some(nodes) =>
            for n in nodes {
              n.remove()
            }
          None => ()
        }
        track_host_destroyed(HostKind::StaticArrayHost, diag_epoch)
        abort(msg)
      }
      None => ()
    }
  }
  {
    placeholder,
    first_child,
    child_hosts,
    direct_nodes,
    destroyed: false,
    diag_epoch,
  }
}

///|
pub impl Host for StaticArrayHost with fn first_node(self) {
  match self.first_child {
    Some(DirectNode(n)) => n
    Some(ChildHost(h)) => h.first_node()
    None => self.placeholder
  }
}

///|
pub impl Host for StaticArrayHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for StaticArrayHost with fn force_handle_element(self) {
  for h in self.child_hosts {
    if h.force_handle_element() {
      return true
    }
  }
  false
}

///|
pub impl Host for StaticArrayHost with fn detach_own_refs(self) {
  for h in self.child_hosts {
    h.detach_own_refs()
  }
}

///|
pub impl Host for StaticArrayHost with fn has_lifecycle_cleanup(self) {
  for h in self.child_hosts {
    if h.has_lifecycle_cleanup() {
      return true
    }
  }
  false
}

///|
pub impl Host for StaticArrayHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::StaticArrayHost, self.diag_epoch)
  let mut unhandled_error : String? = None
  if !parent_handle {
    // Destroy each child host with `parent_handle = false` so child cleanups
    // run while their DOM is still connected AND each child removes its own
    // current DOM interval (even if cleanup mutated signals to replace first_node).
    for h in self.child_hosts {
      match @dom.run_catching_abort(fn() { h.destroy(false) }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    }
    match self.direct_nodes {
      Some(nodes) =>
        for n in nodes {
          n.remove()
        }
      None => ()
    }
    self.placeholder.remove()
  } else {
    for h in self.child_hosts {
      match
        @dom.run_catching_abort(fn() { h.destroy(!h.force_handle_element()) }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    }
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

// ---------------------------------------------------------------------------
// StaticHost (Element & Fragment materializer + helpers)
// ---------------------------------------------------------------------------

///|
priv struct BoundEventListener {
  el : @dom.DomElement
  event_name : String
  capture : Bool
  handle : @dom.EventListenerHandle
  diag_epoch : Int32
}

///|
priv struct AttachedElementRef {
  el : @dom.DomElement
  binding : ElementRefBinding
}

///|
/// Accumulator for lazy resource collection while materializing a `StaticHost`
/// subtree (allocates zero arrays for purely static subtrees).
priv struct StaticResourceCollector {
  mut bindings : Array[LightBindingEffect]?
  mut listeners : Array[BoundEventListener]?
  mut child_hosts : Array[&Host]?
  mut refs : Array[AttachedElementRef]?
}

///|
fn StaticResourceCollector::new() -> StaticResourceCollector {
  { bindings: None, listeners: None, child_hosts: None, refs: None, }
}

///|
/// Releases all bindings, DOM listeners, child hosts, and refs accumulated so
/// far when an uncaught `abort` interrupts element/fragment materialization
/// before the enclosing `StaticHost` / `CompactElementHost` is constructed.
fn StaticResourceCollector::cleanup_on_abort(
  self : StaticResourceCollector,
) -> Unit {
  match self.bindings {
    Some(bindings) => {
      self.bindings = None
      for b in bindings {
        ignore(@dom.run_catching_abort(fn() { b.dispose() }))
      }
    }
    None => ()
  }
  match self.listeners {
    Some(listeners) => {
      self.listeners = None
      for l in listeners {
        l.el.remove_event_listener(l.event_name, l.capture, l.handle)
        track_dom_listener_destroyed(l.diag_epoch)
      }
    }
    None => ()
  }
  match self.child_hosts {
    Some(hosts) => {
      self.child_hosts = None
      for h in hosts {
        ignore(@dom.run_catching_abort(fn() { h.destroy(false) }))
      }
    }
    None => ()
  }
  match self.refs {
    Some(refs) => {
      self.refs = None
      for r in refs {
        detach_element_ref(r)
      }
    }
    None => ()
  }
}

///|
fn StaticResourceCollector::add_binding(
  self : StaticResourceCollector,
  b : LightBindingEffect?,
) -> Unit {
  match b {
    Some(eff) =>
      match self.bindings {
        Some(arr) => arr.push(eff)
        None => self.bindings = Some([eff])
      }
    None => ()
  }
}

///|
fn StaticResourceCollector::add_listener(
  self : StaticResourceCollector,
  l : BoundEventListener,
) -> Unit {
  match self.listeners {
    Some(arr) => arr.push(l)
    None => self.listeners = Some([l])
  }
}

///|
fn StaticResourceCollector::add_child_host(
  self : StaticResourceCollector,
  h : &Host,
) -> Unit {
  match self.child_hosts {
    Some(arr) => arr.push(h)
    None => self.child_hosts = Some([h])
  }
}

///|
fn StaticResourceCollector::add_ref(
  self : StaticResourceCollector,
  r : AttachedElementRef,
) -> Unit {
  match self.refs {
    Some(arr) => arr.push(r)
    None => self.refs = Some([r])
  }
}

///|
/// Composes static base classes, reactive class strings, and reactive toggle
/// classes into independent slots so updates never clobber sibling slots.
priv struct ClassComposer {
  static_tokens : Array[String]
  dynamic_slots : Array[String]
  toggle_names : Array[String]
  toggle_values : Array[Bool]
  mut ready : Bool
}

///|
fn ClassComposer::compose(self : ClassComposer) -> String {
  let parts : Array[String] = []
  for s in self.static_tokens {
    if s != "" {
      parts.push(s)
    }
  }
  for s in self.dynamic_slots {
    if s != "" {
      parts.push(s)
    }
  }
  let tlen = self.toggle_names.length()
  for i = 0; i < tlen; i = i + 1 {
    if self.toggle_values[i] && self.toggle_names[i] != "" {
      parts.push(self.toggle_names[i])
    }
  }
  let plen = parts.length()
  if plen == 0 {
    return ""
  }
  if plen == 1 {
    return parts[0]
  }
  let buf = StringBuilder()
  for i = 0; i < plen; i = i + 1 {
    if i > 0 {
      buf.write_char(' ')
    }
    buf.write_string(parts[i])
  }
  buf.to_string()
}

///|
fn ClassComposer::flush(
  self : ClassComposer,
  el : @dom.DomElement,
  is_svg : Bool,
) -> Unit {
  if !self.ready {
    return
  }
  el.set_class_name(self.compose(), is_svg)
}

///|
fn is_reactive_class_binding(cb : ClassBinding) -> Bool {
  match cb {
    StaticClass(_) => false
    _ => true
  }
}

///|
fn is_reactive_attr_class_binding(ab : AttrBinding) -> Bool {
  match ab {
    RxStr(n, _)
    | RxStrComputed(n, _)
    | RxOptStr(n, _)
    | RxOptStrComputed(n, _)
    | RxStrFn(n, _) => @dom.is_class_attr(n)
    _ => false
  }
}

///|
fn is_reactive_style_sheet_binding(sb : StyleSheetBinding) -> Bool {
  match sb {
    Static(_) => false
    _ => true
  }
}

///|
fn style_sheet_opt_class(opt : StyleSheetEntry?) -> String {
  match opt {
    Some(entry) => entry.class_name
    None => ""
  }
}

///|
fn apply_element_classes(
  ctx : MountCtx,
  el : @dom.DomElement,
  is_svg : Bool,
  classes : Array[ClassBinding],
  style_sheets : Array[StyleSheetBinding],
  attrs : Array[AttrBinding],
  collector : StaticResourceCollector,
  adapter : &HydrateAdapter?,
) -> Bool {
  // Returns `true` if class attributes in `attrs` were folded into class composition.
  if classes.is_empty() && style_sheets.is_empty() {
    return false
  }
  let mut has_reactive = false
  for cb in classes {
    if is_reactive_class_binding(cb) {
      has_reactive = true
      break
    }
  }
  if !has_reactive {
    for sb in style_sheets {
      if is_reactive_style_sheet_binding(sb) {
        has_reactive = true
        break
      }
    }
  }
  if !has_reactive {
    for ab in attrs {
      if is_reactive_attr_class_binding(ab) {
        has_reactive = true
        break
      }
    }
  }
  if !has_reactive {
    // Pure static hot path: zero ClassComposer, zero LightBindingEffect.
    let buf = StringBuilder()
    let mut first = true
    for cb in classes {
      match cb {
        StaticClass(s) =>
          if s != "" {
            if !first {
              buf.write_char(' ')
            }
            buf.write_string(s)
            first = false
          }
        _ => ()
      }
    }
    for sb in style_sheets {
      match sb {
        Static(entry) =>
          if entry.class_name != "" {
            if !first {
              buf.write_char(' ')
            }
            buf.write_string(entry.class_name)
            first = false
          }
        _ => ()
      }
    }
    for ab in attrs {
      match ab {
        StaticStr(n, v) =>
          if @dom.is_class_attr(n) && v != "" {
            if !first {
              buf.write_char(' ')
            }
            buf.write_string(v)
            first = false
          }
        StaticOptStr(n, Some(v)) =>
          if @dom.is_class_attr(n) && v != "" {
            if !first {
              buf.write_char(' ')
            }
            buf.write_string(v)
            first = false
          }
        _ => ()
      }
    }
    let composed = buf.to_string()
    match adapter {
      Some(ad) => ad.verify_static_class(el, composed, is_svg)
      None => ()
    }
    el.set_class_name(composed, is_svg)
    return true
  }
  let composer : ClassComposer = {
    static_tokens: [],
    dynamic_slots: [],
    toggle_names: [],
    toggle_values: [],
    ready: false,
  }
  for cb in classes {
    match cb {
      StaticClass(s) => if s != "" { composer.static_tokens.push(s) }
      RxClassAtom(a) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            composer.dynamic_slots[slot] = v
            composer.flush(el, is_svg)
          }),
        )
      }
      RxClassOptAtom(a) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            composer.dynamic_slots[slot] = @dom.normalize_optional_text(v)
            composer.flush(el, is_svg)
          }),
        )
      }
      RxClassComputed(c) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              composer.dynamic_slots[slot] = v
              composer.flush(el, is_svg)
            }),
          ),
        )
      }
      RxClassFn(f) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
            composer.dynamic_slots[slot] = v
            composer.flush(el, is_svg)
          }),
        )
      }
      RxClassToggle(name, a) => {
        let idx = composer.toggle_names.length()
        composer.toggle_names.push(name)
        composer.toggle_values.push(false)
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(flag) {
            composer.toggle_values[idx] = flag
            composer.flush(el, is_svg)
          }),
        )
      }
      RxClassToggleComputed(name, c) => {
        let idx = composer.toggle_names.length()
        composer.toggle_names.push(name)
        composer.toggle_values.push(false)
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(flag) {
              composer.toggle_values[idx] = flag
              composer.flush(el, is_svg)
            }),
          ),
        )
      }
      RxClassToggleFn(name, f) => {
        let idx = composer.toggle_names.length()
        composer.toggle_names.push(name)
        composer.toggle_values.push(false)
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(flag) {
            composer.toggle_values[idx] = flag
            composer.flush(el, is_svg)
          }),
        )
      }
    }
  }
  for sb in style_sheets {
    match sb {
      Static(entry) =>
        if entry.class_name != "" {
          composer.static_tokens.push(entry.class_name)
        }
      RxAtom(a) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(opt) {
            composer.dynamic_slots[slot] = style_sheet_opt_class(opt)
            composer.flush(el, is_svg)
          }),
        )
      }
      RxComputed(c) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(opt) {
              composer.dynamic_slots[slot] = style_sheet_opt_class(opt)
              composer.flush(el, is_svg)
            }),
          ),
        )
      }
      RxFn(f) => {
        let slot = composer.dynamic_slots.length()
        composer.dynamic_slots.push("")
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(opt) {
            composer.dynamic_slots[slot] = style_sheet_opt_class(opt)
            composer.flush(el, is_svg)
          }),
        )
      }
    }
  }
  // Fold any class/className attrs into the composer as well so they never clobber toggles.
  for ab in attrs {
    match ab {
      StaticStr(n, v) =>
        if @dom.is_class_attr(n) && v != "" {
          composer.static_tokens.push(v)
        }
      StaticOptStr(n, Some(v)) =>
        if @dom.is_class_attr(n) && v != "" {
          composer.static_tokens.push(v)
        }
      RxStr(n, a) =>
        if @dom.is_class_attr(n) {
          let slot = composer.dynamic_slots.length()
          composer.dynamic_slots.push("")
          collector.add_binding(
            LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
              composer.dynamic_slots[slot] = v
              composer.flush(el, is_svg)
            }),
          )
        }
      RxStrComputed(n, c) =>
        if @dom.is_class_attr(n) {
          let slot = composer.dynamic_slots.length()
          composer.dynamic_slots.push("")
          collector.add_binding(
            Some(
              LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
                composer.dynamic_slots[slot] = v
                composer.flush(el, is_svg)
              }),
            ),
          )
        }
      RxOptStr(n, a) =>
        if @dom.is_class_attr(n) {
          let slot = composer.dynamic_slots.length()
          composer.dynamic_slots.push("")
          collector.add_binding(
            LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
              composer.dynamic_slots[slot] = @dom.normalize_optional_text(v)
              composer.flush(el, is_svg)
            }),
          )
        }
      RxOptStrComputed(n, c) =>
        if @dom.is_class_attr(n) {
          let slot = composer.dynamic_slots.length()
          composer.dynamic_slots.push("")
          collector.add_binding(
            Some(
              LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
                composer.dynamic_slots[slot] = @dom.normalize_optional_text(v)
                composer.flush(el, is_svg)
              }),
            ),
          )
        }
      RxStrFn(n, f) =>
        if @dom.is_class_attr(n) {
          let slot = composer.dynamic_slots.length()
          composer.dynamic_slots.push("")
          collector.add_binding(
            LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
              composer.dynamic_slots[slot] = @dom.normalize_optional_text(v)
              composer.flush(el, is_svg)
            }),
          )
        }
      _ => ()
    }
  }
  composer.ready = true
  composer.flush(el, is_svg)
  true
}

///|
fn apply_element_attrs(
  ctx : MountCtx,
  el : @dom.DomElement,
  bp : ElementBlueprint,
  skip_class_attrs : Bool,
  collector : StaticResourceCollector,
  adapter : &HydrateAdapter?,
) -> Unit {
  let is_svg = bp.is_svg
  let attrs = bp.attrs
  match adapter {
    Some(ad) => {
      // Verify effective (non-shadowed) static attributes against pre-hydration
      // SSR DOM BEFORE any attribute/property mutation runs, using the single
      // source of truth `ElementBlueprint::is_static_attr_shadowed`.
      let is_controlled_option = ctx.in_controlled_select &&
        !is_svg &&
        ascii_lower_tag(bp.tag) == "option"
      let alen = attrs.length()
      for i = 0; i < alen; i = i + 1 {
        if bp.is_static_attr_shadowed(i) {
          continue
        }
        let attr_name = attr_binding_name(attrs[i])
        if skip_class_attrs && @dom.is_class_attr(attr_name) {
          continue
        }
        if is_controlled_option &&
          canonical_attr_key(attr_name, is_svg) == "selected" {
          continue
        }
        match attrs[i] {
          StaticStr(name, v) => ad.verify_static_attr(el, name, Some(v), is_svg)
          StaticOptStr(name, v) => ad.verify_static_attr(el, name, v, is_svg)
          StaticBool(name, v) => ad.verify_static_bool_attr(el, name, v, is_svg)
          _ => ()
        }
      }
    }
    None => ()
  }
  for ab in attrs {
    match ab {
      StaticStr(name, v) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        if adapter is Some(_) &&
          !is_svg &&
          name == "dangerouslySetInnerHTML" &&
          el.inner_html() == v {
          continue
        }
        el.set_smart_attribute(name, Some(v), is_svg)
      }
      StaticOptStr(name, v) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        if adapter is Some(_) &&
          !is_svg &&
          name == "dangerouslySetInnerHTML" &&
          el.inner_html() == @dom.normalize_optional_text(v) {
          continue
        }
        el.set_smart_attribute(name, v, is_svg)
      }
      StaticBool(name, v) => el.set_bool_attribute(name, v, is_svg)
      RxStr(name, a) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_smart_attribute(name, Some(v), is_svg)
          }),
        )
      }
      RxStrComputed(name, c) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_smart_attribute(name, Some(v), is_svg)
            }),
          ),
        )
      }
      RxOptStr(name, a) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_smart_attribute(name, v, is_svg)
          }),
        )
      }
      RxOptStrComputed(name, c) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_smart_attribute(name, v, is_svg)
            }),
          ),
        )
      }
      RxStrFn(name, f) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
            el.set_smart_attribute(name, v, is_svg)
          }),
        )
      }
      RxBool(name, a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_bool_attribute(name, v, is_svg)
          }),
        )
      RxBoolComputed(name, c) =>
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_bool_attribute(name, v, is_svg)
            }),
          ),
        )
      RxBoolFn(name, f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
            el.set_bool_attribute(name, v, is_svg)
          }),
        )
    }
  }
}

///|
fn make_style_map_updater(
  el : @dom.DomElement,
) -> (Array[(String, String)]) -> Unit {
  let prev_keys : Array[String] = []
  fn(entries : Array[(String, String)]) {
    let next_set : Map[String, Bool] = Map([])
    for pair in entries {
      let (k, _) = pair
      next_set[@dom.camel_to_kebab_css_prop(k)] = true
    }
    for old_k in prev_keys {
      if !next_set.contains(old_k) {
        el.set_style_property(old_k, "")
      }
    }
    prev_keys.clear()
    for pair in entries {
      let (k, v) = pair
      let kebab = @dom.camel_to_kebab_css_prop(k)
      el.set_style_property(kebab, v)
      if v != "" {
        prev_keys.push(kebab)
      }
    }
  }
}

///|
fn apply_element_styles(
  ctx : MountCtx,
  el : @dom.DomElement,
  styles : Array[StyleBinding],
  collector : StaticResourceCollector,
) -> Unit {
  for sb in styles {
    match sb {
      StaticProp(prop, value) => el.set_style_property(prop, value)
      StaticCssText(css_text) => el.set_style_css_text(css_text)
      RxPropAtom(prop, a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_style_property(prop, v)
          }),
        )
      RxPropOptAtom(prop, a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_style_property(prop, @dom.normalize_optional_text(v))
          }),
        )
      RxPropComputed(prop, c) =>
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_style_property(prop, v)
            }),
          ),
        )
      RxPropFn(prop, f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
            el.set_style_property(prop, @dom.normalize_optional_text(v))
          }),
        )
      RxStyleMapAtom(a) => {
        let updater = make_style_map_updater(el)
        collector.add_binding(LightBindingEffect::bind_atom(ctx.rt, a, updater))
      }
      RxStyleMapFn(f) => {
        let updater = make_style_map_updater(el)
        collector.add_binding(LightBindingEffect::bind_fn(ctx.rt, f, updater))
      }
      RxCssTextAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_style_css_text(v)
          }),
        )
      RxCssTextFn(f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) {
            el.set_style_css_text(v)
          }),
        )
    }
  }
}

///|
fn apply_element_form_bindings(
  ctx : MountCtx,
  el : @dom.DomElement,
  form_bindings : Array[FormBinding],
  collector : StaticResourceCollector,
) -> Unit {
  for fb in form_bindings {
    match fb {
      StaticValue(v) => el.set_input_value(v)
      RxValueAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_input_value(Some(v))
          }),
        )
      RxValueOptAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) {
            el.set_input_value(v)
          }),
        )
      RxValueComputed(c) =>
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_input_value(Some(v))
            }),
          ),
        )
      RxValueFn(f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) { el.set_input_value(v) }),
        )
      StaticSelectValues(vals) => el.set_select_values(vals)
      RxSelectValuesAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(vals) {
            el.set_select_values(vals)
          }),
        )
      RxSelectValuesFn(f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(vals) {
            el.set_select_values(vals)
          }),
        )
      StaticChecked(v) => el.set_checked(v)
      RxCheckedAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) { el.set_checked(v) }),
        )
      RxCheckedComputed(c) =>
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_checked(v)
            }),
          ),
        )
      RxCheckedFn(f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) { el.set_checked(v) }),
        )
      StaticSelected(v) => el.set_selected(v)
      RxSelectedAtom(a) =>
        collector.add_binding(
          LightBindingEffect::bind_atom(ctx.rt, a, fn(v) { el.set_selected(v) }),
        )
      RxSelectedComputed(c) =>
        collector.add_binding(
          Some(
            LightBindingEffect::bind_computed(ctx.rt, c, fn(v) {
              el.set_selected(v)
            }),
          ),
        )
      RxSelectedFn(f) =>
        collector.add_binding(
          LightBindingEffect::bind_fn(ctx.rt, f, fn(v) { el.set_selected(v) }),
        )
    }
  }
}

///|
fn apply_element_events(
  el : @dom.DomElement,
  events : Array[EventBinding],
  collector : StaticResourceCollector,
) -> Unit {
  for ev in events {
    let handle = el.add_event_listener(
      ev.spec.event_name,
      ev.spec.capture,
      ev.handler,
    )
    let diag_epoch = track_dom_listener_created()
    collector.add_listener({
      el,
      event_name: ev.spec.event_name,
      capture: ev.spec.capture,
      handle,
      diag_epoch,
    })
  }
}

///|
fn materialize_element(
  ctx : MountCtx,
  bp : ElementBlueprint,
  collector : StaticResourceCollector,
) -> @dom.DomElement {
  let el = if bp.is_svg {
    @dom.create_svg_element(bp.tag)
  } else {
    @dom.create_element(bp.tag)
  }
  let skip_class_attrs = apply_element_classes(
    ctx,
    el,
    bp.is_svg,
    bp.classes,
    bp.style_sheets,
    bp.attrs,
    collector,
    None,
  )
  apply_element_attrs(ctx, el, bp, skip_class_attrs, collector, None)
  apply_element_styles(ctx, el, bp.styles, collector)
  apply_element_form_bindings(ctx, el, bp.form_bindings, collector)
  apply_element_events(el, bp.events, collector)
  for r in bp.refs {
    collector.add_ref({ el, binding: r, })
  }
  materialize_children_into(ctx, el.as_node(), bp.children, true, collector)
  el
}

///|
fn materialize_children_into(
  ctx : MountCtx,
  parent : @dom.DomNode,
  children : Array[ViewNode],
  is_element_parent : Bool,
  collector : StaticResourceCollector,
) -> Unit {
  for child in children {
    if !ctx.gen.alive {
      break
    }
    match child {
      ViewNode::Text(s) =>
        parent.append_child(@dom.create_text_node(s).as_node())
      ViewNode::BoolText(b) =>
        parent.append_child(
          @dom.create_text_node(@dom.normalize_bool_text(b)).as_node(),
        )
      ViewNode::Element(child_bp) => {
        let child_el = materialize_element(ctx, child_bp, collector)
        parent.append_child(child_el.as_node())
      }
      ViewNode::Fragment(grand_children) =>
        materialize_children_into(
          ctx, parent, grand_children, is_element_parent, collector,
        )
      ViewNode::Empty =>
        if is_element_parent {
          let empty_node = @dom.create_comment("empty").as_node()
          parent.append_child(empty_node)
          let h = mount_empty_host(empty_node, Some(empty_node))
          collector.add_child_host(h)
        } else {
          let ph = @dom.create_comment("unhandledChild").as_node()
          parent.append_child(ph)
          let h = mount_empty_host(ph, None)
          collector.add_child_host(h)
        }
      ViewNode::AtomText(source) =>
        if is_element_parent {
          // Optimistic DomText placeholder directly inside element: zero comment nodes!
          let text_ph = @dom.create_text_node("")
          parent.append_child(text_ph.as_node())
          let h = mount_atom_host(ctx, source, text_ph.as_node(), Some(text_ph))
          collector.add_child_host(h)
        } else {
          let ph = @dom.create_comment("unhandledChild").as_node()
          parent.append_child(ph)
          let h = mount_atom_host(ctx, source, ph, None)
          collector.add_child_host(h)
        }
      ViewNode::StaticArray(items) => {
        let ph = @dom.create_comment("unhandledChild").as_node()
        parent.append_child(ph)
        let h = mount_static_array_host(ctx, items, ph)
        collector.add_child_host(h)
      }
      ViewNode::Dynamic(render) =>
        if is_element_parent {
          // Optimistic DomText placeholder directly inside element: zero comment nodes on text fast path!
          let text_ph = @dom.create_text_node("")
          parent.append_child(text_ph.as_node())
          let h = mount_function_host(ctx, render, text_ph.as_node())
          collector.add_child_host(h)
        } else {
          let ph = @dom.create_comment("unhandledChild").as_node()
          parent.append_child(ph)
          let h = mount_function_host(ctx, render, ph)
          collector.add_child_host(h)
        }
      ViewNode::Component(comp_bp) => {
        let ph = @dom.create_comment("unhandledChild").as_node()
        parent.append_child(ph)
        let h = mount_component_host(ctx, comp_bp, ph)
        collector.add_child_host(h)
      }
      ViewNode::Reusable(handle) => {
        let ph = @dom.create_comment("unhandledChild").as_node()
        parent.append_child(ph)
        let h = mount_reusable_host(ctx, handle, ph)
        collector.add_child_host(h)
      }
      ViewNode::ContextProvider(cp_bp) => {
        let mut err_opt : String? = None
        push_context_frame(cp_bp.push, cp_bp.pop, fn(frame) {
          let child_ctx : MountCtx = {
            rt: ctx.rt,
            root: ctx.root,
            gen: ctx.gen,
            context_env: Some(frame),
            hydrate: ctx.hydrate,
            in_controlled_select: ctx.in_controlled_select,
          }
          err_opt = @dom.run_catching_abort(fn() {
            materialize_children_into(
              child_ctx,
              parent,
              [cp_bp.child],
              is_element_parent,
              collector,
            )
          })
        })
        match err_opt {
          Some(msg) => abort(msg)
          None => ()
        }
      }
      ViewNode::RxList(list_bp) => {
        let ph = @dom.create_comment("rx list").as_node()
        parent.append_child(ph)
        let h = mount_rx_list_host(ctx, list_bp, ph)
        collector.add_child_host(h)
      }
      ViewNode::Portal(portal_bp) =>
        if is_element_parent {
          let empty_node = @dom.create_comment("empty").as_node()
          parent.append_child(empty_node)
          let h = mount_portal_host(
            ctx,
            portal_bp,
            empty_node,
            Some(empty_node),
          )
          collector.add_child_host(h)
        } else {
          let ph = @dom.create_comment("unhandledChild").as_node()
          parent.append_child(ph)
          let h = mount_portal_host(ctx, portal_bp, ph, None)
          collector.add_child_host(h)
        }
    }
  }
}

///|
/// Flat Host representing a materialized HTML/SVG `Element` or `Fragment` subtree.
/// Lazily stores bindings, listeners, child hosts, and refs (`None` when unused).
pub struct StaticHost {
  priv first : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv fragment_nodes : Array[@dom.DomNode]?
  priv bindings : Array[LightBindingEffect]?
  priv listeners : Array[BoundEventListener]?
  priv child_hosts : Array[&Host]?
  priv refs : Array[AttachedElementRef]?
  priv mut refs_detached : Bool
  priv attach_cancels : Array[() -> Unit]?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn attach_element_ref(entry : AttachedElementRef) -> Unit {
  match entry.binding {
    Plain(r) => r.current = Some(entry.el)
    Reactive(r) => r.set(Some(entry.el))
  }
}

///|
fn detach_element_ref(entry : AttachedElementRef) -> Unit {
  match entry.binding {
    Plain(r) => r.current = None
    Reactive(r) => r.set(None)
  }
}

///|
fn schedule_element_refs(
  ctx : MountCtx,
  refs : Array[AttachedElementRef]?,
) -> Array[() -> Unit]? {
  if !ctx.gen.alive {
    return None
  }
  match refs {
    None => None
    Some(entries) => {
      let mut cancels : Array[() -> Unit]? = None
      for entry in entries {
        if !ctx.gen.alive {
          break
        }
        let node = entry.el.as_node()
        if ctx.hydrate is None && node.is_connected() {
          attach_element_ref(entry)
        } else {
          let gen = ctx.gen
          let cancel = gen.defer_until_attached(node, fn() {
            if gen.alive {
              attach_element_ref(entry)
            }
          })
          match cancels {
            Some(arr) => arr.push(cancel)
            None => cancels = Some([cancel])
          }
        }
      }
      cancels
    }
  }
}

///|
fn mount_static_element_host(
  ctx : MountCtx,
  bp : ElementBlueprint,
  placeholder : @dom.DomNode,
) -> StaticHost {
  let diag_epoch = track_host_created(HostKind::StaticHost)
  let collector = StaticResourceCollector::new()
  let mut el_opt : @dom.DomElement? = None
  let mat_err = @dom.run_catching_abort(fn() {
    el_opt = Some(materialize_element(ctx, bp, collector))
  })
  match mat_err {
    Some(msg) => {
      collector.cleanup_on_abort()
      track_host_destroyed(HostKind::StaticHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  let el = el_opt.unwrap()
  let first = el.as_node()
  insert_node_before_placeholder(first, placeholder)
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  let host : StaticHost = {
    first,
    placeholder,
    fragment_nodes: None,
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    refs_detached: false,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
  if placeholder.is_connected() {
    match @dom.run_catching_abort(fn() { ctx.gen.flush_attach_queue() }) {
      Some(msg) => {
        ignore(@dom.run_catching_abort(fn() { Host::destroy(host, true) }))
        first.remove()
        abort(msg)
      }
      None => ()
    }
  }
  host
}

///|
fn mount_static_fragment_host(
  ctx : MountCtx,
  children : Array[ViewNode],
  placeholder : @dom.DomNode,
) -> StaticHost {
  let diag_epoch = track_host_created(HostKind::StaticHost)
  let collector = StaticResourceCollector::new()
  let frag_start = @dom.create_comment("fragment start").as_node()
  let frag = @dom.create_document_fragment()
  frag.as_node().append_child(frag_start)
  let mat_err = @dom.run_catching_abort(fn() {
    materialize_children_into(ctx, frag.as_node(), children, false, collector)
  })
  match mat_err {
    Some(msg) => {
      collector.cleanup_on_abort()
      track_host_destroyed(HostKind::StaticHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  let frag_nodes = frag.as_node().child_nodes()
  insert_node_before_placeholder(frag.as_node(), placeholder)
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  let host : StaticHost = {
    first: frag_start,
    placeholder,
    fragment_nodes: Some(frag_nodes),
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    refs_detached: false,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
  if placeholder.is_connected() {
    match @dom.run_catching_abort(fn() { ctx.gen.flush_attach_queue() }) {
      Some(msg) => {
        ignore(@dom.run_catching_abort(fn() { Host::destroy(host, true) }))
        for n in frag_nodes {
          n.remove()
        }
        abort(msg)
      }
      None => ()
    }
  }
  host
}

///|
pub impl Host for StaticHost with fn first_node(self) {
  self.first
}

///|
pub impl Host for StaticHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for StaticHost with fn force_handle_element(self) {
  match self.child_hosts {
    Some(hosts) => {
      for h in hosts {
        if h.force_handle_element() {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
pub impl Host for StaticHost with fn detach_own_refs(self) {
  if !self.refs_detached {
    self.refs_detached = true
    match self.refs {
      Some(refs) =>
        for r in refs {
          detach_element_ref(r)
        }
      None => ()
    }
  }
  match self.child_hosts {
    Some(hosts) =>
      for h in hosts {
        h.detach_own_refs()
      }
    None => ()
  }
}

///|
pub impl Host for StaticHost with fn has_lifecycle_cleanup(self) {
  match self.child_hosts {
    Some(hosts) => {
      for h in hosts {
        if h.has_lifecycle_cleanup() {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
pub impl Host for StaticHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::StaticHost, self.diag_epoch)
  let mut unhandled_error : String? = None
  let range_ok = if !parent_handle {
    is_range_reachable(self.first, self.placeholder)
  } else {
    true
  }
  match self.attach_cancels {
    Some(cancels) =>
      for c in cancels {
        c()
      }
    None => ()
  }
  match self.bindings {
    Some(bindings) =>
      for b in bindings {
        match @dom.run_catching_abort(fn() { b.dispose() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    None => ()
  }
  match self.listeners {
    Some(listeners) =>
      for l in listeners {
        l.el.remove_event_listener(l.event_name, l.capture, l.handle)
        track_dom_listener_destroyed(l.diag_epoch)
      }
    None => ()
  }
  match self.child_hosts {
    Some(hosts) =>
      for h in hosts {
        let child_parent_handle = range_ok && !h.force_handle_element()
        match @dom.run_catching_abort(fn() { h.destroy(child_parent_handle) }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    None => ()
  }
  if !self.refs_detached {
    self.refs_detached = true
    match self.refs {
      Some(refs) =>
        for r in refs {
          detach_element_ref(r)
        }
      None => ()
    }
  }
  if !parent_handle {
    if range_ok {
      safe_delete_range(self.first, self.placeholder)
    } else {
      match self.fragment_nodes {
        Some(nodes) =>
          for n in nodes {
            n.remove()
          }
        None => ()
      }
      self.first.remove()
      self.placeholder.remove()
    }
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

// ---------------------------------------------------------------------------
// FunctionHost
// ---------------------------------------------------------------------------

///|
/// Flat Host driving a reactive `() -> ViewNode` closure.
///
/// - Primitive text fast path (`Text` / `BoolText`): reuses the same `DomText`
///   node in place (`same_node === true`) without rebuilding DOM nodes.
/// - Structural path: mounts the returned subtree under `rt.untrack` +
///   `rt.without_owner` at a `<!--computed node-->` child anchor, destroying
///   the previous subtree on branch switches.
/// - Initial evaluation runs inside an independent `OwnerScope` handed off to
///   `attach_probed_autorun_plain(..., initial_eval_scope~)` when dependencies
///   are non-empty; 0-dependency pure closures allocate zero `@delta` effects.
/// - Captures mount-time `ContextFrame?` and replays it on every recomputation.
/// - Propagates `force_handle_element()` from the active `inner_host`.
pub struct FunctionHost {
  priv rt : @delta.Runtime
  priv root : Root
  priv render_gen : RenderGeneration
  priv source : () -> ViewNode
  priv mut placeholder : @dom.DomNode
  priv context_env : ContextFrame?
  priv mut text_node : @dom.DomText?
  priv mut inner_host : &Host?
  priv mut effect_handle : @delta.EffectHandle?
  priv mut static_eval_scope : @delta.OwnerScope?
  priv mut diag_binding_epoch : Int32
  priv mut render_version : Int32
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn FunctionHost::is_dead(self : FunctionHost) -> Bool {
  self.destroyed || !self.render_gen.alive
}

///|
fn FunctionHost::destroy_inner_host(
  self : FunctionHost,
  parent_handle : Bool,
) -> Unit {
  match self.inner_host {
    Some(h) => {
      self.inner_host = None
      h.destroy(parent_handle && !h.force_handle_element())
    }
    None => ()
  }
}

///|
fn FunctionHost::apply_view(self : FunctionHost, view : ViewNode) -> Unit {
  if self.is_dead() {
    return
  }
  self.render_version = self.render_version + 1
  let ver = self.render_version
  match view {
    ViewNode::Text(s) => {
      match self.text_node {
        Some(t) => t.set_data(s)
        None => {
          self.destroy_inner_host(false)
          if self.is_dead() || self.render_version != ver {
            return
          }
          match self.placeholder.as_text() {
            Some(t) => {
              t.set_data(s)
              self.text_node = Some(t)
            }
            None => {
              let t = @dom.create_text_node(s)
              insert_node_before_placeholder(t.as_node(), self.placeholder)
              self.text_node = Some(t)
            }
          }
        }
      }
      return
    }
    ViewNode::BoolText(b) => {
      let s = @dom.normalize_bool_text(b)
      match self.text_node {
        Some(t) => t.set_data(s)
        None => {
          self.destroy_inner_host(false)
          if self.is_dead() || self.render_version != ver {
            return
          }
          match self.placeholder.as_text() {
            Some(t) => {
              t.set_data(s)
              self.text_node = Some(t)
            }
            None => {
              let t = @dom.create_text_node(s)
              insert_node_before_placeholder(t.as_node(), self.placeholder)
              self.text_node = Some(t)
            }
          }
        }
      }
      return
    }
    _ => ()
  }
  // Structural subtree path.
  match self.text_node {
    Some(t) => {
      if t.as_node().same_node(self.placeholder) {
        t.set_data("")
      } else {
        t.as_node().remove()
      }
      self.text_node = None
    }
    None => ()
  }
  self.destroy_inner_host(false)
  if self.is_dead() || self.render_version != ver {
    return
  }
  let child_ph = @dom.create_comment("computed node").as_node()
  insert_node_before_placeholder(child_ph, self.placeholder)
  let child_ctx : MountCtx = {
    rt: self.rt,
    root: self.root,
    gen: self.render_gen,
    context_env: self.context_env,
    hydrate: None,
    in_controlled_select: false,
  }
  let mut mounted_opt : &Host? = None
  let mount_err = @dom.run_catching_abort(fn() {
    mounted_opt = Some(mount_view(child_ctx, view, child_ph))
  })
  match mount_err {
    Some(msg) => {
      child_ph.remove()
      let full_msg = "FunctionHost mount error: " + msg
      if !self.root.dispatch_error(full_msg) {
        abort(full_msg)
      }
      return
    }
    None => ()
  }
  let mounted = mounted_opt.unwrap()
  if self.is_dead() || self.render_version != ver {
    mounted.destroy(false)
    return
  }
  self.inner_host = Some(mounted)
  if !self.is_dead() &&
    self.root.is_attached() &&
    self.placeholder.is_connected() {
    self.render_gen.flush_attach_queue()
  }
}

///|
fn FunctionHost::recompute(self : FunctionHost) -> Unit {
  if self.is_dead() {
    return
  }
  let mut unhandled_error : String? = None
  with_context_env(self.context_env, fn() {
    let mut next_view_opt : ViewNode? = None
    let eval_err = @dom.run_catching_abort(fn() {
      next_view_opt = Some((self.source)())
    })
    match eval_err {
      Some(msg) => {
        let full_msg = "FunctionHost recompute error: " + msg
        if !self.root.dispatch_error(full_msg) {
          unhandled_error = Some(full_msg)
        }
        return
      }
      None => ()
    }
    match next_view_opt {
      Some(next_view) =>
        self.rt.untrack(fn() {
          self.rt.without_owner(fn() {
            let apply_err = @dom.run_catching_abort(fn() {
              self.apply_view(next_view)
            })
            match apply_err {
              Some(msg) => {
                let full_msg = "FunctionHost apply_view error: " + msg
                if !self.root.dispatch_error(full_msg) {
                  unhandled_error = Some(full_msg)
                }
              }
              None => ()
            }
          })
        })
      None => ()
    }
  })
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

///|
fn mount_function_host(
  ctx : MountCtx,
  source : () -> ViewNode,
  placeholder : @dom.DomNode,
) -> FunctionHost {
  let diag_epoch = track_host_created(HostKind::FunctionHost)
  let eval_scope = ctx.rt.create_detached_scope()
  let deps : Array[@delta.SignalId] = []
  let mut initial_view_opt : ViewNode? = None
  ctx.rt.enter_dep_probe(deps)
  let eval_err = ctx.rt.with_scope(eval_scope, fn() {
    @dom.run_catching_abort(fn() { initial_view_opt = Some(source()) })
  })
  ctx.rt.exit_dep_probe()
  let host : FunctionHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    source,
    placeholder,
    context_env: ctx.context_env,
    text_node: None,
    inner_host: None,
    effect_handle: None,
    static_eval_scope: None,
    diag_binding_epoch: 0,
    render_version: 0,
    destroyed: false,
    diag_epoch,
  }
  match eval_err {
    Some(msg) => {
      let full_msg = "FunctionHost render error: " + msg
      if !ctx.root.dispatch_error(full_msg) {
        eval_scope.dispose()
        host.destroyed = true
        track_host_destroyed(HostKind::FunctionHost, diag_epoch)
        abort(full_msg)
      }
      if !host.is_dead() && !deps.is_empty() {
        let handle = ctx.rt.without_owner(fn() {
          ctx.rt.attach_probed_autorun_plain(
            initial_eval_scope=eval_scope,
            deps,
            fn() { host.recompute() },
          )
        })
        host.effect_handle = Some(handle)
        host.diag_binding_epoch = track_light_binding_created()
      } else {
        eval_scope.dispose()
      }
      return host
    }
    None => ()
  }
  let initial_view = initial_view_opt.unwrap()
  if host.is_dead() {
    eval_scope.dispose()
    return host
  }
  if !deps.is_empty() {
    let handle = ctx.rt.without_owner(fn() {
      ctx.rt.attach_probed_autorun_plain(initial_eval_scope=eval_scope, deps, fn() {
        host.recompute()
      })
    })
    host.effect_handle = Some(handle)
    host.diag_binding_epoch = track_light_binding_created()
  } else if ctx.rt.is_scope_empty(eval_scope.id()) {
    eval_scope.dispose()
  } else {
    host.static_eval_scope = Some(eval_scope)
  }
  let mut init_apply_unhandled : String? = None
  ctx.rt.untrack(fn() {
    ctx.rt.without_owner(fn() {
      match @dom.run_catching_abort(fn() { host.apply_view(initial_view) }) {
        Some(msg) => {
          let full_msg = "FunctionHost apply_view error: " + msg
          if !ctx.root.dispatch_error(full_msg) {
            init_apply_unhandled = Some(full_msg)
          }
        }
        None => ()
      }
    })
  })
  match init_apply_unhandled {
    Some(msg) => {
      ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
      abort(msg)
    }
    None => ()
  }
  host
}

///|
pub impl Host for FunctionHost with fn first_node(self) {
  match self.text_node {
    Some(t) => t.as_node()
    None =>
      match self.inner_host {
        Some(h) => h.first_node()
        None => self.placeholder
      }
  }
}

///|
pub impl Host for FunctionHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for FunctionHost with fn force_handle_element(self) {
  match self.inner_host {
    Some(h) => h.force_handle_element()
    None => false
  }
}

///|
pub impl Host for FunctionHost with fn detach_own_refs(self) {
  match self.inner_host {
    Some(h) => h.detach_own_refs()
    None => ()
  }
}

///|
pub impl Host for FunctionHost with fn has_lifecycle_cleanup(self) {
  if self.effect_handle is Some(_) || self.static_eval_scope is Some(_) {
    return true
  }
  match self.inner_host {
    Some(h) => h.has_lifecycle_cleanup()
    None => false
  }
}

///|
fn FunctionHost::dispose_reactive_tracking(self : FunctionHost) -> String? {
  let mut unhandled_error : String? = None
  match self.effect_handle {
    Some(h) => {
      self.effect_handle = None
      let dispose_err = @dom.run_catching_abort(fn() { h.dispose() })
      track_light_binding_destroyed(self.diag_binding_epoch)
      self.diag_binding_epoch = 0
      match dispose_err {
        Some(msg) => {
          let full_msg = "FunctionHost cleanup error: " + msg
          if !self.root.dispatch_error(full_msg) && unhandled_error is None {
            unhandled_error = Some(full_msg)
          }
        }
        None => ()
      }
    }
    None => ()
  }
  match self.static_eval_scope {
    Some(sc) => {
      self.static_eval_scope = None
      match @dom.run_catching_abort(fn() { sc.dispose() }) {
        Some(msg) => {
          let full_msg = "FunctionHost cleanup error: " + msg
          if !self.root.dispatch_error(full_msg) && unhandled_error is None {
            unhandled_error = Some(full_msg)
          }
        }
        None => ()
      }
    }
    None => ()
  }
  unhandled_error
}

///|
pub impl Host for FunctionHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::FunctionHost, self.diag_epoch)
  let mut unhandled_error = self.dispose_reactive_tracking()
  match
    @dom.run_catching_abort(fn() { self.destroy_inner_host(parent_handle) }) {
    Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
    None => ()
  }
  if !parent_handle {
    match self.text_node {
      Some(t) =>
        if !t.as_node().same_node(self.placeholder) {
          t.as_node().remove()
        }
      None => ()
    }
    self.text_node = None
    self.placeholder.remove()
  } else {
    self.text_node = None
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

// ---------------------------------------------------------------------------
// ComponentHost
// ---------------------------------------------------------------------------

///|
/// Flat Host executing a component function strictly once inside an independent
/// child `@delta.OwnerScope` with lazy lifecycle/expose containers and strict
/// destruction ordering:
///   layout_effect cleanups -> use_effect cleanups -> on_cleanup
///   -> detach_refs (expose_to + own element refs)
///   -> dispose component OwnerScope
///   -> destroy inner_host & remove DOM.
pub struct ComponentHost {
  priv rt : @delta.Runtime
  priv root : Root
  priv render_gen : RenderGeneration
  priv comp_scope : @delta.OwnerScope
  priv placeholder : @dom.DomNode
  priv mut inner_host : &Host?
  priv mut layout_effect_cleanups : Array[() -> Unit]?
  priv mut effect_cleanups : Array[() -> Unit]?
  priv mut cleanups : Array[() -> Unit]?
  priv mut detach_refs : Array[() -> Unit]?
  priv mut reusable_handles : Array[ReusableHandle]?
  priv mut attach_cancel : (() -> Unit)?
  priv mut destroyed : Bool
  priv diag_epoch : Int32
}

///|
fn ComponentHost::is_dead(self : ComponentHost) -> Bool {
  self.destroyed || !self.render_gen.alive
}

///|
fn ComponentHost::push_layout_cleanup(
  self : ComponentHost,
  cleanup : () -> Unit,
) -> Unit {
  if self.destroyed {
    let err = self.rt.without_owner(fn() {
      @dom.run_catching_abort(fn() { cleanup() })
    })
    match err {
      Some(msg) => {
        let full_msg = "ComponentHost layout_effect cleanup error: " + msg
        if !self.root.dispatch_error(full_msg) {
          abort(full_msg)
        }
      }
      None => ()
    }
    return
  }
  match self.layout_effect_cleanups {
    Some(arr) => arr.push(cleanup)
    None => self.layout_effect_cleanups = Some([cleanup])
  }
}

///|
fn ComponentHost::push_effect_cleanup(
  self : ComponentHost,
  cleanup : () -> Unit,
) -> Unit {
  if self.destroyed {
    let err = self.rt.without_owner(fn() {
      @dom.run_catching_abort(fn() { cleanup() })
    })
    match err {
      Some(msg) => {
        let full_msg = "ComponentHost use_effect cleanup error: " + msg
        if !self.root.dispatch_error(full_msg) {
          abort(full_msg)
        }
      }
      None => ()
    }
    return
  }
  match self.effect_cleanups {
    Some(arr) => arr.push(cleanup)
    None => self.effect_cleanups = Some([cleanup])
  }
}

///|
fn mount_component_host(
  ctx : MountCtx,
  bp : ComponentBlueprint,
  placeholder : @dom.DomNode,
) -> ComponentHost {
  let diag_epoch = track_host_created(HostKind::ComponentHost)
  let comp_scope = ctx.rt.create_detached_scope()
  let comp_ctx = ComponentCtx::new(ctx.rt, comp_scope)
  // Run-Once: execute component function strictly once under untracked comp_scope.
  // Innermost `run_catching_abort` ensures `with_scope`/`untrack`/outer `Context`
  // frames always unwind cleanly if the render function aborts.
  let mut body_view_opt : ViewNode? = None
  let render_err = ctx.rt.untrack(fn() {
    ctx.rt.with_scope(comp_scope, fn() {
      @dom.run_catching_abort(fn() {
        body_view_opt = Some((bp.render)(comp_ctx))
      })
    })
  })
  match render_err {
    Some(msg) => {
      // Do NOT commit effects, layout_effects, cleanups, or expose_to refs.
      match comp_ctx.reusable_handles {
        Some(handles) =>
          for handle in handles {
            handle.destroy()
          }
        None => ()
      }
      ignore(@dom.run_catching_abort(fn() { comp_scope.dispose() }))
      let full_msg = "ComponentHost(" + bp.name + ") render error: " + msg
      if !ctx.root.dispatch_error(full_msg) {
        track_host_destroyed(HostKind::ComponentHost, diag_epoch)
        abort(full_msg)
      }
      return {
        rt: ctx.rt,
        root: ctx.root,
        render_gen: ctx.gen,
        comp_scope,
        placeholder,
        inner_host: None,
        layout_effect_cleanups: None,
        effect_cleanups: None,
        cleanups: None,
        detach_refs: None,
        reusable_handles: None,
        attach_cancel: None,
        destroyed: false,
        diag_epoch,
      }
    }
    None => ()
  }
  let body_view = body_view_opt.unwrap()
  // Mount inner subtree at the shared placeholder outside comp_scope so child
  // Host-owned bindings & child ComponentHosts manage their own lifetimes cleanly.
  let mut inner_host : &Host? = None
  if ctx.gen.alive {
    let inner_err = ctx.rt.without_owner(fn() {
      @dom.run_catching_abort(fn() {
        inner_host = Some(mount_view(ctx, body_view, placeholder))
      })
    })
    match inner_err {
      Some(msg) => {
        match comp_ctx.reusable_handles {
          Some(handles) =>
            for handle in handles {
              handle.destroy()
            }
          None => ()
        }
        ignore(@dom.run_catching_abort(fn() { comp_scope.dispose() }))
        track_host_destroyed(HostKind::ComponentHost, diag_epoch)
        abort(msg)
      }
      None => ()
    }
  }
  let host : ComponentHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    comp_scope,
    placeholder,
    inner_host,
    layout_effect_cleanups: None,
    effect_cleanups: None,
    cleanups: comp_ctx.cleanups,
    detach_refs: comp_ctx.detach_refs,
    reusable_handles: comp_ctx.reusable_handles,
    attach_cancel: None,
    destroyed: false,
    diag_epoch,
  }
  // Run use_effect hooks (if any) under untracked comp_scope with innermost abort isolation.
  match comp_ctx.effects {
    Some(effs) => {
      let mut eff_unhandled : String? = None
      ctx.rt.untrack(fn() {
        ctx.rt.with_scope(comp_scope, fn() {
          for eff in effs {
            if host.is_dead() {
              break
            }
            let mut cleanup_opt : (() -> Unit)? = None
            let err = @dom.run_catching_abort(fn() { cleanup_opt = eff() })
            match err {
              Some(msg) => {
                let full_msg = "ComponentHost(" +
                  bp.name +
                  ") use_effect error: " +
                  msg
                if !host.root.dispatch_error(full_msg) && eff_unhandled is None {
                  eff_unhandled = Some(full_msg)
                }
              }
              None =>
                match cleanup_opt {
                  Some(c) => host.push_effect_cleanup(c)
                  None => ()
                }
            }
          }
        })
      })
      match eff_unhandled {
        Some(msg) => {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
          abort(msg)
        }
        None => ()
      }
    }
    None => ()
  }
  // Zero-allocation fast path: skip attach queue when neither expose_to nor use_layout_effect was used.
  let attach_refs = comp_ctx.attach_refs
  let layout_effects = comp_ctx.layout_effects
  if !host.is_dead() && (attach_refs is Some(_) || layout_effects is Some(_)) {
    let run_attach_and_layout = fn() {
      if host.is_dead() {
        return
      }
      host.attach_cancel = None
      match attach_refs {
        Some(refs) =>
          for f in refs {
            if host.is_dead() {
              return
            }
            f()
          }
        None => ()
      }
      match layout_effects {
        Some(leffs) => {
          let mut leff_unhandled : String? = None
          host.rt.untrack(fn() {
            host.rt.with_scope(host.comp_scope, fn() {
              for leff in leffs {
                if host.is_dead() {
                  break
                }
                let mut cleanup_opt : (() -> Unit)? = None
                let err = @dom.run_catching_abort(fn() { cleanup_opt = leff() })
                match err {
                  Some(msg) => {
                    let full_msg = "ComponentHost(" +
                      bp.name +
                      ") use_layout_effect error: " +
                      msg
                    if !host.root.dispatch_error(full_msg) &&
                      leff_unhandled is None {
                      leff_unhandled = Some(full_msg)
                    }
                  }
                  None =>
                    match cleanup_opt {
                      Some(c) => host.push_layout_cleanup(c)
                      None => ()
                    }
                }
              }
            })
          })
          match leff_unhandled {
            Some(msg) => abort(msg)
            None => ()
          }
        }
        None => ()
      }
    }
    if ctx.root.is_attached() && placeholder.is_connected() {
      match @dom.run_catching_abort(fn() { run_attach_and_layout() }) {
        Some(msg) => {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
          abort(msg)
        }
        None => ()
      }
    } else {
      let cancel = ctx.gen.defer_until_attached(
        placeholder, run_attach_and_layout,
      )
      host.attach_cancel = Some(cancel)
    }
  }
  host
}

///|
pub impl Host for ComponentHost with fn first_node(self) {
  match self.inner_host {
    Some(h) => h.first_node()
    None => self.placeholder
  }
}

///|
pub impl Host for ComponentHost with fn last_node(self) {
  self.placeholder
}

///|
pub impl Host for ComponentHost with fn force_handle_element(self) {
  match self.inner_host {
    Some(h) => h.force_handle_element()
    None => false
  }
}

///|
/// Stops parent `detach_own_refs` traversal at child component boundaries so
/// child components always run their own cleanups before their refs detach.
pub impl Host for ComponentHost with fn detach_own_refs(_self) {
  ()
}

///|
pub impl Host for ComponentHost with fn has_lifecycle_cleanup(_self) {
  true
}

///|
pub impl Host for ComponentHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::ComponentHost, self.diag_epoch)
  let mut unhandled_error : String? = None
  // 1. Cancel any pending deferred attach/layout_effect callback.
  match self.attach_cancel {
    Some(cancel) => {
      self.attach_cancel = None
      cancel()
    }
    None => ()
  }
  // 2. Run cleanups while DOM, refs, expose_to handles, and comp_scope are still alive.
  //    Each cleanup is isolated so a throw never skips sibling cleanups, detach_refs,
  //    comp_scope disposal, inner_host teardown, or reusable handle cleanup.
  match self.layout_effect_cleanups {
    Some(cleanups) => {
      self.layout_effect_cleanups = None
      for c in cleanups {
        match @dom.run_catching_abort(fn() { c() }) {
          Some(msg) => {
            let full_msg = "ComponentHost layout_effect cleanup error: " + msg
            if !self.root.dispatch_error(full_msg) && unhandled_error is None {
              unhandled_error = Some(full_msg)
            }
          }
          None => ()
        }
      }
    }
    None => ()
  }
  match self.effect_cleanups {
    Some(cleanups) => {
      self.effect_cleanups = None
      for c in cleanups {
        match @dom.run_catching_abort(fn() { c() }) {
          Some(msg) => {
            let full_msg = "ComponentHost use_effect cleanup error: " + msg
            if !self.root.dispatch_error(full_msg) && unhandled_error is None {
              unhandled_error = Some(full_msg)
            }
          }
          None => ()
        }
      }
    }
    None => ()
  }
  match self.cleanups {
    Some(cleanups) => {
      self.cleanups = None
      for c in cleanups {
        match @dom.run_catching_abort(fn() { c() }) {
          Some(msg) => {
            let full_msg = "ComponentHost on_cleanup error: " + msg
            if !self.root.dispatch_error(full_msg) && unhandled_error is None {
              unhandled_error = Some(full_msg)
            }
          }
          None => ()
        }
      }
    }
    None => ()
  }
  // 3. Detach component expose_to refs and own direct element refs BEFORE disposing comp_scope.
  match self.detach_refs {
    Some(refs) => {
      self.detach_refs = None
      for f in refs {
        f()
      }
    }
    None => ()
  }
  match self.inner_host {
    Some(h) => h.detach_own_refs()
    None => ()
  }
  // 4. Dispose component OwnerScope.
  match @dom.run_catching_abort(fn() { self.comp_scope.dispose() }) {
    Some(msg) => {
      let full_msg = "ComponentHost scope cleanup error: " + msg
      if !self.root.dispatch_error(full_msg) && unhandled_error is None {
        unhandled_error = Some(full_msg)
      }
    }
    None => ()
  }
  // 5. Destroy inner_host (destroys child components, bindings, listeners, and removes DOM).
  match self.inner_host {
    Some(h) => {
      self.inner_host = None
      match
        @dom.run_catching_abort(fn() {
          h.destroy(parent_handle && !h.force_handle_element())
        }) {
        Some(msg) => if unhandled_error is None { unhandled_error = Some(msg) }
        None => ()
      }
    }
    None => if !parent_handle { self.placeholder.remove() }
  }
  // 6. Permanently destroy all component-owned ReusableHandles (whether mounted or detached).
  match self.reusable_handles {
    Some(handles) => {
      self.reusable_handles = None
      for handle in handles {
        match @dom.run_catching_abort(fn() { handle.destroy() }) {
          Some(msg) =>
            if unhandled_error is None {
              unhandled_error = Some(msg)
            }
          None => ()
        }
      }
    }
    None => ()
  }
  match unhandled_error {
    Some(msg) => abort(msg)
    None => ()
  }
}

// ---------------------------------------------------------------------------
// Central ViewNode -> Host Dispatcher
// ---------------------------------------------------------------------------

///|
fn mount_view(
  ctx : MountCtx,
  view : ViewNode,
  placeholder : @dom.DomNode,
) -> &Host {
  if !ctx.gen.alive {
    return mount_empty_host(placeholder, None) as &Host
  }
  match view {
    ViewNode::Empty => mount_empty_host(placeholder, None) as &Host
    ViewNode::Text(s) => mount_primitive_host(s, placeholder) as &Host
    ViewNode::BoolText(b) =>
      mount_primitive_host(@dom.normalize_bool_text(b), placeholder) as &Host
    ViewNode::Element(bp) =>
      mount_static_element_host(ctx, bp, placeholder) as &Host
    ViewNode::Fragment(children) =>
      mount_static_fragment_host(ctx, children, placeholder) as &Host
    ViewNode::StaticArray(items) =>
      mount_static_array_host(ctx, items, placeholder) as &Host
    ViewNode::AtomText(source) =>
      mount_atom_host(ctx, source, placeholder, None) as &Host
    ViewNode::Dynamic(render) =>
      mount_function_host(ctx, render, placeholder) as &Host
    ViewNode::Component(comp_bp) =>
      mount_component_host(ctx, comp_bp, placeholder) as &Host
    ViewNode::Reusable(handle) => mount_reusable_host(ctx, handle, placeholder)
    ViewNode::ContextProvider(cp_bp) => {
      let mut mounted_opt : &Host? = None
      let mut err_opt : String? = None
      push_context_frame(cp_bp.push, cp_bp.pop, fn(frame) {
        let child_ctx : MountCtx = {
          rt: ctx.rt,
          root: ctx.root,
          gen: ctx.gen,
          context_env: Some(frame),
          hydrate: ctx.hydrate,
          in_controlled_select: ctx.in_controlled_select,
        }
        err_opt = @dom.run_catching_abort(fn() {
          mounted_opt = Some(mount_view(child_ctx, cp_bp.child, placeholder))
        })
      })
      match err_opt {
        Some(msg) => abort(msg)
        None => mounted_opt.unwrap()
      }
    }
    ViewNode::RxList(list_bp) =>
      mount_rx_list_host(ctx, list_bp, placeholder) as &Host
    ViewNode::Portal(portal_bp) =>
      mount_portal_host(ctx, portal_bp, placeholder, None) as &Host
  }
}

// ---------------------------------------------------------------------------
// Hydration Materializers (sharing all flat Hosts & RetainedDiagnostics)
// ---------------------------------------------------------------------------

///|
fn hydrate_element(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : ElementBlueprint,
  collector : StaticResourceCollector,
) -> @dom.DomElement {
  let expected_id = extract_static_id(bp.attrs)
  match adapter.claim_element(bp.tag, bp.is_svg, expected_id) {
    ClaimElementResult::Claimed(el) => {
      let skip_class_attrs = apply_element_classes(
        ctx,
        el,
        bp.is_svg,
        bp.classes,
        bp.style_sheets,
        bp.attrs,
        collector,
        Some(adapter),
      )
      apply_element_attrs(
        ctx,
        el,
        bp,
        skip_class_attrs,
        collector,
        Some(adapter),
      )
      apply_element_styles(ctx, el, bp.styles, collector)
      apply_element_form_bindings(ctx, el, bp.form_bindings, collector)
      apply_element_events(el, bp.events, collector)
      for r in bp.refs {
        collector.add_ref({ el, binding: r, })
      }
      let tag_lower = ascii_lower_tag(bp.tag)
      match bp.children_mode() {
        Void | InnerHtmlControlled | TextareaValueControlled => ()
        NormalChildren => {
          let child_in_ctrl_select = if !bp.is_svg && tag_lower == "select" {
            bp.is_controlled_select()
          } else if !bp.is_svg && tag_lower == "optgroup" {
            ctx.in_controlled_select
          } else {
            false
          }
          let child_ctx : MountCtx = if child_in_ctrl_select ==
            ctx.in_controlled_select {
            ctx
          } else {
            {
              rt: ctx.rt,
              root: ctx.root,
              gen: ctx.gen,
              context_env: ctx.context_env,
              hydrate: ctx.hydrate,
              in_controlled_select: child_in_ctrl_select,
            }
          }
          if !bp.is_svg &&
            tag_lower == "table" &&
            table_needs_tbody_wrap(bp.children) {
            if adapter.enter_table_tbody(el) {
              hydrate_children_into(
                child_ctx,
                adapter,
                bp.children,
                true,
                collector,
              )
              if ctx.gen.alive {
                adapter.exit_table_tbody()
              }
            } else {
              adapter.enter_element(el, bp.tag, bp.is_svg)
              hydrate_children_into(
                child_ctx,
                adapter,
                bp.children,
                true,
                collector,
              )
              if ctx.gen.alive {
                adapter.exit_element()
              }
            }
          } else {
            adapter.enter_element(el, bp.tag, bp.is_svg)
            hydrate_children_into(
              child_ctx,
              adapter,
              bp.children,
              true,
              collector,
            )
            if ctx.gen.alive {
              adapter.exit_element()
            }
          }
        }
      }
      if ctx.gen.alive && !bp.is_svg && tag_lower == "select" {
        el.replay_owner_select_value()
      }
      el
    }
    ClaimElementResult::FallbackInsertBefore(parent, ref_node) => {
      let csr_ctx : MountCtx = {
        rt: ctx.rt,
        root: ctx.root,
        gen: ctx.gen,
        context_env: ctx.context_env,
        hydrate: None,
        in_controlled_select: false,
      }
      let el = materialize_element(csr_ctx, bp, collector)
      if ctx.gen.alive {
        parent.insert_before(el.as_node(), ref_node)
      }
      el
    }
  }
}

///|
fn mount_unhandled_child_csr_fallback(
  ctx : MountCtx,
  parent : @dom.DomNode,
  ref_node : @dom.DomNode?,
  child : ViewNode,
  collector : StaticResourceCollector,
) -> Unit {
  let csr_ctx : MountCtx = {
    rt: ctx.rt,
    root: ctx.root,
    gen: ctx.gen,
    context_env: ctx.context_env,
    hydrate: None,
    in_controlled_select: ctx.in_controlled_select,
  }
  let frag = @dom.create_document_fragment()
  let ph = @dom.create_comment("unhandledChild").as_node()
  frag.as_node().append_child(ph)
  let h = mount_view(csr_ctx, child, ph)
  collector.add_child_host(h)
  if ctx.gen.alive {
    parent.insert_before(frag.as_node(), ref_node)
  }
}

///|
fn hydrate_children_into(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  children : Array[ViewNode],
  is_element_parent : Bool,
  collector : StaticResourceCollector,
) -> Unit {
  for child in children {
    if !ctx.gen.alive {
      break
    }
    match child {
      ViewNode::Text(s) => ignore(adapter.claim_text(s))
      ViewNode::BoolText(b) =>
        ignore(adapter.claim_text(@dom.normalize_bool_text(b)))
      ViewNode::Element(child_bp) =>
        ignore(hydrate_element(ctx, adapter, child_bp, collector))
      ViewNode::Fragment(grand_children) =>
        hydrate_children_into(
          ctx, adapter, grand_children, is_element_parent, collector,
        )
      ViewNode::Empty =>
        if is_element_parent {
          let empty_node = adapter.claim_comment("empty")
          let h = mount_empty_host(empty_node, Some(empty_node))
          collector.add_child_host(h)
        } else {
          match adapter.enter_slot("unhandledChild") {
            SlotEnter::FallbackCsr(parent, ref_node) =>
              mount_unhandled_child_csr_fallback(
                ctx, parent, ref_node, child, collector,
              )
            SlotEnter::Hydrate(mark) => {
              defer adapter.exit_slot(mark)
              let empty_node = adapter.claim_comment("empty")
              let ph = adapter.claim_comment("unhandledChild")
              let diag_epoch = track_host_created(HostKind::EmptyHost)
              let h : EmptyHost = {
                empty_node,
                placeholder: ph,
                destroyed: false,
                diag_epoch,
              }
              collector.add_child_host(h)
            }
          }
        }
      ViewNode::AtomText(source) =>
        if is_element_parent {
          let (h, _ph) = mount_atom_host_hydrate(ctx, adapter, source, None)
          collector.add_child_host(h)
        } else {
          match adapter.enter_slot("unhandledChild") {
            SlotEnter::FallbackCsr(parent, ref_node) =>
              mount_unhandled_child_csr_fallback(
                ctx, parent, ref_node, child, collector,
              )
            SlotEnter::Hydrate(mark) => {
              defer adapter.exit_slot(mark)
              let (h, _ph) = mount_atom_host_hydrate(
                ctx,
                adapter,
                source,
                Some("unhandledChild"),
              )
              collector.add_child_host(h)
            }
          }
        }
      ViewNode::StaticArray(items) =>
        match adapter.enter_slot("unhandledChild") {
          SlotEnter::FallbackCsr(parent, ref_node) =>
            mount_unhandled_child_csr_fallback(
              ctx, parent, ref_node, child, collector,
            )
          SlotEnter::Hydrate(mark) => {
            defer adapter.exit_slot(mark)
            let (h, _ph) = mount_static_array_host_hydrate(
              ctx, adapter, items, "unhandledChild",
            )
            collector.add_child_host(h)
          }
        }
      ViewNode::Dynamic(render) =>
        if is_element_parent {
          let (h, _ph) = mount_function_host_hydrate(ctx, adapter, render, None)
          collector.add_child_host(h)
        } else {
          match adapter.enter_slot("unhandledChild") {
            SlotEnter::FallbackCsr(parent, ref_node) =>
              mount_unhandled_child_csr_fallback(
                ctx, parent, ref_node, child, collector,
              )
            SlotEnter::Hydrate(mark) => {
              defer adapter.exit_slot(mark)
              let (h, _ph) = mount_function_host_hydrate(
                ctx,
                adapter,
                render,
                Some("unhandledChild"),
              )
              collector.add_child_host(h)
            }
          }
        }
      ViewNode::Component(comp_bp) =>
        match adapter.enter_slot("unhandledChild") {
          SlotEnter::FallbackCsr(parent, ref_node) =>
            mount_unhandled_child_csr_fallback(
              ctx, parent, ref_node, child, collector,
            )
          SlotEnter::Hydrate(mark) => {
            defer adapter.exit_slot(mark)
            let (h, _ph) = mount_component_host_hydrate(
              ctx, adapter, comp_bp, "unhandledChild",
            )
            collector.add_child_host(h)
          }
        }
      ViewNode::Reusable(handle) =>
        match adapter.enter_slot("unhandledChild") {
          SlotEnter::FallbackCsr(parent, ref_node) =>
            mount_unhandled_child_csr_fallback(
              ctx, parent, ref_node, child, collector,
            )
          SlotEnter::Hydrate(mark) => {
            defer adapter.exit_slot(mark)
            let (h, _ph) = mount_reusable_host_hydrate(
              ctx, adapter, handle, "unhandledChild",
            )
            collector.add_child_host(h)
          }
        }
      ViewNode::ContextProvider(cp_bp) => {
        let mut err_opt : String? = None
        push_context_frame(cp_bp.push, cp_bp.pop, fn(frame) {
          let child_ctx : MountCtx = {
            rt: ctx.rt,
            root: ctx.root,
            gen: ctx.gen,
            context_env: Some(frame),
            hydrate: ctx.hydrate,
            in_controlled_select: ctx.in_controlled_select,
          }
          err_opt = @dom.run_catching_abort(fn() {
            hydrate_children_into(
              child_ctx,
              adapter,
              [cp_bp.child],
              is_element_parent,
              collector,
            )
          })
        })
        match err_opt {
          Some(msg) => abort(msg)
          None => ()
        }
      }
      ViewNode::RxList(list_bp) => {
        let (h, _ph) = mount_rx_list_host_hydrate(
          ctx, adapter, list_bp, "rx list",
        )
        collector.add_child_host(h)
      }
      ViewNode::Portal(portal_bp) =>
        if is_element_parent {
          let (h, _ph) = mount_portal_host_hydrate(
            ctx,
            adapter,
            portal_bp,
            None,
          )
          collector.add_child_host(h)
        } else {
          match adapter.enter_slot("unhandledChild") {
            SlotEnter::FallbackCsr(parent, ref_node) => {
              let (h, _ph) = mount_portal_host_hydrate_fallback(
                ctx, adapter, portal_bp, parent, ref_node, "unhandledChild",
              )
              collector.add_child_host(h)
            }
            SlotEnter::Hydrate(mark) => {
              defer adapter.exit_slot(mark)
              let (h, _ph) = mount_portal_host_hydrate(
                ctx,
                adapter,
                portal_bp,
                Some("unhandledChild"),
              )
              collector.add_child_host(h)
            }
          }
        }
    }
  }
}

///|
fn mount_atom_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  source : AtomTextSource,
  anchor_label : String?,
) -> (AtomHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::AtomHost)
  let mut text_node_opt : @dom.DomText? = None
  let mut latest_text = ""
  let mut claiming = false
  let mut updated_during_claim = false
  let binding = bind_atom_text_source(ctx.rt, source, fn(s) {
    latest_text = s
    match text_node_opt {
      Some(t) => t.set_data(s)
      None => if claiming { updated_during_claim = true }
    }
  })
  if !ctx.gen.alive {
    let dead_ph = @dom.create_comment("dead").as_node()
    return (
      {
        element: dead_ph,
        placeholder: dead_ph,
        binding,
        destroyed: false,
        diag_epoch,
      },
      dead_ph,
    )
  }
  claiming = true
  let text_node = adapter.claim_text(latest_text)
  claiming = false
  text_node_opt = Some(text_node)
  if updated_during_claim {
    text_node.set_data(latest_text)
  }
  let element = text_node.as_node()
  let placeholder = match anchor_label {
    Some(lbl) => adapter.claim_comment(lbl)
    None => element
  }
  (
    { element, placeholder, binding, destroyed: false, diag_epoch, },
    placeholder,
  )
}

///|
fn mount_static_array_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  items : Array[ViewNode],
  anchor_label : String,
) -> (StaticArrayHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::StaticArrayHost)
  let child_hosts : Array[&Host] = []
  let mut direct_nodes : Array[@dom.DomNode]? = None
  let mut first_child : FirstArrayChild? = None
  let hyd_err = @dom.run_catching_abort(fn() {
    for item in items {
      if !ctx.gen.alive {
        break
      }
      match item {
        ViewNode::Text(s) => {
          let tn = adapter.claim_text(s).as_node()
          match direct_nodes {
            Some(arr) => arr.push(tn)
            None => direct_nodes = Some([tn])
          }
          if first_child is None {
            first_child = Some(FirstArrayChild::DirectNode(tn))
          }
        }
        ViewNode::BoolText(b) => {
          let tn = adapter.claim_text(@dom.normalize_bool_text(b)).as_node()
          match direct_nodes {
            Some(arr) => arr.push(tn)
            None => direct_nodes = Some([tn])
          }
          if first_child is None {
            first_child = Some(FirstArrayChild::DirectNode(tn))
          }
        }
        _ => {
          let h : &Host = match adapter.enter_slot("array item") {
            SlotEnter::FallbackCsr(parent, ref_node) => {
              let csr_ctx : MountCtx = {
                rt: ctx.rt,
                root: ctx.root,
                gen: ctx.gen,
                context_env: ctx.context_env,
                hydrate: None,
                in_controlled_select: ctx.in_controlled_select,
              }
              let frag = @dom.create_document_fragment()
              let item_ph = @dom.create_comment("array item").as_node()
              frag.as_node().append_child(item_ph)
              let mounted = mount_view(csr_ctx, item, item_ph)
              if ctx.gen.alive {
                parent.insert_before(frag.as_node(), ref_node)
              }
              mounted
            }
            SlotEnter::Hydrate(mark) => {
              defer adapter.exit_slot(mark)
              let mut mounted_opt : &Host? = None
              let slot_err = @dom.run_catching_abort(fn() {
                let (mounted, _ph) = mount_view_hydrate(
                  ctx, adapter, item, "array item",
                )
                mounted_opt = Some(mounted)
              })
              match slot_err {
                Some(msg) => {
                  adapter.exit_slot(mark)
                  abort(msg)
                }
                None => mounted_opt.unwrap()
              }
            }
          }
          child_hosts.push(h)
          if first_child is None {
            first_child = Some(FirstArrayChild::ChildHost(h))
          }
        }
      }
    }
  })
  match hyd_err {
    Some(msg) => {
      for h in child_hosts {
        ignore(@dom.run_catching_abort(fn() { h.destroy(false) }))
      }
      track_host_destroyed(HostKind::StaticArrayHost, diag_epoch)
      abort(msg)
    }
    None => ()
  }
  let placeholder = if ctx.gen.alive || adapter.is_at_comment(anchor_label) {
    adapter.claim_comment(anchor_label)
  } else {
    @dom.create_comment(anchor_label).as_node()
  }
  (
    {
      placeholder,
      first_child,
      child_hosts,
      direct_nodes,
      destroyed: false,
      diag_epoch,
    },
    placeholder,
  )
}

///|
fn mount_function_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  source : () -> ViewNode,
  anchor_label : String?,
) -> (FunctionHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::FunctionHost)
  let eval_scope = ctx.rt.create_detached_scope()
  let deps : Array[@delta.SignalId] = []
  let mut initial_view_opt : ViewNode? = None
  ctx.rt.enter_dep_probe(deps)
  let eval_err = ctx.rt.with_scope(eval_scope, fn() {
    @dom.run_catching_abort(fn() { initial_view_opt = Some(source()) })
  })
  ctx.rt.exit_dep_probe()
  let host : FunctionHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    source,
    placeholder: @dom.DomNode::null_handle(),
    context_env: ctx.context_env,
    text_node: None,
    inner_host: None,
    effect_handle: None,
    static_eval_scope: None,
    diag_binding_epoch: 0,
    render_version: 0,
    destroyed: false,
    diag_epoch,
  }
  match eval_err {
    Some(msg) => {
      let full_msg = "FunctionHost render error: " + msg
      if !ctx.root.dispatch_error(full_msg) {
        eval_scope.dispose()
        host.destroyed = true
        track_host_destroyed(HostKind::FunctionHost, diag_epoch)
        abort(full_msg)
      }
      if !host.is_dead() && !deps.is_empty() {
        let handle = ctx.rt.without_owner(fn() {
          ctx.rt.attach_probed_autorun_plain(
            initial_eval_scope=eval_scope,
            deps,
            fn() { host.recompute() },
          )
        })
        host.effect_handle = Some(handle)
        host.diag_binding_epoch = track_light_binding_created()
      } else {
        eval_scope.dispose()
      }
      let ph = match anchor_label {
        Some(lbl) => adapter.claim_comment(lbl)
        None => adapter.claim_text("").as_node()
      }
      host.placeholder = ph
      return (host, ph)
    }
    None => ()
  }
  let initial_view = initial_view_opt.unwrap()
  if host.is_dead() {
    eval_scope.dispose()
    let ph = @dom.create_comment("dead").as_node()
    host.placeholder = ph
    return (host, ph)
  }
  // Defer any synchronous re-entrant recomputations fired while claiming
  // initial_view and host.placeholder so we never access null_handle or
  // corrupt the hydration cursor for following siblings.
  let mut claiming = true
  let mut pending_recompute = false
  if !deps.is_empty() {
    let handle = ctx.rt.without_owner(fn() {
      ctx.rt.attach_probed_autorun_plain(initial_eval_scope=eval_scope, deps, fn() {
        if claiming {
          pending_recompute = true
        } else {
          host.recompute()
        }
      })
    })
    host.effect_handle = Some(handle)
    host.diag_binding_epoch = track_light_binding_created()
  } else if ctx.rt.is_scope_empty(eval_scope.id()) {
    eval_scope.dispose()
  } else {
    host.static_eval_scope = Some(eval_scope)
  }
  let ph : @dom.DomNode = match initial_view {
    ViewNode::Text(s) => {
      let t = adapter.claim_function_text(s, anchor_label)
      host.text_node = Some(t)
      match anchor_label {
        Some(lbl) =>
          if !host.is_dead() || adapter.is_at_comment(lbl) {
            adapter.claim_comment(lbl)
          } else {
            t.as_node()
          }
        None => t.as_node()
      }
    }
    ViewNode::BoolText(b) => {
      let t = adapter.claim_function_text(
        @dom.normalize_bool_text(b),
        anchor_label,
      )
      host.text_node = Some(t)
      match anchor_label {
        Some(lbl) =>
          if !host.is_dead() || adapter.is_at_comment(lbl) {
            adapter.claim_comment(lbl)
          } else {
            t.as_node()
          }
        None => t.as_node()
      }
    }
    _ =>
      match adapter.enter_slot("computed node") {
        SlotEnter::FallbackCsr(parent, ref_node) => {
          let csr_ctx : MountCtx = {
            rt: ctx.rt,
            root: ctx.root,
            gen: ctx.gen,
            context_env: ctx.context_env,
            hydrate: None,
            in_controlled_select: ctx.in_controlled_select,
          }
          let frag = @dom.create_document_fragment()
          let child_ph = @dom.create_comment("computed node").as_node()
          frag.as_node().append_child(child_ph)
          let mut inner_opt : &Host? = None
          let inner_err = ctx.rt.untrack(fn() {
            ctx.rt.without_owner(fn() {
              @dom.run_catching_abort(fn() {
                inner_opt = Some(mount_view(csr_ctx, initial_view, child_ph))
              })
            })
          })
          match inner_err {
            Some(msg) => {
              claiming = false
              host.placeholder = child_ph
              ignore(
                @dom.run_catching_abort(fn() { Host::destroy(host, false) }),
              )
              abort(msg)
            }
            None => ()
          }
          let inner = inner_opt.unwrap()
          if host.is_dead() {
            inner.destroy(false)
            claiming = false
            let dead_ph = match anchor_label {
              Some(lbl) =>
                if adapter.is_at_comment(lbl) {
                  adapter.claim_comment(lbl)
                } else {
                  child_ph
                }
              None => child_ph
            }
            host.placeholder = dead_ph
            return (host, dead_ph)
          }
          host.inner_host = Some(inner)
          match anchor_label {
            Some(lbl) => {
              parent.insert_before(frag.as_node(), ref_node)
              adapter.claim_comment(lbl)
            }
            None => {
              let empty_t = @dom.create_text_node("").as_node()
              frag.as_node().append_child(empty_t)
              parent.insert_before(frag.as_node(), ref_node)
              empty_t
            }
          }
        }
        SlotEnter::Hydrate(mark) => {
          defer adapter.exit_slot(mark)
          let mut inner_pair_opt : (&Host, @dom.DomNode)? = None
          let inner_err = ctx.rt.untrack(fn() {
            ctx.rt.without_owner(fn() {
              @dom.run_catching_abort(fn() {
                inner_pair_opt = Some(
                  mount_view_hydrate(
                    ctx, adapter, initial_view, "computed node",
                  ),
                )
              })
            })
          })
          match inner_err {
            Some(msg) => {
              adapter.exit_slot(mark)
              claiming = false
              ignore(
                @dom.run_catching_abort(fn() { Host::destroy(host, true) }),
              )
              abort(msg)
            }
            None => ()
          }
          let (inner, child_ph) = inner_pair_opt.unwrap()
          if host.is_dead() {
            adapter.exit_slot(mark)
            inner.destroy(false)
            claiming = false
            let dead_ph = match anchor_label {
              Some(lbl) =>
                if adapter.is_at_comment(lbl) {
                  adapter.claim_comment(lbl)
                } else {
                  child_ph
                }
              None =>
                if adapter.is_at_comment("facet:0") {
                  adapter.claim_comment("facet:0")
                } else {
                  child_ph
                }
            }
            host.placeholder = dead_ph
            return (host, dead_ph)
          }
          host.inner_host = Some(inner)
          match anchor_label {
            Some(lbl) => adapter.claim_comment(lbl)
            None => adapter.claim_text("").as_node()
          }
        }
      }
  }
  host.placeholder = ph
  claiming = false
  if pending_recompute && !host.is_dead() {
    // Re-probe and re-attach a fresh tracked autorun because the deferred
    // firing during claiming cleared the old effect's tracked dependencies.
    match host.dispose_reactive_tracking() {
      Some(msg) => {
        ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
        abort(msg)
      }
      None => ()
    }
    let next_scope = ctx.rt.create_detached_scope()
    let next_deps : Array[@delta.SignalId] = []
    let mut next_view_opt : ViewNode? = None
    let next_err = with_context_env(host.context_env, fn() {
      ctx.rt.enter_dep_probe(next_deps)
      let err = ctx.rt.with_scope(next_scope, fn() {
        @dom.run_catching_abort(fn() { next_view_opt = Some(source()) })
      })
      ctx.rt.exit_dep_probe()
      err
    })
    match next_err {
      Some(msg) => {
        next_scope.dispose()
        let full_msg = "FunctionHost recompute error: " + msg
        if !ctx.root.dispatch_error(full_msg) {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
          abort(full_msg)
        }
        return (host, ph)
      }
      None => ()
    }
    let next_view = next_view_opt.unwrap()
    if host.is_dead() {
      next_scope.dispose()
      return (host, ph)
    }
    if !next_deps.is_empty() {
      let handle = ctx.rt.without_owner(fn() {
        ctx.rt.attach_probed_autorun_plain(
          initial_eval_scope=next_scope,
          next_deps,
          fn() { host.recompute() },
        )
      })
      host.effect_handle = Some(handle)
      host.diag_binding_epoch = track_light_binding_created()
    } else if ctx.rt.is_scope_empty(next_scope.id()) {
      next_scope.dispose()
    } else {
      host.static_eval_scope = Some(next_scope)
    }
    let mut pending_apply_unhandled : String? = None
    ctx.rt.untrack(fn() {
      ctx.rt.without_owner(fn() {
        match @dom.run_catching_abort(fn() { host.apply_view(next_view) }) {
          Some(msg) => {
            let full_msg = "FunctionHost apply_view error: " + msg
            if !ctx.root.dispatch_error(full_msg) {
              pending_apply_unhandled = Some(full_msg)
            }
          }
          None => ()
        }
      })
    })
    match pending_apply_unhandled {
      Some(msg) => {
        ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
        abort(msg)
      }
      None => ()
    }
  }
  (host, ph)
}

///|
fn mount_component_host_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  bp : ComponentBlueprint,
  anchor_label : String,
) -> (ComponentHost, @dom.DomNode) {
  let diag_epoch = track_host_created(HostKind::ComponentHost)
  let comp_scope = ctx.rt.create_detached_scope()
  let comp_ctx = ComponentCtx::new(ctx.rt, comp_scope)
  let mut body_view_opt : ViewNode? = None
  let render_err = ctx.rt.untrack(fn() {
    ctx.rt.with_scope(comp_scope, fn() {
      @dom.run_catching_abort(fn() {
        body_view_opt = Some((bp.render)(comp_ctx))
      })
    })
  })
  match render_err {
    Some(msg) => {
      match comp_ctx.reusable_handles {
        Some(handles) =>
          for handle in handles {
            handle.destroy()
          }
        None => ()
      }
      ignore(@dom.run_catching_abort(fn() { comp_scope.dispose() }))
      let full_msg = "ComponentHost(" + bp.name + ") render error: " + msg
      if !ctx.root.dispatch_error(full_msg) {
        track_host_destroyed(HostKind::ComponentHost, diag_epoch)
        abort(full_msg)
      }
      let ph = adapter.claim_comment(anchor_label)
      let host : ComponentHost = {
        rt: ctx.rt,
        root: ctx.root,
        render_gen: ctx.gen,
        comp_scope,
        placeholder: ph,
        inner_host: None,
        layout_effect_cleanups: None,
        effect_cleanups: None,
        cleanups: None,
        detach_refs: None,
        reusable_handles: None,
        attach_cancel: None,
        destroyed: false,
        diag_epoch,
      }
      return (host, ph)
    }
    None => ()
  }
  let body_view = body_view_opt.unwrap()
  let mut inner_host : &Host? = None
  let mut placeholder = @dom.DomNode::null_handle()
  if ctx.gen.alive {
    let inner_err = ctx.rt.without_owner(fn() {
      @dom.run_catching_abort(fn() {
        let (h, ph) = mount_view_hydrate(ctx, adapter, body_view, anchor_label)
        inner_host = Some(h)
        placeholder = ph
      })
    })
    match inner_err {
      Some(msg) => {
        match comp_ctx.reusable_handles {
          Some(handles) =>
            for handle in handles {
              handle.destroy()
            }
          None => ()
        }
        ignore(@dom.run_catching_abort(fn() { comp_scope.dispose() }))
        track_host_destroyed(HostKind::ComponentHost, diag_epoch)
        abort(msg)
      }
      None => ()
    }
  } else {
    placeholder = @dom.create_comment(anchor_label).as_node()
  }
  let host : ComponentHost = {
    rt: ctx.rt,
    root: ctx.root,
    render_gen: ctx.gen,
    comp_scope,
    placeholder,
    inner_host,
    layout_effect_cleanups: None,
    effect_cleanups: None,
    cleanups: comp_ctx.cleanups,
    detach_refs: comp_ctx.detach_refs,
    reusable_handles: comp_ctx.reusable_handles,
    attach_cancel: None,
    destroyed: false,
    diag_epoch,
  }
  match comp_ctx.effects {
    Some(effs) => {
      let mut eff_unhandled : String? = None
      ctx.rt.untrack(fn() {
        ctx.rt.with_scope(comp_scope, fn() {
          for eff in effs {
            if host.is_dead() {
              break
            }
            let mut cleanup_opt : (() -> Unit)? = None
            let err = @dom.run_catching_abort(fn() { cleanup_opt = eff() })
            match err {
              Some(msg) => {
                let full_msg = "ComponentHost(" +
                  bp.name +
                  ") use_effect error: " +
                  msg
                if !host.root.dispatch_error(full_msg) && eff_unhandled is None {
                  eff_unhandled = Some(full_msg)
                }
              }
              None =>
                match cleanup_opt {
                  Some(c) => host.push_effect_cleanup(c)
                  None => ()
                }
            }
          }
        })
      })
      match eff_unhandled {
        Some(msg) => {
          ignore(@dom.run_catching_abort(fn() { Host::destroy(host, false) }))
          abort(msg)
        }
        None => ()
      }
    }
    None => ()
  }
  let attach_refs = comp_ctx.attach_refs
  let layout_effects = comp_ctx.layout_effects
  if !host.is_dead() && (attach_refs is Some(_) || layout_effects is Some(_)) {
    let run_attach_and_layout = fn() {
      if host.is_dead() {
        return
      }
      host.attach_cancel = None
      match attach_refs {
        Some(refs) =>
          for f in refs {
            if host.is_dead() {
              return
            }
            f()
          }
        None => ()
      }
      match layout_effects {
        Some(leffs) => {
          let mut leff_unhandled : String? = None
          host.rt.untrack(fn() {
            host.rt.with_scope(host.comp_scope, fn() {
              for leff in leffs {
                if host.is_dead() {
                  break
                }
                let mut cleanup_opt : (() -> Unit)? = None
                let err = @dom.run_catching_abort(fn() { cleanup_opt = leff() })
                match err {
                  Some(msg) => {
                    let full_msg = "ComponentHost(" +
                      bp.name +
                      ") use_layout_effect error: " +
                      msg
                    if !host.root.dispatch_error(full_msg) &&
                      leff_unhandled is None {
                      leff_unhandled = Some(full_msg)
                    }
                  }
                  None =>
                    match cleanup_opt {
                      Some(c) => host.push_layout_cleanup(c)
                      None => ()
                    }
                }
              }
            })
          })
          match leff_unhandled {
            Some(msg) => abort(msg)
            None => ()
          }
        }
        None => ()
      }
    }
    // Always defer during initial hydration so Root::hydrate_with finishes
    // finish_root and assigns self.host before flushing attach_queue.
    let cancel = ctx.gen.defer_until_attached(
      placeholder, run_attach_and_layout,
    )
    host.attach_cancel = Some(cancel)
  }
  (host, placeholder)
}

///|
fn mount_view_hydrate(
  ctx : MountCtx,
  adapter : &HydrateAdapter,
  view : ViewNode,
  anchor_label : String,
) -> (&Host, @dom.DomNode) {
  if !ctx.gen.alive {
    let ph = @dom.create_comment(anchor_label).as_node()
    return (mount_empty_host(ph, Some(ph)) as &Host, ph)
  }
  match view {
    ViewNode::Empty => {
      let empty_node = adapter.claim_comment("empty")
      let placeholder = adapter.claim_comment(anchor_label)
      let diag_epoch = track_host_created(HostKind::EmptyHost)
      let h : EmptyHost = {
        empty_node,
        placeholder,
        destroyed: false,
        diag_epoch,
      }
      (h as &Host, placeholder)
    }
    ViewNode::Text(s) => {
      let text_node = adapter.claim_text(s).as_node()
      let placeholder = adapter.claim_comment(anchor_label)
      let diag_epoch = track_host_created(HostKind::PrimitiveHost)
      let h : PrimitiveHost = {
        text_node,
        placeholder,
        destroyed: false,
        diag_epoch,
      }
      (h as &Host, placeholder)
    }
    ViewNode::BoolText(b) => {
      let text_node = adapter.claim_text(@dom.normalize_bool_text(b)).as_node()
      let placeholder = adapter.claim_comment(anchor_label)
      let diag_epoch = track_host_created(HostKind::PrimitiveHost)
      let h : PrimitiveHost = {
        text_node,
        placeholder,
        destroyed: false,
        diag_epoch,
      }
      (h as &Host, placeholder)
    }
    ViewNode::Element(bp) => {
      let diag_epoch = track_host_created(HostKind::StaticHost)
      let collector = StaticResourceCollector::new()
      let mut el_opt : @dom.DomElement? = None
      let hyd_err = @dom.run_catching_abort(fn() {
        el_opt = Some(hydrate_element(ctx, adapter, bp, collector))
      })
      match hyd_err {
        Some(msg) => {
          collector.cleanup_on_abort()
          track_host_destroyed(HostKind::StaticHost, diag_epoch)
          abort(msg)
        }
        None => ()
      }
      let el = el_opt.unwrap()
      let placeholder = if ctx.gen.alive {
        adapter.claim_comment(anchor_label)
      } else {
        match el.as_node().next_sibling() {
          Some(sib) if sib.node_type() == 8 && sib.node_value() == anchor_label =>
            sib
          _ => @dom.create_comment(anchor_label).as_node()
        }
      }
      let attach_cancels = schedule_element_refs(ctx, collector.refs)
      let h : StaticHost = {
        first: el.as_node(),
        placeholder,
        fragment_nodes: None,
        bindings: collector.bindings,
        listeners: collector.listeners,
        child_hosts: collector.child_hosts,
        refs: collector.refs,
        refs_detached: false,
        attach_cancels,
        destroyed: false,
        diag_epoch,
      }
      (h as &Host, placeholder)
    }
    ViewNode::Fragment(children) => {
      let diag_epoch = track_host_created(HostKind::StaticHost)
      let collector = StaticResourceCollector::new()
      let frag_start = adapter.claim_comment("fragment start")
      let hyd_err = @dom.run_catching_abort(fn() {
        hydrate_children_into(ctx, adapter, children, false, collector)
      })
      match hyd_err {
        Some(msg) => {
          collector.cleanup_on_abort()
          track_host_destroyed(HostKind::StaticHost, diag_epoch)
          abort(msg)
        }
        None => ()
      }
      let placeholder = if ctx.gen.alive || adapter.is_at_comment(anchor_label) {
        adapter.claim_comment(anchor_label)
      } else {
        @dom.create_comment(anchor_label).as_node()
      }
      let frag_nodes : Array[@dom.DomNode] = []
      if is_range_reachable(frag_start, placeholder) {
        let mut cur : @dom.DomNode? = Some(frag_start)
        while cur is Some(n) {
          if n.same_node(placeholder) {
            break
          }
          frag_nodes.push(n)
          cur = n.next_sibling()
        }
      }
      let attach_cancels = schedule_element_refs(ctx, collector.refs)
      let h : StaticHost = {
        first: frag_start,
        placeholder,
        fragment_nodes: Some(frag_nodes),
        bindings: collector.bindings,
        listeners: collector.listeners,
        child_hosts: collector.child_hosts,
        refs: collector.refs,
        refs_detached: false,
        attach_cancels,
        destroyed: false,
        diag_epoch,
      }
      (h as &Host, placeholder)
    }
    ViewNode::StaticArray(items) => {
      let (h, ph) = mount_static_array_host_hydrate(
        ctx, adapter, items, anchor_label,
      )
      (h as &Host, ph)
    }
    ViewNode::AtomText(source) => {
      let (h, ph) = mount_atom_host_hydrate(
        ctx,
        adapter,
        source,
        Some(anchor_label),
      )
      (h as &Host, ph)
    }
    ViewNode::Dynamic(render) => {
      let (h, ph) = mount_function_host_hydrate(
        ctx,
        adapter,
        render,
        Some(anchor_label),
      )
      (h as &Host, ph)
    }
    ViewNode::Component(comp_bp) => {
      let (h, ph) = mount_component_host_hydrate(
        ctx, adapter, comp_bp, anchor_label,
      )
      (h as &Host, ph)
    }
    ViewNode::Reusable(handle) =>
      mount_reusable_host_hydrate(ctx, adapter, handle, anchor_label)
    ViewNode::ContextProvider(cp_bp) => {
      let mut res_opt : (&Host, @dom.DomNode)? = None
      let mut err_opt : String? = None
      push_context_frame(cp_bp.push, cp_bp.pop, fn(frame) {
        let child_ctx : MountCtx = {
          rt: ctx.rt,
          root: ctx.root,
          gen: ctx.gen,
          context_env: Some(frame),
          hydrate: ctx.hydrate,
          in_controlled_select: ctx.in_controlled_select,
        }
        err_opt = @dom.run_catching_abort(fn() {
          res_opt = Some(
            mount_view_hydrate(child_ctx, adapter, cp_bp.child, anchor_label),
          )
        })
      })
      match err_opt {
        Some(msg) => abort(msg)
        None => res_opt.unwrap()
      }
    }
    ViewNode::RxList(list_bp) => {
      let (h, ph) = mount_rx_list_host_hydrate(
        ctx, adapter, list_bp, anchor_label,
      )
      (h as &Host, ph)
    }
    ViewNode::Portal(portal_bp) => {
      let (h, ph) = mount_portal_host_hydrate(
        ctx,
        adapter,
        portal_bp,
        Some(anchor_label),
      )
      (h as &Host, ph)
    }
  }
}
