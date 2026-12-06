#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 [--p1 character] [opponent]"
  echo "Player 1 defaults to Tezuka. Missing or unknown opponents default to kfm_zss."
}

player1=TezukaZSS
opponent=TezukaZSS
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help)
      usage
      exit 0
      ;;
    --p1)
      if [[ -z "${2:-}" || "${2:-}" == -* ]]; then
        echo "--p1 requires a character name." >&2
        usage >&2
        exit 2
      fi
      player1="$2"
      shift 2
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "$opponent" ]]; then
        echo "Only one opponent may be specified." >&2
        usage >&2
        exit 2
      fi
      opponent="${1:-kfm_zss}"
      shift
      ;;
  esac
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

exec bash "$ROOT/scripts/bootstrap.sh" -- \
  -loadmotif -quick-debug-training -p1 "$player1" -p2 "${opponent:-kfm_zss}" -time -1 -rounds 0 -draws 0
