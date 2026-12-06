///|
test "HydrationMismatchKind names, equality, and HydrateOptions construction" {
  assert_eq(
    @hydration.HydrationMismatchKind::TextMismatch.name(),
    "TextMismatch",
  )
  assert_eq(
    @hydration.HydrationMismatchKind::EmptySentinelMissing.name(),
    "EmptySentinelMissing",
  )
  assert_eq(@hydration.HydrationMismatchKind::TagMismatch.name(), "TagMismatch")
  assert_eq(@hydration.HydrationMismatchKind::AttrDrift.name(), "AttrDrift")
  assert_eq(
    @hydration.HydrationMismatchKind::CommentAnchorMissing.name(),
    "CommentAnchorMissing",
  )
  assert_eq(@hydration.HydrationMismatchKind::OrphanNode.name(), "OrphanNode")
  assert_eq(
    @hydration.HydrationMismatchKind::ListLengthMismatch.name(),
    "ListLengthMismatch",
  )
  assert_eq(
    @hydration.HydrationMismatchKind::PortalTargetMissing.name(),
    "PortalTargetMissing",
  )
  let m1 : @hydration.HydrationMismatch = {
    kind: @hydration.HydrationMismatchKind::TagMismatch,
    expected: "Element(<div>)",
    actual: "Element(<span>)",
  }
  let m2 : @hydration.HydrationMismatch = {
    kind: @hydration.HydrationMismatchKind::TagMismatch,
    expected: "Element(<div>)",
    actual: "Element(<span>)",
  }
  assert_eq(m1, m2)
  let opts = @hydration.HydrateOptions::new(on_mismatch=fn(_m) { () })
  assert_true(opts.on_mismatch is Some(_))
  assert_true(opts.portals is None)
}
