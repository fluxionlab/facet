///|
fn main {
  @core.enable_retained_diagnostics(reset=true)
  js_cleanup_stray_styles()
  let r = Runner::new()

  // Group 1 (R-07(a)): Real Chromium getComputedStyle full feature coverage
  run_test_basic_units_custom_props(r)
  run_test_nesting_and_pseudo_classes(r)
  run_test_media_and_at_rules(r)
  run_test_keyframes_animation(r)

  // Group 2 (R-07(b), R-07(c)): 120-row RxList deduplication & multi-tier cascade invariance
  run_test_rx_list_120_dedup_and_switching(r)
  run_test_multi_tier_cascade_invariance(r)

  // Group 3 (R-06, R-07(d), R-02): SSR <style data-facet-ssr> claim, promotions & multi-root
  run_test_ssr_head_claim_and_cond_b_promotion(r)
  run_test_ssr_body_container_claim_and_cond_a_promotion(r)
  run_test_ssr_portal_claim_and_variants(r)
  run_test_ssr_case_b_and_multi_root_sharing(r)

  // Group 4 (R-05, R-03, R-04): All 6 host types, pre-built SSR->Hydrate reuse & negative proofs
  run_test_all_six_hosts_and_api_variants(r)
  run_test_negative_proofs_and_isolated_target(r)

  r.report("style_browser_test")
}
