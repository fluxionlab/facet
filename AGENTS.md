# AGENTS.md — `fluxionlab/facet`

Authoritative project profile, architectural invariants, package boundaries, and test gates live in [`docs/agent-project-profile.md`](docs/agent-project-profile.md). Read it first before making design or code changes.

## MoonBit 1.0 & Workspace Conventions

- `moon.work` resolves `fluxionlab/delta` from `.deps/delta` (populated idempotently by `bash scripts/ensure-deps.sh`). Never modify files inside `.deps/delta` (`/Users/camus/Work/fluxionlab/delta`).
- `moon.mod` sets `source = "src"` and `preferred_target = "js"`:
  - `src/` is the root facade package (`fluxionlab/facet`).
  - `src/<subpkg>/` defines sub-packages (`fluxionlab/facet/<subpkg>`), each containing its own `moon.pkg`, source `.mbt` files, tests (`*_test.mbt`, `*_wbtest.mbt`), and generated interface `pkg.generated.mbti`.
  - Real-browser Chromium e2e suites live in `src/<name>_browser_test/` (or `src/browser_smoke/`) with `pkgtype(kind: "executable")` and set `window.__FACET_BROWSER_SUMMARY__ = { suite, passed, failed, failures }`.
- Separate top-level items with `///|` block markers.
- Never hand-edit `*.mbti` files; run `moon info ./src && moon fmt ./src` after code changes and verify `pkg.generated.mbti` diffs.
- Before finishing any step or milestone, run `bash scripts/ci.sh` (runs formatting, `.mbti` drift check, `--deny-warn` checks, isomorphic `native`/`wasm-gc` checks for DOM-free packages, `--target js` unit tests, and Headless Chromium Playwright tests).
- `/Users/camus/Work/axii/axii` and `/Users/camus/Work/fluxionlab/delta` are **strictly read-only** from this repository.
