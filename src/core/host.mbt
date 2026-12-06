///|
/// Flat, zero-`PathContext` Host interface governing a contiguous DOM interval
/// `[first_node() .. last_node()]`.
pub(open) trait Host {
  fn first_node(Self) -> @dom.DomNode
  fn last_node(Self) -> @dom.DomNode
  fn force_handle_element(Self) -> Bool
  fn destroy(Self, Bool) -> Unit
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
        @dom.delete_node_range(first, last)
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
  for item in items {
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
  insert_node_before_placeholder(frag.as_node(), placeholder)
  if placeholder.is_connected() {
    ctx.root.flush_attach_queue()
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
pub impl Host for StaticArrayHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::StaticArrayHost, self.diag_epoch)
  if !parent_handle && Host::force_handle_element(self) {
    for h in self.child_hosts {
      h.destroy(false)
    }
    match self.direct_nodes {
      Some(nodes) =>
        for n in nodes {
          n.remove()
        }
      None => ()
    }
    self.placeholder.remove()
    return
  }
  if !parent_handle {
    safe_delete_range(Host::first_node(self), self.placeholder)
  }
  for h in self.child_hosts {
    h.destroy(true)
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
fn apply_element_classes(
  ctx : MountCtx,
  el : @dom.DomElement,
  is_svg : Bool,
  classes : Array[ClassBinding],
  attrs : Array[AttrBinding],
  collector : StaticResourceCollector,
) -> Bool {
  // Returns `true` if class attributes in `attrs` were folded into class composition.
  if classes.is_empty() {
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
    el.set_class_name(buf.to_string(), is_svg)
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
  is_svg : Bool,
  attrs : Array[AttrBinding],
  skip_class_attrs : Bool,
  collector : StaticResourceCollector,
) -> Unit {
  for ab in attrs {
    match ab {
      StaticStr(name, v) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
          continue
        }
        el.set_smart_attribute(name, Some(v), is_svg)
      }
      StaticOptStr(name, v) => {
        if skip_class_attrs && @dom.is_class_attr(name) {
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
    bp.attrs,
    collector,
  )
  apply_element_attrs(ctx, el, bp.is_svg, bp.attrs, skip_class_attrs, collector)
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
    }
  }
}

///|
/// Flat Host representing a materialized HTML/SVG `Element` or `Fragment` subtree.
/// Lazily stores bindings, listeners, child hosts, and refs (`None` when unused).
pub struct StaticHost {
  priv first : @dom.DomNode
  priv placeholder : @dom.DomNode
  priv is_fragment : Bool
  priv bindings : Array[LightBindingEffect]?
  priv listeners : Array[BoundEventListener]?
  priv child_hosts : Array[&Host]?
  priv refs : Array[AttachedElementRef]?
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
  match refs {
    None => None
    Some(entries) => {
      let mut cancels : Array[() -> Unit]? = None
      for entry in entries {
        let node = entry.el.as_node()
        if node.is_connected() {
          attach_element_ref(entry)
        } else {
          let cancel = ctx.root.defer_until_attached(node, fn() {
            attach_element_ref(entry)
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
  let el = materialize_element(ctx, bp, collector)
  let first = el.as_node()
  insert_node_before_placeholder(first, placeholder)
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  if placeholder.is_connected() {
    ctx.root.flush_attach_queue()
  }
  {
    first,
    placeholder,
    is_fragment: false,
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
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
  materialize_children_into(ctx, frag.as_node(), children, false, collector)
  insert_node_before_placeholder(frag.as_node(), placeholder)
  let attach_cancels = schedule_element_refs(ctx, collector.refs)
  if placeholder.is_connected() {
    ctx.root.flush_attach_queue()
  }
  {
    first: frag_start,
    placeholder,
    is_fragment: true,
    bindings: collector.bindings,
    listeners: collector.listeners,
    child_hosts: collector.child_hosts,
    refs: collector.refs,
    attach_cancels,
    destroyed: false,
    diag_epoch,
  }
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
  if !self.is_fragment {
    return false
  }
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
pub impl Host for StaticHost with fn destroy(self, parent_handle) {
  if self.destroyed {
    return
  }
  self.destroyed = true
  track_host_destroyed(HostKind::StaticHost, self.diag_epoch)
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
        b.dispose()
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
        h.destroy(!(self.is_fragment && h.force_handle_element()))
      }
    None => ()
  }
  match self.refs {
    Some(refs) =>
      for r in refs {
        detach_element_ref(r)
      }
    None => ()
  }
  if !parent_handle {
    safe_delete_range(self.first, self.placeholder)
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
  }
}
