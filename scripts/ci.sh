#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

echo "==> [0/6] Ensuring local workspace & Playwright dependencies..."
bash scripts/ensure-deps.sh "$ROOT_DIR"

echo "==> [1/6] Checking formatting (moon fmt --check ./src)..."
moon fmt --check ./src

echo "==> [2/6] Updating & verifying package interfaces (.mbti)..."
moon info ./src
if ! git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'; then
  echo "error: .mbti interface files under src/ are out of date. Run 'moon info ./src && moon fmt ./src' and commit the updated .mbti files." >&2
  exit 1
fi

echo "==> [3/6] Typechecking JS frontend packages (moon check --deny-warn --target js ./src)..."
moon check --deny-warn --target js ./src

echo "==> [4/6] Checking & testing DOM-free isomorphic packages across native & wasm-gc (when present)..."
ISOMORPHIC_PKGS=()
for d in src/ssr src/style; do
  if [[ -f "$d/moon.pkg" ]]; then
    ISOMORPHIC_PKGS+=("./$d")
  fi
done
if [[ ${#ISOMORPHIC_PKGS[@]} -gt 0 ]]; then
  moon check --deny-warn --target native "${ISOMORPHIC_PKGS[@]}"
  moon check --deny-warn --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
  moon test --target native "${ISOMORPHIC_PKGS[@]}"
  moon test --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
else
  echo "  (no isomorphic src/ssr or src/style package yet; skipped)"
fi

echo "==> [5/6] Running MoonBit JS unit & snapshot test suites (moon test --target js ./src)..."
moon test --target js ./src

echo "==> [6/6] Running real Headless Chromium DOM suites (Playwright)..."
node scripts/browser-test.mjs

echo "==> All facet CI gates passed."
