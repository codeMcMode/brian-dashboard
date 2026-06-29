# Brian Dashboard

A simple, elderly-friendly full-screen dashboard for Linux Mint XFCE. Turns an old PC into a locked-down appliance that auto-boots into a clear home screen for Brian.

**Welcome back Brian** — large buttons, high contrast, warm design, hard to break accidentally.

## Target hardware

- Intel i5, 8 GB RAM, HDD
- Linux Mint XFCE
- Google Chrome
- Mouse and keyboard (no touchscreen required)

## Features

- **Config-driven** — all buttons, URLs, and sections in `app/apps.json`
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
│   ├── apps.json       # Button config (edit this!)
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

### 3. Configure apps.json

Edit `~/brian-dashboard/app/apps.json`:

- Set **bank**, **GP surgery**, **supermarket**, and **travel** URLs
- Set **weather location** (and API key — see below)
- Adjust any labels or URLs as needed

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

## Editing apps.json

All dashboard buttons are defined in `app/apps.json`. No code changes needed.

### Button types

| Type | Description |
|------|-------------|
| `url` | Opens URL in Chrome (new tab) |
| `gallery` | Opens built-in photo/video gallery |
| `local-folder` | Opens folder in file manager (fallback) |
| `system-action` | Shut down, restart, log out |
| `admin-action` | Admin panel actions |
| `help` | Help / remote support screen |

### Example button

```json
{
  "id": "bank",
  "label": "Bank",
  "type": "url",
  "url": "https://www.yourbank.co.uk/login",
  "icon": "bank.svg",
  "confirmMessage": "You are opening your bank website. Never share passwords or codes over the phone."
}
```

Leave `url` as `""` for placeholders — the dashboard shows a friendly "not set up yet" message.

### Weather

Uses [Open-Meteo](https://open-meteo.com/) — no API key required. Set latitude and longitude in `apps.json`:

```json
"weather": {
  "enabled": true,
  "provider": "open-meteo",
  "locationName": "Braintree",
  "latitude": 51.8787,
  "longitude": 0.5529,
  "units": "metric",
  "refreshMinutes": 30
}
```

Find coordinates at [latlong.net](https://www.latlong.net/) or similar. The widget caches the last successful result in the browser so Brian still sees recent weather if the internet drops briefly.

If latitude/longitude are not set, the dashboard shows *"Set weather location in apps.json"* — it never breaks the page.

### How website buttons work

Brian's dashboard stays full-screen in a **kiosk Chrome window** (`dashboard-profile`). When he clicks Email, Netflix, etc.:

1. The dashboard calls `POST http://127.0.0.1:8765/open-url` with the URL from `apps.json`
2. The action server validates the URL (http/https only, must be listed in `apps.json`)
3. `scripts/open-url.sh` launches a **normal maximized Chrome window** (`web-profile`) on top
4. Brian closes that window with **X** — the dashboard is still underneath

The web profile has homepage and bookmark **🏠 Brian Home** → `http://127.0.0.1:8888/` (set up by `scripts/setup-web-profile.sh`).

Install `wmctrl` so new website windows are raised above the dashboard (offered during `install.sh`).

## Adding icons

Icons live in `app/assets/icons/` and are bundled offline (no external loading at runtime).

1. Add an SVG file to `app/assets/icons/`
2. Reference it in apps.json: `"icon": "my-icon.svg"`

Brand icons can be refreshed from [Simple Icons](https://simpleicons.org/) with:

```bash
bash scripts/fetch-icons.sh
```

If an icon fails to load, a clean generic fallback icon is shown.

## Updating from GitHub

Updates run **on boot only** (not while Brian is using the PC):

```bash
# Manual update
bash ~/brian-dashboard/scripts/update-dashboard.sh
```

Or from admin mode → "Update from GitHub".

The update script:
- Backs up the current `app/` folder
- Runs `git pull`
- Restores the backup if pull fails

## Admin mode

| Access | Method |
|--------|--------|
| Settings cog | Top-right corner of dashboard (subtle) |
| Keyboard | `Ctrl + Alt + M` |

Enter the admin PIN to access:

- Exit dashboard
- Open normal desktop
- Update from GitHub
- Reload dashboard
- Open config folder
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
- Check `apps.json` is valid JSON (use a JSON validator)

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
