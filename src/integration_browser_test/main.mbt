///|
fn main {
  let r = Runner::new()
  r.add("full_isomorphic_app", test_full_isomorphic_app)
  r.add("direct_hydrate_root_entry", test_direct_hydrate_root_entry)
  r.add(
    "js_framework_benchmark_1000_rows", test_js_framework_benchmark_1000_rows,
  )
  r.run_all()
}
