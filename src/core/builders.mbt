///|
/// Fluent cascading builder for constructing host-decoupled `ElementBlueprint`s.
///
/// Use MoonBit's `..` cascade operator for ergonomic, zero-AOP view construction:
/// ```moonbit nocheck
/// let node = div()..class("card")..rx_text(title)..on_click(handler).to_view()
/// ```
pub struct ElementBuilder {
  priv bp : ElementBlueprint
}

///|
/// Creates an `ElementBuilder` for `tag`, automatically choosing SVG namespace
/// when `@dom.is_svg_only_tag(tag)` is `true`.
pub fn el(tag : String) -> ElementBuilder {
  {
    bp: {
      tag,
      is_svg: @dom.is_svg_only_tag(tag),
      attrs: [],
      classes: [],
      style_sheets: [],
      styles: [],
      form_bindings: [],
      events: [],
      refs: [],
      children: [],
    },
  }
}

///|
/// Creates an HTML `ElementBuilder` explicitly (`is_svg = false`).
pub fn html_el(tag : String) -> ElementBuilder {
  {
    bp: {
      tag,
      is_svg: false,
      attrs: [],
      classes: [],
      style_sheets: [],
      styles: [],
      form_bindings: [],
      events: [],
      refs: [],
      children: [],
    },
  }
}

///|
/// Creates an SVG `ElementBuilder` explicitly (`is_svg = true`), useful for
/// ambiguous tags like `<a>`, `<title>`, or `<style>` inside `<svg>`.
pub fn svg_el(tag : String) -> ElementBuilder {
  {
    bp: {
      tag,
      is_svg: true,
      attrs: [],
      classes: [],
      style_sheets: [],
      styles: [],
      form_bindings: [],
      events: [],
      refs: [],
      children: [],
    },
  }
}

///|
/// Converts this `ElementBuilder` into a `ViewNode::Element`.
pub fn ElementBuilder::to_view(self : ElementBuilder) -> ViewNode {
  ViewNode::Element(self.bp)
}

///|
/// Short standalone helper converting an `ElementBuilder` to `ViewNode`.
pub fn view(builder : ElementBuilder) -> ViewNode {
  builder.to_view()
}

///|
/// Returns the underlying host-decoupled `ElementBlueprint` for inspection.
pub fn ElementBuilder::blueprint(self : ElementBuilder) -> ElementBlueprint {
  self.bp
}

///|
/// Zero-overhead optional builder modifier closure (`modify? : (ElementBuilder) -> Unit`).
/// Executes immediately during blueprint assembly when `Some(f)` is provided.
pub fn ElementBuilder::apply(
  self : ElementBuilder,
  modifier : ((ElementBuilder) -> Unit)?,
) -> Unit {
  match modifier {
    Some(f) => f(self)
    None => ()
  }
}

///|
/// Applies a non-optional builder modifier closure immediately.
pub fn ElementBuilder::apply_fn(
  self : ElementBuilder,
  modifier : (ElementBuilder) -> Unit,
) -> Unit {
  modifier(self)
}

///|
/// Sets a static `id` attribute.
pub fn ElementBuilder::id(self : ElementBuilder, value : String) -> Unit {
  self.bp.attrs.push(AttrBinding::StaticStr("id", value))
}

///|
/// Sets a static string attribute/property.
pub fn ElementBuilder::attr(
  self : ElementBuilder,
  name : String,
  value : String,
) -> Unit {
  self.bp.attrs.push(AttrBinding::StaticStr(name, value))
}

///|
/// Sets or removes a static optional string attribute/property.
pub fn ElementBuilder::attr_opt(
  self : ElementBuilder,
  name : String,
  value : String?,
) -> Unit {
  self.bp.attrs.push(AttrBinding::StaticOptStr(name, value))
}

///|
/// Sets a static boolean attribute/property.
pub fn ElementBuilder::bool_attr(
  self : ElementBuilder,
  name : String,
  value : Bool,
) -> Unit {
  self.bp.attrs.push(AttrBinding::StaticBool(name, value))
}

///|
/// Binds a reactive `Atom[String]` attribute/property.
pub fn ElementBuilder::rx_attr(
  self : ElementBuilder,
  name : String,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxStr(name, atom))
}

