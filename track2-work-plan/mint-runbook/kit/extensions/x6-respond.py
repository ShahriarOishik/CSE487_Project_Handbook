#!/usr/bin/env python3
"""Serve pre-signed OCSP status for the single X6 leaf on loopback."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys

response = Path(sys.argv[1])


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if not self.path.startswith('/ocsp/'):
            self.send_error(404)
            return
        try:
            payload = response.read_bytes()
        except OSError:
            self.send_error(503)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'application/ocsp-response')
        self.send_header('Content-Length', str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


ThreadingHTTPServer(('127.0.0.1', 8886), Handler).serve_forever()
