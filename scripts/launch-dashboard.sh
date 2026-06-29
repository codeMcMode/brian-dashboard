#!/usr/bin/env bash
# Brian Dashboard — serve app over HTTP and launch Chrome in kiosk mode
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

APP_DIR="${INSTALL_DIR}/app"
PORT="${BRIAN_DASHBOARD_PORT:-8888}"
DASHBOARD_URL="http://127.0.0.1:${PORT}/"
CHROME_PROFILE="${HOME}/.config/brian-dashboard/chrome-profile"
HTTP_PID_FILE="${HOME}/.config/brian-dashboard/http-server.pid"
HTTP_LOG="/tmp/brian-dashboard-server.log"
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
    echo "ERROR: Google Chrome not found. Install Chrome first." >&2
    exit 1
fi

if [[ ! -f "${APP_DIR}/index.html" ]]; then
    echo "ERROR: Dashboard app not found at ${APP_DIR}/index.html" >&2
    exit 1
fi

mkdir -p "${CHROME_PROFILE}" "${LOG_DIR}" "${HOME}/.config/brian-dashboard"

stop_old_chrome() {
    pkill -f "user-data-dir=${CHROME_PROFILE}" 2>/dev/null || true
    pkill -f "127.0.0.1:${PORT}" 2>/dev/null || true
    sleep 1
}

stop_http_server() {
    if [[ -f "${HTTP_PID_FILE}" ]]; then
        local old_pid
        old_pid=$(cat "${HTTP_PID_FILE}")
        if kill -0 "${old_pid}" 2>/dev/null; then
            kill "${old_pid}" 2>/dev/null || true
            sleep 0.5
        fi
        rm -f "${HTTP_PID_FILE}"
    fi
    pkill -f "python3 -m http.server ${PORT}" 2>/dev/null || true
    sleep 0.5
}

start_helper_server() {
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

start_http_server() {
    stop_http_server

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting HTTP server on port ${PORT} (dir: ${APP_DIR})" >> "${HTTP_LOG}"

    (
        cd "${APP_DIR}"
        exec python3 -m http.server "${PORT}"
    ) >> "${HTTP_LOG}" 2>&1 &

    local pid=$!
    echo "${pid}" > "${HTTP_PID_FILE}"

    local attempt=0
    while [[ "${attempt}" -lt 20 ]]; do
        if ! kill -0 "${pid}" 2>/dev/null; then
            echo "ERROR: HTTP server process died. Check ${HTTP_LOG}" >&2
            tail -n 20 "${HTTP_LOG}" >&2 2>/dev/null || true
            exit 1
        fi

        if command -v curl &>/dev/null; then
            if curl -sf --max-time 2 "http://127.0.0.1:${PORT}/" >/dev/null 2>&1; then
                echo "HTTP server ready at ${DASHBOARD_URL} (PID ${pid})"
                return 0
            fi
        else
            # No curl — wait briefly and assume success if process still alive
            if [[ "${attempt}" -ge 3 ]]; then
                echo "HTTP server started at ${DASHBOARD_URL} (PID ${pid}, curl not available to verify)"
                return 0
            fi
        fi

        sleep 0.5
        attempt=$((attempt + 1))
    done

    echo "ERROR: HTTP server not responding on port ${PORT}. Check ${HTTP_LOG}" >&2
    tail -n 20 "${HTTP_LOG}" >&2 2>/dev/null || true
    kill "${pid}" 2>/dev/null || true
    rm -f "${HTTP_PID_FILE}"
    exit 1
}

echo "Starting Brian Dashboard..."

stop_old_chrome
start_http_server

# Start local helper servers (gallery, system actions)
start_helper_server "media-server" "${INSTALL_DIR}/scripts/media-server.py" "${MEDIA_PID_FILE}"
start_helper_server "action-server" "${INSTALL_DIR}/scripts/action-server.py" "${ACTION_PID_FILE}"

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
