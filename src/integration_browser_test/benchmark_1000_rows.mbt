///|
priv struct BenchRow {
  id : Int32
  label : @delta.Atom[String]
}

///|
impl Eq for BenchRow with fn equal(self, other) {
  self.id == other.id
}

///|
impl Hash for BenchRow with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.id, hasher)
}

///|
fn bench_row_label(id : Int32) -> String {
  let adjectives : Array[String] = [
    "pretty", "large", "big", "small", "tall", "short", "long", "handsome", "plain",
    "quaint", "clean", "elegant", "easy", "angry", "crazy", "helpful", "mushy", "odd",
    "unsightly", "adorable",
  ]
  let colours : Array[String] = [
    "red", "yellow", "blue", "green", "pink", "brown", "purple", "white", "black",
    "orange",
  ]
  let nouns : Array[String] = [
    "table", "chair", "house", "bbq", "desk", "car", "pony", "cookie", "sandwich",
    "burger", "pizza", "mouse", "keyboard",
  ]
  let idx = id - 1
  let adj = adjectives[idx % adjectives.length()]
  let col = colours[idx / adjectives.length() % colours.length()]
  let noun = nouns[idx /
    (adjectives.length() * colours.length()) %
    nouns.length()]
  adj + " " + col + " " + noun + " #" + id.to_string()
}

///|
fn make_bench_rows(
  rt : @delta.Runtime,
  start_id : Int32,
  count : Int32,
) -> Array[BenchRow] {
  let out : Array[BenchRow] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    let id = start_id + i
    out.push({ id, label: @delta.atom(rt, bench_row_label(id)), })
  }
  out
}

///|
fn collect_tr_elements(tbody : @facet.DomElement) -> Array[@facet.DomElement] {
  let out : Array[@facet.DomElement] = []
  let mut cur = tbody.as_node().first_child()
  while true {
    match cur {
      Some(node) => {
        match node.as_element() {
          Some(el) => if el.tag_name() == "TR" { out.push(el) }
          None => ()
        }
        cur = node.next_sibling()
      }
      None => break
    }
  }
  out
}

///|
fn count_comments_recursive(root : @facet.DomNode) -> (Int32, Int32, Int32) {
  let mut total : Int32 = 0
  let mut rx_list_anchors : Int32 = 0
  let mut rx_list_item_anchors : Int32 = 0
  let stack : Array[@facet.DomNode] = [root]
  while !stack.is_empty() {
    let parent = stack.pop().unwrap()
    let mut cur = parent.first_child()
    while true {
      match cur {
        Some(node) => {
          match node.as_comment() {
            Some(c) => {
              total = total + 1
              let data = c.data()
              if data == "rx list" {
                rx_list_anchors = rx_list_anchors + 1
              } else if data == "rx list item" {
                rx_list_item_anchors = rx_list_item_anchors + 1
              }
            }
            None => if node.first_child() is Some(_) { stack.push(node) }
          }
          cur = node.next_sibling()
        }
        None => break
      }
    }
  }
  (total, rx_list_anchors, rx_list_item_anchors)
}

///|
fn row_label_text(tr : @facet.DomElement) -> String {
  match tr.query_selector("a.lbl") {
    Some(a) => a.as_node().text_content()
    None => ""
  }
}

