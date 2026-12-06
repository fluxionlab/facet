///|
/// Attribute binding entry stored on a host-decoupled `ElementBlueprint`.
pub(all) enum AttrBinding {
  StaticStr(String, String)
  StaticOptStr(String, String?)
  StaticBool(String, Bool)
  RxStr(String, @delta.Atom[String])
  RxStrComputed(String, @delta.Computed[String])
  RxOptStr(String, @delta.Atom[String?])
  RxOptStrComputed(String, @delta.Computed[String?])
  RxStrFn(String, () -> String?)
  RxBool(String, @delta.Atom[Bool])
  RxBoolComputed(String, @delta.Computed[Bool])
  RxBoolFn(String, () -> Bool)
}

///|
/// Class binding entry stored on `ElementBlueprint`.
/// Static base classes, reactive class strings, and reactive class toggles
/// compose in independent slots without overwriting each other.
pub(all) enum ClassBinding {
  StaticClass(String)
  RxClassAtom(@delta.Atom[String])
  RxClassOptAtom(@delta.Atom[String?])
  RxClassComputed(@delta.Computed[String])
  RxClassFn(() -> String)
  RxClassToggle(String, @delta.Atom[Bool])
  RxClassToggleComputed(String, @delta.Computed[Bool])
  RxClassToggleFn(String, () -> Bool)
}

///|
/// Inline style binding entry stored on `ElementBlueprint`.
pub(all) enum StyleBinding {
  StaticProp(String, String)
  StaticCssText(String)
  RxPropAtom(String, @delta.Atom[String])
  RxPropOptAtom(String, @delta.Atom[String?])
  RxPropComputed(String, @delta.Computed[String])
  RxPropFn(String, () -> String?)
  RxStyleMapAtom(@delta.Atom[Array[(String, String)]])
  RxStyleMapFn(() -> Array[(String, String)])
  RxCssTextAtom(@delta.Atom[String])
  RxCssTextFn(() -> String)
}

///|
/// Controlled form property binding (`value`, `<select multiple>` values, `checked`, `selected`).
pub(all) enum FormBinding {
  StaticValue(String?)
  RxValueAtom(@delta.Atom[String])
  RxValueOptAtom(@delta.Atom[String?])
  RxValueComputed(@delta.Computed[String])
  RxValueFn(() -> String?)
  StaticSelectValues(Array[String])
  RxSelectValuesAtom(@delta.Atom[Array[String]])
  RxSelectValuesFn(() -> Array[String])
  StaticChecked(Bool)
  RxCheckedAtom(@delta.Atom[Bool])
  RxCheckedComputed(@delta.Computed[Bool])
  RxCheckedFn(() -> Bool)
  StaticSelected(Bool)
  RxSelectedAtom(@delta.Atom[Bool])
  RxSelectedComputed(@delta.Computed[Bool])
  RxSelectedFn(() -> Bool)
}

///|
/// Single-bind event registration stored on `ElementBlueprint`.
/// `spec` is normalized through `@dom.parse_explicit_event_spec` (single source of truth).
pub(all) struct EventBinding {
  spec : @dom.EventSpec
  handler : (@dom.DomEvent) -> Unit
}

///|
/// Element ref binding attached once the element becomes connected to the document.
pub(all) enum ElementRefBinding {
  Plain(Ref[@dom.DomElement])
  Reactive(RxRef[@dom.DomElement])
}

///|
/// Reactive text source carried by `ViewNode::AtomText` and materialized by `AtomHost`.
pub(all) enum AtomTextSource {
  StrAtom(@delta.Atom[String])
  OptStrAtom(@delta.Atom[String?])
  StrComputed(@delta.Computed[String])
  OptStrComputed(@delta.Computed[String?])
  IntAtom(@delta.Atom[Int32])
  IntComputed(@delta.Computed[Int32])
  BoolAtom(@delta.Atom[Bool])
  BoolComputed(@delta.Computed[Bool])
  FnStr(() -> String)
  FnOptStr(() -> String?)
}

///|
/// Evaluates the current string representation of an `AtomTextSource` without
/// creating any DOM node or subscription (usable in Node, native, wasm-gc, and SSR).
pub fn AtomTextSource::peek_text(self : AtomTextSource) -> String {
  match self {
    StrAtom(a) => a.peek()
    OptStrAtom(a) => @dom.normalize_optional_text(a.peek())
    StrComputed(c) => c.peek()
    OptStrComputed(c) => @dom.normalize_optional_text(c.peek())
    IntAtom(a) => a.peek().to_string()
    IntComputed(c) => c.peek().to_string()
    BoolAtom(a) => @dom.normalize_bool_text(a.peek())
    BoolComputed(c) => @dom.normalize_bool_text(c.peek())
    FnStr(f) => f()
    FnOptStr(f) => @dom.normalize_optional_text(f())
  }
}

