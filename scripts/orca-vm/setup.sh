#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."

log() {
  printf '[setup] %s\n' "$*" >&2
}

python_bin=""
for candidate in python3.12 python3.11 python3.10 python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 &&
    "$candidate" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
    python_bin="$candidate"
    break
  fi
done

if [ -z "$python_bin" ]; then
  log "Python 3.8+ is required (found: $(command -v python3 || echo none))."
  exit 1
fi

log "Using $($python_bin --version 2>&1)"

# Syntax-check the helper and update-server scripts.
"$python_bin" -m compileall -q server tools

# Repo-native Swift sanity check that works without an Xcode toolchain.
"$python_bin" tools/check_brackets.py GlassMusic Tests

if "$python_bin" -c 'import PIL, numpy' >/dev/null 2>&1; then
  log "Pillow and numpy are available for tools/make_*.py."
else
  log "Pillow/numpy are not installed; the icon/asset generators in tools/ require them."
fi

log "Setup complete."
