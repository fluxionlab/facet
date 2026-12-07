///|
test "DetPrng determinism, seed divergence, and valid permutations" {
  let a = @fuzz.DetPrng::new(42U)
  let b = @fuzz.DetPrng::new(42U)
  let c = @fuzz.DetPrng::new(43U)
  let mut same_with_neighbor = 0
  for _i = 0; _i < 64; _i = _i + 1 {
    let va = a.next_u32()
    let vb = b.next_u32()
    let vc = c.next_u32()
    assert_eq(va, vb)
    if va == vc {
      same_with_neighbor = same_with_neighbor + 1
    }
  }
  assert_true(same_with_neighbor < 4)

  // Verify permutation moves form a strict bijection on 0..len-1.
  let rng = @fuzz.DetPrng::new(7U)
  for len = 2; len <= 10; len = len + 1 {
    let moves = rng.make_permutation_moves(len)
    let seen_old : Map[Int32, Bool] = Map([])
    let seen_new : Map[Int32, Bool] = Map([])
    for pair in moves {
      let (o, n) = pair
      assert_true(o >= 0 && o < len)
      assert_true(n >= 0 && n < len)
      assert_true(o != n)
      assert_false(seen_old.contains(o))
      assert_false(seen_new.contains(n))
      seen_old[o] = true
      seen_new[n] = true
    }
    for pair in moves {
      let (_, n) = pair
      assert_true(seen_old.contains(n))
    }
  }
}

///|
test "generate_scenario deterministic replay across identical seeds" {
  let s1 = @fuzz.generate_scenario(13U, 60)
  let s2 = @fuzz.generate_scenario(13U, 60)
  assert_eq(s1.initial, s2.initial)
  assert_eq(s1.ops, s2.ops)
  assert_eq(s1.coverage, s2.coverage)

  let o1 = @fuzz.OracleState::from_spec(s1.initial)
  let o2 = @fuzz.OracleState::from_spec(s2.initial)
  assert_eq(o1.expected_snapshot(), o2.expected_snapshot())
  for i = 0; i < s1.ops.length(); i = i + 1 {
    o1.apply(s1.ops[i])
    o2.apply(s2.ops[i])
    assert_eq(o1.expected_snapshot(), o2.expected_snapshot())
  }
}

///|
test "5 seeds x 60 steps cover all 12 RxList ops, 5 RowModes, and composite ops" {
  let total = @fuzz.OpCoverageStats::new()
  for seed = 1; seed <= 5; seed = seed + 1 {
    let sc = @fuzz.generate_scenario(seed.reinterpret_as_uint(), 60)
    total.merge(sc.coverage)
  }
  assert_true(total.all_twelve_list_ops_covered())
  assert_true(total.all_five_modes_covered())
  assert_true(total.all_composite_ops_covered())
  assert_true(total.list_splice_neg_or_oob > 0)
}

