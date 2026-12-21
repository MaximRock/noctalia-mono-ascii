#!/usr/bin/env bash
# Runs every check required for a contribution:
#   1. shared/*.luau copies in <plugin>/lib/ are in sync
#   2. plugin.toml / catalog.toml / translations are valid and consistent
#   3. Noctalia's own plugin linter passes for all plugins
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fail=0
step() { printf '\n==> %s\n' "$1"; }

step "shared/ sync"
./scripts/sync-shared.sh --check || fail=1

step "manifests, catalog and translations"
PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="python3"
elif command -v python >/dev/null 2>&1; then
  PYTHON_BIN="python"
fi
if [[ -n "$PYTHON_BIN" ]]; then
  "$PYTHON_BIN" ./scripts/check-plugins.py || fail=1
else
  echo "error: python3 is required to run scripts/check-plugins.py" >&2
  fail=1
fi

step "noctalia plugins lint ."
if command -v noctalia >/dev/null 2>&1; then
  noctalia plugins lint . || fail=1
else
  echo "error: noctalia CLI is required (install Noctalia)" >&2
  fail=1
fi

if (( fail != 0 )); then
  printf '\nCHECKS FAILED\n' >&2
  exit 1
fi

printf '\nALL CHECKS PASSED\n'
