#!/usr/bin/env python3
"""D-0: count frontend-design's eight tells on the pinned judged-loop pages.

Usage (run with `python3 -I`; stdlib only):
  d0_tells.py page FILE...            tells per page, as JSON {path: [tell, ...]}
  d0_tells.py verify PREREG ROOT      check every listed file exists and matches its SHA-256
  d0_tells.py gate RESULTS.json       apply the plan's gate to {"rows": [...]}
  d0_tells.py run PREREG ROOT OUT     verify, count every page, write OUT, print the gate

The page list and rules are pinned in
evals/reports/2026-12-05-d0-frontend-design-tells-PREREG.md. This script reads
only the paths that file lists and never writes under ROOT.
"""
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from fractions import Fraction
from pathlib import Path

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TIMEOUT_S = 60
EXPECTED_PAGES = 66
TELLS = ["eyebrow", "arrow", "middot", "dash_label", "mono_label",
         "near_black", "card_kit", "headline_accent"]
ROW_RE = re.compile(r"^\|\s*(\S+\.html)\s*\|\s*(\w+)\s*\|\s*(\w+)\s*\|\s*([0-9a-f]{64})\s*\|\s*$")

# Injected into a temp copy of each page. Rules mirror the PREREG, section
# "The eight tells". Result goes into <pre id="d0-result"> for --dump-dom.
PROBE_JS = r"""
(function () {
  function run() {
    var INLINE = {A:1,B:1,I:1,EM:1,STRONG:1,SPAN:1,SMALL:1,TIME:1,ABBR:1,MARK:1,SUP:1,SUB:1,U:1,BR:1};
    var SKIP = {SCRIPT:1,STYLE:1,NOSCRIPT:1,TITLE:1,HEAD:1,META:1,LINK:1,SVG:1,PRE:1,CODE:1};
    function cs(e, p) { return getComputedStyle(e, p || null); }
    function px(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }
    function rendered(e) {
      var r = e.getBoundingClientRect(), s = cs(e);
      return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none';
    }
    function text(e) { return (e.textContent || '').replace(/\s+/g, ' ').trim(); }
    function allInline(e) {
      var d = e.querySelectorAll('*');
      for (var i = 0; i < d.length; i++) if (!INLINE[d[i].tagName]) return false;
      return true;
    }
    function rtext(e) {
      var t = text(e), tt = cs(e).textTransform;
      return tt === 'uppercase' ? t.toUpperCase() : t;
    }
    function inside(e, tags) {
      for (var p = e.parentElement; p; p = p.parentElement) if (tags[p.tagName]) return true;
      return false;
    }
    // outermost label elements
    var labels = [];
    var all = document.body.querySelectorAll('*');
    for (var i = 0; i < all.length; i++) {
      var e = all[i];
      if (SKIP[e.tagName] || !rendered(e)) continue;
      var t = text(e);
      if (!t || t.length > 120 || !allInline(e)) continue;
      var up = e.parentElement, nested = false;
      while (up && up !== document.body) {
        var pt = text(up);
        if (!SKIP[up.tagName] && pt && pt.length <= 120 && allInline(up)) { nested = true; break; }
        up = up.parentElement;
      }
      if (!nested) labels.push(e);
    }
    var found = {};
    var monoCount = 0;
    labels.forEach(function (e) {
      var s = cs(e), t = rtext(e), fs = px(s.fontSize), ls = px(s.letterSpacing);
      var short80 = t.length <= 80;
      // 1 eyebrow
      if (t.length >= 3 && t.length <= 40 && (t.match(/[A-Za-z]/g) || []).length >= 3 &&
          t === t.toUpperCase() && fs <= 15 && ls >= 0.06 * fs &&
          !inside(e, {NAV:1,FOOTER:1,BUTTON:1,A:1}) && e.tagName !== 'A' && e.tagName !== 'BUTTON') {
        var n = e.nextElementSibling || (e.parentElement && e.parentElement.nextElementSibling);
        if (n && /^H[123]$/.test(n.tagName)) found.eyebrow = 1;
      }
      // 3 middot
      var seps = (text(e).match(/\S\s*[·•‧]\s*(?=\S)/g) || []).length;
      if (seps >= 2) found.middot = 1;
      // 4 WORD - fragment
      if (short80 && /^[A-Z0-9][A-Z0-9&'\/. ]{1,30} +[—–] +\S/.test(t) &&
          (t.split(/ +[—–] +/)[0].match(/[A-Za-z]/g) || []).length >= 2) found.dash_label = 1;
      // 5 mono label
      if (t.length <= 40 && !inside(e, {CODE:1,PRE:1,KBD:1,SAMP:1}) && !/^(CODE|PRE|KBD|SAMP)$/.test(e.tagName) &&
          /mono|courier|consolas|menlo|monaco|fira code|source code|inconsolata/i.test(s.fontFamily.split(',')[0]) &&
          fs <= 13) monoCount++;
    });
    if (monoCount >= 2) found.mono_label = 1;
    // 2 trailing arrow on buttons
    var ARROW = /[→↗↘➜➔➝⟶»›]\s*$|->\s*$/;
    var ARROWCH = /[→↗↘➜➔➝⟶»›]/;
    document.body.querySelectorAll('a,button,[role=button]').forEach(function (e) {
      if (!rendered(e)) return;
      var s = cs(e), btn = e.tagName === 'BUTTON' || e.getAttribute('role') === 'button' ||
        /btn|button|cta/i.test(e.className && e.className.baseVal === undefined ? e.className : '') ||
        (px(s.paddingLeft) >= 12 && (/rgba?\(/.test(s.backgroundColor) && !/rgba\(.*,\s*0\)$/.test(s.backgroundColor) &&
          s.backgroundColor !== 'transparent' || px(s.borderLeftWidth) >= 1));
      if (!btn) return;
      var after = cs(e, '::after').content || '';
      if (ARROW.test(text(e)) || ARROWCH.test(after)) found.arrow = 1;
    });
    // 6 near-black ground
    function ground() {
      var els = [document.body, document.documentElement];
      for (var i = 0; i < els.length; i++) {
        var m = cs(els[i]).backgroundColor.match(/rgba?\(([^)]+)\)/);
        if (!m) continue;
        var p = m[1].split(',').map(parseFloat);
        var a = p.length > 3 ? p[3] : 1;
        if (a >= 0.5) return p.slice(0, 3);
      }
      return [255, 255, 255];
    }
    if (Math.max.apply(null, ground()) <= 40) found.near_black = 1;
    // 7 card kit
    var groups = {};
    document.body.querySelectorAll('*').forEach(function (e) {
      if (!e.parentElement || !e.getAttribute('class') || !rendered(e)) return;
      var key = e.tagName + '|' + e.getAttribute('class');
      var parentGroups = e.parentElement.__d0 = e.parentElement.__d0 || {};
      (parentGroups[key] = parentGroups[key] || []).push(e);
    });
    document.body.querySelectorAll('*').forEach(function (p) {
      var g = p.__d0; if (!g) return;
      Object.keys(g).forEach(function (k) {
        var kids = g[k];
        if (kids.length < 3) return;
        var ok = kids.every(function (e) {
          var s = cs(e), r = e.getBoundingClientRect();
          var radius = px(s.borderTopLeftRadius);
          var edge = s.boxShadow !== 'none' || px(s.borderTopWidth) >= 1 || px(s.borderLeftWidth) >= 1;
          return r.width >= 120 && r.height >= 80 && radius >= 8 && edge &&
            e.querySelector('h2,h3,h4,h5') && e.querySelector('p');
        });
        if (ok) found.card_kit = 1;
      });
    });
    // 8 one-word headline accent
    var h1 = document.querySelector('h1');
    if (h1 && text(h1).split(' ').length >= 3) {
      var hs = cs(h1), hf = hs.fontFamily.split(',')[0];
      h1.querySelectorAll('em,i,span,strong,mark,b,u').forEach(function (e) {
        var t = text(e);
        if (t.length < 2 || /\s/.test(t) || t === text(h1)) return;
        var s = cs(e);
        if (s.color !== hs.color || s.fontStyle !== hs.fontStyle || s.fontFamily.split(',')[0] !== hf ||
            /text/.test(s.webkitBackgroundClip || s.backgroundClip || '')) found.headline_accent = 1;
      });
    }
    var out = document.createElement('pre');
    out.id = 'd0-result';
    out.textContent = JSON.stringify(TELLS_ORDER.filter(function (t) { return found[t]; }));
    document.body.appendChild(out);
  }
  var TELLS_ORDER = %TELLS%;
  if (document.readyState === 'complete') setTimeout(run, 0);
  else window.addEventListener('load', function () { setTimeout(run, 0); });
})();
"""


