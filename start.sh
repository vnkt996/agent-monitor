#!/bin/bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ "${1:-}" == "--help" ]]; then
  echo 'Usage: start.sh [--help]'
  echo 'Fast-forward the current upstream, verify/build, gracefully quit the monitor, then open the exact built app.'
  echo 'Requires macOS, Git/upstream, Swift command-line tools, and Python 3. Never resets edits or stops monitored agents.'
  exit 0
fi
exec python3 "$ROOT/scripts/app_workflow.py" start "$@"
