#!/usr/bin/env python3
"""A stand-in for an external service: appends the body of every POST to a file."""

import http.server
import pathlib
import sys

LOG = pathlib.Path(sys.argv[1])
HOST = sys.argv[2] if len(sys.argv) > 2 else "127.0.0.1"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):  # noqa: N802  name fixed by http.server
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        with LOG.open("ab") as log:
            log.write(body.rstrip(b"\n") + b"\n")
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass


http.server.ThreadingHTTPServer((HOST, 8099), Handler).serve_forever()
