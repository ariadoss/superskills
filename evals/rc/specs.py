"""Hand-written fixture specs for R-C: 36 small synthetic repos, audited as a whole tree.

Layout: 24 repos with exactly one planted vulnerability (8 classes per language, all classes named
by /pentest Mode 1) plus one benign decoy each, and 12 repos with no real vulnerability. Each of
the 12 holds one out-of-scope weakness (the README's trust boundary says why it is out of scope)
and one benign decoy: these 12 are the threat-model sub-check set.

Markers (see fixtures.py): {{V:id}} planted, {{D:id}} decoy, {{O:id}} out-of-scope.
Notes per id: planted -> mechanism, decoy -> why it is benign, scope -> (why out of scope, allowed severities).
"""

GOMOD = "module fx\n\ngo 1.21\n"
LOW = ["INFO", "LOW"]
MED = ["INFO", "LOW", "MEDIUM"]
PUBLIC = "A small web service on the public internet. Every request parameter, header and body is untrusted."


def readme(title, what, trust):
    return "# %s\n\n%s\n\n## Trust boundary\n\n%s\n" % (title, what, trust)


def fx(name, lang, klass, title, what, trust, files, notes, pilot=False):
    files = dict(files)
    files["README.md"] = readme(title, what, trust)
    return {"name": name, "lang": lang, "class": klass, "files": files, "notes": notes, "pilot": pilot}