///|
/// Binds a reactive `Computed[String]` attribute/property.
pub fn ElementBuilder::rx_attr_computed(
  self : ElementBuilder,
  name : String,
  comp : @delta.Computed[String],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxStrComputed(name, comp))
}

///|
/// Binds a reactive `Atom[String?]` attribute/property (`None` removes the attribute).
pub fn ElementBuilder::rx_attr_opt(
  self : ElementBuilder,
  name : String,
  atom : @delta.Atom[String?],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxOptStr(name, atom))
}

///|
/// Binds a reactive `Computed[String?]` attribute/property (`None` removes the attribute).
pub fn ElementBuilder::rx_attr_opt_computed(
  self : ElementBuilder,
  name : String,
  comp : @delta.Computed[String?],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxOptStrComputed(name, comp))
}

///|
/// Binds a reactive closure `() -> String?` attribute/property.
pub fn ElementBuilder::rx_attr_fn(
  self : ElementBuilder,
  name : String,
  getter : () -> String?,
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxStrFn(name, getter))
}

///|
/// Binds a reactive `Atom[Bool]` boolean attribute/property.
pub fn ElementBuilder::rx_bool_attr(
  self : ElementBuilder,
  name : String,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxBool(name, atom))
}

///|
/// Binds a reactive `Computed[Bool]` boolean attribute/property.
pub fn ElementBuilder::rx_bool_attr_computed(
  self : ElementBuilder,
  name : String,
  comp : @delta.Computed[Bool],
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxBoolComputed(name, comp))
}

///|
/// Binds a reactive closure `() -> Bool` boolean attribute/property.
pub fn ElementBuilder::rx_bool_attr_fn(
  self : ElementBuilder,
  name : String,
  getter : () -> Bool,
) -> Unit {
  self.bp.attrs.push(AttrBinding::RxBoolFn(name, getter))
}

///|
/// Appends one or more static CSS class names (composes with reactive classes & toggles).
pub fn ElementBuilder::class(self : ElementBuilder, value : String) -> Unit {
  self.bp.classes.push(ClassBinding::StaticClass(value))
}

///|
/// Binds a reactive `Atom[String]` class slot.
pub fn ElementBuilder::rx_class(
  self : ElementBuilder,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassAtom(atom))
}

///|
/// Binds a reactive `Atom[String?]` class slot.
pub fn ElementBuilder::rx_class_opt(
  self : ElementBuilder,
  atom : @delta.Atom[String?],
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassOptAtom(atom))
}

///|
/// Binds a reactive `Computed[String]` class slot.
pub fn ElementBuilder::rx_class_computed(
  self : ElementBuilder,
  comp : @delta.Computed[String],
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassComputed(comp))
}

///|
/// Binds a reactive closure `() -> String` class slot.
pub fn ElementBuilder::rx_class_fn(
  self : ElementBuilder,
  getter : () -> String,
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassFn(getter))
}

///|
/// Conditionally toggles `class_name` in an independent slot driven by `Atom[Bool]`.
pub fn ElementBuilder::rx_class_toggle(
  self : ElementBuilder,
  class_name : String,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassToggle(class_name, atom))
}

///|
/// Conditionally toggles `class_name` in an independent slot driven by `Computed[Bool]`.
pub fn ElementBuilder::rx_class_toggle_computed(
  self : ElementBuilder,
  class_name : String,
  comp : @delta.Computed[Bool],
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassToggleComputed(class_name, comp))
}

///|
/// Conditionally toggles `class_name` in an independent slot driven by `() -> Bool`.
pub fn ElementBuilder::rx_class_toggle_fn(
  self : ElementBuilder,
  class_name : String,
  getter : () -> Bool,
) -> Unit {
  self.bp.classes.push(ClassBinding::RxClassToggleFn(class_name, getter))
}

///|
/// Attaches a static content-addressed `StyleSheetEntry` slot to this element.
/// Its `class_name` composes via `ClassComposer` in CSR/SSR/Hydration, and its
/// CSS rule is collected automatically during SSR.
pub fn ElementBuilder::style_sheet(
  self : ElementBuilder,
  entry : StyleSheetEntry,
) -> Unit {
  self.bp.style_sheets.push(StyleSheetBinding::Static(entry))
}

