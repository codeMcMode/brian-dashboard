# Brian Dashboard — Kiosk & Lockdown Setup Notes

This document covers how to lock down Brian's Linux Mint XFCE PC so he only sees the dashboard, while keeping a safe admin escape for maintenance.

## Overview

The goal is an **appliance-like** experience:

- Brian logs in → dashboard appears full-screen
- No normal desktop, panels, or file manager visible
- If he closes Chrome, the watchdog relaunches it
- Mike (admin) can escape via PIN or a separate admin Linux account

## Custom login session (preferred)

To avoid the normal XFCE desktop flashing for 10–15 seconds before the dashboard:

```bash
sudo bash ~/brian-dashboard/scripts/install-kiosk-session.sh
```

Log out → select **Brian Dashboard** at the login screen → log in.

This starts only openbox + dashboard — no XFCE panel, menu, or desktop. See README.md for rollback steps.

XFCE autostart (`setup-autostart.sh`) is a **fallback** only if you cannot use the custom session.

## User accounts

| Account | Purpose | Sudo? |
|---------|---------|-------|
| `brian` | Daily use — dashboard only | **No** |
| `mike` (or your name) | Maintenance, updates, troubleshooting | **Yes** |

Create Brian's account without admin rights:

```bash
# As admin user:
sudo adduser brian
# Do NOT add brian to the sudo group
```

## Chrome kiosk mode

The dashboard launches via `launch-dashboard.sh` which:

- Serves `~/brian-dashboard/app` with `python3 -m http.server` (port **8888** by default)
- Starts the action server on port **8765** (opens external websites)
- Opens Chrome kiosk at `http://127.0.0.1:8888/` using profile `~/.config/brian-dashboard/dashboard-profile`

External websites (Email, Netflix, etc.) open in a **separate normal Chrome window** using `~/.config/brian-dashboard/web-profile`. Brian closes that window with X to reveal the dashboard still running underneath.

Override the port with `export BRIAN_DASHBOARD_PORT=8888` in `~/.profile` if needed.

### Saving login sessions

Log Brian into Netflix, BBC iPlayer, email, etc. **once** using his Chrome profile. Sessions persist in the profile directory.

To log in manually:

1. Enter admin mode (PIN or `Ctrl+Alt+M`)
2. Choose "Exit Dashboard" or "Open Normal Desktop"
3. Launch Chrome with Brian's profile and log into sites
4. Log out — autostart will resume kiosk on next login

## XFCE lockdown checklist

Run these as the **brian** user after installing the dashboard:

### Hide the desktop

- Right-click desktop → **Desktop Settings** → **Icons** → **None**

### Minimise or remove the panel

- Right-click the bottom panel → **Panel Preferences**
- Set **Automatically show and hide** → **Always hide**
- Or delete the panel entirely for a cleaner look

### Disable workspace switching

- **Settings → Window Manager Tweaks → Workspaces**
- Uncheck "Use keyboard shortcuts for workspace switching"
- Set number of workspaces to **1**

### Disable screen saver lock (optional)

If Brian finds lock screens confusing:

- **Settings → Power Manager → Display**
- Set "Blank after" to **Never** (or a long time)
- **Settings → Screensaver** → disable or set long delay

### Disable right-click on panel

- **Panel Preferences → Items** — remove extra launchers

## Autostart order

On login, these run in sequence (with delays):

1. **Update** (5s) — pulls latest from GitHub
2. **Dashboard** (10s) — launches Chrome kiosk
3. **Watchdog** (15s) — monitors and relaunches if needed

Set up with:

```bash
bash ~/brian-dashboard/scripts/setup-autostart.sh
```

## Admin escape routes

| Method | How |
|--------|-----|
| Settings cog | Tiny gear icon, top-right of dashboard → enter PIN |
| Keyboard shortcut | `Ctrl + Alt + M` → enter PIN |
| Switch user | `Ctrl + Alt + F1` → login as mike (admin) at TTY |
| Reboot | Hold power button (last resort) |

### Admin mode actions

