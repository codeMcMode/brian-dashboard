#!/usr/bin/env bash
# Install user systemd timer for automatic GitHub updates.
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

UNIT_DIR="${HOME}/.config/systemd/user"
mkdir -p "${UNIT_DIR}" "${HOME}/.local/share/brian-dashboard/logs"

SERVICE_SRC="${INSTALL_DIR}/systemd/brian-dashboard-update.service"
TIMER_SRC="${INSTALL_DIR}/systemd/brian-dashboard-update.timer"

if [[ ! -f "${SERVICE_SRC}" ]] || [[ ! -f "${TIMER_SRC}" ]]; then
    echo "ERROR: systemd unit files not found in ${INSTALL_DIR}/systemd/" >&2
    exit 1
fi

# Expand %h to actual home path for reliability
sed "s|%h|${HOME}|g" "${SERVICE_SRC}" > "${UNIT_DIR}/brian-dashboard-update.service"
cp "${TIMER_SRC}" "${UNIT_DIR}/brian-dashboard-update.timer"

systemctl --user daemon-reload
systemctl --user enable brian-dashboard-update.timer
systemctl --user start brian-dashboard-update.timer

echo "Installed user systemd timer:"
echo "  ${UNIT_DIR}/brian-dashboard-update.service"
echo "  ${UNIT_DIR}/brian-dashboard-update.timer"
echo ""
echo "Schedule: 3 minutes after login, then every 1 hour."
echo ""
systemctl --user status brian-dashboard-update.timer --no-pager || true
echo ""
echo "Manual check:  systemctl --user start brian-dashboard-update.service"
echo "View log:      tail -f ~/.local/share/brian-dashboard/logs/update.log"