///|
/// Host-decoupled element blueprint containing tag, namespace flag, attributes,
/// classes, styles, controlled form bindings, events, refs, and child view nodes.
///
/// Constructing an `ElementBlueprint` performs zero DOM operations.
pub(all) struct ElementBlueprint {
  tag : String
  is_svg : Bool
  attrs : Array[AttrBinding]
  classes : Array[ClassBinding]
  style_sheets : Array[StyleSheetBinding]
  styles : Array[StyleBinding]
  form_bindings : Array[FormBinding]
  events : Array[EventBinding]
  refs : Array[ElementRefBinding]
  children : Array[ViewNode]
}

///|
/// Host-decoupled declarative view blueprint consumed by CSR materialization
/// (`create_root`), DOM-free isomorphic SSR (`render_to_string`), and Hydration
/// (`hydrate_root`).
pub(all) enum ViewNode {
  Empty
  Text(String)
  BoolText(Bool)
  Element(ElementBlueprint)
  Fragment(Array[ViewNode])
  StaticArray(Array[ViewNode])
  AtomText(AtomTextSource)
  Dynamic(() -> ViewNode)
  Component(ComponentBlueprint)
  Reusable(ReusableHandle)
  ContextProvider(ContextProviderBlueprint)
  RxList(RxListBlueprint)
  Portal(PortalBlueprint)
}

///|
/// Creates an `Empty` view node (`<!--empty-->` anchor).
pub fn empty() -> ViewNode {
  ViewNode::Empty
}

///|
/// Creates a static `Text` view node.
pub fn text(value : String) -> ViewNode {
  ViewNode::Text(value)
}

///|
/// Creates a boolean text view node (always normalizes to `""` via `@dom.normalize_bool_text`).
pub fn bool_text(value : Bool) -> ViewNode {
  ViewNode::BoolText(value)
}

///|
/// Creates a `Fragment` view node.
pub fn fragment(children : Array[ViewNode]) -> ViewNode {
  ViewNode::Fragment(children)
}

///|
/// Creates a `StaticArray` view node.
pub fn static_array(children : Array[ViewNode]) -> ViewNode {
  ViewNode::StaticArray(children)
}

///|
/// Creates an `AtomText` view node backed by `@delta.Atom[String]`.
pub fn atom_text(atom : @delta.Atom[String]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::StrAtom(atom))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Atom[String?]`.
pub fn atom_text_opt(atom : @delta.Atom[String?]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::OptStrAtom(atom))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Computed[String]`.
pub fn computed_text(comp : @delta.Computed[String]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::StrComputed(comp))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Computed[String?]`.
pub fn computed_text_opt(comp : @delta.Computed[String?]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::OptStrComputed(comp))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Atom[Int32]`.
pub fn atom_int_text(atom : @delta.Atom[Int32]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::IntAtom(atom))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Computed[Int32]`.
pub fn computed_int_text(comp : @delta.Computed[Int32]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::IntComputed(comp))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Atom[Bool]` (renders `""`).
pub fn atom_bool_text(atom : @delta.Atom[Bool]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::BoolAtom(atom))
}

///|
/// Creates an `AtomText` view node backed by `@delta.Computed[Bool]` (renders `""`).
pub fn computed_bool_text(comp : @delta.Computed[Bool]) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::BoolComputed(comp))
}

///|
/// Creates a reactive text view node backed by a closure `() -> String`.
pub fn fn_text(getter : () -> String) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::FnStr(getter))
}

///|
/// Creates a reactive optional text view node backed by a closure `() -> String?`.
pub fn fn_text_opt(getter : () -> String?) -> ViewNode {
  ViewNode::AtomText(AtomTextSource::FnOptStr(getter))
}

///|
/// Creates a reactive dynamic view node materialized by `FunctionHost`.
///
/// When `render` returns `Text`/`BoolText`, `FunctionHost` updates an in-place
/// `DomText` node without rebuilding DOM nodes. When `render` returns structural
/// nodes, `FunctionHost` mounts the new subtree under `rt.untrack` and disposes
/// the previous subtree and evaluation `OwnerScope`.
pub fn dynamic(render : () -> ViewNode) -> ViewNode {
  ViewNode::Dynamic(render)
}

///|
/// Conditional rendering helper built directly on `ViewNode::Dynamic`.
pub fn show(
  cond : () -> Bool,
  render : () -> ViewNode,
  fallback? : () -> ViewNode,
) -> ViewNode {
  ViewNode::Dynamic(fn() {
    if cond() {
      render()
    } else {
      match fallback {
        Some(fb) => fb()
        None => ViewNode::Empty
      }
    }
  })
}

///|
/// Wraps a `ReusableHandle` as a `ViewNode::Reusable` blueprint.
pub fn reusable(handle : ReusableHandle) -> ViewNode {
  ViewNode::Reusable(handle)
}