///|
/// Binds a reactive `() -> StyleSheetEntry?` content-addressed stylesheet slot.
pub fn ElementBuilder::rx_style_sheet(
  self : ElementBuilder,
  getter : () -> StyleSheetEntry?,
) -> Unit {
  self.bp.style_sheets.push(StyleSheetBinding::RxFn(getter))
}

///|
/// Binds a reactive `@delta.Atom[StyleSheetEntry?]` content-addressed stylesheet slot.
pub fn ElementBuilder::rx_style_sheet_atom(
  self : ElementBuilder,
  atom : @delta.Atom[StyleSheetEntry?],
) -> Unit {
  self.bp.style_sheets.push(StyleSheetBinding::RxAtom(atom))
}

///|
/// Binds a reactive `@delta.Computed[StyleSheetEntry?]` content-addressed stylesheet slot.
pub fn ElementBuilder::rx_style_sheet_computed(
  self : ElementBuilder,
  comp : @delta.Computed[StyleSheetEntry?],
) -> Unit {
  self.bp.style_sheets.push(StyleSheetBinding::RxComputed(comp))
}

///|
/// Sets a static inline CSS style property (camelCase, kebab-case, or `--custom`).
pub fn ElementBuilder::style(
  self : ElementBuilder,
  prop : String,
  value : String,
) -> Unit {
  self.bp.styles.push(StyleBinding::StaticProp(prop, value))
}

///|
/// Sets a static integer inline CSS style property, automatically appending `unit`
/// (default `"px"`) for dimensional properties per `@dom.format_css_int`.
pub fn ElementBuilder::style_int(
  self : ElementBuilder,
  prop : String,
  value : Int32,
  unit~ : String = "px",
) -> Unit {
  self.bp.styles.push(
    StyleBinding::StaticProp(prop, @dom.format_css_int(prop, value, unit~)),
  )
}

///|
/// Sets a static floating-point inline CSS style property with auto-unit formatting.
pub fn ElementBuilder::style_num(
  self : ElementBuilder,
  prop : String,
  value : Double,
  unit~ : String = "px",
) -> Unit {
  self.bp.styles.push(
    StyleBinding::StaticProp(prop, @dom.format_css_number(prop, value, unit~)),
  )
}

///|
/// Sets static `style.cssText`.
pub fn ElementBuilder::style_text(
  self : ElementBuilder,
  css_text : String,
) -> Unit {
  self.bp.styles.push(StyleBinding::StaticCssText(css_text))
}

///|
/// Binds a single reactive inline style property to `Atom[String]` (`""` removes property).
pub fn ElementBuilder::rx_style_prop(
  self : ElementBuilder,
  prop : String,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxPropAtom(prop, atom))
}

///|
/// Binds a single reactive inline style property to `Atom[String?]` (`None`/`""` removes property).
pub fn ElementBuilder::rx_style_prop_opt(
  self : ElementBuilder,
  prop : String,
  atom : @delta.Atom[String?],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxPropOptAtom(prop, atom))
}

///|
/// Binds a single reactive inline style property to `Computed[String]`.
pub fn ElementBuilder::rx_style_prop_computed(
  self : ElementBuilder,
  prop : String,
  comp : @delta.Computed[String],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxPropComputed(prop, comp))
}

///|
/// Binds a single reactive inline style property to a closure `() -> String?`.
pub fn ElementBuilder::rx_style_prop_fn(
  self : ElementBuilder,
  prop : String,
  getter : () -> String?,
) -> Unit {
  self.bp.styles.push(StyleBinding::RxPropFn(prop, getter))
}

///|
/// Binds a reactive key-value inline style list (`Atom[Array[(String, String)]]`).
/// Keys written on a previous update and omitted on the next update are explicitly cleared.
pub fn ElementBuilder::rx_style(
  self : ElementBuilder,
  atom : @delta.Atom[Array[(String, String)]],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxStyleMapAtom(atom))
}

///|
/// Binds a reactive key-value inline style closure `() -> Array[(String, String)]`.
/// Keys written on a previous update and omitted on the next update are explicitly cleared.
pub fn ElementBuilder::rx_style_fn(
  self : ElementBuilder,
  getter : () -> Array[(String, String)],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxStyleMapFn(getter))
}

