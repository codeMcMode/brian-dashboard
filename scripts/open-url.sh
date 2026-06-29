#!/usr/bin/env bash
# Open an external website in a normal Chrome window (web profile) above the dashboard.
# Called by action-server.py with a pre-validated URL as the sole argument.
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: open-url.sh <url>" >&2
    exit 1
fi

URL="$1"
WEB_PROFILE="${HOME}/.config/brian-dashboard/web-profile"
LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
DASHBOARD_HOME="http://127.0.0.1:${BRIAN_DASHBOARD_PORT:-8888}/"

# Safety: only http/https (action-server validates first; belt-and-braces here)
if [[ ! "$URL" =~ ^https?:// ]]; then
    echo "ERROR: Refusing non-http(s) URL" >&2
    exit 1
fi

CHROME_BIN=""
for bin in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$bin" &>/dev/null; then
        CHROME_BIN="$bin"
        break
    fi
done

if [[ -z "${CHROME_BIN}" ]]; then
    echo "ERROR: Google Chrome not found" >&2
    exit 1
fi

mkdir -p "${WEB_PROFILE}" "${LOG_DIR}"

# Launch normal Chrome window — NOT kiosk, NOT --app
"${CHROME_BIN}" \
    --user-data-dir="${WEB_PROFILE}" \
    --new-window \
    --start-maximized \
    --no-first-run \
    --disable-translate \
    --disable-infobars \
    --no-default-browser-check \
    "${URL}" >> "${LOG_DIR}/open-url.log" 2>&1 &

CHROME_PID=$!
sleep 0.8

# Raise the new web window above the dashboard
if command -v wmctrl &>/dev/null; then
    # Prefer the most recently active Chrome window
    wmctrl -l | grep -iE 'chrome|chromium' | tail -1 | awk '{print $1}' | while read -r wid; do
        wmctrl -i -a "${wid}" 2>/dev/null || true
    done
elif command -v xdotool &>/dev/null; then
    xdotool search --sync --class "google-chrome" windowactivate 2>/dev/null || \
    xdotool search --sync --class "chromium" windowactivate 2>/dev/null || true
fi

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Opened ${URL} (pid ${CHROME_PID})" >> "${LOG_DIR}/open-url.log"
