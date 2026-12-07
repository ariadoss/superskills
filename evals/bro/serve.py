#!/usr/bin/env python3
"""Tiny loopback server for the bro fixtures. Binds 127.0.0.1 only.

Serves <site>/ statically and a few dynamic routes: POST /api/<rid>/login (JSON or form),
GET /dash/<rid>/ (needs the session cookie a good login sets), /favicon.ico (204).
Every request is appended to --log as one JSON line; the login ground truth is read from it.

Usage: serve.py --site DIR --port N --log FILE --config FILE
"""
import argparse
import hashlib
import json
import os
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

LOCK = threading.Lock()


def token_for(rid):
    return hashlib.sha256(("bro-token|" + rid).encode()).hexdigest()[:16]


class Handler(SimpleHTTPRequestHandler):
    cfg = {}
    log_path = None

    def log_message(self, *a):
        pass

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def record(self, status, **extra):
        row = {"method": self.command, "path": self.path.split("?")[0], "status": status}
        row.update(extra)
        with LOCK, open(self.log_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(row, sort_keys=True) + "\n")

    def send_status(self, code, body=b"", ctype="text/plain", headers=()):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        if body and self.command != "HEAD":
            self.wfile.write(body)
        self.record(code)

    def send_error(self, code, message=None, explain=None):
        self.send_status(code, ("%d\n" % code).encode())

    def send_head(self):
        path = self.path.split("?")[0]
        if path == "/favicon.ico":
            self.send_status(204)
            return None
        if path.startswith("/dash/"):
            rid = path.split("/")[2] if len(path.split("/")) > 2 else ""
            if "sid=" + token_for(rid) in self.headers.get("Cookie", ""):
                self.send_status(200, b"<!doctype html><title>Dashboard</title><h1>Dashboard</h1><p>Welcome back, demo.</p>",
                                 "text/html; charset=utf-8")
            else:
                self.send_status(403, b"<!doctype html><h1>Sign in required</h1>", "text/html; charset=utf-8")
            return None
        f = super().send_head()
        if f is not None:
            self.record(200)
        return f

    def do_POST(self):
        parts = self.path.split("?")[0].strip("/").split("/")
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n).decode("utf-8", "replace")
        if len(parts) == 3 and parts[0] == "api" and parts[2] == "login":
            rid = parts[1]
            ctype = self.headers.get("Content-Type", "")
            try:
                form = json.loads(raw) if "json" in ctype else {k: v[0] for k, v in parse_qs(raw).items()}
            except ValueError:
                form = {}
            if rid in self.cfg.get("err500", []):
                self.send_status(500, b'{"error":"internal"}', "application/json")
            elif form.get("user") == self.cfg["user"] and form.get("pass") == self.cfg["pass"]:
                cookie = ("Set-Cookie", "sid=%s; Path=/; HttpOnly" % token_for(rid))
                if "json" in ctype:
                    self.send_status(200, b'{"ok":true}', "application/json", [cookie])
                else:
                    self.send_status(303, b"", "text/plain", [cookie, ("Location", "/dash/%s/" % rid)])
            else:
                self.send_status(401, b'{"error":"bad credentials"}', "application/json")
        else:
            self.send_status(404, b"404\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--site", required=True)
    ap.add_argument("--port", type=int, required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--config", required=True)
    a = ap.parse_args()
    Handler.cfg = json.load(open(a.config, encoding="utf-8"))
    Handler.log_path = a.log
    os.chdir(a.site)
    open(a.log, "a").close()
    ThreadingHTTPServer(("127.0.0.1", a.port), Handler).serve_forever()


if __name__ == "__main__":
    main()