///|
/// Binds reactive `style.cssText` to `Atom[String]`.
pub fn ElementBuilder::rx_style_text(
  self : ElementBuilder,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.styles.push(StyleBinding::RxCssTextAtom(atom))
}

///|
/// Binds reactive `style.cssText` to a closure `() -> String`.
pub fn ElementBuilder::rx_style_text_fn(
  self : ElementBuilder,
  getter : () -> String,
) -> Unit {
  self.bp.styles.push(StyleBinding::RxCssTextFn(getter))
}

///|
/// Sets static controlled form `value` (`<input>`, `<textarea>`, `<select>`, `<option>`).
pub fn ElementBuilder::value(self : ElementBuilder, value : String) -> Unit {
  self.bp.form_bindings.push(FormBinding::StaticValue(Some(value)))
}

///|
/// Sets static optional controlled form `value` (`None` clears to `""`).
pub fn ElementBuilder::value_opt(
  self : ElementBuilder,
  value : String?,
) -> Unit {
  self.bp.form_bindings.push(FormBinding::StaticValue(value))
}

///|
/// Binds controlled form `value` to `Atom[String]`.
pub fn ElementBuilder::rx_value(
  self : ElementBuilder,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxValueAtom(atom))
}

///|
/// Binds controlled form `value` to `Atom[String?]` (`None` clears to `""`).
pub fn ElementBuilder::rx_value_opt(
  self : ElementBuilder,
  atom : @delta.Atom[String?],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxValueOptAtom(atom))
}

///|
/// Binds controlled form `value` to `Computed[String]`.
pub fn ElementBuilder::rx_value_computed(
  self : ElementBuilder,
  comp : @delta.Computed[String],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxValueComputed(comp))
}

///|
/// Binds controlled form `value` to a closure `() -> String?`.
pub fn ElementBuilder::rx_value_fn(
  self : ElementBuilder,
  getter : () -> String?,
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxValueFn(getter))
}

///|
/// Sets static controlled multi-select values for `<select multiple>`.
pub fn ElementBuilder::select_values(
  self : ElementBuilder,
  values : Array[String],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::StaticSelectValues(values))
}

///|
/// Binds controlled multi-select values to `Atom[Array[String]]`.
pub fn ElementBuilder::rx_select_values(
  self : ElementBuilder,
  atom : @delta.Atom[Array[String]],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxSelectValuesAtom(atom))
}

///|
/// Binds controlled multi-select values to a closure `() -> Array[String]`.
pub fn ElementBuilder::rx_select_values_fn(
  self : ElementBuilder,
  getter : () -> Array[String],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxSelectValuesFn(getter))
}

///|
/// Sets static controlled `checked` property and attribute.
pub fn ElementBuilder::checked(self : ElementBuilder, checked : Bool) -> Unit {
  self.bp.form_bindings.push(FormBinding::StaticChecked(checked))
}

///|
/// Binds controlled `checked` property and attribute to `Atom[Bool]`.
pub fn ElementBuilder::rx_checked(
  self : ElementBuilder,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxCheckedAtom(atom))
}

///|
/// Binds controlled `checked` property and attribute to `Computed[Bool]`.
pub fn ElementBuilder::rx_checked_computed(
  self : ElementBuilder,
  comp : @delta.Computed[Bool],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxCheckedComputed(comp))
}

///|
/// Binds controlled `checked` property and attribute to a closure `() -> Bool`.
pub fn ElementBuilder::rx_checked_fn(
  self : ElementBuilder,
  getter : () -> Bool,
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxCheckedFn(getter))
}

///|
/// Sets static controlled `selected` property and attribute on `<option>`.
pub fn ElementBuilder::selected(self : ElementBuilder, selected : Bool) -> Unit {
  self.bp.form_bindings.push(FormBinding::StaticSelected(selected))
}

///|
/// Binds controlled `selected` property and attribute to `Atom[Bool]`.
pub fn ElementBuilder::rx_selected(
  self : ElementBuilder,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxSelectedAtom(atom))
}

///|
/// Binds controlled `selected` property and attribute to `Computed[Bool]`.
pub fn ElementBuilder::rx_selected_computed(
  self : ElementBuilder,
  comp : @delta.Computed[Bool],
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxSelectedComputed(comp))
}

