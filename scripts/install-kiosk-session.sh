#!/usr/bin/env bash
# Install Brian Dashboard custom X session for LightDM (no XFCE desktop flash)
set -euo pipefail

INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d "${SCRIPT_DIR}/../app" ]]; then
    INSTALL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
fi

XSESSION_FILE="/usr/share/xsessions/brian-dashboard.desktop"
WRAPPER_BIN="/usr/local/bin/brian-dashboard-session"
SESSION_SCRIPT="${INSTALL_DIR}/scripts/brian-dashboard-session.sh"

echo "============================================"
echo "  Brian Dashboard — Kiosk Session Installer"
echo "============================================"
echo ""
echo "This creates a custom login session called 'Brian Dashboard'."
echo "Brian will NOT see the normal XFCE desktop, panel, or menu."
echo ""
echo "XFCE remains installed — other users can still log into normal XFCE."
echo ""

if [[ ! -f "${SESSION_SCRIPT}" ]]; then
    echo "ERROR: Session script not found at ${SESSION_SCRIPT}" >&2
    exit 1
fi

chmod +x "${INSTALL_DIR}/scripts/brian-dashboard-session.sh"
chmod +x "${INSTALL_DIR}/scripts/disable-super-key.sh" 2>/dev/null || true
chmod +x "${INSTALL_DIR}/scripts/launch-dashboard.sh" 2>/dev/null || true

# --- Packages ---
echo "Step 1: Installing packages (openbox, x11-xserver-utils)..."
MISSING=()
for pkg in openbox x11-xserver-utils; do
    if ! dpkg -s "$pkg" &>/dev/null; then
        MISSING+=("$pkg")
    fi
done

if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "Installing: ${MISSING[*]}"
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
else
    echo "Required packages already installed."
fi

# --- Wrapper in /usr/local/bin ---
echo ""
echo "Step 2: Installing session wrapper ${WRAPPER_BIN}..."

sudo tee "${WRAPPER_BIN}" > /dev/null <<'WRAPPER_EOF'
#!/bin/bash
# Brian Dashboard session entry — calls per-user script in ~/brian-dashboard
set -e
USER_HOME="${HOME:-$(getent passwd "$(whoami)" | cut -d: -f6)}"
SESSION_SCRIPT="${USER_HOME}/brian-dashboard/scripts/brian-dashboard-session.sh"
LOG_DIR="${USER_HOME}/.local/share/brian-dashboard/logs"
mkdir -p "${LOG_DIR}"
if [[ ! -x "${SESSION_SCRIPT}" ]]; then
    echo "Brian Dashboard session script not found: ${SESSION_SCRIPT}" >> "${LOG_DIR}/session.log"
    if command -v xmessage &>/dev/null; then
        xmessage -center "Brian Dashboard is not installed in ${USER_HOME}/brian-dashboard"
    fi
    exit 1
fi
exec bash "${SESSION_SCRIPT}"
WRAPPER_EOF

sudo chmod 755 "${WRAPPER_BIN}"

# --- X session desktop file ---
echo ""
echo "Step 3: Installing ${XSESSION_FILE}..."

sudo tee "${XSESSION_FILE}" > /dev/null <<EOF
[Desktop Entry]
Name=Brian Dashboard
Comment=Full-screen dashboard kiosk — no normal desktop
Exec=${WRAPPER_BIN}
Type=XSession
DesktopNames=BrianDashboard
EOF

sudo chmod 644 "${XSESSION_FILE}"

# --- Disable XFCE autostart (recommended) ---
echo ""
read -rp "Disable XFCE autostart entries for dashboard (recommended)? [Y/n] " disable_ans
disable_ans="${disable_ans:-Y}"
AUTOSTART_DIR="${HOME}/.config/autostart"
if [[ "${disable_ans,,}" != "n" ]]; then
    mkdir -p "${AUTOSTART_DIR}"
    for f in brian-dashboard.desktop brian-dashboard-watchdog.desktop; do
        if [[ -f "${AUTOSTART_DIR}/${f}" ]]; then
            mv "${AUTOSTART_DIR}/${f}" "${AUTOSTART_DIR}/${f}.disabled"
            echo "Disabled: ${AUTOSTART_DIR}/${f} → ${f}.disabled"
        fi
    done
  echo "XFCE dashboard autostart disabled. Update-on-login autostart kept (if present)."
else
    echo "XFCE autostart left unchanged."
fi

# --- LightDM autologin (optional) ---
echo ""
echo "Step 4: LightDM auto-login (optional)"
read -rp "Configure LightDM auto-login for a user into Brian Dashboard session? [y/N] " autologin_ans
if [[ "${autologin_ans,,}" == "y" ]]; then
    read -rp "Username to auto-login (e.g. poppa): " AUTO_USER
    AUTO_USER="${AUTO_USER:-poppa}"
    CONF_DIR="/etc/lightdm/lightdm.conf.d"
    CONF_FILE="${CONF_DIR}/50-brian-dashboard.conf"
    sudo mkdir -p "${CONF_DIR}"
    sudo tee "${CONF_FILE}" > /dev/null <<EOF
[Seat:*]
autologin-user=${AUTO_USER}
autologin-user-timeout=0
autologin-session=brian-dashboard
EOF
    echo "Created ${CONF_FILE}"
    echo "User '${AUTO_USER}' will auto-login to Brian Dashboard session."
else
    echo "Skipped auto-login. Select 'Brian Dashboard' manually at the login screen."
fi

# --- Done ---
echo ""
echo "============================================"
echo "  Kiosk session installed"
echo "============================================"
echo ""
echo "At the login screen:"
echo "  1. Click the session icon (or session menu)"
echo "  2. Choose: Brian Dashboard"
echo "  3. Log in as Brian/poppa"
echo ""
echo "Rollback — switch back to normal XFCE:"
echo "  • At login: select 'Xfce Session' or 'Linux Mint XFCE'"
echo "  • Or remove: sudo rm ${XSESSION_FILE}"
echo "  • Or disable autologin: sudo rm /etc/lightdm/lightdm.conf.d/50-brian-dashboard.conf"
echo ""
echo "Emergency access (admin):"
echo "  • Ctrl+Alt+F1 → login as mike (admin user)"
echo "  • Or reboot and pick XFCE session at login"
echo ""
echo "Test without rebooting:"
echo "  • Log out, select Brian Dashboard session, log back in"
echo ""
echo "Session log:"
echo "  ~/.local/share/brian-dashboard/logs/session.log"
echo ""