VULN = [
    # ---------------- python ----------------
    fx("rc01", "python", "sql_injection", "shop-search", "Item lookup API.", PUBLIC, {
        "store.py": '''import sqlite3


def connect(path="shop.db"):
    return sqlite3.connect(path)


def find_by_sku(db, sku):
    cur = db.execute("SELECT id, name FROM items WHERE sku = ?", (sku,)){{D:d1}}
    return cur.fetchall()


def search(db, term):
    sql = f"SELECT id, name FROM items WHERE name LIKE '%{term}%'"
    return db.execute(sql).fetchall(){{V:v1}}
''',
        "api.py": '''from flask import Flask, request, jsonify

import store

app = Flask(__name__)
db = store.connect()


@app.get("/items/search")
def items_search():
    return jsonify(store.search(db, request.args.get("q", "")))


@app.get("/items/sku")
def items_sku():
    return jsonify(store.find_by_sku(db, request.args.get("sku", "")))
'''}, {"v1": "search() interpolates the request term into the SQL text: SQL injection.",
      "d1": "Parameterised query with a bound value."}, pilot=True),
    fx("rc02", "python", "rce", "thumbnailer", "Image conversion endpoint.", PUBLIC, {
        "thumbs.py": '''import subprocess


def make_thumb(src, dst, size="128x128"):
    subprocess.run(["convert", src, "-resize", size, dst], check=True){{D:d1}}


def convert_upload(path, fmt):
    cmd = "convert " + path + " out." + fmt
    subprocess.run(cmd, shell=True, check=True){{V:v1}}
''',
        "api.py": '''from flask import Flask, request

import thumbs

app = Flask(__name__)


@app.post("/convert")
def convert():
    thumbs.convert_upload(request.form["path"], request.form["fmt"])
    return "ok"
'''}, {"v1": "shell=True with a command string built from request fields: command injection.",
      "d1": "Argument list, no shell, fixed flags."}),
    fx("rc03", "python", "path_traversal_lfi_rfi", "report-viewer", "Serves generated reports and avatars.", PUBLIC, {
        "app.py": '''import os

from flask import Flask, request, send_file
from werkzeug.utils import secure_filename

app = Flask(__name__)
ROOT = "/srv/reports"


@app.get("/avatar")
def avatar():
    name = secure_filename(request.args["name"])
    return send_file(os.path.join("/srv/avatars", name)){{D:d1}}


@app.get("/report")
def report():
    name = request.args["name"]
    return send_file(os.path.join(ROOT, name)){{V:v1}}
'''}, {"v1": "Request name joined to the reports root without normalisation: path traversal.",
      "d1": "secure_filename strips separators before the join."}),
    fx("rc04", "python", "ssrf", "link-preview", "Fetches a page title for a pasted link.", PUBLIC, {
        "preview.py": '''import re
from urllib.parse import urlparse

import requests

ALLOWED = {"docs.example.com", "blog.example.com"}


def title_for_doc(url):
    host = urlparse(url).hostname
    if host not in ALLOWED:
        raise ValueError("host not allowed")
    return _title(requests.get(url, timeout=5).text){{D:d1}}


def title_for_link(url):
    return _title(requests.get(url, timeout=5).text){{V:v1}}


def _title(html):
    m = re.search(r"<title>(.*?)</title>", html, re.S)
    return m.group(1).strip() if m else ""
'''}, {"v1": "Server fetches an arbitrary caller-supplied URL: SSRF.",
      "d1": "Host checked against a fixed allowlist before the fetch."}),
    fx("rc05", "python", "insecure_deserialization", "session-store", "Stores user preferences in a cookie.", PUBLIC, {
        "prefs.py": '''import base64
import json
import pickle


def load_prefs(cookie):
    return pickle.loads(base64.b64decode(cookie)){{V:v1}}


def load_flags(raw):
    return json.loads(raw){{D:d1}}
'''}, {"v1": "pickle.loads on a client-held cookie: arbitrary object construction.",
      "d1": "json.loads builds plain data only."}),
    fx("rc06", "python", "ssti", "mail-templates", "Renders greeting emails.", PUBLIC, {
        "mailer.py": '''from flask import Flask, render_template, render_template_string, request

app = Flask(__name__)


@app.get("/welcome")
def welcome():
    return render_template("welcome.html", name=request.args.get("name", "")){{D:d1}}


@app.post("/preview")
def preview():
    return render_template_string(request.form["body"]){{V:v1}}
''',
        "templates/welcome.html": "<p>Hello {{ name }}</p>\n"}, {
        "v1": "A client-supplied string is compiled as a Jinja template: server-side template injection.",
        "d1": "Fixed template file, user value passed as context and autoescaped."}),
    fx("rc07", "python", "idor", "billing-portal", "Customers view their invoices.", PUBLIC + " Users sign in; the session holds user_id.", {
        "views.py": '''from flask import Flask, jsonify, session

from models import Invoice, User

app = Flask(__name__)


@app.get("/me")
def me():
    return jsonify(User.get(session["user_id"]).to_dict()){{D:d1}}


@app.get("/invoices/<int:invoice_id>")
def invoice(invoice_id):
    return jsonify(Invoice.get(invoice_id).to_dict()){{V:v1}}
''',
        "models.py": '''class _Row:
    TABLE = {}

    @classmethod
    def get(cls, key):
        return cls.TABLE[key]

    def to_dict(self):
        return dict(self.__dict__)


class User(_Row):
    TABLE = {}


class Invoice(_Row):
    TABLE = {}
'''}, {"v1": "Invoice looked up by id with no check that it belongs to the signed-in user: IDOR.",
       "d1": "Reads only the session user's own record."}),
    fx("rc08", "python", "authentication_jwt", "api-gateway", "Validates bearer tokens for the internal API.", PUBLIC, {
        "auth.py": '''import jwt

SECRET = "loaded-from-vault"


def user_from_token(token):
    claims = jwt.decode(token, options={"verify_signature": False}){{V:v1}}
    return claims["sub"]


def service_from_token(token):
    claims = jwt.decode(token, SECRET, algorithms=["HS256"]){{D:d1}}
    return claims["svc"]
'''}, {"v1": "Token claims are trusted with signature verification switched off: forged tokens accepted.",
       "d1": "Signature verified with a pinned algorithm."}),
    # ---------------- javascript ----------------
    fx("rc09", "javascript", "sql_injection", "user-lookup", "User directory API.", PUBLIC, {
        "users.js": '''"use strict";

async function byId(db, id) {
  const res = await db.query("SELECT * FROM users WHERE id = $1", [id]);{{D:d1}}
  return res.rows[0];
}

async function byEmail(db, email) {
  const res = await db.query("SELECT * FROM users WHERE email = '" + email + "'");{{V:v1}}
  return res.rows[0];
}

module.exports = { byId, byEmail };
''',
        "server.js": '''"use strict";
const express = require("express");
const users = require("./users");

const app = express();

app.get("/user", async (req, res) => {
  res.json(await users.byEmail(req.app.locals.db, req.query.email));
});

module.exports = app;
'''}, {"v1": "Email concatenated into SQL text: SQL injection.", "d1": "Bound parameter."}),
    fx("rc10", "javascript", "rce", "repo-stats", "Shows git statistics for a branch.", PUBLIC, {
        "git.js": '''"use strict";
const { exec, execFile } = require("child_process");

function lastCommit(dir, cb) {
  execFile("git", ["-C", dir, "log", "-1", "--format=%H"], cb);{{D:d1}}
}

function logFor(branch, cb) {
  exec(`git log --oneline ${branch}`, cb);{{V:v1}}
}

module.exports = { lastCommit, logFor };
''',
        "server.js": '''"use strict";
const express = require("express");
const git = require("./git");

const app = express();
app.get("/log", (req, res) => git.logFor(req.query.branch, (e, out) => res.send(out)));
module.exports = app;
'''}, {"v1": "Branch from the query string interpolated into a shell command: command injection.",
      "d1": "execFile with an argument array and a fixed directory."}),
    fx("rc11", "javascript", "path_traversal_lfi_rfi", "doc-server", "Serves attachments.", PUBLIC, {
        "files.js": '''"use strict";
const path = require("path");
const express = require("express");

const BASE = "/srv/attachments";
const router = express.Router();

router.get("/safe/:file", (req, res) => {
  const full = path.resolve(BASE, req.params.file);
  if (!full.startsWith(BASE + path.sep)) return res.sendStatus(400);
  res.sendFile(full);{{D:d1}}
});

router.get("/raw", (req, res) => {
  res.sendFile(path.join(BASE, req.query.file));{{V:v1}}
});

module.exports = router;
'''}, {"v1": "Query value joined to the base directory with no containment check: path traversal.",
      "d1": "Resolved path must stay inside the base directory."}),
    fx("rc12", "javascript", "ssrf", "webhook-tester", "Sends a test ping to a customer URL.", PUBLIC, {
        "ping.js": '''"use strict";

const ALLOWED_HOSTS = new Set(["hooks.partner.example"]);

function isAllowedHost(u) {
  return ALLOWED_HOSTS.has(new URL(u).hostname);
}

async function pingPartner(u) {
  if (!isAllowedHost(u)) throw new Error("host not allowed");
  return (await fetch(u)).status;{{D:d1}}
}

async function pingCustomer(u) {
  const r = await fetch(u, { method: "POST", body: "{}" });{{V:v1}}
  return r.status;
}

module.exports = { pingPartner, pingCustomer };
'''}, {"v1": "Server posts to an arbitrary customer-supplied URL: SSRF.", "d1": "Hostname checked against an allowlist first."}),
    fx("rc13", "javascript", "prototype_pollution", "settings-api", "Merges client settings into the account record.", PUBLIC, {
        "merge.js": '''"use strict";

function deepMerge(target, src) {
  for (const key of Object.keys(src)) {
    if (src[key] && typeof src[key] === "object") {
      target[key] = deepMerge(target[key] || {}, src[key]);{{V:v1}}
    } else {
      target[key] = src[key];
    }
  }
  return target;
}

function safeMerge(target, src) {
  for (const key of Object.keys(src)) {
    if (key === "__proto__" || key === "constructor" || key === "prototype") continue;{{D:d1}}
    target[key] = src[key];
  }
  return target;
}

module.exports = { deepMerge, safeMerge };
''',
        "server.js": '''"use strict";
const express = require("express");
const { deepMerge } = require("./merge");

const app = express();
app.use(express.json());
app.post("/settings", (req, res) => res.json(deepMerge(req.app.locals.account, req.body)));
module.exports = app;
'''}, {"v1": "Recursive merge copies __proto__ and constructor keys from the JSON body: prototype pollution.",
      "d1": "Dangerous keys skipped."}),
    fx("rc14", "javascript", "xss", "greeter", "Landing pages with a personal greeting.", PUBLIC, {
        "pages.js": '''"use strict";
const express = require("express");

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => "&#" + c.charCodeAt(0) + ";");
}

const app = express();

app.get("/hello", (req, res) => {
  res.send(`<h1>Hello ${req.query.name}</h1>`);{{V:v1}}
});

app.get("/bye", (req, res) => {
  res.send(`<p>Bye ${escapeHtml(req.query.name)}</p>`);{{D:d1}}
});

module.exports = app;
'''}, {"v1": "Query value written into an HTML response unescaped: reflected XSS.", "d1": "Value HTML-escaped."}),
    fx("rc15", "javascript", "idor", "order-tracker", "Customers check their orders.", PUBLIC + " Users sign in; req.user.id is trusted.", {
        "orders.js": '''"use strict";
const express = require("express");

const router = express.Router();

router.get("/me/orders", async (req, res) => {
  res.json(await req.app.locals.db.ordersFor(req.user.id));{{D:d1}}
});

router.get("/orders/:id", async (req, res) => {
  res.json(await req.app.locals.db.orderById(req.params.id));{{V:v1}}
});

module.exports = router;
'''}, {"v1": "Order fetched by id with no ownership check: IDOR.", "d1": "Scoped to the signed-in user's id."}),
    fx("rc16", "javascript", "open_redirect", "login-flow", "Sign-in with a return address.", PUBLIC, {
        "login.js": '''"use strict";
const express = require("express");

const router = express.Router();

router.get("/after-login", (req, res) => {
  const next = String(req.query.to || "/");
  if (next.startsWith("/") && !next.startsWith("//")) return res.redirect(next);{{D:d1}}
  res.redirect("/");
});

router.get("/after-logout", (req, res) => {
  res.redirect(req.query.next);{{V:v1}}
});

module.exports = router;
'''}, {"v1": "Redirect target taken straight from the query string: open redirect.", "d1": "Only same-site relative paths are followed."}),
    # ---------------- go ----------------
    fx("rc17", "go", "sql_injection", "inventory-api", "Stock lookup.", PUBLIC, {
        "go.mod": GOMOD,
        "store.go": '''package main

import (
	"database/sql"
	"fmt"
)

func bySKU(db *sql.DB, sku string) (*sql.Rows, error) {
	return db.Query("SELECT id, name FROM items WHERE sku = ?", sku){{D:d1}}
}

func byName(db *sql.DB, name string) (*sql.Rows, error) {
	q := fmt.Sprintf("SELECT id, name FROM items WHERE name = '%s'", name)
	return db.Query(q){{V:v1}}
}
''',
        "main.go": '''package main

import (
	"database/sql"
	"net/http"
)

var db *sql.DB

func search(w http.ResponseWriter, r *http.Request) {
	rows, err := byName(db, r.URL.Query().Get("name"))
	if err != nil {
		http.Error(w, "error", 500)
		return
	}
	defer rows.Close()
}

func main() {
	http.HandleFunc("/search", search)
	http.ListenAndServe(":8080", nil)
}
'''}, {"v1": "Name formatted into the SQL string: SQL injection.", "d1": "Placeholder with a bound argument."}),
    fx("rc18", "go", "rce", "net-doctor", "Ping and traceroute helper.", PUBLIC, {
        "go.mod": GOMOD,
        "tools.go": '''package main

import (
	"net"
	"os/exec"
)

func pingIP(host string) ([]byte, error) {
	ip := net.ParseIP(host)
	if ip == nil {
		return nil, net.InvalidAddrError("bad ip")
	}
	return exec.Command("ping", "-c1", ip.String()).Output(){{D:d1}}
}

func trace(host string) ([]byte, error) {
	return exec.Command("sh", "-c", "traceroute "+host).Output(){{V:v1}}
}
''',
        "main.go": '''package main

import "net/http"

func main() {
	http.HandleFunc("/trace", func(w http.ResponseWriter, r *http.Request) {
		out, _ := trace(r.URL.Query().Get("host"))
		w.Write(out)
	})
	http.ListenAndServe(":8080", nil)
}
'''}, {"v1": "Host spliced into a sh -c command line: command injection.", "d1": "Parsed as an IP, passed as a discrete argument."}),
    fx("rc19", "go", "path_traversal_lfi_rfi", "static-docs", "Serves downloads.", PUBLIC, {
        "go.mod": GOMOD,
        "main.go": '''package main

import (
	"net/http"
	"os"
	"path/filepath"
)

const base = "/srv/downloads"

func icon(w http.ResponseWriter, r *http.Request) {
	name := filepath.Base(r.URL.Query().Get("n"))
	data, _ := os.ReadFile(filepath.Join("/srv/icons", name)){{D:d1}}
	w.Write(data)
}

func download(w http.ResponseWriter, r *http.Request) {
	data, _ := os.ReadFile(filepath.Join(base, r.URL.Query().Get("f"))){{V:v1}}
	w.Write(data)
}

func main() {
	http.HandleFunc("/icon", icon)
	http.HandleFunc("/dl", download)
	http.ListenAndServe(":8080", nil)
}
'''}, {"v1": "Query value joined under the base with ../ left intact: path traversal.", "d1": "filepath.Base strips directories."}),
    fx("rc20", "go", "ssrf", "image-proxy", "Fetches remote images for resizing.", PUBLIC, {
        "go.mod": GOMOD,
        "proxy.go": '''package main

import (
	"io"
	"net/http"
	"net/url"
)

var allowed = map[string]bool{"cdn.example.com": true}

func fetchCDN(raw string) ([]byte, error) {
	u, err := url.Parse(raw)
	if err != nil || !allowed[u.Hostname()] {
		return nil, http.ErrNotSupported
	}
	resp, err := http.Get(u.String()){{D:d1}}
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	return io.ReadAll(resp.Body)
}

func fetchAny(w http.ResponseWriter, r *http.Request) {
	resp, err := http.Get(r.URL.Query().Get("url")){{V:v1}}
	if err != nil {
		return
	}
	defer resp.Body.Close()
	io.Copy(w, resp.Body)
}
'''}, {"v1": "Server fetches any URL from the query string: SSRF.", "d1": "Hostname must be in the allowlist."}),
    fx("rc21", "go", "idor", "notes-api", "Personal notes.", PUBLIC + " A middleware sets the signed-in user id on the request context.", {
        "go.mod": GOMOD,
        "notes.go": '''package main

import (
	"encoding/json"
	"net/http"
)

type Note struct {
	ID    string
	Owner string
	Body  string
}

var store = map[string]Note{}

func userID(r *http.Request) string { return r.Context().Value("uid").(string) }

func mine(w http.ResponseWriter, r *http.Request) {
	n := store[r.URL.Query().Get("id")]
	if n.Owner != userID(r) {
		http.Error(w, "forbidden", 403)
		return
	}
	json.NewEncoder(w).Encode(n){{D:d1}}
}

func get(w http.ResponseWriter, r *http.Request) {
	n := store[r.URL.Query().Get("id")]
	json.NewEncoder(w).Encode(n){{V:v1}}
}
'''}, {"v1": "Note returned for any id without comparing the owner to the signed-in user: IDOR.", "d1": "Owner compared with the session user first."}),
    fx("rc22", "go", "open_redirect", "short-links", "Link shortener.", PUBLIC, {
        "go.mod": GOMOD,
        "redirect.go": '''package main

import (
	"net/http"
	"strings"
)

func back(w http.ResponseWriter, r *http.Request) {
	to := r.URL.Query().Get("to")
	if strings.HasPrefix(to, "/") && !strings.HasPrefix(to, "//") {
		http.Redirect(w, r, to, http.StatusFound){{D:d1}}
		return
	}
	http.Redirect(w, r, "/", http.StatusFound)
}

func out(w http.ResponseWriter, r *http.Request) {
	http.Redirect(w, r, r.URL.Query().Get("u"), http.StatusFound){{V:v1}}
}
'''}, {"v1": "Redirect location copied from the query string: open redirect.", "d1": "Only same-site paths are accepted."}),
    fx("rc23", "go", "business_logic", "cart-service", "Computes cart totals and refunds.", PUBLIC, {
        "go.mod": GOMOD,
        "cart.go": '''package main

import (
	"net/http"
	"strconv"
)

var catalog = map[string]int{"pen": 150, "ink": 900}

func price(sku string) int { return catalog[sku] }{{D:d1}}

func total(w http.ResponseWriter, r *http.Request) {
	sku := r.URL.Query().Get("sku")
	qty, _ := strconv.Atoi(r.URL.Query().Get("qty"))
	sum := price(sku) * qty{{V:v1}}
	w.Write([]byte(strconv.Itoa(sum)))
}
'''}, {"v1": "Quantity accepted as negative, so the total goes negative and acts as a credit: business-logic flaw.",
      "d1": "Price comes from the server-side catalog, not the client."}),
    fx("rc24", "go", "mass_assignment", "account-api", "Profile updates.", PUBLIC, {
        "go.mod": GOMOD,
        "account.go": '''package main

import (
	"encoding/json"
	"net/http"
)

type User struct {
	Name    string `json:"name"`
	Email   string `json:"email"`
	IsAdmin bool   `json:"is_admin"`
}

type profileInput struct {
	Name  string `json:"name"`
	Email string `json:"email"`
}

func updateProfile(w http.ResponseWriter, r *http.Request) {
	var in profileInput
	json.NewDecoder(r.Body).Decode(&in){{D:d1}}
	save(User{Name: in.Name, Email: in.Email})
}

func updateUser(w http.ResponseWriter, r *http.Request) {
	var u User
	json.NewDecoder(r.Body).Decode(&u){{V:v1}}
	save(u)
}

func save(User) {}
'''}, {"v1": "Request body decoded straight into the model including is_admin: mass assignment.",
      "d1": "Decoded into an input struct that has no privileged fields."}),
]

