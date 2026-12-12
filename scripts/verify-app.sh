#!/bin/bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${1:-}" == "--help" ]]; then
  echo 'Usage: scripts/verify-app.sh — check sources, test, package, and verify signature/version; logs in .build/verification/.'
  exit 0
fi
exec python3 "$ROOT/scripts/app_workflow.py" verify "$@"