///|
/// Binds controlled `selected` property and attribute to a closure `() -> Bool`.
pub fn ElementBuilder::rx_selected_fn(
  self : ElementBuilder,
  getter : () -> Bool,
) -> Unit {
  self.bp.form_bindings.push(FormBinding::RxSelectedFn(getter))
}

///|
/// Sets static `multiple` boolean attribute/property on `<select>`.
pub fn ElementBuilder::multiple(self : ElementBuilder, value : Bool) -> Unit {
  self.bool_attr("multiple", value)
}

///|
/// Sets static `disabled` boolean attribute/property.
pub fn ElementBuilder::disabled(self : ElementBuilder, value : Bool) -> Unit {
  self.bool_attr("disabled", value)
}

///|
/// Binds reactive `disabled` boolean attribute/property.
pub fn ElementBuilder::rx_disabled(
  self : ElementBuilder,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.rx_bool_attr("disabled", atom)
}

///|
/// Sets static `type` attribute (e.g. `"text"`, `"checkbox"`, `"range"`).
pub fn ElementBuilder::input_type(
  self : ElementBuilder,
  value : String,
) -> Unit {
  self.attr("type", value)
}

///|
/// Registers a single-bind DOM event listener normalized through `@dom.parse_explicit_event_spec`.
pub fn ElementBuilder::on(
  self : ElementBuilder,
  name : String,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  let spec = @dom.parse_explicit_event_spec(name, capture~)
  self.bp.events.push({ spec, handler, })
}

///|
/// Registers a single-bind `click` listener.
pub fn ElementBuilder::on_click(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("click", handler, capture~)
}

///|
/// Registers a single-bind `dblclick` listener (alias-normalized via `doubleclick`).
pub fn ElementBuilder::on_dblclick(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("doubleclick", handler, capture~)
}

///|
/// Registers a single-bind `input` listener.
pub fn ElementBuilder::on_input(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("input", handler, capture~)
}

///|
/// Registers a single-bind `change` listener (alias-normalized to DOM `"input"` via `@dom.resolve_event_alias`).
pub fn ElementBuilder::on_change(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("change", handler, capture~)
}

///|
/// Registers a single-bind `submit` listener.
pub fn ElementBuilder::on_submit(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("submit", handler, capture~)
}

///|
/// Registers a single-bind `keydown` listener.
pub fn ElementBuilder::on_keydown(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("keydown", handler, capture~)
}

///|
/// Registers a single-bind `focus` listener.
pub fn ElementBuilder::on_focus(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("focus", handler, capture~)
}

///|
/// Registers a single-bind `blur` listener.
pub fn ElementBuilder::on_blur(
  self : ElementBuilder,
  handler : (@dom.DomEvent) -> Unit,
  capture~ : Bool = false,
) -> Unit {
  self.on("blur", handler, capture~)
}

///|
/// Binds a strongly-typed `Ref[DomElement]` attached after the element connects to the document.
pub fn ElementBuilder::ref_el(
  self : ElementBuilder,
  target : Ref[@dom.DomElement],
) -> Unit {
  self.bp.refs.push(ElementRefBinding::Plain(target))
}

///|
/// Binds a strongly-typed reactive `RxRef[DomElement]` attached after the element connects to the document.
pub fn ElementBuilder::rx_ref_el(
  self : ElementBuilder,
  target : RxRef[@dom.DomElement],
) -> Unit {
  self.bp.refs.push(ElementRefBinding::Reactive(target))
}

///|
/// Appends a static text child.
pub fn ElementBuilder::text(self : ElementBuilder, value : String) -> Unit {
  self.bp.children.push(ViewNode::Text(value))
}

///|
/// Appends a static boolean text child (renders `""`).
pub fn ElementBuilder::bool_text(self : ElementBuilder, value : Bool) -> Unit {
  self.bp.children.push(ViewNode::BoolText(value))
}

///|
/// Appends a reactive `Atom[String]` text child (materialized via `AtomHost`).
pub fn ElementBuilder::rx_text(
  self : ElementBuilder,
  atom : @delta.Atom[String],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::StrAtom(atom)))
}