- **Exit Dashboard** — closes Chrome, stops watchdog
- **Open Normal Desktop** — opens terminal, stops watchdog
- **Update from GitHub** — runs update script
- **Reload Dashboard** — refreshes the page
- **Open Config Folder** — opens `~/brian-dashboard/app/` in file manager
- **Stop Watchdog** — for maintenance (dashboard won't auto-relaunch)

### Change admin PIN

```bash
# Option 1: File (recommended)
echo "your-pin" > ~/.config/brian-dashboard/admin.pin
chmod 600 ~/.config/brian-dashboard/admin.pin

# Option 2: Environment variable (in ~/.profile or autostart)
export BRIAN_DASHBOARD_ADMIN_PIN="your-pin"
```

Default PIN `1234` is insecure — change it immediately.

## Chrome Remote Desktop (primary remote support)

Chrome Remote Desktop is free and works well for helping Brian remotely.

### Setup on Brian's PC (as admin user mike)

1. Install Chrome if not already installed
2. Visit https://remotedesktop.google.com/access
3. Click **Set up remote access**
4. Choose a name (e.g. "Brian's PC")
5. Set a **PIN** for remote access (6+ digits)
6. Enable **Start Chrome Remote Desktop when Brian logs in** if offered

### Linux-specific notes

- Chrome Remote Desktop on Linux may show a static login screen rather than the live session when nobody is logged in
- **Brian must be logged in** with the dashboard running for you to see his screen
- The "Request Remote Support" button reminds Brian to phone you and leave the PC on

### Unattended access

For unattended access (PC on but nobody at keyboard):

1. Set up remote access while logged in as Brian
2. Disable screen lock (see above)
3. Ensure Brian's account auto-logs in (optional — see below)

### Auto-login (optional)

```bash
# As admin — enable autologin for Brian in LightDM
sudo nano /etc/lightdm/lightdm.conf
# Under [Seat:*]:
# autologin-user=brian
# autologin-user-timeout=0
```

⚠️ Only do this if the PC is physically secure in Brian's home.

## RustDesk (fallback)

If Chrome Remote Desktop cannot see the live XFCE session or has display issues:

1. Install RustDesk: https://rustdesk.com/
   ```bash
   # Download .deb from rustdesk.com and install
   sudo apt install ./rustdesk-*.deb
   ```
2. Set up an unattended password in RustDesk settings
3. Note Brian's RustDesk ID
4. Connect from your PC/phone using the ID and password

RustDesk often handles Linux desktop sessions more reliably than Chrome Remote Desktop for live screen sharing.

## Power management permissions

Brian's shut down / restart buttons use D-Bus. A polkit rule may be needed:

The install script offers to create `/etc/polkit-1/rules.d/50-brian-dashboard.rules`.

If power buttons don't work, run install.sh again or create the rule manually (see `install.sh`).

## Disabling kiosk mode

To temporarily restore normal desktop for Brian:

1. Log in as **mike** (admin), or
2. As Brian: admin PIN → Exit Dashboard, or
3. Disable autostart entries:
   ```bash
   rm ~/.config/autostart/brian-dashboard*.desktop
   ```
4. Log out and back in

## Restoring after problems

If the dashboard won't start:

1. `Ctrl+Alt+F1` → login as mike
2. Check logs:
   ```bash
   cat ~/.local/share/brian-dashboard/logs/watchdog.log
   cat ~/.local/share/brian-dashboard/logs/launch.log
   cat ~/.local/share/brian-dashboard/logs/update.log
   ```
3. Test manually:
   ```bash
   bash ~/brian-dashboard/scripts/launch-dashboard.sh
   ```
4. Restore from backup if update broke something:
   ```bash
   ls ~/.local/share/brian-dashboard/backups/
   cp -a ~/.local/share/brian-dashboard/backups/backup-YYYYMMDD-HHMMSS ~/brian-dashboard/app
   ```

## Security reminders

- Never store passwords in the repo or apps.json
- Brian should never share passwords or bank codes over the phone
- The bank button shows a safety warning before opening
- Keep the admin account separate with a strong password
- Change the default admin PIN immediately
