"""Minimal synthetic submission ledger; reachable only via a local Unix socket."""

import hashlib
import json
import os
import re
import socketserver
import sqlite3
from http.server import BaseHTTPRequestHandler


DB_PATH = os.environ.get("TRACK2_DB", "/var/lib/track2-upload/uploads.db")
SOCKET_PATH = os.environ.get("TRACK2_SOCKET", "/run/track2-upload/app.sock")
ID = re.compile(r"[a-zA-Z0-9-]{1,64}")


def initialize():
    with sqlite3.connect(DB_PATH) as db:
        db.execute(
            """CREATE TABLE IF NOT EXISTS uploads (
                 device TEXT NOT NULL, submission TEXT NOT NULL,
                 digest TEXT NOT NULL, sample TEXT NOT NULL,
                 received TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                 PRIMARY KEY(device, submission)
               )"""
        )


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        # Do not write raw URI, headers or body to the journal.
        pass

    def reply(self, status, **payload):
        body = json.dumps(payload).encode("utf-8") + b"\n"
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        device = self.headers.get("X-Branch-Device", "")
        case = self.headers.get("X-Test-Id", "")
        case = case if ID.fullmatch(case) else "-"
        if self.path != "/submit":
            return self.reply(404, error="not found")
        if not ID.fullmatch(device):
            return self.reply(403, error="no verified device")
        if self.headers.get_content_type() != "application/json":
            return self.reply(415, error="expected application/json")
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if not 0 < size <= 16384:
                return self.reply(400, error="invalid body size")
            obj = json.loads(self.rfile.read(size))
            submission, sample = obj["submission_id"], obj["synthetic_sample"]
            if not all(isinstance(v, str) and ID.fullmatch(v) for v in (submission, sample)):
                return self.reply(400, error="invalid fields")
            if set(obj) != {"submission_id", "synthetic_sample"}:
                return self.reply(400, error="unexpected fields")
        except (ValueError, TypeError, KeyError):
            return self.reply(400, error="invalid JSON")
        digest = hashlib.sha256(sample.encode("utf-8")).hexdigest()
        with sqlite3.connect(DB_PATH) as db:
            cursor = db.execute(
                "INSERT INTO uploads (device, submission, digest, sample) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(device, submission) DO NOTHING", (device, submission, digest, sample)
            )
            (saved_digest,) = db.execute(
                "SELECT digest FROM uploads WHERE device=? AND submission=?", (device, submission)
            ).fetchone()
        if saved_digest != digest:
            print(f"case={case} device={device} decision=conflict", flush=True)
            return self.reply(409, error="submission ID has different content")
        stored = cursor.rowcount == 1
        print(f"case={case} device={device} decision={'stored' if stored else 'duplicate'}", flush=True)
        return self.reply(201 if stored else 200, receipt=f"{device}/{submission}", stored=stored)


if __name__ == "__main__":
    initialize()
    # systemd owns the dedicated runtime directory. Refuse a path outside it
    # unless an explicit alternate path has been supplied for a local test.
    if os.path.lexists(SOCKET_PATH):
        os.unlink(SOCKET_PATH)
    with socketserver.UnixStreamServer(SOCKET_PATH, Handler) as service:
        os.chmod(SOCKET_PATH, 0o660)
        service.serve_forever()
