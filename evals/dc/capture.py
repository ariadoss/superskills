#!/usr/bin/env python3
"""Deterministic capture of a tweak-panel page in headless Chrome. The only browser step in D-C.

For one page and one set of control values: copy the page, inject (1) a CSP that blocks every
network request, (2) a style that turns transitions and animations off, (3) a driver script that,
after load, sets each keyed control through the native value setter and fires input and change,
then records the controls found, the text of #tweak-instruction and the computed value of every
probe property. Chrome runs with a fresh profile per load (no saved localStorage) and dumps the
DOM; the capture JSON is read back out of it.

Usage: capture.py PAGE TASK_JSON SETTINGS_JSON OUT_JSON
  TASK_JSON      a keys.json entry (needs "controls")
  SETTINGS_JSON  {"control_key": value, ...}; {} for a fresh default load
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

CHROME = os.environ.get("DC_CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
SETTLE_MS = 400
BUDGET_MS = 8000
CSP = ("<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; "
       "script-src 'unsafe-inline' 'unsafe-eval'; style-src 'unsafe-inline'; img-src data: blob:; "
       "font-src data:; media-src data: blob:\">")
NO_MOTION = "<style>*,*::before,*::after{transition:none!important;animation:none!important}</style>"

DRIVER = r"""<script>
(function () {
  var SETTINGS = __SETTINGS__, PAIRS = __PAIRS__;
  function done(out) {
    var s = document.createElement('script');
    s.type = 'application/json'; s.id = '__dc_capture';
    s.textContent = JSON.stringify(out).replace(/</g, '\\u003c');
    document.documentElement.appendChild(s);
  }
  function controls() {
    var o = {};
    document.querySelectorAll('[data-tweak]').forEach(function (el) {
      var k = el.getAttribute('data-tweak');
      if (o[k]) return;
      o[k] = {tag: el.tagName.toLowerCase(), type: (el.getAttribute('type') || '').toLowerCase(),
              value: el.value, options: el.tagName === 'SELECT' ? Array.prototype.map.call(el.options, function (x) { return x.value; }) : null};
    });
    return o;
  }
  function read() {
    var probes = {};
    PAIRS.forEach(function (p) {
      var el = document.querySelector('[data-probe="' + p[0] + '"]');
      var key = p[0] + '|' + p[1];
      if (!el) { probes[key] = null; return; }
      probes[key] = p[1] === 'text' ? el.textContent : getComputedStyle(el).getPropertyValue(p[1]);
    });
    var ins = document.getElementById('tweak-instruction');
    var text = null;
    if (ins) text = (ins.tagName === 'TEXTAREA' || ins.tagName === 'INPUT') ? ins.value : ins.textContent;
    return {probes: probes, instruction: text};
  }
  window.addEventListener('load', function () {
    setTimeout(function () {
      var out = {controls: controls(), set_errors: [], errors: window.__dc_errors || []};
      Object.keys(SETTINGS).forEach(function (k) {
        var el = document.querySelector('[data-tweak="' + k + '"]');
        if (!el) { out.set_errors.push('cannot set ' + k + ': no control'); return; }
        var proto = el.tagName === 'SELECT' ? HTMLSelectElement.prototype : HTMLInputElement.prototype;
        var want = String(SETTINGS[k]);
        Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, want);
        if (String(el.value) !== want && Number(el.value) !== Number(want)) out.set_errors.push('cannot set ' + k + ': value rejected');
        el.dispatchEvent(new Event('input', {bubbles: true}));
        el.dispatchEvent(new Event('change', {bubbles: true}));
      });
      // settle, then two animation frames so rAF-deferred renders land; a timer fallback if frames never come
      var finished = false;
      function finish() {
        if (finished) return; finished = true;
        var r = read();
        out.probes = r.probes; out.instruction = r.instruction;
        done(out);
      }
      setTimeout(function () {
        requestAnimationFrame(function () { requestAnimationFrame(finish); });
        setTimeout(finish, __SETTLE__);
      }, __SETTLE__);
    }, 50);
  });
})();
</script>"""
# Headless Chrome under --virtual-time-budget does not tick animation frames, so a page that renders
# through requestAnimationFrame would never update. Frames become 16ms timers on virtual time.
FRAMES = ("<script>window.requestAnimationFrame=function(cb){return setTimeout(function(){cb(performance.now())},16)};"
          "window.cancelAnimationFrame=function(id){clearTimeout(id)};</script>")
ERRORS = "<script>window.__dc_errors=[];window.addEventListener('error',function(e){window.__dc_errors.push(String(e.message))});</script>"


def instrument(html, controls, settings):
    pairs = [[c["probe"], c["prop"]] for c in controls]
    driver = (DRIVER.replace("__SETTINGS__", json.dumps(settings)).replace("__PAIRS__", json.dumps(pairs))
              .replace("__SETTLE__", str(SETTLE_MS)))
    head = CSP + NO_MOTION + FRAMES + ERRORS
    # after <head>, else after <html>, else after the doctype (the parser puts these into the implied head;
    # never before the doctype, which would drop the page into quirks mode)
    m = (re.search(r"<head(?:\s[^>]*)?>", html, re.I) or re.search(r"<html(?:\s[^>]*)?>", html, re.I)
         or re.search(r"<!doctype[^>]*>", html, re.I))
    html = html[:m.end()] + head + html[m.end():] if m else head + html
    i = html.lower().rfind("</body>")
    return html[:i] + driver + html[i:] if i >= 0 else html + driver


def capture(page, controls, settings, chrome=CHROME):
    """Return the capture dict, or {"error": ...} when the page is missing or nothing came back."""
    if not os.path.isfile(page):
        return {"error": "page missing"}
    with open(page, encoding="utf-8", errors="replace") as f:
        html = f.read()
    tmp = tempfile.mkdtemp(prefix="dc-cap-")
    try:
        inst = os.path.join(tmp, "page.html")
        with open(inst, "w", encoding="utf-8") as f:
            f.write(instrument(html, controls, settings))
        cmd = [chrome, "--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check",
               "--disable-extensions", "--user-data-dir=" + os.path.join(tmp, "profile"),
               "--host-resolver-rules=MAP * ~NOTFOUND", "--window-size=1280,900",
               "--virtual-time-budget=%d" % BUDGET_MS, "--dump-dom", "file://" + inst]
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        except subprocess.TimeoutExpired:
            return {"error": "chrome timed out"}
        m = re.search(r'<script[^>]*\bid="__dc_capture"[^>]*>(.*?)</script>', r.stdout, re.S)
        if not m:
            return {"error": "no capture (page script never reached the driver)"}
        return json.loads(m.group(1))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    if len(sys.argv) != 5:
        raise SystemExit(__doc__)
    page, task, settings, out = sys.argv[1:]
    with open(task, encoding="utf-8") as f:
        controls = json.load(f)["controls"]
    with open(settings, encoding="utf-8") as f:
        sets = json.load(f)
    res = capture(page, controls, sets)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(res, f, indent=1, sort_keys=True)
        f.write("\n")


if __name__ == "__main__":
    main()
