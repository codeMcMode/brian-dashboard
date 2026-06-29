#!/usr/bin/env bash
# Brian Dashboard — XFCE autostart + systemd update timer setup
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

AUTOSTART_DIR="${HOME}/.config/autostart"
mkdir -p "${AUTOSTART_DIR}"

echo ""
echo "Brian Dashboard — Autostart Setup"
echo "================================="
echo ""
echo "NOTE: For Brian's PC, the preferred approach is the custom"
echo "      'Brian Dashboard' login session (no XFCE desktop flash):"
echo "      sudo bash ${INSTALL_DIR}/scripts/install-kiosk-session.sh"
echo ""
read -rp "Continue with XFCE autostart setup anyway? [y/N] " continue_ans
if [[ "${continue_ans,,}" != "y" ]]; then
    echo "Skipped. Run install-kiosk-session.sh instead."
    exit 0
fi
echo ""

# --- Systemd user timer (preferred for hourly updates) ---
echo "Step 1: Systemd user update timer"
read -rp "Install systemd timer (boot + hourly GitHub check)? [Y/n] " systemd_ans
systemd_ans="${systemd_ans:-Y}"
if [[ "${systemd_ans,,}" != "n" ]]; then
    if command -v systemctl &>/dev/null; then
        bash "${INSTALL_DIR}/scripts/setup-systemd-update.sh" || echo "Systemd setup failed — using XFCE autostart fallback."
    else
        echo "systemctl not found — skipping systemd timer."
    fi
else
    echo "Skipped systemd timer."
fi

echo ""

# --- XFCE autostart: update on login (fallback / extra check before dashboard) ---
read -rp "Enable update check on login via XFCE autostart? [Y/n] " update_ans
update_ans="${update_ans:-Y}"
if [[ "${update_ans,,}" != "n" ]]; then
    cat > "${AUTOSTART_DIR}/brian-dashboard-update.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard Update
Comment=Check GitHub for dashboard updates on login
Exec=bash ${INSTALL_DIR}/scripts/update-dashboard.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=5
EOF
    echo "Created: brian-dashboard-update.desktop (runs 5s after login)"
else
    rm -f "${AUTOSTART_DIR}/brian-dashboard-update.desktop"
    echo "XFCE login update check disabled."
fi

# --- Dashboard launch ---
cat > "${AUTOSTART_DIR}/brian-dashboard.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard
Comment=Serve dashboard on http://127.0.0.1:8888 and launch Chrome kiosk
Exec=bash ${INSTALL_DIR}/scripts/launch-dashboard.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=12
EOF
echo ""
echo "Created: brian-dashboard.desktop (runs 12s after login)"

# --- Watchdog ---
read -rp "Enable watchdog (relaunch if dashboard stops)? [Y/n] " wd_ans
wd_ans="${wd_ans:-Y}"
if [[ "${wd_ans,,}" != "n" ]]; then
    cat > "${AUTOSTART_DIR}/brian-dashboard-watchdog.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Brian Dashboard Watchdog
Comment=Relaunch dashboard server and kiosk Chrome if stopped
Exec=bash ${INSTALL_DIR}/scripts/watchdog.sh
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=18
EOF
    echo "Created: brian-dashboard-watchdog.desktop (runs 18s after login)"
else
    rm -f "${AUTOSTART_DIR}/brian-dashboard-watchdog.desktop"
    echo "Watchdog autostart disabled."
fi

# --- Local config ---
bash "${INSTALL_DIR}/scripts/init-local-config.sh" || true

echo ""
echo "================================="
echo "Installed startup components:"
echo ""
echo "  Update:    systemd timer (hourly) + XFCE autostart (on login)"
echo "  Dashboard: XFCE autostart → launch-dashboard.sh"
echo "  Watchdog:  optional relaunch if kiosk stops"
echo ""
echo "Local config (not in git):"
echo "  ~/.config/brian-dashboard/local.json"
echo "  ~/.config/brian-dashboard/admin.pin"
echo ""
echo "Update log:"
echo "  ~/.local/share/brian-dashboard/logs/update.log"
echo ""
echo "Log out and back in as Brian to test."
echo ""
