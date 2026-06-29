#!/usr/bin/env bash
# Brian Dashboard — watchdog: relaunch dashboard if closed
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

SIGNAL_FILE="${HOME}/.config/brian-dashboard/watchdog.signal"
LAUNCH_SCRIPT="${INSTALL_DIR}/scripts/launch-dashboard.sh"
LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
LOG_FILE="${LOG_DIR}/watchdog.log"
CHECK_INTERVAL=5

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "${LOG_FILE}"
}

is_dashboard_running() {
    pgrep -f "google-chrome.*brian-dashboard" &>/dev/null || \
    pgrep -f "google-chrome.*app/index.html" &>/dev/null
}

get_signal() {
    if [[ -f "${SIGNAL_FILE}" ]]; then
        cat "${SIGNAL_FILE}"
    else
        echo "running"
    fi
}

mkdir -p "${LOG_DIR}"
log "Watchdog started (PID $$)."

while true; do
    signal="$(get_signal)"

    if [[ "${signal}" == "stop" ]] || [[ "${signal}" == "admin-active" ]]; then
        sleep "${CHECK_INTERVAL}"
        continue
    fi

    if ! is_dashboard_running; then
        log "Dashboard not running — relaunching..."
        # Only relaunch Chrome, not the full script (servers may still be running)
        if [[ -f "${LAUNCH_SCRIPT}" ]]; then
            bash "${LAUNCH_SCRIPT}" >> "${LOG_DIR}/launch.log" 2>&1 &
            sleep 10
        else
            log "ERROR: Launch script not found at ${LAUNCH_SCRIPT}"
        fi
    fi

    sleep "${CHECK_INTERVAL}"
done
