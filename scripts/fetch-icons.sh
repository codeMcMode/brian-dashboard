#!/usr/bin/env bash
# Download brand icons from Simple Icons into app/assets/icons/
# Generic icons are bundled in the repo. Run on Linux/Mac during development.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ICON_DIR="${SCRIPT_DIR}/../app/assets/icons"
BASE="https://raw.githubusercontent.com/simple-icons/simple-icons/11.4.0/icons"

mkdir -p "${ICON_DIR}"

download() {
    local slug="$1"
    local outfile="$2"
    if curl -sfL "${BASE}/${slug}.svg" -o "${outfile}"; then
        echo "OK: ${outfile}"
    else
        echo "SKIP: ${slug} (not found — using bundled fallback)"
    fi
}

download netflix "${ICON_DIR}/netflix.svg"
download youtube "${ICON_DIR}/youtube.svg"
download facebook "${ICON_DIR}/facebook.svg"
download bbc "${ICON_DIR}/bbc-iplayer.svg"
download bbc "${ICON_DIR}/bbc-news.svg"
download itv "${ICON_DIR}/itvx.svg" || true
download channel4 "${ICON_DIR}/channel4.svg" || true

echo "Done. Generic and weather icons are bundled in the repo."
