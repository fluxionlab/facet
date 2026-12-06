///|
test "scaffold links fluxionlab/delta" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let title = @delta.atom(rt, "facet")
    assert_eq(title.get(), "facet")
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_eq(@facet.version(), "0.1.0")
  assert_eq(@facet.delta_version(), "0.1.0")
}
