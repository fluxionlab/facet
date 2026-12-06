///|
extern "js" fn dom_smoke_mount_and_report(
  text : String,
  clean : Bool,
) -> Unit =
  #|(text, clean) => {
  #|  const root = document.getElementById('app');
  #|  const el = document.createElement('h1');
  #|  el.textContent = text;
  #|  root.appendChild(el);
  #|  const ok = root.querySelector('h1')?.textContent === text && clean === true;
  #|  window.__FACET_BROWSER_SUMMARY__ = {
  #|    suite: 'browser_smoke',
  #|    passed: ok ? 1 : 0,
  #|    failed: ok ? 0 : 1,
  #|    failures: ok ? [] : ['dom_smoke_mount_and_report failed'],
  #|  };
  #|}

///|
fn main {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut snapshot = ""
  scope.with_scope(() => {
    let label = @delta.atom(rt, "facet:" + @facet.version())
    snapshot = label.get()
  })
  scope.dispose()
  dom_smoke_mount_and_report(snapshot, rt.diagnostics().is_clean())
}