///|
test "OracleState exercises all 12 list ops, inner ops, batches, reusable & portal lifecycle" {
  let make_row = fn(
    id : Int32,
    lbl : String,
    mode : @fuzz.RowMode,
  ) -> @fuzz.OuterRowSpec {
    {
      id,
      label: lbl,
      mode,
      inner: [
        { id: id * 10 + 1, kind: Compact, tag: "c" + id.to_string(), },
        { id: id * 10 + 2, kind: Dynamic, tag: "d" + id.to_string(), },
      ],
    }
  }
  let oracle = @fuzz.OracleState::from_spec({
    seed: 99U,
    rows: [
      make_row(1, "a", ModeText),
      make_row(2, "b", ModeNestedList),
      make_row(3, "c", ModeFragment),
    ],
    reusable_owner: 2,
    reusable_label: "keep",
    portal_owners: [2, -1],
    portal_texts: ["p0txt", "p1txt"],
  })
  assert_true(oracle.is_reusable_mounted())
  let snap0 = oracle.expected_snapshot()
  assert_true(snap0.contains("<div.reuse-box[data-id=reuse]>"))
  assert_true(
    snap0.contains(
      "|PORTAL[p0]:<div.p-card[data-id=p0-2][data-slot=p0][data-owner=2]>T(p0txt)</>|PORTAL[p1]:",
    ),
  )

  // Negative start = -2 on length 3 => norm_start = 1, delete 1 removes row2.
  oracle.apply(
    @fuzz.FuzzOp::OuterList(
      @fuzz.ListOp::Splice(start=-2, delete_count=1, inserted=[]),
    ),
  )
  assert_eq(oracle.rows.length(), 2)
  assert_eq(oracle.rows[0].id, 1)
  assert_eq(oracle.rows[1].id, 3)
  assert_false(oracle.is_reusable_mounted())
  assert_true(oracle.expected_snapshot().has_suffix("|PORTAL[p0]:|PORTAL[p1]:"))

  // Push, Unshift, Pop, Shift, SetAt, Out-of-bounds Splice.
  oracle.apply(
    @fuzz.FuzzOp::OuterList(@fuzz.ListOp::Push(make_row(4, "d", ModeElement))),
  )
  oracle.apply(
    @fuzz.FuzzOp::OuterList(@fuzz.ListOp::Unshift(make_row(5, "e", ModeEmpty))),
  )
  assert_eq(oracle.rows[0].id, 5)
  assert_eq(oracle.rows[3].id, 4)

  oracle.apply(
    @fuzz.FuzzOp::OuterList(@fuzz.ListOp::Swap(start=0, new_start=2, limit=2)),
  )
  assert_eq(oracle.rows[0].id, 3)
  assert_eq(oracle.rows[1].id, 4)
  assert_eq(oracle.rows[2].id, 5)
  assert_eq(oracle.rows[3].id, 1)

  oracle.apply(
    @fuzz.FuzzOp::OuterList(
      @fuzz.ListOp::Reposition(start=2, new_start=0, limit=1),
    ),
  )
  assert_eq(oracle.rows[0].id, 5)
  assert_eq(oracle.rows[1].id, 3)

  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::Reorder([(0, 1), (1, 0)])))
  assert_eq(oracle.rows[0].id, 3)
  assert_eq(oracle.rows[1].id, 5)

  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::Pop))
  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::Shift))
  assert_eq(oracle.rows.length(), 2)
  assert_eq(oracle.rows[0].id, 5)
  assert_eq(oracle.rows[1].id, 4)

  oracle.apply(
    @fuzz.FuzzOp::OuterList(
      @fuzz.ListOp::SetAt(index=0, item=make_row(6, "f", ModeNestedList)),
    ),
  )
  assert_eq(oracle.rows[0].id, 6)

  // Out-of-bounds splice appends at tail.
  oracle.apply(
    @fuzz.FuzzOp::OuterList(
      @fuzz.ListOp::Splice(start=99, delete_count=5, inserted=[
        make_row(7, "g", ModeEmpty),
      ]),
    ),
  )
  assert_eq(oracle.rows.length(), 3)
  assert_eq(oracle.rows[2].id, 7)

  // Sort descending then ascending.
  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::SortSelf(ascending=false)))
  assert_eq(oracle.rows[0].id, 7)
  assert_eq(oracle.rows[1].id, 6)
  assert_eq(oracle.rows[2].id, 4)
  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::SortSelf(ascending=true)))
  assert_eq(oracle.rows[0].id, 4)
  assert_eq(oracle.rows[1].id, 6)
  assert_eq(oracle.rows[2].id, 7)

  // InnerList + BatchMulti + Reusable/Portal restore.
  oracle.apply(
    @fuzz.FuzzOp::BatchMulti([
      @fuzz.FuzzOp::MoveReusable(owner_row_id=6),
      @fuzz.FuzzOp::MovePortal(slot=0, owner_row_id=6),
      @fuzz.FuzzOp::UpdatePortalText(slot=0, new_text="updated-p0"),
      @fuzz.FuzzOp::InnerList(
        row_idx=1,
        op=@fuzz.ListOp::Push({ id: 99, kind: Compact, tag: "extra", }),
      ),
      @fuzz.FuzzOp::FlipInnerTag(row_idx=1, inner_idx=0, new_tag="flipped"),
    ]),
  )
  assert_true(oracle.is_reusable_mounted())
  let snap_b = oracle.expected_snapshot()
  assert_true(snap_b.contains("<div.in-c[data-id=99]>T(extra)</>"))
  assert_true(snap_b.contains("T(flipped)"))
  assert_true(
    snap_b.contains(
      "|PORTAL[p0]:<div.p-card[data-id=p0-6][data-slot=p0][data-owner=6]>T(updated-p0)</>",
    ),
  )

  // Clear and ReplaceData.
  oracle.apply(@fuzz.FuzzOp::OuterList(@fuzz.ListOp::Clear))
  assert_eq(oracle.rows.length(), 0)
  assert_false(oracle.is_reusable_mounted())
  oracle.apply(
    @fuzz.FuzzOp::OuterList(
      @fuzz.ListOp::ReplaceData([make_row(8, "h", ModeText)]),
    ),
  )
  assert_eq(oracle.rows.length(), 1)
  assert_eq(oracle.rows[0].id, 8)
}

