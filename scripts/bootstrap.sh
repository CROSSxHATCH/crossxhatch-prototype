#!/usr/bin/env bash
# macOS (Apple Silicon) and Linux (x86_64) bootstrap / launcher.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETUP_ONLY=0
if [[ "${1:-}" == "--setup-only" ]]; then SETUP_ONLY=1; shift; fi
if [[ $SETUP_ONLY -eq 0 && "${1:-}" == "--" ]]; then
  shift
elif [[ $# -ne 0 ]]; then
  echo "Usage: $0 [--setup-only | -- <engine arguments>]" >&2
  exit 2
fi

case "$(uname -s):$(uname -m)" in
  Darwin:arm64|Darwin:aarch64) TARGET=macos ;;
  Linux:x86_64|Linux:amd64) TARGET=linux ;;
  *) echo "This starter supports Apple Silicon macOS and x86-64 Linux only." >&2; exit 1 ;;
esac
VERSION="$(tr -d '\r\n ' < "$ROOT/engine-version.txt")"
if [[ ! "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
  echo "Invalid engine-version.txt: $VERSION" >&2; exit 1
fi
ARCHIVE="Ikemen_GO-${VERSION}-${TARGET}.zip"
URL="https://github.com/ikemen-engine/Ikemen-GO/releases/download/${VERSION}/${ARCHIVE}"
CACHE="$ROOT/.cache/$ARCHIVE"
BASE="$ROOT/.engine/$VERSION/$TARGET"
RUN="$ROOT/.runtime/$VERSION/$TARGET"
GAME="$ROOT/game"
MANIFEST="$RUN/.game-overlay-manifest"

command -v curl >/dev/null || { echo "curl is required." >&2; exit 1; }
if [[ "$TARGET" == macos ]]; then
  command -v ditto >/dev/null || { echo "ditto is required." >&2; exit 1; }
else
  command -v unzip >/dev/null || { echo "unzip is required (install with your package manager)." >&2; exit 1; }
fi
[[ -d "$GAME" ]] || { echo "Missing game/ directory." >&2; exit 1; }

mkdir -p "$(dirname "$CACHE")" "$(dirname "$BASE")" "$(dirname "$RUN")"
if [[ ! -f "$CACHE" ]]; then
  echo "Downloading IKEMEN-GO ${VERSION} (${TARGET})..."
  curl --fail --location --retry 3 --output "$CACHE.part" "$URL"
  mv "$CACHE.part" "$CACHE"
fi
# Optional checksums: lines are "<sha256>  <archive_filename>".
if [[ -f "$ROOT/engine-checksums.txt" ]]; then
  EXPECTED="$(awk -v f="$ARCHIVE" '$2==f {print $1; exit}' "$ROOT/engine-checksums.txt")"
  if [[ -n "$EXPECTED" ]]; then
    if [[ "$TARGET" == macos ]]; then ACTUAL="$(shasum -a 256 "$CACHE" | awk '{print $1}')";
    else ACTUAL="$(sha256sum "$CACHE" | awk '{print $1}')"; fi
    if [[ "$EXPECTED" != "$ACTUAL" ]]; then
      echo "Checksum mismatch for $ARCHIVE; remove $CACHE and investigate." >&2
      exit 1
    fi
  fi
fi

if [[ ! -d "$BASE" ]]; then
  echo "Extracting complete engine runtime..."
  TEMP="$BASE.partial"
  rm -rf "$TEMP"
  mkdir -p "$TEMP"
  if [[ "$TARGET" == macos ]]; then ditto -x -k "$CACHE" "$TEMP"
  else unzip -q "$CACHE" -d "$TEMP"; fi
  [[ -f "$TEMP/data/select.def" && -f "$TEMP/external/script/main.lua" ]] || {
    echo "Unexpected engine archive layout." >&2; exit 1;
  }
  mv "$TEMP" "$BASE"
fi

if [[ ! -f "$RUN/.base-ready" ]]; then
  echo "Creating local playable runtime..."
  # The base remains pristine; the playable runtime may contain local saves.
  rm -rf "$RUN"
  mkdir -p "$RUN"
  cp -R "$BASE/." "$RUN/"
  touch "$RUN/.base-ready"
fi

# Maintain a manifest of game-owned files so deletions are correctly handled.
# If a removed override replaced an upstream file, restore the upstream file.
NEW_MANIFEST="$RUN/.game-overlay-manifest.new"
(cd "$GAME" && find . -type f ! -name '.gitkeep' ! -name '.DS_Store' \
    | sed 's#^\./##' | LC_ALL=C sort) > "$NEW_MANIFEST"
if [[ -f "$MANIFEST" ]]; then
  while IFS= read -r relative; do
    [[ -n "$relative" ]] || continue
    if ! grep -Fxq -- "$relative" "$NEW_MANIFEST"; then
      destination="$RUN/$relative"
      if [[ -f "$BASE/$relative" ]]; then
        cp -p "$BASE/$relative" "$destination"
      else
        rm -f "$destination"
      fi
    fi
  done < "$MANIFEST"
fi

file_size() {
  if [[ "$TARGET" == macos ]]; then stat -f %z "$1"; else stat -c %s "$1"; fi
}
while IFS= read -r relative; do
  [[ -n "$relative" ]] || continue
  # Prevent the editable overlay from replacing engine executables or save data.
  case "$relative" in
    chars/*|stages/*|data/*|external/*|font/*|sound/*|video/*) ;;
    *) echo "Unsupported game/ path: $relative" >&2; exit 1 ;;
  esac
  source_file="$GAME/$relative"
  destination="$RUN/$relative"
  mkdir -p "$(dirname "$destination")"
  if [[ ! -f "$destination" || "$source_file" -nt "$destination" ]] || \
     [[ "$(file_size "$source_file")" != "$(file_size "$destination")" ]]; then
    cp -p "$source_file" "$destination"
  fi
done < "$NEW_MANIFEST"
mv "$NEW_MANIFEST" "$MANIFEST"

echo "Game ready: $RUN"
if [[ $SETUP_ONLY -eq 1 ]]; then exit 0; fi

MOTIF=""
if [[ -f "$ROOT/motif-path.txt" ]]; then
  MOTIF="$(tr -d '\r\n' < "$ROOT/motif-path.txt")"
  if [[ -n "$MOTIF" ]]; then
    [[ "$MOTIF" == data/* && "$MOTIF" != *..* && -f "$RUN/$MOTIF" ]] || {
      echo "Invalid motif-path.txt: $MOTIF" >&2; exit 1;
    }
  fi
fi

if [[ -n "$MOTIF" ]]; then set -- -r "$MOTIF" "$@"; fi

if [[ "$TARGET" == macos ]]; then
  APP="$RUN/I.K.E.M.E.N-Go.app/Contents/MacOS"
  chmod u+x "$APP/bundle_run.sh" "$APP/Ikemen_GO_MacOSARM"
  LAUNCHER="$APP/bundle_run.sh"
else
  chmod u+x "$RUN/Ikemen_GO_Linux"
  LAUNCHER="$RUN/Ikemen_GO_Linux"
fi
cd "$RUN"
if [[ -x ./ikemen-relay ]]; then
  exec ./ikemen-relay "$LAUNCHER" "$@"
fi
exec "$LAUNCHER" "$@"
