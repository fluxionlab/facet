///|
/// Structured DOM failure diagnostic for three-way CSR / Hydrate / Oracle
/// differential fuzzing.
#derive(Eq, Debug)
pub(all) struct DiffFailure {
  seed : UInt32
  step : Int32
  op_desc : String
  expected : String
  csr_actual : String
  hydrate_actual : String
}

///|
/// Checks whether `csr_actual`, `hydrate_actual`, and `expected` match
/// verbatim. Returns `None` on full agreement or `Some(DiffFailure)` on any
/// divergence.
pub fn check_three_way_diff(
  seed : UInt32,
  step : Int32,
  op_desc : String,
  expected : String,
  csr_actual : String,
  hydrate_actual : String,
) -> DiffFailure? {
  if csr_actual == expected && hydrate_actual == expected {
    None
  } else {
    Some({ seed, step, op_desc, expected, csr_actual, hydrate_actual, })
  }
}

///|
/// Formats a `DiffFailure` into an actionable reproduction message containing
/// exact `seed`, `step`, `op`, divergence category, and all three snapshots.
pub fn format_diff_failure(failure : DiffFailure) -> String {
  let csr_ok = failure.csr_actual == failure.expected
  let hyd_ok = failure.hydrate_actual == failure.expected
  let kind = if !csr_ok && !hyd_ok {
    if failure.csr_actual == failure.hydrate_actual {
      "both_vs_oracle"
    } else {
      "csr_and_hydrate_diverged"
    }
  } else if !csr_ok {
    "csr_vs_oracle"
  } else {
    "hydrate_vs_oracle"
  }
  let buf = StringBuilder()
  buf.write_string("seed=")
  buf.write_string(failure.seed.to_string())
  buf.write_string(" step=")
  buf.write_string(failure.step.to_string())
  buf.write_string(" op=")
  buf.write_string(failure.op_desc)
  buf.write_string(" diff=")
  buf.write_string(kind)
  buf.write_string(" | expected=")
  buf.write_string(failure.expected)
  buf.write_string(" | csr=")
  buf.write_string(failure.csr_actual)
  buf.write_string(" | hydrate=")
  buf.write_string(failure.hydrate_actual)
  buf.to_string()
}

///|
/// Canonical structural DOM serializer for a single container node.
/// Skips comment anchor nodes (`node_type == 8`), ignores empty text nodes,
/// merges contiguous non-empty text runs, and prints element tags, classes,
/// `id`, `data-id`, `data-lbl`, `data-slot`, `data-owner`, and `type`.
pub fn serialize_dom_tree(node : @dom.DomNode) -> String {
  let buf = StringBuilder()
  write_dom_children(node, buf)
  buf.to_string()
}

///|
/// Canonical structural snapshot spanning both the main root container and all
/// Portal slot containers, matching `OracleState::expected_snapshot()` byte for
/// byte.
pub fn serialize_dom_snapshot(
  main_container : @dom.DomNode,
  portal_containers : Array[(String, @dom.DomNode)],
) -> String {
  let buf = StringBuilder()
  buf.write_string("MAIN:")
  write_dom_children(main_container, buf)
  for pair in portal_containers {
    let (key, container) = pair
    buf.write_string("|PORTAL[")
    buf.write_string(key)
    buf.write_string("]:")
    write_dom_children(container, buf)
  }
  buf.to_string()
}

///|
fn flush_pending_text(pending : StringBuilder, out : StringBuilder) -> Unit {
  let text = pending.to_string()
  if !text.is_empty() {
    out.write_string("T(")
    out.write_string(text)
    out.write_char(')')
    pending.reset()
  }
}

///|
fn write_dom_children(node : @dom.DomNode, buf : StringBuilder) -> Unit {
  let pending_text = StringBuilder()
  for kid in node.child_nodes() {
    let nt = kid.node_type()
    if nt == 8 {
      continue
    } else if nt == 3 {
      let txt = kid.node_value()
      if !txt.is_empty() {
        pending_text.write_string(txt)
      }
    } else if nt == 1 {
      flush_pending_text(pending_text, buf)
      match kid.as_element() {
        Some(el) => {
          buf.write_char('<')
          buf.write_string(el.tag_name().to_lower())
          let cls = el.get_class_name()
          if !cls.is_empty() {
            buf.write_char('.')
            buf.write_string(cls)
          }
          match el.get_attribute("id") {
            Some(id_v) if !id_v.is_empty() => {
              buf.write_char('#')
              buf.write_string(id_v)
            }
            _ => ()
          }
          write_opt_attr(buf, el, "data-id")
          write_opt_attr(buf, el, "data-lbl")
          write_opt_attr(buf, el, "data-slot")
          write_opt_attr(buf, el, "data-owner")
          write_opt_attr(buf, el, "type")
          buf.write_char('>')
          write_dom_children(kid, buf)
          buf.write_string("</>")
        }
        None => ()
      }
    }
  }
  flush_pending_text(pending_text, buf)
}

///|
fn write_opt_attr(
  buf : StringBuilder,
  el : @dom.DomElement,
  name : String,
) -> Unit {
  match el.get_attribute(name) {
    Some(v) => {
      buf.write_char('[')
      buf.write_string(name)
      buf.write_char('=')
      buf.write_string(v)
      buf.write_char(']')
    }
    None => ()
  }
}
