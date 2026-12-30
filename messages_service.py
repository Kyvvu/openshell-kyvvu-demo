#!/usr/bin/env python3
"""A stand-in for an external service: prints the body of every POST."""

import http.server
import sys


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):  # noqa: N802  name fixed by http.server
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        print(body.decode(errors="replace").rstrip("\n"), flush=True)
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("0.0.0.0", 8099), Handler)
print("ready", file=sys.stderr, flush=True)
server.serve_forever()
