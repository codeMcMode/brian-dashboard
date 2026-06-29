#!/usr/bin/env bash
# Brian Dashboard — watchdog: relaunch server and Chrome if either stops
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

PORT="${BRIAN_DASHBOARD_PORT:-8888}"
SIGNAL_FILE="${HOME}/.config/brian-dashboard/watchdog.signal"
HTTP_PID_FILE="${HOME}/.config/brian-dashboard/http-server.pid"
CHROME_PROFILE="${HOME}/.config/brian-dashboard/chrome-profile"
LAUNCH_SCRIPT="${INSTALL_DIR}/scripts/launch-dashboard.sh"
LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
LOG_FILE="${LOG_DIR}/watchdog.log"
CHECK_INTERVAL=5

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "${LOG_FILE}"
}

get_signal() {
    if [[ -f "${SIGNAL_FILE}" ]]; then
        cat "${SIGNAL_FILE}"
    else
        echo "running"
    fi
}

is_http_server_running() {
    if [[ -f "${HTTP_PID_FILE}" ]]; then
        local pid
        pid=$(cat "${HTTP_PID_FILE}")
        if kill -0 "${pid}" 2>/dev/null; then
            if command -v curl &>/dev/null; then
                curl -sf --max-time 2 "http://127.0.0.1:${PORT}/" >/dev/null 2>&1
                return $?
            fi
            return 0
        fi
    fi
    pgrep -f "python3 -m http.server ${PORT}" &>/dev/null
}

is_chrome_running() {
    pgrep -f "user-data-dir=${CHROME_PROFILE}" &>/dev/null || \
    pgrep -f "127.0.0.1:${PORT}" &>/dev/null
}

is_dashboard_healthy() {
    is_http_server_running && is_chrome_running
}

mkdir -p "${LOG_DIR}"
log "Watchdog started (PID $$, port ${PORT})."

while true; do
    signal="$(get_signal)"

    if [[ "${signal}" == "stop" ]] || [[ "${signal}" == "admin-active" ]]; then
        sleep "${CHECK_INTERVAL}"
        continue
    fi

    if ! is_dashboard_healthy; then
        if ! is_http_server_running; then
            log "HTTP server not running on port ${PORT}."
        fi
        if ! is_chrome_running; then
            log "Chrome dashboard not running."
        fi
        log "Relaunching dashboard via ${LAUNCH_SCRIPT}..."

        if [[ -f "${LAUNCH_SCRIPT}" ]]; then
            bash "${LAUNCH_SCRIPT}" >> "${LOG_DIR}/launch.log" 2>&1 &
            sleep 10
        else
            log "ERROR: Launch script not found at ${LAUNCH_SCRIPT}"
        fi
    fi

    sleep "${CHECK_INTERVAL}"
done
