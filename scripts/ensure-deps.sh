#!/usr/bin/env bash
set -euo pipefail

TARGET_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
mkdir -p "$TARGET_ROOT/.deps"

# Resolve local fluxionlab/delta checkout across main repo, sibling worktrees, or clean /tmp clones.
DELTA_SRC=""
if [[ -n "${DELTA_DIR:-}" && -f "${DELTA_DIR}/moon.mod" ]]; then
  DELTA_SRC="$(cd "$DELTA_DIR" && pwd)"
elif [[ -f "$TARGET_ROOT/../delta/moon.mod" ]]; then
  DELTA_SRC="$(cd "$TARGET_ROOT/../delta" && pwd)"
elif [[ -f "/Users/camus/Work/fluxionlab/delta/moon.mod" ]]; then
  DELTA_SRC="/Users/camus/Work/fluxionlab/delta"
else
  echo "error: cannot locate fluxionlab/delta checkout (checked \$DELTA_DIR, ../delta, /Users/camus/Work/fluxionlab/delta)" >&2
  exit 1
fi

ln -sfn "$DELTA_SRC" "$TARGET_ROOT/.deps/delta"

# Link Playwright runtime for headless Chromium verification without network installs.
PW_SRC=""
if [[ -n "${PLAYWRIGHT_MODULE_DIR:-}" && -f "${PLAYWRIGHT_MODULE_DIR}/index.mjs" ]]; then
  PW_SRC="$PLAYWRIGHT_MODULE_DIR"
elif [[ -f "/Users/camus/Work/axii/axii/node_modules/playwright/index.mjs" ]]; then
  PW_SRC="/Users/camus/Work/axii/axii/node_modules/playwright"
fi

if [[ -n "$PW_SRC" ]]; then
  ln -sfn "$PW_SRC" "$TARGET_ROOT/.deps/playwright"
fi
