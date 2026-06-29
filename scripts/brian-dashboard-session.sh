#!/usr/bin/env bash
# Brian Dashboard — custom X session (no XFCE desktop/panel)
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

LOG_DIR="${HOME}/.local/share/brian-dashboard/logs"
SESSION_LOG="${LOG_DIR}/session.log"
CONFIG_DIR="${HOME}/.config/brian-dashboard"
BG_COLOR="#f4f1eb"

mkdir -p "${LOG_DIR}" "${CONFIG_DIR}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${SESSION_LOG}"
}

log "Brian Dashboard session starting (user: $(whoami), DISPLAY: ${DISPLAY:-unset})"

export BRIAN_KIOSK_SESSION=1

# --- Screen power / blanking ---
if command -v xset &>/dev/null; then
    xset s off 2>/dev/null || true
    xset -dpms 2>/dev/null || true
    xset s noblank 2>/dev/null || true
fi

# --- Plain background immediately (before anything else visible) ---
if command -v xsetroot &>/dev/null; then
    xsetroot -solid "${BG_COLOR}" 2>/dev/null || true
fi

# --- Stop screensaver if present ---
pkill -x xscreensaver 2>/dev/null || true

# --- Disable Super/Windows key ---
if [[ -x "${INSTALL_DIR}/scripts/disable-super-key.sh" ]]; then
    bash "${INSTALL_DIR}/scripts/disable-super-key.sh" >> "${SESSION_LOG}" 2>&1 || true
fi

# --- Minimal window manager (no panel, no desktop icons) ---
if ! command -v openbox &>/dev/null; then
    log "ERROR: openbox not installed. Run: sudo bash ${INSTALL_DIR}/scripts/install-kiosk-session.sh"
    if command -v xmessage &>/dev/null; then
        xmessage -center "Brian Dashboard: openbox is not installed."
    fi
    exit 1
fi

openbox --sm-disable >> "${SESSION_LOG}" 2>&1 &
OPENBOX_PID=$!
sleep 0.8

if command -v xsetroot &>/dev/null; then
    xsetroot -solid "${BG_COLOR}" 2>/dev/null || true
fi

log "Openbox started (PID ${OPENBOX_PID})"

# --- Quiet update check (does not block dashboard) ---
if [[ -x "${INSTALL_DIR}/scripts/update-dashboard.sh" ]]; then
    bash "${INSTALL_DIR}/scripts/update-dashboard.sh" >> "${SESSION_LOG}" 2>&1 &
fi

# --- Optional watchdog (off by default in session — session loop restarts dashboard) ---
if [[ -f "${CONFIG_DIR}/watchdog-enabled" ]]; then
    log "Starting watchdog (watchdog-enabled flag set)"
    bash "${INSTALL_DIR}/scripts/watchdog.sh" >> "${SESSION_LOG}" 2>&1 &
fi

echo "running" > "${CONFIG_DIR}/watchdog.signal"

# --- Dashboard main loop ---
if [[ ! -x "${INSTALL_DIR}/scripts/launch-dashboard.sh" ]]; then
    log "ERROR: launch-dashboard.sh not found at ${INSTALL_DIR}/scripts/launch-dashboard.sh"
    exit 1
fi

log "Entering dashboard loop"

while true; do
    log "Launching dashboard..."
    if bash "${INSTALL_DIR}/scripts/launch-dashboard.sh" >> "${SESSION_LOG}" 2>&1; then
        log "Dashboard exited cleanly."
    else
        log "Dashboard exited with error $?"
    fi
    log "Restarting dashboard in 3 seconds..."
    sleep 3
done
