#!/usr/bin/env bash
# Brian Dashboard — XFCE autostart setup
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

AUTOSTART_DIR="${HOME}/.config/autostart"
mkdir -p "${AUTOSTART_DIR}"

echo "Brian Dashboard — Autostart Setup"
echo "================================="
echo ""

# --- Update on boot (before dashboard) ---
read -rp "Enable auto-update from GitHub on boot? [Y/n] " update_ans
update_ans="${update_ans:-Y}"
if [[ "${update_ans,,}" != "n" ]]; then
    cat > "${AUTOSTART_DIR}/brian-dashboard-update.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard Update
Comment=Pull latest dashboard from GitHub on boot
Exec=bash ${INSTALL_DIR}/scripts/update-dashboard.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=5
EOF
    echo "Created: brian-dashboard-update.desktop (runs 5s after login)"
else
    rm -f "${AUTOSTART_DIR}/brian-dashboard-update.desktop"
    echo "Auto-update on boot disabled."
fi

# --- Dashboard launch (HTTP server + Chrome kiosk) ---
cat > "${AUTOSTART_DIR}/brian-dashboard.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard
Comment=Serve dashboard on http://127.0.0.1:8888 and launch Chrome kiosk
Exec=bash ${INSTALL_DIR}/scripts/launch-dashboard.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=10
EOF
echo "Created: brian-dashboard.desktop (runs 10s after login)"
echo "  Serves ~/brian-dashboard/app via python3 -m http.server (port 8888)"
echo "  Override port: export BRIAN_DASHBOARD_PORT=8888 in ~/.profile"

# --- Watchdog ---
read -rp "Enable watchdog (relaunch if closed)? [Y/n] " wd_ans
wd_ans="${wd_ans:-Y}"
if [[ "${wd_ans,,}" != "n" ]]; then
    cat > "${AUTOSTART_DIR}/brian-dashboard-watchdog.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard Watchdog
Comment=Relaunch HTTP server and Chrome if either stops
Exec=bash ${INSTALL_DIR}/scripts/watchdog.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=15
EOF
    echo "Created: brian-dashboard-watchdog.desktop (runs 15s after login)"
else
    rm -f "${AUTOSTART_DIR}/brian-dashboard-watchdog.desktop"
    echo "Watchdog autostart disabled."
fi

echo ""
echo "================================="
echo "Autostart entries created in:"
echo "  ${AUTOSTART_DIR}"
echo ""
echo "Manual XFCE settings (recommended for lockdown):"
echo ""
echo "  1. Settings → Session and Startup → Application Autostart"
echo "     Verify the three Brian Dashboard entries are enabled."
echo ""
echo "  2. Settings → Workspaces → uncheck 'Show workspace selector'"
echo ""
echo "  3. Right-click panel → Panel Preferences → set panel to autohide"
echo "     or remove the panel entirely for a cleaner kiosk look."
echo ""
echo "  4. Settings → Window Manager Tweaks → Workspaces"
echo "     Disable workspace switching shortcuts."
echo ""
echo "  5. To hide the desktop icons:"
echo "     Right-click desktop → Desktop Settings → Icons → None"
echo ""
echo "  6. Log out and log back in as Brian to test."
echo ""
echo "To disable kiosk mode temporarily, remove or disable"
echo "brian-dashboard.desktop from autostart."
echo ""
