#!/usr/bin/env bash
# Brian Dashboard — launch Chrome in kiosk mode with local servers
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

DASHBOARD_URL="file://${INSTALL_DIR}/app/index.html"
CHROME_PROFILE="${HOME}/.config/brian-dashboard/chrome-profile"
MEDIA_PID_FILE="${HOME}/.config/brian-dashboard/media-server.pid"
ACTION_PID_FILE="${HOME}/.config/brian-dashboard/action-server.pid"
LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"

CHROME_BIN=""
for bin in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$bin" &>/dev/null; then
        CHROME_BIN="$bin"
        break
    fi
done

if [[ -z "${CHROME_BIN}" ]]; then
    echo "ERROR: Google Chrome not found. Install Chrome first."
    exit 1
fi

mkdir -p "${CHROME_PROFILE}" "${LOG_DIR}" "${HOME}/.config/brian-dashboard"

start_server() {
    local name="$1"
    local script="$2"
    local pid_file="$3"

    if [[ -f "${pid_file}" ]]; then
        local old_pid
        old_pid=$(cat "${pid_file}")
        if kill -0 "${old_pid}" 2>/dev/null; then
            return 0
        fi
    fi

    python3 "${script}" >> "${LOG_DIR}/${name}.log" 2>&1 &
    echo $! > "${pid_file}"
    sleep 0.5
}

echo "Starting Brian Dashboard..."

# Start local helper servers
start_server "media-server" "${INSTALL_DIR}/scripts/media-server.py" "${MEDIA_PID_FILE}"
start_server "action-server" "${INSTALL_DIR}/scripts/action-server.py" "${ACTION_PID_FILE}"

# Clear watchdog stop signal on launch
echo "running" > "${HOME}/.config/brian-dashboard/watchdog.signal"

# Launch Chrome in kiosk mode
exec "${CHROME_BIN}" \
    --user-data-dir="${CHROME_PROFILE}" \
    --kiosk \
    --app="${DASHBOARD_URL}" \
    --no-first-run \
    --disable-translate \
    --disable-infobars \
    --disable-session-crashed-bubble \
    --disable-features=TranslateUI \
    --check-for-update-interval=31536000 \
    --no-default-browser-check \
    "${DASHBOARD_URL}"
