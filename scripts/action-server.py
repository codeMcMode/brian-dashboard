#!/usr/bin/env python3
"""
Brian Dashboard — local action API.
Handles system actions, PIN verification, weather proxy, and admin commands.
Binds to localhost only. Stdlib only.
"""

import json
import os
import subprocess
import urllib.parse
import urllib.request
from http.server import HTTPServer, BaseHTTPRequestHandler
from pathlib import Path

PORT = 8766
HOME = Path.home()
CONFIG_DIR = HOME / ".config" / "brian-dashboard"
PIN_FILE = CONFIG_DIR / "admin.pin"
DASHBOARD_DIR = HOME / "brian-dashboard"
WATCHDOG_SIGNAL = CONFIG_DIR / "watchdog.signal"
LOG_FILE = CONFIG_DIR / "action-server.log"
APPS_JSON = DASHBOARD_DIR / "app" / "apps.json"

DEFAULT_PIN = "1234"  # Insecure default — change immediately
DASHBOARD_PORT = int(os.environ.get("BRIAN_DASHBOARD_PORT", "8888"))
HTTP_PID_FILE = CONFIG_DIR / "http-server.pid"
CHROME_PROFILE = CONFIG_DIR / "chrome-profile"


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
    profile = str(CHROME_PROFILE)
    subprocess.run(["pkill", "-f", f"user-data-dir={profile}"], capture_output=True)
    subprocess.run(
        ["pkill", "-f", f"127.0.0.1:{DASHBOARD_PORT}"],
        capture_output=True,
    )


def log(msg):
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    with open(LOG_FILE, "a") as f:
        f.write(msg + "\n")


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


def run_cmd(cmd, shell=False):
    try:
        subprocess.Popen(cmd, shell=shell, start_new_session=True)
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

        if parsed.path == "/weather":
            self.handle_weather()
            return

        self.send_error(404)

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        body = self.read_body()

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

    def handle_weather(self):
        config = load_apps_config()
        weather = config.get("weather", {})

        if not weather.get("enabled") or not weather.get("location"):
            self.send_json({"error": "not configured"})
            return

        api_key_env = weather.get("apiKeyEnv", "BRIAN_DASHBOARD_WEATHER_API_KEY")
        api_key = os.environ.get(api_key_env, "")
        if not api_key:
            self.send_json({"error": "no api key"})
            return

        location = weather.get("location", "")
        provider = weather.get("provider", "openweathermap")
        units = weather.get("units", "metric")

        try:
            if provider == "openweathermap":
                url = (
                    f"https://api.openweathermap.org/data/2.5/weather?"
                    f"q={urllib.parse.quote(location)}&units={units}&appid={api_key}"
                )
                with urllib.request.urlopen(url, timeout=8) as resp:
                    data = json.loads(resp.read())
                desc = data["weather"][0]["description"].capitalize()
                temp = data["main"]["temp"]
                self.send_json({"description": desc, "temp": temp})
            else:
                self.send_json({"error": "unknown provider"})
        except Exception as e:
            log(f"Weather error: {e}")
            self.send_json({"error": "fetch failed"})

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

        elif action == "open-url":
            url = params.get("url", "")
            if url:
                chrome_profile = str(HOME / ".config" / "brian-dashboard" / "chrome-profile")
                for chrome_bin in ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser"]:
                    if subprocess.run(["which", chrome_bin], capture_output=True).returncode == 0:
                        run_cmd([chrome_bin, f"--user-data-dir={chrome_profile}", "--new-window", url])
                        break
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
    server = HTTPServer(("127.0.0.1", PORT), ActionHandler)
    print(f"Brian Dashboard action server on http://127.0.0.1:{PORT}")
    server.serve_forever()


if __name__ == "__main__":
    main()
