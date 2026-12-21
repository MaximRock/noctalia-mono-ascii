#!/usr/bin/env bash
# Синхронизирует общие Luau-файлы из shared/ в <plugin>/lib/.
# Использование:
#   scripts/sync-shared.sh          # скопировать shared/*.luau во все плагины
#   scripts/sync-shared.sh --check  # проверить копии (для CI), exit 1 при расхождении
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHARED_DIR="$ROOT/shared"
MODE="sync"

if [[ $# -gt 1 ]]; then
  echo "usage: ${0##*/} [--check]" >&2
  exit 2
fi

case "${1:-}" in
  "")
    ;;
  --check)
    MODE="check"
    ;;
  -h|--help)
    echo "usage: ${0##*/} [--check]"
    echo "  (no args)  copy shared/*.luau into <plugin>/lib/"
    echo "  --check    verify copies match shared/ (exit 1 on drift)"
    exit 0
    ;;
  *)
    echo "unknown option: $1" >&2
    echo "usage: ${0##*/} [--check]" >&2
    exit 2
    ;;
esac

shopt -s nullglob
shared_files=("$SHARED_DIR"/*.luau)
if (( ${#shared_files[@]} == 0 )); then
  echo "error: no .luau files in $SHARED_DIR" >&2
  exit 1
fi

plugins=()
for toml in "$ROOT"/*/plugin.toml; do
  plugins+=("$(dirname "$toml")")
done
if (( ${#plugins[@]} == 0 )); then
  echo "error: no plugins found under $ROOT" >&2
  exit 1
fi

# cmp может отсутствовать в минимальных контейнерах (Arch base без diffutils),
# поэтому есть запасное сравнение средствами bash.
files_equal() {
  if command -v cmp >/dev/null 2>&1; then
    cmp -s "$1" "$2"
  else
    [[ "$(<"$1")" == "$(<"$2")" ]]
  fi
}

drift=0
for plugin_dir in "${plugins[@]}"; do
  lib_dir="$plugin_dir/lib"
  if [[ "$MODE" == "sync" ]]; then
    mkdir -p "$lib_dir"
  fi

  for src in "${shared_files[@]}"; do
    file="$(basename "$src")"
    dst="$lib_dir/$file"

    if [[ "$MODE" == "sync" ]]; then
      if [[ ! -f "$dst" ]] || ! files_equal "$src" "$dst"; then
        cp "$src" "$dst"
      fi
    elif [[ ! -f "$dst" ]]; then
      echo "missing: ${dst#"$ROOT"/} (run scripts/sync-shared.sh)" >&2
      drift=$((drift + 1))
    elif ! files_equal "$src" "$dst"; then
      echo "out of sync: ${dst#"$ROOT"/} (run scripts/sync-shared.sh)" >&2
      if command -v diff >/dev/null 2>&1; then
        diff -u "$dst" "$src" || true
      fi
      drift=$((drift + 1))
    fi
  done
done

if [[ "$MODE" == "check" ]]; then
  if (( drift > 0 )); then
    echo "FAILED: $drift shared file copy(ies) out of sync." >&2
    exit 1
  fi
  echo "OK: ${#shared_files[@]} shared file(s) in sync across ${#plugins[@]} plugin(s)."
else
  echo "Synced ${#shared_files[@]} shared file(s) to ${#plugins[@]} plugin(s)."
fi
