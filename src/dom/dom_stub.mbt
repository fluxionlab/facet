///|
priv enum RawDomNode {
  Stub
}

///|
priv enum RawDomElement {
  Stub
}

///|
priv enum RawDomText {
  Stub
}

///|
priv enum RawDomComment {
  Stub
}

///|
priv enum RawDomFragment {
  Stub
}

///|
priv enum RawDomEvent {}

///|
priv enum RawDomRange {
  Stub
}

///|
priv enum RawEventListenerHandle {
  Stub
}

///|
priv enum RawNodeList {
  Stub
}

///|
priv enum RawElementList {
  Stub
}

///|
priv enum RawJsStrArray {
  Stub
}

///|
fn raw_create_html_element(_tag : String) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_create_svg_element(_ns : String, _tag : String) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_create_text_node(_text : String) -> RawDomText {
  RawDomText::Stub
}

///|
fn raw_create_comment(_text : String) -> RawDomComment {
  RawDomComment::Stub
}

///|
fn raw_create_document_fragment() -> RawDomFragment {
  RawDomFragment::Stub
}

///|
fn raw_create_range() -> RawDomRange {
  RawDomRange::Stub
}

///|
fn raw_get_element_by_id(_id : String) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_document_body() -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_query_selector(
  _root : RawDomElement,
  _selector : String,
) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_query_selector_all(
  _root : RawDomElement,
  _selector : String,
) -> RawElementList {
  RawElementList::Stub
}

///|
fn raw_element_list_length(_list : RawElementList) -> Int32 {
  0
}

///|
fn raw_element_list_item(
  _list : RawElementList,
  _index : Int32,
) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_null_node() -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_node_is_null(_node : RawDomNode) -> Bool {
  true
}

///|
fn raw_element_is_null(_el : RawDomElement) -> Bool {
  true
}

///|
fn raw_element_as_node(_el : RawDomElement) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_text_as_node(_text : RawDomText) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_comment_as_node(_comment : RawDomComment) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_fragment_as_node(_frag : RawDomFragment) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_same_node(_a : RawDomNode, _b : RawDomNode) -> Bool {
  false
}

///|
fn raw_same_element(_a : RawDomElement, _b : RawDomElement) -> Bool {
  false
}

///|
fn raw_node_type(_node : RawDomNode) -> Int32 {
  0
}

///|
fn raw_node_is_connected(_node : RawDomNode) -> Bool {
  false
}

///|
fn raw_node_to_element_unchecked(_node : RawDomNode) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_node_to_text_unchecked(_node : RawDomNode) -> RawDomText {
  RawDomText::Stub
}

///|
fn raw_node_to_comment_unchecked(_node : RawDomNode) -> RawDomComment {
  RawDomComment::Stub
}

///|
fn raw_parent_node(_node : RawDomNode) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_parent_element(_node : RawDomNode) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_first_child(_node : RawDomNode) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_last_child(_node : RawDomNode) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_next_sibling(_node : RawDomNode) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_previous_sibling(_node : RawDomNode) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_child_count(_node : RawDomNode) -> Int32 {
  0
}

///|
fn raw_child_nodes(_node : RawDomNode) -> RawNodeList {
  RawNodeList::Stub
}

///|
fn raw_node_list_length(_list : RawNodeList) -> Int32 {
  0
}

///|
fn raw_node_list_item(_list : RawNodeList, _index : Int32) -> RawDomNode {
  RawDomNode::Stub
}

///|
fn raw_append_child(_parent : RawDomNode, _child : RawDomNode) -> Unit {
  ()
}

///|
fn raw_insert_before(
  _parent : RawDomNode,
  _new_node : RawDomNode,
  _ref_node : RawDomNode,
) -> Unit {
  ()
}

///|
fn raw_remove_child(_parent : RawDomNode, _child : RawDomNode) -> Unit {
  ()
}

///|
fn raw_remove_node(_node : RawDomNode) -> Unit {
  ()
}

///|
fn raw_replace_children_with_node(
  _parent : RawDomNode,
  _node : RawDomNode,
) -> Unit {
  ()
}

///|
fn raw_clear_children(_parent : RawDomNode) -> Unit {
  ()
}

///|
fn raw_insert_range_before(
  _first : RawDomNode,
  _last : RawDomNode,
  _ref_node : RawDomNode,
) -> Unit {
  ()
}

///|
fn raw_move_range_to_fragment(
  _first : RawDomNode,
  _last : RawDomNode,
  _fragment : RawDomFragment,
) -> Unit {
  ()
}

///|
fn raw_delete_node_range(_first : RawDomNode, _last : RawDomNode) -> Unit {
  ()
}

///|
fn raw_get_text_content(_node : RawDomNode) -> String {
  ""
}

///|
fn raw_set_text_content(_node : RawDomNode, _text : String) -> Unit {
  ()
}

///|
fn raw_get_node_value(_node : RawDomNode) -> String {
  ""
}

///|
fn raw_set_node_value(_node : RawDomNode, _value : String) -> Unit {
  ()
}