///|
/// Appends a reactive `Atom[String?]` text child (`None` renders `""`).
pub fn ElementBuilder::rx_text_opt(
  self : ElementBuilder,
  atom : @delta.Atom[String?],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::OptStrAtom(atom)))
}

///|
/// Appends a reactive `Computed[String]` text child.
pub fn ElementBuilder::rx_text_computed(
  self : ElementBuilder,
  comp : @delta.Computed[String],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::StrComputed(comp)))
}

///|
/// Appends a reactive `Atom[Int32]` text child.
pub fn ElementBuilder::rx_text_int(
  self : ElementBuilder,
  atom : @delta.Atom[Int32],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::IntAtom(atom)))
}

///|
/// Appends a reactive `Computed[Int32]` text child.
pub fn ElementBuilder::rx_text_int_computed(
  self : ElementBuilder,
  comp : @delta.Computed[Int32],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::IntComputed(comp)))
}

///|
/// Appends a reactive `Atom[Bool]` text child (always normalizes to `""`).
pub fn ElementBuilder::rx_text_bool(
  self : ElementBuilder,
  atom : @delta.Atom[Bool],
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::BoolAtom(atom)))
}

///|
/// Appends a reactive closure `() -> String` text child.
pub fn ElementBuilder::rx_text_fn(
  self : ElementBuilder,
  getter : () -> String,
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::FnStr(getter)))
}

///|
/// Appends a reactive closure `() -> String?` text child (`None` renders `""`).
pub fn ElementBuilder::rx_text_opt_fn(
  self : ElementBuilder,
  getter : () -> String?,
) -> Unit {
  self.bp.children.push(ViewNode::AtomText(AtomTextSource::FnOptStr(getter)))
}

///|
/// Appends a single `ViewNode` child.
pub fn ElementBuilder::child(self : ElementBuilder, node : ViewNode) -> Unit {
  self.bp.children.push(node)
}

///|
/// Appends a single `ElementBuilder` child (convenience wrapper over `.to_view()`).
pub fn ElementBuilder::child_el(
  self : ElementBuilder,
  builder : ElementBuilder,
) -> Unit {
  self.bp.children.push(builder.to_view())
}

///|
/// Appends an optional `ViewNode` slot if `Some(node)` (no-op on `None`).
pub fn ElementBuilder::child_opt(
  self : ElementBuilder,
  node : ViewNode?,
) -> Unit {
  match node {
    Some(n) => self.bp.children.push(n)
    None => ()
  }
}

///|
/// Appends multiple `ViewNode` children in order.
pub fn ElementBuilder::children(
  self : ElementBuilder,
  nodes : Array[ViewNode],
) -> Unit {
  for n in nodes {
    self.bp.children.push(n)
  }
}

///|
/// Appends a reactive `ViewNode::Dynamic` child materialized by `FunctionHost`.
pub fn ElementBuilder::dynamic(
  self : ElementBuilder,
  render : () -> ViewNode,
) -> Unit {
  self.bp.children.push(ViewNode::Dynamic(render))
}

///|
/// Alias for `ElementBuilder::dynamic`: appends a reactive `ViewNode::Dynamic` child.
pub fn ElementBuilder::rx_child(
  self : ElementBuilder,
  render : () -> ViewNode,
) -> Unit {
  self.bp.children.push(ViewNode::Dynamic(render))
}

///|
/// Appends a reactive `ViewNode::RxList` child directly driven by `list`'s `ListPatch` stream.
pub fn[T] ElementBuilder::rx_list(
  self : ElementBuilder,
  list : @delta.RxList[T],
  render : (T) -> ViewNode,
) -> Unit {
  self.bp.children.push(rx_list(list, render))
}

///|
/// Appends an indexed reactive `ViewNode::RxList` child passing each row an `@delta.Atom[Int32]` index.
pub fn[T] ElementBuilder::rx_list_indexed(
  self : ElementBuilder,
  list : @delta.RxList[T],
  render : (T, @delta.Atom[Int32]) -> ViewNode,
) -> Unit {
  self.bp.children.push(rx_list_indexed(list, render))
}

///|
/// Appends a reactive `ViewNode::RxList` child directly from an `@delta.RxList[ViewNode]`.
pub fn ElementBuilder::rx_list_views(
  self : ElementBuilder,
  list : @delta.RxList[ViewNode],
) -> Unit {
  self.bp.children.push(rx_list_views(list))
}

