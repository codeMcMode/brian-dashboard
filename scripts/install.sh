#!/usr/bin/env bash
# Brian Dashboard — installation script for Linux Mint XFCE
set -euo pipefail

REPO_URL="${BRIAN_DASHBOARD_REPO:-https://github.com/codemcmode/brian-dashboard.git}"
INSTALL_DIR="${HOME}/brian-dashboard"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "============================================"
echo "  Brian Dashboard — Installer"
echo "============================================"
echo ""

# --- Check OS ---
if [[ ! -f /etc/linuxmint/info ]]; then
    echo "WARNING: This script is designed for Linux Mint."
    echo "It may still work on other Debian/Ubuntu-based distros."
    read -rp "Continue anyway? [y/N] " ans
    [[ "${ans,,}" == "y" ]] || exit 1
fi

# --- Install packages ---
echo "Step 1: Checking required packages..."
PACKAGES=(python3 git curl xdg-utils)
MISSING=()
for pkg in "${PACKAGES[@]}"; do
    if ! dpkg -s "$pkg" &>/dev/null; then
        MISSING+=("$pkg")
    fi
done

if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "Installing: ${MISSING[*]}"
    echo "(You may be prompted for your admin password.)"
    sudo apt-get update -qq
    sudo apt-get install -y "${MISSING[@]}"
else
    echo "All required packages already installed."
fi

echo ""
read -rp "Install wmctrl (helps raise website windows above dashboard)? [Y/n] " wmctrl_ans
wmctrl_ans="${wmctrl_ans:-Y}"
if [[ "${wmctrl_ans,,}" != "n" ]]; then
    if ! dpkg -s wmctrl &>/dev/null; then
        sudo apt-get install -y wmctrl || echo "wmctrl install failed — optional, continuing."
    else
        echo "wmctrl already installed."
    fi
fi

# --- Check Google Chrome ---
echo ""
echo "Step 2: Checking Google Chrome..."
if command -v google-chrome &>/dev/null || command -v google-chrome-stable &>/dev/null; then
    echo "Google Chrome found."
else
    echo "Google Chrome is NOT installed."
    echo ""
    echo "Install Chrome with these steps:"
    echo "  1. Download from: https://www.google.com/chrome/"
    echo "  2. Or run:"
    echo "     wget https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
    echo "     sudo apt install ./google-chrome-stable_current_amd64.deb"
    echo ""
    read -rp "Continue installation without Chrome? [y/N] " ans
    [[ "${ans,,}" == "y" ]] || exit 1
fi

# --- Copy or clone dashboard ---
echo ""
echo "Step 3: Installing dashboard to ${INSTALL_DIR}..."

if [[ -d "${INSTALL_DIR}/.git" ]]; then
    echo "Existing installation found — syncing from GitHub..."
    cd "${INSTALL_DIR}"
    bash "${INSTALL_DIR}/scripts/update-dashboard.sh" || true
elif [[ "${REPO_ROOT}" == "${INSTALL_DIR}" ]] || [[ -f "${REPO_ROOT}/app/index.html" ]]; then
    if [[ "${REPO_ROOT}" != "${INSTALL_DIR}" ]]; then
        mkdir -p "$(dirname "${INSTALL_DIR}")"
        cp -a "${REPO_ROOT}" "${INSTALL_DIR}"
    fi
    echo "Dashboard files installed from local copy."
else
    git clone "${REPO_URL}" "${INSTALL_DIR}"
fi

# --- Create folders ---
echo ""
echo "Step 4: Creating folders..."
mkdir -p "${HOME}/Pictures"
mkdir -p "${HOME}/Videos"
mkdir -p "${HOME}/.config/brian-dashboard"
mkdir -p "${HOME}/.local/share/brian-dashboard/logs"

# --- Make scripts executable ---
echo ""
echo "Step 5: Making scripts executable..."
chmod +x "${INSTALL_DIR}/scripts/"*.sh 2>/dev/null || true
chmod +x "${INSTALL_DIR}/scripts/"*.py 2>/dev/null || true

# --- Web Chrome profile (external websites) ---
echo ""
echo "Step 5b: Setting up web browser profile..."
bash "${INSTALL_DIR}/scripts/setup-web-profile.sh" || true

# --- Local machine config (outside git) ---
echo ""
echo "Step 5c: Initialising local config..."
bash "${INSTALL_DIR}/scripts/init-local-config.sh" || true

# --- Polkit rule for power actions (optional) ---
echo ""
echo "Step 6: Power management permissions..."
POLKIT_FILE="/etc/polkit-1/rules.d/50-brian-dashboard.rules"
if [[ ! -f "${POLKIT_FILE}" ]]; then
    echo "Brian needs permission to shut down/restart without a password prompt."
    echo "This creates a polkit rule for the current user: $(whoami)"
    read -rp "Create polkit rule? [y/N] " ans
    if [[ "${ans,,}" == "y" ]]; then
        CURRENT_USER="$(whoami)"
        sudo tee "${POLKIT_FILE}" > /dev/null <<EOF
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.login1.power-off" ||
         action.id == "org.freedesktop.login1.reboot") &&
        subject.user == "${CURRENT_USER}") {
        return polkit.Result.YES;
    }
});
EOF
        echo "Polkit rule created."
    fi
else
    echo "Polkit rule already exists."
fi

# --- Admin PIN reminder ---
echo ""
echo "Step 7: Admin PIN..."
if [[ ! -f "${HOME}/.config/brian-dashboard/admin.pin" ]]; then
    echo "No admin PIN set. Default is 1234 (NOT SECURE)."
    echo "Set a PIN now:"
    read -rp "Enter admin PIN (or press Enter to keep default): " pin
    if [[ -n "${pin}" ]]; then
        echo "${pin}" > "${HOME}/.config/brian-dashboard/admin.pin"
        chmod 600 "${HOME}/.config/brian-dashboard/admin.pin"
        echo "PIN saved to ~/.config/brian-dashboard/admin.pin"
    fi
else
    echo "Admin PIN already configured."
fi

# --- Done ---
echo ""
echo "============================================"
echo "  Installation complete!"
echo "============================================"
echo ""
echo "Next steps:"
echo "  1. Edit local config:  ~/.config/brian-dashboard/local.json"
echo "     Set bank, GP, supermarket URLs and weather location."
echo "     (app/apps.json in the repo is only a default template.)"
echo ""
echo "  2. Test the dashboard:"
echo "     bash ${INSTALL_DIR}/scripts/launch-dashboard.sh"
echo ""
echo "  3. Install kiosk session (recommended — no desktop flash):"
echo "     sudo bash ${INSTALL_DIR}/scripts/install-kiosk-session.sh"
echo ""
echo "  4. Or XFCE autostart fallback (shows desktop briefly):"
echo "     bash ${INSTALL_DIR}/scripts/setup-autostart.sh"
echo ""
echo "  5. Read setup-kiosk-notes.md for full lockdown guide."
echo ""
echo "  6. Set up Chrome Remote Desktop for remote support."
echo ""