///|
fn raw_text_set_data(_text : RawDomText, _value : String) -> Unit {
  ()
}

///|
fn raw_tag_name(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_namespace_uri(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_has_attribute(_el : RawDomElement, _name : String) -> Bool {
  false
}

///|
fn raw_get_attribute_unchecked(_el : RawDomElement, _name : String) -> String {
  ""
}

///|
fn raw_set_attribute(
  _el : RawDomElement,
  _name : String,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_remove_attribute(_el : RawDomElement, _name : String) -> Unit {
  ()
}

///|
fn raw_set_attribute_ns(
  _el : RawDomElement,
  _ns : String,
  _name : String,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_remove_attribute_ns(
  _el : RawDomElement,
  _ns : String,
  _name : String,
) -> Unit {
  ()
}

///|
fn raw_set_attr_only_prop(
  _el : RawDomElement,
  _name : String,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_set_html_prop_or_attr(
  _el : RawDomElement,
  _name : String,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_remove_html_prop_or_attr(_el : RawDomElement, _name : String) -> Unit {
  ()
}

///|
fn raw_set_disabled(_el : RawDomElement, _value : Bool) -> Unit {
  ()
}

///|
fn raw_clear_bool_attr(
  _el : RawDomElement,
  _name : String,
  _is_svg : Bool,
) -> Unit {
  ()
}

///|
fn raw_set_class_name(_el : RawDomElement, _value : String) -> Unit {
  ()
}

///|
fn raw_get_class_name(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_set_style_css_text(_el : RawDomElement, _css_text : String) -> Unit {
  ()
}

///|
fn raw_set_style_property(
  _el : RawDomElement,
  _prop : String,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_get_style_property(_el : RawDomElement, _prop : String) -> String {
  ""
}

///|
fn raw_get_inner_html(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_set_inner_html(_el : RawDomElement, _html : String) -> Unit {
  ()
}

///|
fn raw_get_outer_html(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_focus(_el : RawDomElement) -> Unit {
  ()
}

///|
fn raw_blur(_el : RawDomElement) -> Unit {
  ()
}

///|
fn raw_set_input_value(
  _el : RawDomElement,
  _has_value : Bool,
  _value : String,
) -> Unit {
  ()
}

///|
fn raw_str_array_new() -> RawJsStrArray {
  RawJsStrArray::Stub
}

///|
fn raw_str_array_push(_arr : RawJsStrArray, _s : String) -> Unit {
  ()
}

///|
fn raw_set_select_values(_el : RawDomElement, _values : RawJsStrArray) -> Unit {
  ()
}

///|
fn raw_replay_owner_select_value(_el : RawDomElement) -> Unit {
  ()
}

///|
fn raw_get_input_value(_el : RawDomElement) -> String {
  ""
}

///|
fn raw_set_checked(_el : RawDomElement, _checked : Bool) -> Unit {
  ()
}

///|
fn raw_get_checked(_el : RawDomElement) -> Bool {
  false
}

///|
fn raw_set_selected(_el : RawDomElement, _selected : Bool) -> Unit {
  ()
}

///|
fn raw_get_selected(_el : RawDomElement) -> Bool {
  false
}

///|
fn raw_set_multiple(_el : RawDomElement, _multiple : Bool) -> Unit {
  ()
}

///|
fn raw_add_event_listener(
  _el : RawDomElement,
  _event_name : String,
  _capture : Bool,
  _handler : (RawDomEvent) -> Unit,
) -> RawEventListenerHandle {
  RawEventListenerHandle::Stub
}

///|
fn raw_remove_event_listener(
  _el : RawDomElement,
  _event_name : String,
  _capture : Bool,
  _handle : RawEventListenerHandle,
) -> Unit {
  ()
}

///|
fn raw_dispatch_simple_event(
  _el : RawDomElement,
  _event_name : String,
  _bubbles : Bool,
) -> Bool {
  false
}

///|
fn raw_click(_el : RawDomElement) -> Unit {
  ()
}

///|
fn raw_event_type(_evt : RawDomEvent) -> String {
  ""
}

///|
fn raw_event_target(_evt : RawDomEvent) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_event_current_target(_evt : RawDomEvent) -> RawDomElement {
  RawDomElement::Stub
}

///|
fn raw_event_prevent_default(_evt : RawDomEvent) -> Unit {
  ()
}

///|
fn raw_event_stop_propagation(_evt : RawDomEvent) -> Unit {
  ()
}

///|
fn raw_event_target_value(_evt : RawDomEvent) -> String {
  ""
}

///|
fn raw_event_target_checked(_evt : RawDomEvent) -> Bool {
  false
}

///|
fn raw_range_set_start_before(_range : RawDomRange, _node : RawDomNode) -> Unit {
  ()
}

///|
fn raw_range_set_end_after(_range : RawDomRange, _node : RawDomNode) -> Unit {
  ()
}

///|
fn raw_range_delete_contents(_range : RawDomRange) -> Unit {
  ()
}

///|
fn raw_run_catching_abort(f : () -> Unit, _on_error : (String) -> Unit) -> Bool {
  f()
  false
}
