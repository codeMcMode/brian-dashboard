#!/usr/bin/env python3
"""
Brian Dashboard — local media server for Photos/Videos gallery.
Serves files from ~/Pictures and ~/Videos on localhost only.
Stdlib only — no extra dependencies.
"""

import json
import mimetypes
import os
import urllib.parse
from http.server import HTTPServer, BaseHTTPRequestHandler
from pathlib import Path

PORT = 8767
HOME = Path.home()
PICTURES = HOME / "Pictures"
VIDEOS = HOME / "Videos"

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".gif", ".webp", ".bmp"}
VIDEO_EXTS = {".mp4", ".webm", ".ogg", ".mov", ".avi", ".mkv"}


def expand_path(p):
    return Path(os.path.expanduser(p)).resolve()


def list_media(folder, extensions):
    items = []
    folder = expand_path(folder)
    if not folder.is_dir():
        return items
    try:
        for entry in sorted(folder.iterdir()):
            if entry.name.startswith("."):
                continue
            if entry.is_dir():
                items.append({"name": entry.name, "type": "folder", "path": str(entry)})
            elif entry.suffix.lower() in extensions:
                items.append({"name": entry.name, "type": "file", "path": str(entry)})
    except OSError:
        pass
    return items


class MediaHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass  # Quiet — kiosk appliance

    def send_json(self, data, status=200):
        body = json.dumps(data).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        params = urllib.parse.parse_qs(parsed.query)

        if parsed.path == "/list":
            media_type = params.get("type", ["pictures"])[0]
            if media_type == "videos":
                items = list_media(VIDEOS, VIDEO_EXTS)
            else:
                items = list_media(PICTURES, IMAGE_EXTS)
            self.send_json({"items": items})
            return

        if parsed.path == "/file":
            rel = params.get("path", [""])[0]
            if not rel:
                self.send_error(400)
                return
            filepath = expand_path(rel)
            allowed_roots = [expand_path(PICTURES), expand_path(VIDEOS)]
            if not any(str(filepath).startswith(str(root)) for root in allowed_roots):
                self.send_error(403)
                return
            if not filepath.is_file():
                self.send_error(404)
                return
            mime, _ = mimetypes.guess_type(str(filepath))
            mime = mime or "application/octet-stream"
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            with open(filepath, "rb") as f:
                self.wfile.write(f.read())
            return

        if parsed.path == "/health":
            self.send_json({"ok": True})
            return

        self.send_error(404)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, OPTIONS")
        self.end_headers()


def main():
    PICTURES.mkdir(parents=True, exist_ok=True)
    VIDEOS.mkdir(parents=True, exist_ok=True)
    server = HTTPServer(("127.0.0.1", PORT), MediaHandler)
    print(f"Brian Dashboard media server on http://127.0.0.1:{PORT}")
    server.serve_forever()


if __name__ == "__main__":
    main()