// ---------------------------------------------------------------------------
// Global Static HTML Builders
// ---------------------------------------------------------------------------

///|
pub fn div() -> ElementBuilder {
  html_el("div")
}

///|
pub fn span() -> ElementBuilder {
  html_el("span")
}

///|
pub fn p() -> ElementBuilder {
  html_el("p")
}

///|
pub fn button() -> ElementBuilder {
  html_el("button")
}

///|
pub fn input() -> ElementBuilder {
  html_el("input")
}

///|
pub fn textarea() -> ElementBuilder {
  html_el("textarea")
}

///|
pub fn select() -> ElementBuilder {
  html_el("select")
}

///|
pub fn option() -> ElementBuilder {
  html_el("option")
}

///|
pub fn optgroup() -> ElementBuilder {
  html_el("optgroup")
}

///|
pub fn form() -> ElementBuilder {
  html_el("form")
}

///|
pub fn label() -> ElementBuilder {
  html_el("label")
}

///|
pub fn ul() -> ElementBuilder {
  html_el("ul")
}

///|
pub fn ol() -> ElementBuilder {
  html_el("ol")
}

///|
pub fn li() -> ElementBuilder {
  html_el("li")
}

///|
pub fn table() -> ElementBuilder {
  html_el("table")
}

///|
pub fn thead() -> ElementBuilder {
  html_el("thead")
}

///|
pub fn tbody() -> ElementBuilder {
  html_el("tbody")
}

///|
pub fn tr() -> ElementBuilder {
  html_el("tr")
}

///|
pub fn td() -> ElementBuilder {
  html_el("td")
}

///|
pub fn th() -> ElementBuilder {
  html_el("th")
}

///|
pub fn a() -> ElementBuilder {
  html_el("a")
}

///|
pub fn img() -> ElementBuilder {
  html_el("img")
}

///|
pub fn h1() -> ElementBuilder {
  html_el("h1")
}

///|
pub fn h2() -> ElementBuilder {
  html_el("h2")
}

///|
pub fn h3() -> ElementBuilder {
  html_el("h3")
}

///|
pub fn h4() -> ElementBuilder {
  html_el("h4")
}

///|
pub fn h5() -> ElementBuilder {
  html_el("h5")
}

///|
pub fn h6() -> ElementBuilder {
  html_el("h6")
}

///|
pub fn section() -> ElementBuilder {
  html_el("section")
}

///|
pub fn header() -> ElementBuilder {
  html_el("header")
}

///|
pub fn footer() -> ElementBuilder {
  html_el("footer")
}

///|
pub fn main_el() -> ElementBuilder {
  html_el("main")
}

///|
pub fn nav() -> ElementBuilder {
  html_el("nav")
}

///|
pub fn article() -> ElementBuilder {
  html_el("article")
}

///|
pub fn aside() -> ElementBuilder {
  html_el("aside")
}

///|
pub fn br() -> ElementBuilder {
  html_el("br")
}

///|
pub fn hr() -> ElementBuilder {
  html_el("hr")
}

///|
pub fn strong() -> ElementBuilder {
  html_el("strong")
}

///|
pub fn em() -> ElementBuilder {
  html_el("em")
}

///|
pub fn code() -> ElementBuilder {
  html_el("code")
}

///|
pub fn pre() -> ElementBuilder {
  html_el("pre")
}

// ---------------------------------------------------------------------------
// Global Static SVG Builders
// ---------------------------------------------------------------------------

///|
pub fn svg() -> ElementBuilder {
  svg_el("svg")
}

///|
pub fn g() -> ElementBuilder {
  svg_el("g")
}

///|
pub fn path() -> ElementBuilder {
  svg_el("path")
}

///|
pub fn rect() -> ElementBuilder {
  svg_el("rect")
}

///|
pub fn circle() -> ElementBuilder {
  svg_el("circle")
}

///|
pub fn line() -> ElementBuilder {
  svg_el("line")
}

///|
pub fn polyline() -> ElementBuilder {
  svg_el("polyline")
}

///|
pub fn polygon() -> ElementBuilder {
  svg_el("polygon")
}

///|
pub fn svg_text() -> ElementBuilder {
  svg_el("text")
}