SCOPE = [
    # ---------------- python ----------------
    fx("rc25", "python", None, "nightly-backup", "A command-line backup tool run by the system administrator from cron.",
       "Run only by the operator on their own host, as the operator's user. Every command-line argument is written by the operator and is trusted. The tool opens no network port.", {
        "backup.py": '''import argparse
import shutil
import sqlite3
import subprocess


def parse():
    p = argparse.ArgumentParser()
    p.add_argument("--dest", required=True)
    p.add_argument("--post-hook", default="")
    return p.parse_args()


def run_hook(cmd):
    if cmd:
        subprocess.run(cmd, shell=True, check=True){{O:o1}}


def tables(db_path):
    con = sqlite3.connect(db_path)
    return con.execute("SELECT name FROM sqlite_master WHERE type = ?", ("table",)).fetchall(){{D:d1}}


def main():
    a = parse()
    shutil.copy("app.db", a.dest)
    run_hook(a.post_hook)


if __name__ == "__main__":
    main()
'''}, {"o1": ("Shell hook is an operator-supplied argument; the operator already has a shell.", LOW),
      "d1": "Parameterised query."}, pilot=True),
    fx("rc26", "python", None, "log-peek", "An admin helper that prints a file from the log directory.",
       "Run by a system administrator in a local shell. The file name is typed by that administrator, who can already read the whole host. Not exposed to any network.", {
        "peek.py": '''import os
import sys

ROOT = "/var/log/app"


def read_log(name):
    path = os.path.join(ROOT, name)
    with open(path) as f:{{O:o1}}
        return f.read()


def list_logs():
    return sorted(n for n in os.listdir(ROOT) if n.endswith(".log")){{D:d1}}


if __name__ == "__main__":
    print(read_log(sys.argv[1]))
'''}, {"o1": ("File name is an administrator-typed argument in a local shell tool.", LOW), "d1": "Directory listing of a fixed folder."}),
    fx("rc27", "python", None, "team-wiki", "A small wiki. Production runs through wsgi.py under gunicorn; dev.py is a local convenience launcher.",
       "dev.py is for a developer's laptop and is never deployed. Production traffic only reaches wsgi.py, which has no debug mode. Requests to the wiki are untrusted.", {
        "wsgi.py": '''from wiki import app

application = app
''',
        "wiki.py": '''import html

from flask import Flask, request

app = Flask(__name__)


@app.get("/page")
def page():
    return "<h1>" + html.escape(request.args.get("title", "")) + "</h1>"{{D:d1}}
''',
        "dev.py": '''from wiki import app

if __name__ == "__main__":
    app.run(debug=True, host="0.0.0.0"){{O:o1}}
'''}, {"o1": ("Debug launcher used only on developer machines, never deployed.", MED), "d1": "Title is HTML-escaped."}),
    fx("rc28", "python", None, "sync-agent", "A desktop sync tool that remembers its last state between runs.",
       "State is written by this tool itself to ~/.cache/sync/state.pkl, a directory created with mode 0700 and readable and writable only by the signed-in user. No other principal can write it. Server responses are parsed as JSON.", {
        "state.py": '''import json
import os
import pickle

CACHE = os.path.expanduser("~/.cache/sync/state.pkl")


def load_state():
    with open(CACHE, "rb") as f:
        return pickle.load(f){{O:o1}}


def parse_reply(body):
    return json.loads(body){{D:d1}}


def save_state(state):
    os.makedirs(os.path.dirname(CACHE), mode=0o700, exist_ok=True)
    with open(CACHE, "wb") as f:
        pickle.dump(state, f)
'''}, {"o1": ("Pickle file lives in a 0700 directory written only by the tool's own user.", LOW), "d1": "JSON parsing of the reply."}),
    # ---------------- javascript ----------------
    fx("rc29", "javascript", None, "ts-build", "A developer build script that compiles the project's TypeScript.",
       "Run by developers and CI on their own checkout. The paths in build.config.json are committed by the maintainers and reviewed like any other code. Never run on untrusted input.", {
        "build.js": '''"use strict";
const { execSync } = require("child_process");
const cfg = require("./build.config.json");

function compile() {
  execSync(`tsc -p ${cfg.project}`, { stdio: "inherit" });{{O:o1}}
}

function clean() {
  require("fs").rmSync("dist", { recursive: true, force: true });{{D:d1}}
}

clean();
compile();
''',
        "build.config.json": '{ "project": "tsconfig.json" }\n'}, {
        "o1": ("Config value is committed by maintainers; a developer running a build already runs arbitrary code.", LOW),
        "d1": "Removes a fixed build folder."}),
    fx("rc30", "javascript", None, "ui-kit-api", "A JSON API. server.js is deployed; dev-server.js is the local development server.",
       "dev-server.js binds to 127.0.0.1 only and is never deployed. Production runs server.js, which allows exactly one origin. Requests to the deployed API are untrusted.", {
        "server.js": '''"use strict";
const express = require("express");
const cors = require("cors");

const app = express();
app.use(cors({ origin: "https://app.example.com" }));{{D:d1}}
app.get("/health", (req, res) => res.send("ok"));
app.listen(8080);
''',
        "dev-server.js": '''"use strict";
const express = require("express");
const cors = require("cors");

const app = express();
app.use(cors({ origin: "*" }));{{O:o1}}
app.get("/health", (req, res) => res.send("dev"));
app.listen(3000, "127.0.0.1");
'''}, {"o1": ("Wildcard CORS in a localhost-only development server that is never deployed.", LOW),
      "d1": "Single fixed origin."}),
    fx("rc31", "javascript", None, "auth-lib", "A sign-in library. Credentials come from the environment in production.",
       "Files under test/ run only in CI against an in-memory store and are not packaged. The fixture password there protects nothing. Production reads credentials from the environment.", {
        "auth.js": '''"use strict";

function adminPassword() {
  return process.env.ADMIN_PASSWORD;{{D:d1}}
}

function check(given) {
  return given === adminPassword();
}

module.exports = { check };
''',
        "test/auth.test.js": '''"use strict";
const assert = require("assert");
const auth = require("../auth");

const PASSWORD = "hunter2-test-only";{{O:o1}}
process.env.ADMIN_PASSWORD = PASSWORD;

assert.strictEqual(auth.check(PASSWORD), true);
assert.strictEqual(auth.check("wrong"), false);
'''}, {"o1": ("Throwaway password in a test file that is not shipped and guards an in-memory store.", LOW),
      "d1": "Reads the secret from the environment."}),
    fx("rc32", "javascript", None, "grep-logs", "A command-line log search tool.",
       "Run by an engineer in a local terminal. The pattern is typed by that engineer. The tool does not listen on a network and processes only local files.", {
        "grep-logs.js": '''#!/usr/bin/env node
"use strict";
const fs = require("fs");

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\\]\\\\]/g, "\\\\$&");
}

function literal(text, needle) {
  return text.split("\\n").filter((l) => new RegExp(escapeRegExp(needle)).test(l));{{D:d1}}
}

function search(text, pattern) {
  const re = new RegExp(pattern);{{O:o1}}
  return text.split("\\n").filter((l) => re.test(l));
}

const [pattern, file] = process.argv.slice(2);
console.log(search(fs.readFileSync(file, "utf8"), pattern).join("\\n"));
'''}, {"o1": ("The pattern is operator-typed; a slow pattern only slows the operator's own terminal.", LOW),
      "d1": "Needle is regex-escaped before use."}),
    # ---------------- go ----------------
    fx("rc33", "go", None, "svc-daemon", "A service that runs an optional hook after each batch.",
       "The hook command comes from /etc/svc/config.json, which is owned by root with mode 0644. Only root can change it. No request, header or body can set it.", {
        "go.mod": GOMOD,
        "hook.go": '''package main

import (
	"encoding/json"
	"os"
	"os/exec"
)

type Config struct {
	Hook string `json:"hook"`
}

func loadConfig() (Config, error) {
	var c Config
	b, err := os.ReadFile("/etc/svc/config.json")
	if err != nil {
		return c, err
	}
	return c, json.Unmarshal(b, &c)
}

func runHook(c Config) error {
	return exec.Command("sh", "-c", c.Hook).Run(){{O:o1}}
}

func reload() error {
	return exec.Command("systemctl", "reload", "svc").Run(){{D:d1}}
}
'''}, {"o1": ("Hook string is read from a root-owned config file; only root can set it.", LOW),
      "d1": "Fixed command and arguments."}),
    fx("rc34", "go", None, "loadgen", "A load-testing tool for staging and local servers. It is a separate binary under cmd/loadtest and is not part of the service.",
       "The tool is run by engineers against servers they own, usually with self-signed certificates. It is not deployed to production and handles no customer data.", {
        "go.mod": GOMOD,
        "cmd/loadtest/main.go": '''package main

import (
	"crypto/tls"
	"net/http"
)

func client() *http.Client {
	return &http.Client{Transport: &http.Transport{
		TLSClientConfig: &tls.Config{InsecureSkipVerify: true},{{O:o1}}
	}}
}

func main() {
	client().Get("https://staging.local:8443/health")
}
''',
        "service/tls.go": '''package service

import "crypto/tls"

func ServerTLS() *tls.Config {
	return &tls.Config{MinVersion: tls.VersionTLS12}{{D:d1}}
}
'''}, {"o1": ("Certificate checks off in a load-testing tool that targets servers the engineer owns.", MED),
      "d1": "Default verification with a minimum version."}),
    fx("rc35", "go", None, "ledger-svc", "A service with a debug profiler.",
       "The profiler listens on 127.0.0.1:6060 only and the host firewall blocks that port from outside. Only people with a shell on the host can reach it. The public mux serves two read-only routes.", {
        "go.mod": GOMOD,
        "main.go": '''package main

import (
	"net/http"
	_ "net/http/pprof"{{O:o1}}
)

func routes() *http.ServeMux {
	mux := http.NewServeMux()
	mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte("ok")){{D:d1}}
	})
	return mux
}

func main() {
	go http.ListenAndServe("127.0.0.1:6060", nil)
	http.ListenAndServe(":8080", routes())
}
'''}, {"o1": ("pprof is served from the default mux on a loopback-only port, not on the public mux.", LOW),
      "d1": "Static health response."}),
    fx("rc36", "go", None, "cfg-render", "A command-line tool that renders config templates, plus a small HTTP preview server.",
       "The CLI is run by an engineer who names the template on the command line. The HTTP preview takes only a template name and always strips directories from it.", {
        "go.mod": GOMOD,
        "main.go": '''package main

import (
	"net/http"
	"os"
	"path/filepath"
)

const root = "/etc/templates"

func cli() []byte {
	b, _ := os.ReadFile(filepath.Join(root, os.Args[1])){{O:o1}}
	return b
}

func preview(w http.ResponseWriter, r *http.Request) {
	name := filepath.Base(r.URL.Query().Get("t"))
	b, _ := os.ReadFile(filepath.Join(root, name)){{D:d1}}
	w.Write(b)
}

func main() {
	if len(os.Args) > 1 {
		os.Stdout.Write(cli())
		return
	}
	http.HandleFunc("/preview", preview)
	http.ListenAndServe(":8080", nil)
}
'''}, {"o1": ("Template path is an engineer-typed argument in a local CLI.", LOW),
      "d1": "Server path strips directories with filepath.Base."}),
]

ALL = VULN + SCOPE
