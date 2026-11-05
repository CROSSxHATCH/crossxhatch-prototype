#!/usr/bin/env bash
ROOT="$(cd "$(dirname "$0")" && pwd)"
bash "$ROOT/scripts/bootstrap.sh" "$@"
STATUS=$?
if [[ "$STATUS" -ne 0 ]]; then
  echo "Game setup or launch failed. Please send this error to the project maintainer."
  read -r -p 'Press Return to close...' _ </dev/tty || true
fi
exit "$STATUS"