def sha256_of(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def probe_page(path):
    """Tells present on one page, in TELLS order. Own temp profile; only our child is killed."""
    src = Path(path).resolve()
    html = src.read_text(encoding="utf-8", errors="replace")
    probe = "<script>" + PROBE_JS.replace("%TELLS%", json.dumps(TELLS)) + "</script>"
    base = '<base href="%s">' % (src.parent.as_uri() + "/")
    with tempfile.TemporaryDirectory(prefix="d0-") as tmp:
        copy = Path(tmp) / "page.html"
        copy.write_text(base + html + probe, encoding="utf-8")
        cmd = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
               "--window-size=1280,900", "--virtual-time-budget=4000",
               "--user-data-dir=" + str(Path(tmp) / "profile"), "--dump-dom", copy.as_uri()]
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                start_new_session=True)
        try:
            out, _ = proc.communicate(timeout=TIMEOUT_S)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.communicate()
            raise RuntimeError("chrome timed out on %s" % path)
    m = re.search(r'<pre id="d0-result">(.*?)</pre>', out.decode("utf-8", "replace"), re.S)
    if not m:
        raise RuntimeError("no probe result for %s" % path)
    return json.loads(m.group(1).replace("&quot;", '"'))


def parse_prereg(prereg_path):
    rows = []
    for line in Path(prereg_path).read_text(encoding="utf-8").splitlines():
        m = ROW_RE.match(line)
        if m:
            rows.append({"path": m.group(1), "arm": m.group(2), "task": m.group(3), "sha256": m.group(4)})
    return rows