///|
/// `js-framework-benchmark` standard 1,000 / 2,000-row 7-stage performance
/// and four-layer zero-residual stress gate in real Headless Chromium:
/// 1. Create 1,000 rows (100% CompactElementHost, 0 `<!--rx list item-->`, only 1 `<!--rx list-->`)
/// 2. Update every 10th row (100 rows updated, 900 unchanged, 100% `<tr>` identity preserved)
/// 3. Swap first & last rows `swap(0, 999)` (exact DOM swap, 0 row creation/destruction)
/// 4. Append 1,000 rows to 2,000 rows (2,000 CompactElementHost, 0 item comments, first 1,000 preserved)
/// 5. Single-row highlight O(1) switch via `@delta.create_single_selection` (strictly 2 evals per switch)
/// 6. Clear 2,000 rows (`rows.clear()` + row label dispose -> 0 CompactElementHost / bindings / listeners)
/// 7. `root.destroy()` & strict 4-layer zero-residual check (`facet`, `style_dom`, `dom_state`, `@delta`)
fn test_js_framework_benchmark_1000_rows(r : Runner, done : () -> Unit) -> Unit {
  let rt = @delta.Runtime::new()
  let (app, _) = fresh_app_and_portal()

  let rows : @delta.RxList[BenchRow] = @delta.rx_list(rt, [])
  let selected : @delta.Atom[BenchRow?] = @delta.atom(rt, None)
  let row_pairs = @delta.create_single_selection(rows, selected)
  let class_eval_count : Ref[Int32] = Ref(0)
  let tbody_ref : @facet.Ref[@facet.DomElement] = @facet.create_ref()
  let all_created_rows : Array[BenchRow] = []

  let root = @facet.create_root(rt, app)
  root.render_el(
    @facet.table()
    ..id("bench-table")
    ..class("table table-hover table-striped test-data")
    ..child_el(
      @facet.tbody()
      ..id("bench-tbody")
      ..ref_el(tbody_ref)
      ..rx_list(row_pairs, fn(pair) {
        let (row, is_sel) = pair
        @facet.tr()
        ..attr("data-row-id", row.id.to_string())
        ..rx_class_fn(fn() {
          class_eval_count.val = class_eval_count.val + 1
          if is_sel.get() {
            "danger"
          } else {
            ""
          }
        })
        ..children([
          @facet.td()..class("col-md-1")..text(row.id.to_string()).to_view(),
          @facet.td()
          ..class("col-md-4")
          ..child_el(
            @facet.a()
            ..class("lbl")
            ..on_click(fn(_) { selected.set(Some(row)) })
            ..rx_text(row.label),
          )
          .to_view(),
        ])
        .to_view()
      }),
    ),
  )

  let tbody_el = tbody_ref.get().unwrap()
  let tbody_node = tbody_el.as_node()
  let base_facet_diag = @facet.get_retained_diagnostics(rt)
  let base_delta_diag = rt.diagnostics()

  // ===== Stage 1: Create 1,000 rows =====
  let t1_start = js_perf_now()
  let first_1000 = make_bench_rows(rt, 1, 1000)
  rows.push_all(first_1000)
  let t1_ms = js_perf_now() - t1_start
  r.add_metric("bench_1_create_1000=" + js_format_ms(t1_ms))
  for row in first_1000 {
    all_created_rows.push(row)
  }

  let diag1 = @facet.get_retained_diagnostics(rt)
  r.check_eq_int(
    "stage1_compact_hosts_1000",
    diag1.active_hosts_of(@facet.HostKind::CompactElementHost),
    1000,
  )
  r.check_eq_int("stage1_compact_field_1000", diag1.compact_hosts_active, 1000)
  r.check_eq_int("stage1_dom_listeners_1000", diag1.dom_listeners_active, 1000)

  let trs_1 = collect_tr_elements(tbody_el)
  r.check_eq_int("stage1_tr_count_1000", trs_1.length(), 1000)
  r.check_eq_int(
    "stage1_tbody_child_count_1001",
    tbody_node.child_count(),
    1001,
  )
  let (c1_total, c1_list, c1_item) = count_comments_recursive(tbody_node)
  r.check_eq_int("stage1_item_comments_0", c1_item, 0)
  r.check_eq_int("stage1_list_anchor_comments_1", c1_list, 1)
  r.check_eq_int("stage1_total_comments_1", c1_total, 1)
  r.check_eq_str(
    "stage1_first_row_text",
    row_label_text(trs_1[0]),
    bench_row_label(1),
  )
  r.check_eq_str(
    "stage1_last_row_text",
    row_label_text(trs_1[999]),
    bench_row_label(1000),
  )

  // ===== Stage 2: Update every 10th row (100 rows) =====
  let compact_created_before_s2 = diag1.hosts_created
    .get("CompactElementHost")
    .unwrap_or(0)
  let compact_destroyed_before_s2 = diag1.hosts_destroyed
    .get("CompactElementHost")
    .unwrap_or(0)

  let t2_start = js_perf_now()
  @delta.batch(rt, fn() {
    let mut i = 0
    while i < 1000 {
      let row = first_1000[i]
      row.label.set(row.label.peek() + " !!!")
      i = i + 10
    }
  })
  let t2_ms = js_perf_now() - t2_start
  r.add_metric("bench_2_update_every_10th=" + js_format_ms(t2_ms))

  let trs_2 = collect_tr_elements(tbody_el)
  r.check_eq_int("stage2_tr_count_1000", trs_2.length(), 1000)
  let mut s2_identity_ok : Int32 = 0
  let mut s2_updated_ok : Int32 = 0
  let mut s2_unchanged_ok : Int32 = 0
  for i = 0; i < 1000; i = i + 1 {
    if trs_1[i].same_element(trs_2[i]) {
      s2_identity_ok = s2_identity_ok + 1
    }
    let base = bench_row_label(i + 1)
    let actual_text = row_label_text(trs_2[i])
    if i % 10 == 0 {
      if actual_text == base + " !!!" {
        s2_updated_ok = s2_updated_ok + 1
      }
    } else if actual_text == base {
      s2_unchanged_ok = s2_unchanged_ok + 1
    }
  }
  r.check_eq_int("stage2_all_1000_tr_identity_preserved", s2_identity_ok, 1000)
  r.check_eq_int("stage2_100_rows_updated_exact", s2_updated_ok, 100)
  r.check_eq_int("stage2_900_rows_unchanged_exact", s2_unchanged_ok, 900)

  let diag2 = @facet.get_retained_diagnostics(rt)
  r.check_eq_int(
    "stage2_compact_hosts_1000",
    diag2.active_hosts_of(@facet.HostKind::CompactElementHost),
    1000,
  )
  r.check_eq_int(
    "stage2_zero_compact_created",
    diag2.hosts_created.get("CompactElementHost").unwrap_or(0),
    compact_created_before_s2,
  )
  r.check_eq_int(
    "stage2_zero_compact_destroyed",
    diag2.hosts_destroyed.get("CompactElementHost").unwrap_or(0),
    compact_destroyed_before_s2,
  )

  // ===== Stage 3: Swap first & last rows (swap(0, 999)) =====
  let pre_first = trs_2[0]
  let pre_last = trs_2[999]
  let compact_created_before_s3 = diag2.hosts_created
    .get("CompactElementHost")
    .unwrap_or(0)
  let compact_destroyed_before_s3 = diag2.hosts_destroyed
    .get("CompactElementHost")
    .unwrap_or(0)

  let t3_start = js_perf_now()
  rows.swap(0, 999)
  let t3_ms = js_perf_now() - t3_start
  r.add_metric("bench_3_swap_rows=" + js_format_ms(t3_ms))

  let trs_3 = collect_tr_elements(tbody_el)
  r.check_eq_int("stage3_tr_count_1000", trs_3.length(), 1000)
  r.check("stage3_first_is_old_last", trs_3[0].same_element(pre_last))
  r.check("stage3_last_is_old_first", trs_3[999].same_element(pre_first))
  r.check_eq_str(
    "stage3_first_row_id_1000",
    trs_3[0].get_attribute("data-row-id").unwrap_or(""),
    "1000",
  )
  r.check_eq_str(
    "stage3_first_row_text_1000",
    row_label_text(trs_3[0]),
    bench_row_label(1000),
  )
  r.check_eq_str(
    "stage3_last_row_id_1",
    trs_3[999].get_attribute("data-row-id").unwrap_or(""),
    "1",
  )
  r.check_eq_str(
    "stage3_last_row_text_1_updated",
    row_label_text(trs_3[999]),
    bench_row_label(1) + " !!!",
  )
  let mut s3_middle_ok : Int32 = 0
  for i = 1; i < 999; i = i + 1 {
    if trs_2[i].same_element(trs_3[i]) {
      s3_middle_ok = s3_middle_ok + 1
    }
  }
  r.check_eq_int("stage3_middle_998_rows_unchanged", s3_middle_ok, 998)

  let diag3 = @facet.get_retained_diagnostics(rt)
  r.check_eq_int(
    "stage3_compact_hosts_1000",
    diag3.active_hosts_of(@facet.HostKind::CompactElementHost),
    1000,
  )
  r.check_eq_int(
    "stage3_zero_compact_created",
    diag3.hosts_created.get("CompactElementHost").unwrap_or(0),
    compact_created_before_s3,
  )
  r.check_eq_int(
    "stage3_zero_compact_destroyed",
    diag3.hosts_destroyed.get("CompactElementHost").unwrap_or(0),
    compact_destroyed_before_s3,
  )

  // ===== Stage 4: Append 1,000 rows (to 2,000 rows) =====
  let t4_start = js_perf_now()
  let next_1000 = make_bench_rows(rt, 1001, 1000)
  rows.push_all(next_1000)
  let t4_ms = js_perf_now() - t4_start
  r.add_metric("bench_4_append_1000=" + js_format_ms(t4_ms))
  for row in next_1000 {
    all_created_rows.push(row)
  }

  let diag4 = @facet.get_retained_diagnostics(rt)
  r.check_eq_int(
    "stage4_compact_hosts_2000",
    diag4.active_hosts_of(@facet.HostKind::CompactElementHost),
    2000,
  )
  r.check_eq_int("stage4_compact_field_2000", diag4.compact_hosts_active, 2000)
  r.check_eq_int("stage4_dom_listeners_2000", diag4.dom_listeners_active, 2000)

  let trs_4 = collect_tr_elements(tbody_el)
  r.check_eq_int("stage4_tr_count_2000", trs_4.length(), 2000)
  r.check_eq_int(
    "stage4_tbody_child_count_2001",
    tbody_node.child_count(),
    2001,
  )
  let (c4_total, c4_list, c4_item) = count_comments_recursive(tbody_node)
  r.check_eq_int("stage4_item_comments_0", c4_item, 0)
  r.check_eq_int("stage4_list_anchor_comments_1", c4_list, 1)
  r.check_eq_int("stage4_total_comments_1", c4_total, 1)

  let mut s4_first_1000_preserved : Int32 = 0
  for i = 0; i < 1000; i = i + 1 {
    if trs_3[i].same_element(trs_4[i]) {
      s4_first_1000_preserved = s4_first_1000_preserved + 1
    }
  }
  r.check_eq_int(
    "stage4_first_1000_tr_identity_preserved", s4_first_1000_preserved, 1000,
  )
  r.check_eq_str(
    "stage4_row_1001_id",
    trs_4[1000].get_attribute("data-row-id").unwrap_or(""),
    "1001",
  )
  r.check_eq_str(
    "stage4_row_2000_id",
    trs_4[1999].get_attribute("data-row-id").unwrap_or(""),
    "2000",
  )

  // ===== Stage 5: Single-row highlight O(1) switch (strictly 2 rows re-evaluated) =====
  // First establish an initial selected row (index 10 -> id 11)
  class_eval_count.val = 0
  selected.set(Some(first_1000[10]))
  r.check_eq_int("stage5_initial_select_1_eval", class_eval_count.val, 1)
  r.check_eq_str(
    "stage5_initial_selected_class",
    trs_4[10].get_class_name(),
    "danger",
  )

  // Timed O(1) switch from index 10 to index 1500 (next_1000[500], id 1501)
  class_eval_count.val = 0
  let t5_start = js_perf_now()
  selected.set(Some(next_1000[500]))
  let t5_ms = js_perf_now() - t5_start
  r.add_metric("bench_5_select_row_o1=" + js_format_ms(t5_ms))

  r.check_eq_int("stage5_switch_strictly_2_evals", class_eval_count.val, 2)
  r.check_eq_str("stage5_old_row_cleared", trs_4[10].get_class_name(), "")
  r.check_eq_str(
    "stage5_new_row_highlighted",
    trs_4[1500].get_class_name(),
    "danger",
  )

  let mut danger_rows : Int32 = 0
  let mut empty_class_rows : Int32 = 0
  for i = 0; i < 2000; i = i + 1 {
    let cls = trs_4[i].get_class_name()
    if cls == "danger" {
      danger_rows = danger_rows + 1
    } else if cls == "" {
      empty_class_rows = empty_class_rows + 1
    }
  }
  r.check_eq_int("stage5_only_1_row_has_danger_class", danger_rows, 1)
  r.check_eq_int("stage5_other_1999_rows_empty_class", empty_class_rows, 1999)

  // Second O(1) switch triggered via real DOM click on swapped row 0 (id 1000)
  class_eval_count.val = 0
  trs_4[0].query_selector("a.lbl").unwrap().click()
  r.check_eq_int(
    "stage5_click_switch_strictly_2_evals",
    class_eval_count.val,
    2,
  )
  r.check_eq_str("stage5_click_prev_cleared", trs_4[1500].get_class_name(), "")
  r.check_eq_str(
    "stage5_click_target_selected",
    trs_4[0].get_class_name(),
    "danger",
  )

  // ===== Stage 6: Clear entire 2,000-row table =====
  let t6_start = js_perf_now()
  rows.clear()
  for row in all_created_rows {
    row.label.dispose()
  }
  let t6_ms = js_perf_now() - t6_start
  r.add_metric("bench_6_clear_2000=" + js_format_ms(t6_ms))

  let diag6 = @facet.get_retained_diagnostics(rt)
  r.check_eq_int(
    "stage6_compact_hosts_0",
    diag6.active_hosts_of(@facet.HostKind::CompactElementHost),
    0,
  )
  r.check_eq_int("stage6_compact_field_0", diag6.compact_hosts_active, 0)
  r.check_eq_int(
    "stage6_atom_hosts_0",
    diag6.active_hosts_of(@facet.HostKind::AtomHost),
    0,
  )
  r.check_eq_int(
    "stage6_only_shell_static_hosts_1",
    diag6.active_hosts_of(@facet.HostKind::StaticHost),
    base_facet_diag.active_hosts_of(@facet.HostKind::StaticHost),
  )
  r.check_eq_int(
    "stage6_total_active_hosts_back_to_shell_baseline",
    diag6.total_active_hosts,
    base_facet_diag.total_active_hosts,
  )
  r.check_eq_int(
    "stage6_light_bindings_0",
    diag6.total_active_light_bindings,
    0,
  )
  r.check_eq_int("stage6_dom_listeners_0", diag6.dom_listeners_active, 0)
  let delta_diag6 = rt.diagnostics()
  r.check_eq_int(
    "stage6_delta_atoms_back_to_shell_baseline",
    delta_diag6.active_atoms,
    base_delta_diag.active_atoms,
  )
  r.check_eq_int(
    "stage6_delta_effects_back_to_shell_baseline",
    delta_diag6.active_effects,
    base_delta_diag.active_effects,
  )
  r.check_eq_int(
    "stage6_delta_scopes_back_to_shell_baseline",
    delta_diag6.active_scopes,
    base_delta_diag.active_scopes,
  )
  r.check_eq_int("stage6_tr_count_0", collect_tr_elements(tbody_el).length(), 0)
  r.check_eq_int("stage6_tbody_child_count_1", tbody_node.child_count(), 1)
  let (c6_total, c6_list, c6_item) = count_comments_recursive(tbody_node)
  r.check_eq_int("stage6_item_comments_0", c6_item, 0)
  r.check_eq_int("stage6_list_anchor_comments_1", c6_list, 1)
  r.check_eq_int("stage6_total_comments_1", c6_total, 1)

  // ===== Stage 7: root.destroy() & strict 4-layer zero-residual assertion =====
  let t7_start = js_perf_now()
  root.destroy()
  row_pairs.dispose()
  rows.dispose()
  selected.dispose()
  let t7_ms = js_perf_now() - t7_start
  r.add_metric("bench_7_destroy_root=" + js_format_ms(t7_ms))

  r.check("stage7_tbody_ref_detached", tbody_ref.get() is None)
  r.check_eq_int("stage7_app_children_0", app.as_node().child_count(), 0)
  r.check_four_layers_clean("stage7_after_bench_destroy", rt)
  done()
}