///|
test "check_three_way_diff and format_diff_failure cover all divergence kinds" {
  let ok = @fuzz.check_three_way_diff(
    7U, 12, "outer.push", "MAIN:<div/>", "MAIN:<div/>", "MAIN:<div/>",
  )
  assert_eq(ok, None)

  // 1. CSR vs Oracle
  match
    @fuzz.check_three_way_diff(
      17U, 42, "outer.splice(start=-1,del=1,ins=2)", "MAIN:A", "MAIN:B", "MAIN:A",
    ) {
    Some(df) => {
      let msg = @fuzz.format_diff_failure(df)
      assert_true(msg.contains("seed=17"))
      assert_true(msg.contains("step=42"))
      assert_true(msg.contains("op=outer.splice(start=-1,del=1,ins=2)"))
      assert_true(msg.contains("diff=csr_vs_oracle"))
      assert_true(msg.contains("expected=MAIN:A"))
      assert_true(msg.contains("csr=MAIN:B"))
      assert_true(msg.contains("hydrate=MAIN:A"))
    }
    None => fail("expected Some(DiffFailure) for CSR divergence")
  }

  // 2. Hydrate vs Oracle
  match
    @fuzz.check_three_way_diff(
      23U, 5, "move_portal(slot=p0,owner=3)", "MAIN:A|PORTAL[p0]:X", "MAIN:A|PORTAL[p0]:X",
      "MAIN:A|PORTAL[p0]:",
    ) {
    Some(df) => {
      let msg = @fuzz.format_diff_failure(df)
      assert_true(msg.contains("seed=23"))
      assert_true(msg.contains("step=5"))
      assert_true(msg.contains("op=move_portal(slot=p0,owner=3)"))
      assert_true(msg.contains("diff=hydrate_vs_oracle"))
    }
    None => fail("expected Some(DiffFailure) for Hydrate divergence")
  }

  // 3. Both vs Oracle (identical tracks, both wrong vs oracle)
  match
    @fuzz.check_three_way_diff(
      31U, 0, "outer.clear", "MAIN:A", "MAIN:B", "MAIN:B",
    ) {
    Some(df) => {
      let msg = @fuzz.format_diff_failure(df)
      assert_true(msg.contains("seed=31"))
      assert_true(msg.contains("step=0"))
      assert_true(msg.contains("diff=both_vs_oracle"))
    }
    None => fail("expected Some(DiffFailure) for both_vs_oracle")
  }

  // 4. CSR & Hydrate diverged from each other and oracle
  match
    @fuzz.check_three_way_diff(
      32U, 9, "outer.reorder(moves=3)", "MAIN:A", "MAIN:B", "MAIN:C",
    ) {
    Some(df) => {
      let msg = @fuzz.format_diff_failure(df)
      assert_true(msg.contains("seed=32"))
      assert_true(msg.contains("step=9"))
      assert_true(msg.contains("diff=csr_and_hydrate_diverged"))
    }
    None => fail("expected Some(DiffFailure) for csr_and_hydrate_diverged")
  }
}