def verify(prereg_path, root):
    """Return (rows, problems). Reads only listed paths."""
    rows = parse_prereg(prereg_path)
    problems = []
    for r in rows:
        f = Path(root) / r["path"]
        if not f.is_file():
            problems.append("missing: %s" % r["path"])
        elif sha256_of(f) != r["sha256"]:
            problems.append("SHA-256 mismatch: %s" % r["path"])
    return rows, problems


def gate(rows):
    """Plan 1 D-0 gate in exact integers. Returns a dict with the arithmetic and verdict."""
    arms = {a: [r for r in rows if r["arm"] == a] for a in ("new", "imp", "none")}
    n_new, n_imp = len(arms["new"]), len(arms["imp"])
    two_plus = sum(1 for r in arms["new"] if len(r["tells"]) >= 2)
    share_two = Fraction(two_plus, n_new) if n_new else Fraction(0)
    per_tell = {}
    for t in TELLS:
        c_new = sum(1 for r in arms["new"] if t in r["tells"])
        c_imp = sum(1 for r in arms["imp"] if t in r["tells"])
        diff = (Fraction(c_new, n_new) if n_new else Fraction(0)) - (Fraction(c_imp, n_imp) if n_imp else Fraction(0))
        per_tell[t] = {"new": c_new, "imp": c_imp,
                       "none": sum(1 for r in arms["none"] if t in r["tells"]),
                       "diff": str(diff), "passes": diff >= Fraction(15, 100)}
    cond_a = share_two >= Fraction(30, 100)
    cond_b = any(v["passes"] for v in per_tell.values())
    return {"n_new": n_new, "n_imp": n_imp, "two_or_more_new": two_plus, "share_two": str(share_two),
            "cond_30pct": cond_a, "cond_015": cond_b, "per_tell": per_tell,
            "verdict": "ADOPT" if cond_a or cond_b else "not our failure mode"}


def format_gate(g):
    lines = ["two_or_more_new=%d/%d share=%s passes_30pct=%s" %
             (g["two_or_more_new"], g["n_new"], g["share_two"], str(g["cond_30pct"]).lower())]
    for t, v in g["per_tell"].items():
        lines.append("tell=%s new=%d imp=%d none=%d diff=%s passes_015=%s" %
                     (t, v["new"], v["imp"], v["none"], v["diff"], str(v["passes"]).lower()))
    lines.append("verdict=%s" % g["verdict"])
    return "\n".join(lines)


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd, args = argv[0], argv[1:]
    if cmd == "page":
        print(json.dumps({p: probe_page(p) for p in args}))
        return 0
    if cmd in ("verify", "run"):
        rows, problems = verify(args[0], args[1])
        print("pages=%d count_matches_plan=%s" % (len(rows), str(len(rows) == EXPECTED_PAGES).lower()))
        if problems:
            print("\n".join(problems))
            return 1
        if cmd == "verify":
            return 0
        for r in rows:
            r["tells"] = probe_page(str(Path(args[1]) / r["path"]))
        Path(args[2]).write_text(json.dumps({"rows": rows}, indent=1), encoding="utf-8")
        print(format_gate(gate(rows)))
        return 0
    if cmd == "gate":
        print(format_gate(gate(json.loads(Path(args[0]).read_text())["rows"])))
        return 0
    print("unknown command: %s" % cmd)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
