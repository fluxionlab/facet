=== delta README.mbt.md doctest proof ===
[fluxionlab/delta] test README.mbt.md:11 ("readme: signals, batch, and scope cleanup") ok
[fluxionlab/delta] test README.mbt.md:38 ("readme: incremental list pipelines via pipe and chain") ok
[fluxionlab/delta] test README.mbt.md:74 ("readme: group_by and O(1) single selection") ok
[fluxionlab/delta] test README.mbt.md:109 ("readme: RxTime linear inequality and cleanup") ok
Total tests: 23, passed: 23, failed: 0.
=== delta pub using enum/suberror proof ===
201:    // Verify CoreError::CyclicDependency is catchable through @delta alone
210:              @delta.CoreError::CyclicDependency(err_sid) => {
277:    let rinfo = @delta.ReorderInfo::from_moves(@delta.ReorderKind::Swap, [
284:      @delta.ListPatch::Reorder(info) => info.kind == @delta.ReorderKind::Swap
414:      @delta.SelectionSource::Single(sel_single),
421:      @delta.SelectionSource::Multi(sel_multi),
631:      @delta.SelectionSource::Single(s_atom),
640:      (@delta.SelectionSource::Single(s_atom), false),
=== facet full workspace moon test timing ===
wall_ms: 555.40
Total tests: 565, passed: 565, failed: 0.
