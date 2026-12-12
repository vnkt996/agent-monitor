#!/bin/bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${1:-}" == "--help" ]]; then
  echo 'Usage: scripts/package-app.sh — build, stage, sign, and verify the application (does not run XCTest).'
  exit 0
fi
exec python3 "$ROOT/scripts/app_workflow.py" package "$@"
