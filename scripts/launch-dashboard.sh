#!/usr/bin/env bash
# Brian Dashboard — serve app over HTTP, start action server, launch kiosk Chrome
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

APP_DIR="${INSTALL_DIR}/app"
PORT="${BRIAN_DASHBOARD_PORT:-8888}"
DASHBOARD_URL="http://127.0.0.1:${PORT}/"
DASHBOARD_PROFILE="${HOME}/.config/brian-dashboard/dashboard-profile"
HTTP_PID_FILE="${HOME}/.config/brian-dashboard/http-server.pid"
MEDIA_PID_FILE="${HOME}/.config/brian-dashboard/media-server.pid"
ACTION_PID_FILE="${HOME}/.config/brian-dashboard/action-server.pid"
HTTP_LOG="/tmp/brian-dashboard-server.log"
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

mkdir -p "${DASHBOARD_PROFILE}" "${LOG_DIR}" "${HOME}/.config/brian-dashboard"

# Ensure machine config exists outside git
bash "${INSTALL_DIR}/scripts/init-local-config.sh" >> "${LOG_DIR}/init-config.log" 2>&1 || true

# Ensure web profile has homepage/bookmark (idempotent)
if [[ -f "${INSTALL_DIR}/scripts/setup-web-profile.sh" ]]; then
    bash "${INSTALL_DIR}/scripts/setup-web-profile.sh" >> "${LOG_DIR}/web-profile-setup.log" 2>&1 || true
fi

stop_old_dashboard_chrome() {
    # Only stop the kiosk dashboard — never kill web-profile windows
    pkill -f "user-data-dir=${DASHBOARD_PROFILE}" 2>/dev/null || true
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
        elif [[ "${attempt}" -ge 3 ]]; then
            echo "HTTP server started at ${DASHBOARD_URL} (PID ${pid})"
            return 0
        fi

        sleep 0.5
        attempt=$((attempt + 1))
    done

    echo "ERROR: HTTP server not responding on port ${PORT}. Check ${HTTP_LOG}" >&2
    kill "${pid}" 2>/dev/null || true
    rm -f "${HTTP_PID_FILE}"
    exit 1
}

verify_action_server() {
    if command -v curl &>/dev/null; then
        curl -sf --max-time 2 "http://127.0.0.1:8765/health" >/dev/null 2>&1
    else
        [[ -f "${ACTION_PID_FILE}" ]] && kill -0 "$(cat "${ACTION_PID_FILE}")" 2>/dev/null
    fi
}

echo "Starting Brian Dashboard..."

stop_old_dashboard_chrome
start_http_server

# Action server (port 8765) — open-url, system actions, admin
start_helper_server "action-server" "${INSTALL_DIR}/scripts/action-server.py" "${ACTION_PID_FILE}"
if ! verify_action_server; then
    echo "WARNING: Action server may not be ready yet (port 8765)" >&2
fi

# Media server (port 8767) — photo/video gallery
start_helper_server "media-server" "${INSTALL_DIR}/scripts/media-server.py" "${MEDIA_PID_FILE}"

echo "running" > "${HOME}/.config/brian-dashboard/watchdog.signal"

# Dashboard Chrome — kiosk, dedicated dashboard profile only
exec "${CHROME_BIN}" \
    --user-data-dir="${DASHBOARD_PROFILE}" \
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
