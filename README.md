# Brian Dashboard

A simple, elderly-friendly full-screen dashboard for Linux Mint XFCE. Turns an old PC into a locked-down appliance that auto-boots into a clear home screen for Brian.

**Welcome back Brian** — large buttons, high contrast, warm design, hard to break accidentally.

## Target hardware

- Intel i5, 8 GB RAM, HDD
- Linux Mint XFCE
- Google Chrome
- Mouse and keyboard (no touchscreen required)

## Features

- **Config-driven** — buttons and URLs in `~/.config/brian-dashboard/local.json`
- **Kiosk mode** — Chrome launches full-screen at `http://127.0.0.1:8888/`
- **Website buttons** — open in a separate normal Chrome window above the dashboard (`web-profile`)
- **Watchdog** — relaunches dashboard if closed
- **Auto-update** — pulls from GitHub on boot (safe rollback on failure)
- **Photo & video gallery** — local media via lightweight Python server
- **Admin escape** — PIN-protected settings (cog icon or `Ctrl+Alt+M`)
- **Remote support** — Chrome Remote Desktop + RustDesk fallback docs
- **Safety confirmations** — shut down, restart, logout, and banking links

## Project structure

```
brian-dashboard/
├── app/
│   ├── index.html      # Dashboard page
│   ├── styles.css      # Elderly-friendly styling
│   ├── app.js          # Dashboard logic
│   ├── apps.json       # Default template (do not edit on Brian's PC)
│   └── assets/
│       └── icons/      # Button & weather icons (offline)
├── assets/             # Legacy path (use app/assets/icons instead)
├── scripts/
│   ├── install.sh           # First-time setup
│   ├── launch-dashboard.sh  # Start kiosk + servers
│   ├── update-dashboard.sh  # Safe git pull
│   ├── watchdog.sh          # Relaunch if closed
│   ├── setup-autostart.sh   # XFCE autostart entries
│   ├── media-server.py      # Local gallery server
│   └── action-server.py     # System actions API
├── setup-kiosk-notes.md     # Lockdown & remote support guide
└── README.md
```

## Quick install (Linux Mint XFCE)

### 1. Install Google Chrome

```bash
wget https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
sudo apt install ./google-chrome-stable_current_amd64.deb
```

### 2. Clone and install

```bash
git clone https://github.com/codemcmode/brian-dashboard.git ~/brian-dashboard
cd ~/brian-dashboard
bash scripts/install.sh
```

### 3. Configure local settings

```bash
# Created automatically on first run if missing:
nano ~/.config/brian-dashboard/local.json
```

Set bank, GP, supermarket URLs and weather location.

### 4. Set admin PIN

```bash
echo "your-secure-pin" > ~/.config/brian-dashboard/admin.pin
chmod 600 ~/.config/brian-dashboard/admin.pin
```

Default PIN is `1234` — change this immediately.

### 5. Test launch

```bash
bash ~/brian-dashboard/scripts/launch-dashboard.sh
```

Press `Ctrl+Alt+M` → enter PIN to access admin mode. Press `Alt+F4` won't work in kiosk — use admin to exit.

### 6. Enable autostart

```bash
bash ~/brian-dashboard/scripts/setup-autostart.sh
```

Log out and log back in as Brian to verify everything starts automatically.

### 7. Lock down the desktop

Follow **[setup-kiosk-notes.md](setup-kiosk-notes.md)** for full lockdown, Chrome Remote Desktop, and RustDesk setup.

## Editing Brian's buttons and URLs

**On Brian's PC, edit:**

```
~/.config/brian-dashboard/local.json
```

This file is **not in git** — updates from GitHub will never overwrite it.

The file `app/apps.json` in the repo is only a **default template**. On first install, `init-local-config.sh` copies it to `local.json` if needed.

Also in `~/.config/brian-dashboard/`:

| File | Purpose |
|------|---------|
| `local.json` | Buttons, URLs, weather location, help phone |
| `admin.pin` | Admin menu PIN |

### Weather (in `local.json`)

