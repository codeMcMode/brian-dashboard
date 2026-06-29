#!/usr/bin/env python3
"""
Brian Dashboard — local action API (port 8765).
Handles open-url, system actions, PIN verification, and admin commands.
Binds to localhost only. Stdlib only.
"""

import json
import os
import re
import subprocess
import urllib.parse
from http.server import HTTPServer, BaseHTTPRequestHandler
from pathlib import Path

PORT = 8765
HOME = Path.home()
CONFIG_DIR = HOME / ".config" / "brian-dashboard"
PIN_FILE = CONFIG_DIR / "admin.pin"
DASHBOARD_DIR = HOME / "brian-dashboard"
WATCHDOG_SIGNAL = CONFIG_DIR / "watchdog.signal"
LOG_FILE = CONFIG_DIR / "action-server.log"
APPS_JSON = DASHBOARD_DIR / "app" / "apps.json"
OPEN_URL_SCRIPT = DASHBOARD_DIR / "scripts" / "open-url.sh"

DEFAULT_PIN = "1234"  # Insecure default — change immediately
DASHBOARD_PORT = int(os.environ.get("BRIAN_DASHBOARD_PORT", "8888"))
HTTP_PID_FILE = CONFIG_DIR / "http-server.pid"
DASHBOARD_PROFILE = CONFIG_DIR / "dashboard-profile"
WEB_PROFILE = CONFIG_DIR / "web-profile"

UNSAFE_URL_CHARS = re.compile(r"[`$;|&\n\r<>]")


def log(msg):
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    with open(LOG_FILE, "a") as f:
        f.write(msg + "\n")


def stop_http_server():
    if HTTP_PID_FILE.is_file():
        try:
            pid = int(HTTP_PID_FILE.read_text().strip())
            os.kill(pid, 15)
        except (OSError, ValueError):
            pass
        HTTP_PID_FILE.unlink(missing_ok=True)
    subprocess.run(
        ["pkill", "-f", f"python3 -m http.server {DASHBOARD_PORT}"],
        capture_output=True,
    )


def stop_dashboard_chrome():
    profile = str(DASHBOARD_PROFILE)
    subprocess.run(["pkill", "-f", f"user-data-dir={profile}"], capture_output=True)


def get_pin():
    env_pin = os.environ.get("BRIAN_DASHBOARD_ADMIN_PIN")
    if env_pin:
        return env_pin.strip()
    if PIN_FILE.is_file():
        return PIN_FILE.read_text().strip()
    return DEFAULT_PIN


def load_apps_config():
    try:
        with open(APPS_JSON) as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError):
        return {}


def get_allowed_urls():
    """Collect http(s) URLs from apps.json url-type buttons."""
    config = load_apps_config()
    urls = set()
    for section in config.get("sections", []):
        for item in section.get("items", []):
            if item.get("type") == "url":
                raw = (item.get("url") or "").strip()
                if raw:
                    urls.add(raw)
    return urls


def validate_url(url):
    if not url or not isinstance(url, str):
        return False, "missing url"
    url = url.strip()
    if UNSAFE_URL_CHARS.search(url):
        return False, "unsafe characters in url"
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in ("http", "https"):
        return False, "only http and https allowed"
    if not parsed.netloc:
        return False, "invalid url"
    if parsed.username or parsed.password:
        return False, "credentials in url not allowed"
    allowed = get_allowed_urls()
    if url not in allowed:
        return False, "url not configured in apps.json"
    return True, url


def find_chrome():
    for name in ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser"]:
        if subprocess.run(["which", name], capture_output=True).returncode == 0:
            return name
    return None


def run_cmd(cmd):
    try:
        subprocess.Popen(cmd, start_new_session=True)
        return True
    except OSError as e:
        log(f"Command failed: {cmd} — {e}")
        return False


class ActionHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def send_json(self, data, status=200):
        body = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def read_body(self):
        length = int(self.headers.get("Content-Length", 0))
        if length == 0:
            return {}
        return json.loads(self.rfile.read(length))

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/health":
            self.send_json({"ok": True})
            return
        self.send_error(404)

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        body = self.read_body()

        if parsed.path == "/open-url":
            self.handle_open_url(body)
            return

        if parsed.path == "/verify-pin":
            ok = body.get("pin", "") == get_pin()
            self.send_json({"ok": ok})
            return

        if parsed.path == "/action":
            self.handle_action(body.get("action", ""), body.get("params", {}))
            return

        if parsed.path == "/update":
            self.handle_update()
            return

        self.send_error(404)

    def handle_open_url(self, body):
        url = body.get("url", "")
        ok, result = validate_url(url)
        if not ok:
            log(f"open-url rejected: {result} — {url!r}")
            self.send_json({"ok": False, "error": result}, 403)
            return

        if not OPEN_URL_SCRIPT.is_file():
            self.send_json({"ok": False, "error": "open-url.sh not found"}, 500)
            return

        log(f"open-url: {result}")
        if run_cmd(["bash", str(OPEN_URL_SCRIPT), result]):
            self.send_json({"ok": True})
        else:
            self.send_json({"ok": False, "error": "failed to launch browser"}, 500)

    def handle_action(self, action, params):
        log(f"Action: {action} params={params}")

        if action == "shutdown":
            run_cmd([
                "dbus-send", "--system", "--print-reply",
                "--dest=org.freedesktop.login1",
                "/org/freedesktop/login1",
                "org.freedesktop.login1.Manager.PowerOff",
                "boolean:true",
            ])
            self.send_json({"ok": True})

        elif action == "restart":
            run_cmd([
                "dbus-send", "--system", "--print-reply",
                "--dest=org.freedesktop.login1",
                "/org/freedesktop/login1",
                "org.freedesktop.login1.Manager.Reboot",
                "boolean:true",
            ])
            self.send_json({"ok": True})

        elif action == "logout":
            run_cmd(["xfce4-session-logout", "--logout", "--fast"])
            self.send_json({"ok": True})

        elif action == "open-folder":
            path = os.path.expanduser(params.get("path", "~/"))
            run_cmd(["xdg-open", path])
            self.send_json({"ok": True})

        elif action == "exit-dashboard":
            WATCHDOG_SIGNAL.write_text("stop")
            stop_dashboard_chrome()
            stop_http_server()
            self.send_json({"ok": True})

        elif action == "open-desktop":
            WATCHDOG_SIGNAL.write_text("stop")
            stop_dashboard_chrome()
            stop_http_server()
            run_cmd(["xfce4-terminal"])
            self.send_json({"ok": True})

        elif action == "open-config":
            config_path = str(DASHBOARD_DIR / "app")
            run_cmd(["xdg-open", config_path])
            self.send_json({"ok": True})

        elif action == "watchdog-signal":
            signal = params.get("signal", "")
            WATCHDOG_SIGNAL.write_text(signal)
            self.send_json({"ok": True})

        else:
            self.send_json({"error": "unknown action"}, 400)

    def handle_update(self):
        update_script = DASHBOARD_DIR / "scripts" / "update-dashboard.sh"
        if update_script.is_file():
            result = subprocess.run(
                ["bash", str(update_script)],
                capture_output=True,
                text=True,
                timeout=120,
            )
            msg = result.stdout.strip() or result.stderr.strip() or "Update finished."
            self.send_json({"ok": result.returncode == 0, "message": msg})
        else:
            self.send_json({"ok": False, "message": "Update script not found."})


def main():
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    DASHBOARD_PROFILE.mkdir(parents=True, exist_ok=True)
    WEB_PROFILE.mkdir(parents=True, exist_ok=True)
    server = HTTPServer(("127.0.0.1", PORT), ActionHandler)
    print(f"Brian Dashboard action server on http://127.0.0.1:{PORT}")
    server.serve_forever()


if __name__ == "__main__":
    main()
