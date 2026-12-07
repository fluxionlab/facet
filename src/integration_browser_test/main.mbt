///|
fn main {
  let r = Runner::new()
  r.add("full_isomorphic_app", test_full_isomorphic_app)
  r.add("direct_hydrate_root_entry", test_direct_hydrate_root_entry)
  r.run_all()
}