Uses [Open-Meteo](https://open-meteo.com/) — no API key. Set `latitude`, `longitude`, and `locationName` in the `weather` section.

### Button types

| Type | Description |
|------|-------------|
| `url` | Opens website in separate Chrome window above dashboard |
| `gallery` | Built-in photo/video gallery |
| `system-action` | Shut down, restart, log out |

### How website buttons work

Brian's dashboard stays full-screen in a **kiosk Chrome window** (`dashboard-profile`). When he clicks Email, Netflix, etc.:

1. The dashboard calls `POST http://127.0.0.1:8765/open-url` with the URL from local config
2. The action server validates the URL (http/https only, must be listed in `local.json`)
3. `scripts/open-url.sh` launches a **normal maximized Chrome window** (`web-profile`) on top
4. Brian closes that window with **X** — the dashboard is still underneath

## Remote updates from GitHub

After one-time setup, you push changes from Cursor to GitHub and Brian's PC updates automatically — no manual `git pull`.

### How it works

1. You push to `main` on GitHub from Cursor
2. Brian's PC checks for updates:
   - **On login** (XFCE autostart, ~5s after login)
   - **Every hour** (systemd user timer, if installed)
   - **Manually** — Admin → **Check for Updates Now**
3. `update-dashboard.sh` runs:
   - `git fetch origin main`
   - Backs up `app/` and `scripts/` to `~/.local/share/brian-dashboard/backups/`
   - `git reset --hard origin/main` (discards local repo changes safely)
   - Verifies `index.html`, `app.js`, `launch-dashboard.sh` exist
   - Rolls back to backup if anything fails
4. Machine config in `~/.config/brian-dashboard/` is **never touched**

### One-time setup on Brian's PC

```bash
bash ~/brian-dashboard/scripts/setup-autostart.sh
```

This installs:

- XFCE autostart for update + dashboard + watchdog
- systemd user timer (`brian-dashboard-update.timer`) for hourly checks

Enable systemd timer manually:

```bash
bash ~/brian-dashboard/scripts/setup-systemd-update.sh
systemctl --user status brian-dashboard-update.timer
```

### Force an update from the dashboard

1. `Ctrl + Alt + M` → admin PIN
2. Click **Check for Updates Now**
3. Result shown on screen; dashboard reloads if a new version was applied

### Logs and backups

| Path | Purpose |
|------|---------|
| `~/.local/share/brian-dashboard/logs/update.log` | All update activity |
| `~/.local/share/brian-dashboard/backups/backup-YYYYMMDD-HHMMSS/` | Rollback copies |

### Manual rollback

If an update causes problems:

```bash
# List backups
ls ~/.local/share/brian-dashboard/backups/

# Restore (example)
BACKUP=~/.local/share/brian-dashboard/backups/backup-20260629-120000
cp -a "$BACKUP/app" ~/brian-dashboard/app
cp -a "$BACKUP/scripts" ~/brian-dashboard/scripts
bash ~/brian-dashboard/scripts/launch-dashboard.sh
```

### Why local changes no longer block updates

Previously, edited script files in the git repo caused `git pull` merge errors. Now:

- **Code** lives in the repo and is reset to `origin/main` on update
- **Brian's settings** live in `~/.config/brian-dashboard/local.json` (outside git)

Do not edit `~/brian-dashboard/app/apps.json` on Brian's PC for custom URLs — use `local.json` instead.

## Adding icons

Icons live in `app/assets/icons/` and are bundled offline (no external loading at runtime).

1. Add an SVG file to `app/assets/icons/`
2. Reference it in `local.json`: `"icon": "my-icon.svg"`

Brand icons can be refreshed from [Simple Icons](https://simpleicons.org/) with:

```bash
bash scripts/fetch-icons.sh
```

If an icon fails to load, a clean generic fallback icon is shown.

## Admin mode

| Access | Method |
|--------|--------|
| Settings cog | Top-right corner of dashboard (subtle) |
| Keyboard | `Ctrl + Alt + M` |

Enter the admin PIN to access:

- Exit dashboard
- Open normal desktop
- **Check for Updates Now**
- Reload dashboard
- Open local config folder (`~/.config/brian-dashboard/`)
- Remote support info
- Stop watchdog (for maintenance)

## System controls

Shut Down, Restart, and Log Out buttons show a confirmation popup with large **No** and **Yes** buttons. **No** is focused by default to prevent accidents.

## Photo & video gallery

The dashboard runs a tiny local media server (`media-server.py` on port 8767) that serves files from:

- `~/Pictures` — photos
- `~/Videos` — videos

If the server is unavailable, the dashboard falls back to opening the folder in the file manager.

**Gallery features (v1):**
- Large thumbnails
- Full-screen image view with Back button
- Video playback with controls
- No delete or move controls

## Remote support

### Chrome Remote Desktop (primary)

1. Install Chrome on Brian's PC
2. Visit https://remotedesktop.google.com/access
3. Set up unattended access with a PIN
4. Brian must be logged in for you to see his screen

See **[setup-kiosk-notes.md](setup-kiosk-notes.md)** for detailed steps.

### RustDesk (fallback)

If Chrome Remote Desktop cannot show the live Linux session, install RustDesk as a fallback. Full instructions in `setup-kiosk-notes.md`.

Brian's help button says: *"If you are stuck, phone Mike and leave the computer turned on."*

## Troubleshooting

### Dashboard does not start on login

```bash
# Check autostart entries
ls ~/.config/autostart/brian-dashboard*

# Check logs
cat ~/.local/share/brian-dashboard/logs/watchdog.log
cat ~/.local/share/brian-dashboard/logs/launch.log

# Test manually
bash ~/brian-dashboard/scripts/launch-dashboard.sh
```

### Chrome shows blank page

- Verify the HTTP server is running: `curl http://127.0.0.1:8888/`
- Check server log: `/tmp/brian-dashboard-server.log`
- Restart manually: `bash ~/brian-dashboard/scripts/launch-dashboard.sh`
- Check `~/.config/brian-dashboard/local.json` is valid JSON

### Gallery shows "Could not load"

- Ensure media server is running (started by `launch-dashboard.sh`)
- Check folders exist: `~/Pictures`, `~/Videos`
- Check log: `~/.local/share/brian-dashboard/logs/media-server.log`

### Shut down / restart does not work

- Run `install.sh` again to create the polkit rule
- Or log in as admin user to shut down manually

### Restore normal desktop

1. Log in as admin user (mike), or
2. Admin PIN → Exit Dashboard, or
3. Remove autostart: `rm ~/.config/autostart/brian-dashboard*.desktop`

## Security notes

- **Do not** commit passwords, API keys, or personal URLs to git
- Brian's Linux account should **not** have sudo access
- Keep a separate admin account for maintenance
- Banking button shows a scam-awareness warning
- Admin PIN is not highly secure — use a proper PIN and consider env var storage
- Website buttons should only point to official login pages

## Performance

Built for old hardware:

- No JavaScript frameworks
- No background polling (clock updates once per second only)
- Minimal CSS, no heavy animations
- Python servers use stdlib only (no pip install)
- Lazy-loaded gallery thumbnails

## Licence

Private family project. Use and modify freely for personal use.

---

Made with care for Brian.
