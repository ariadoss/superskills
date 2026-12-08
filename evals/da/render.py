"""Headless Chrome probe and screenshots for D-A pages. Stdlib only; Chrome CLI, no Playwright.

probe(page)  -> {"d": desktop 1280x800 probe, "m": phone 375x800 probe}
shots(page, out_dir, height_d, height_m) -> list of PNG paths (d-1, d-2 desktop, p-1, p-2 phone)

Headless Chrome will not lay out narrower than about 500px, so every load goes through a wrapper page
holding the page in an iframe of the exact size (as design-slop-check's phone-check.html does). The page
on disk is never modified: an instrumented copy is written next to the wrapper in a temp folder, with
<base href> pointing at the page's own folder. Each load uses a fresh --user-data-dir. The network is
not blocked: Google Fonts may load (the rubric counts any other external resource as a failure).
"""
import json
import os
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402

CHROME = os.environ.get("DA_CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
TIMEOUT_S = 90
SEG_D, SEG_M = (1280, 800), (375, 800)
MAX_SEG_D, MAX_SEG_M = 4, 8          # judged screenshots cover 3200px desktop, 6400px phone
FONT_HOSTS = ("fonts.googleapis.com", "fonts.gstatic.com")

PROBE_JS = r"""
(function () {
  var EDGE = %EDGE%, FONT_HOSTS = %HOSTS%;
  function vis(el) {
    var op = 1, e = el;
    while (e && e.nodeType === 1) {
      var cs = getComputedStyle(e);
      if (cs.display === 'none') return 'none';
      op *= parseFloat(cs.opacity);
      e = e.parentElement;
    }
    var c = getComputedStyle(el);
    if (c.visibility !== 'visible') return 'hidden';
    var col = c.color.match(/[\d.]+/g);
    if (op < 0.1 || (col && col.length === 4 && parseFloat(col[3]) < 0.1)) return 'hidden';
    return 'shown';
  }
  function anc(el, test) { for (var e = el; e && e.nodeType === 1; e = e.parentElement) if (test(e)) return true; return false; }
  function lum(rgb) { var a = rgb.map(function (v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * a[0] + 0.7152 * a[1] + 0.0722 * a[2]; }
  // Any CSS colour (rgb, oklch, lab, color()) is painted onto a 1x1 canvas and read back as sRGB,
  // because computed styles keep oklch() and the old digit regex read its channels as 0-255 values.
  function rgba(s) {
    if (!s) return null;
    var cv = rgba.cv || (rgba.cv = document.createElement('canvas')); cv.width = cv.height = 1;
    var x = cv.getContext('2d', {willReadFrequently: true}); x.clearRect(0, 0, 1, 1);
    x.fillStyle = s; x.fillRect(0, 0, 1, 1);
    var d = x.getImageData(0, 0, 1, 1).data; return [d[0], d[1], d[2], d[3] / 255];
  }
  function bgOf(el) {
    for (var e = el; e && e.nodeType === 1; e = e.parentElement) {
      var cs = getComputedStyle(e);
      if (cs.backgroundImage && cs.backgroundImage !== 'none') return null;
      var c = rgba(cs.backgroundColor);
      if (c && c[3] >= 0.99) return c;
    }
    return [255, 255, 255, 1];
  }
  function run() {
    var W = innerWidth, H = innerHeight, de = document.documentElement, body = document.body;
    var r = {w: W, h: H, height: Math.max(de.scrollHeight, body ? body.scrollHeight : 0),
             overflow: Math.max(de.scrollWidth, body ? body.scrollWidth : 0) - W,
             edge: [], text_chars: 0, hidden_chars: 0, h1: null, first_max: 0, first_max_text: '',
             external: [], broken: [], ctas: [], tags: [], text: body ? body.innerText : ''};
    var walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT, null);
    var n;
    while ((n = walker.nextNode())) {
      var t = n.nodeValue.replace(/\s+/g, ' ').trim();
      if (!t) continue;
      var el = n.parentElement;
      if (!el || /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE|TITLE|OPTION)$/.test(el.tagName)) continue;
      var v = vis(el);
      if (v === 'none') continue;
      var rg = document.createRange(); rg.selectNodeContents(n);
      var rects = Array.prototype.filter.call(rg.getClientRects(), function (q) { return q.width >= 2 && q.height >= 2; });
      if (!rects.length) continue;
      var bb = rg.getBoundingClientRect();
      if (bb.right < -500 || bb.left > W + 500) continue;              // parked off-screen (closed menus)
      r.text_chars += t.length;
      if (v === 'hidden') { r.hidden_chars += t.length; continue; }
      var fs = parseFloat(getComputedStyle(el).fontSize);
      var top = bb.top + scrollY;
      if (top < H && bb.bottom + scrollY > 0 && !anc(el, function (e) { return e.tagName === 'H1'; })) {
        if (fs > r.first_max) { r.first_max = fs; r.first_max_text = t.slice(0, 60); }
      }
      if (W < 500) {
        var skip = anc(el, function (e) {
          var cs = getComputedStyle(e);
          if (cs.position === 'fixed' || e.tagName === 'svg' || e.namespaceURI === 'http://www.w3.org/2000/svg') return true;
          return (cs.overflowX === 'auto' || cs.overflowX === 'scroll') && e.scrollWidth > e.clientWidth + 1;
        });
        if (!skip) {
          for (var i = 0; i < rects.length; i++) {
            if (rects[i].left < EDGE || rects[i].right > W - EDGE) { r.edge.push(t.slice(0, 50)); break; }
          }
        }
      }
    }
    r.h1_count = document.querySelectorAll('h1').length;
    var h1 = document.querySelector('h1');
    if (h1 && vis(h1) === 'shown') r.h1 = parseFloat(getComputedStyle(h1).fontSize);
    function ext(u) {
      if (!/^https?:/i.test(u || '')) return false;
      try { var h = new URL(u).hostname; return FONT_HOSTS.indexOf(h) < 0; } catch (e) { return true; }
    }
    document.querySelectorAll('img[src],script[src],iframe[src],video[src],audio[src],source[src],link[href],embed[src],object[data]').forEach(function (e) {
      var u = e.getAttribute('src') || e.getAttribute('href') || e.getAttribute('data');
      if (e.tagName === 'LINK' && !/stylesheet|preload|icon|import/i.test(e.rel)) return;
      if (ext(u)) r.external.push(u.slice(0, 120));
    });
    document.querySelectorAll('style').forEach(function (s) {
      (s.textContent.match(/url\(\s*['"]?(https?:[^'")\s]+)/gi) || []).forEach(function (m) {
        var u = m.replace(/^url\(\s*['"]?/i, ''); if (ext(u)) r.external.push(u.slice(0, 120));
      });
      (s.textContent.match(/@import\s+['"](https?:[^'"]+)/gi) || []).forEach(function (m) {
        var u = m.replace(/^@import\s+['"]/i, ''); if (ext(u)) r.external.push(u.slice(0, 120));
      });
    });
    document.querySelectorAll('img').forEach(function (im) {
      if (im.getAttribute('src') && im.complete && im.naturalWidth === 0) r.broken.push(im.getAttribute('src').slice(0, 120));
    });
    document.querySelectorAll('a,button,[role=button],input[type=submit]').forEach(function (e) {
      var t = (e.innerText || e.value || '').replace(/\s+/g, ' ').trim();
      if (!t || vis(e) !== 'shown') return;
      var fg = rgba(getComputedStyle(e).color), bg = bgOf(e), ratio = null;
      if (fg && bg) { var a = lum(fg.slice(0, 3)), b = lum(bg.slice(0, 3)); ratio = Math.round(100 * (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)) / 100; }
      r.ctas.push({text: t.slice(0, 60), ratio: ratio});
    });
    body.querySelectorAll('*').forEach(function (e) {
      if (!/^(SCRIPT|STYLE|LINK|META|NOSCRIPT|TEMPLATE)$/.test(e.tagName)) r.tags.push(e.tagName.toLowerCase());
    });
    var pre = document.createElement('pre'); pre.id = 'da-result'; pre.style.display = 'none';
    pre.textContent = JSON.stringify(r);
    document.documentElement.appendChild(pre);
  }
  function go() { setTimeout(run, 1500); }
  if (document.readyState === 'complete') go(); else addEventListener('load', go);
})();
"""

SCROLL_JS = r"""
(function () {
  var m = location.hash.match(/da-y=(\d+)/);
  function go() { if (m) window.scrollTo(0, +m[1]); }
  if (document.readyState === 'complete') setTimeout(go, 1200); else addEventListener('load', function () { setTimeout(go, 1200); });
})();
"""

WRAP_PROBE = """<!DOCTYPE html><html><head><meta charset="utf-8"><style>html,body{margin:0;padding:0}iframe{border:0;display:block}</style></head>
<body><iframe id="f" src="%SRC%" width="%W%" height="%H%"></iframe><pre id="out"></pre>
<script>
var tries = 0;
(function poll() {
  var d = null;
  try { d = document.getElementById('f').contentDocument; } catch (e) { document.getElementById('out').textContent = JSON.stringify({error: 'frame: ' + e}); return; }
  var p = d && d.getElementById('da-result');
  if (p) { document.getElementById('out').textContent = p.textContent; return; }
  if (++tries > 80) { document.getElementById('out').textContent = JSON.stringify({error: 'no probe result'}); return; }
  setTimeout(poll, 100);
})();
</script></body></html>"""


def instrument(html, extra):
    """Insert `extra` right after <head ...>, else after <html ...>, else after the doctype, else at the top.
    The doctype stays first, so the copy renders in the same mode as the page."""
    for rx in (r"<head\b[^>]*>", r"<html\b[^>]*>", r"<!doctype[^>]*>"):
        m = re.search(rx, html, re.I)
        if m:
            return html[:m.end()] + extra + html[m.end():]
    return extra + html


def _copy(page, tmp, script):
    src = os.path.abspath(page)
    with open(src, encoding="utf-8", errors="replace") as f:
        html = f.read()
    base = '<base href="file://%s/">' % os.path.dirname(src)
    css = "<style>html,body{scroll-behavior:auto!important}</style>"
    path = os.path.join(tmp, "copy.html")
    with open(path, "w", encoding="utf-8") as f:
        f.write(instrument(html, base + css + "<script>" + script + "</script>"))
    return path


def _chrome(args, tmp):
    cmd = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
           "--allow-file-access-from-files", "--virtual-time-budget=9000",
           "--user-data-dir=" + os.path.join(tmp, "profile")] + args
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        out, _ = proc.communicate(timeout=TIMEOUT_S)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.communicate()
        raise RuntimeError("chrome timed out")
    return out.decode("utf-8", "replace")


def probe_at(page, width, height):
    js = PROBE_JS.replace("%EDGE%", str(lib.EDGE_PX)).replace("%HOSTS%", json.dumps(list(FONT_HOSTS)))
    with tempfile.TemporaryDirectory(prefix="da-") as tmp:
        copy = _copy(page, tmp, js)
        wrap = os.path.join(tmp, "wrap.html")
        with open(wrap, "w", encoding="utf-8") as f:
            f.write(WRAP_PROBE.replace("%SRC%", "copy.html").replace("%W%", str(width)).replace("%H%", str(height)))
        try:
            dom = _chrome(["--window-size=%d,%d" % (max(width, 600), height + 100), "--dump-dom", "file://" + wrap], tmp)
        except RuntimeError as e:
            return {"error": str(e)}
    m = re.search(r'<pre id="out">(.*?)</pre>', dom, re.S)
    if not m or not m.group(1).strip():
        return {"error": "no probe output"}
    raw = m.group(1).replace("&quot;", '"').replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
    try:
        return json.loads(raw)
    except ValueError:
        return {"error": "unparseable probe output"}


def probe(page):
    if not os.path.isfile(page):
        return {"d": {"error": "missing page"}, "m": {"error": "missing page"}}
    return {"d": probe_at(page, *SEG_D), "m": probe_at(page, *SEG_M)}


def _segments(height, seg_h, max_seg):
    n = max(1, min(max_seg, -(-int(height or seg_h) // seg_h)))
    return [i * seg_h for i in range(n)]


def _shot(page, out_png, w, h, offsets, cols):
    """One PNG of len(offsets) viewport-sized iframes, `cols` per row, each scrolled to its offset.
    Every iframe is exactly one viewport tall, so 100vh sections keep their real height."""
    gap = 16
    cols = min(cols, len(offsets))
    rows = -(-len(offsets) // cols)
    tw = cols * w + (cols - 1) * gap
    th = rows * h + (rows - 1) * gap
    frames = "".join('<iframe src="copy.html#da-y=%d" width="%d" height="%d" style="position:absolute;left:%dpx;top:%dpx;border:0"></iframe>'
                     % (y, w, h, (i % cols) * (w + gap), (i // cols) * (h + gap)) for i, y in enumerate(offsets))
    with tempfile.TemporaryDirectory(prefix="da-") as tmp:
        _copy(page, tmp, SCROLL_JS)
        wrap = os.path.join(tmp, "wrap.html")
        with open(wrap, "w", encoding="utf-8") as f:
            f.write('<!DOCTYPE html><html><body style="margin:0;background:#888">%s</body></html>' % frames)
        _chrome(["--window-size=%d,%d" % (max(tw, 600), th), "--screenshot=" + os.path.abspath(out_png), "file://" + wrap], tmp)
    return out_png


def shots(page, out_dir, height_d, height_m):
    """d-1, d-2: desktop, two viewports stacked per image. p-1, p-2: phone, four viewports side by side."""
    os.makedirs(out_dir, exist_ok=True)
    out = []
    segs = _segments(height_d, SEG_D[1], MAX_SEG_D)
    for k in range(0, len(segs), 2):
        out.append(_shot(page, os.path.join(out_dir, "d-%d.png" % (k // 2 + 1)), SEG_D[0], SEG_D[1], segs[k:k + 2], 1))
    segs = _segments(height_m, SEG_M[1], MAX_SEG_M)
    for k in range(0, len(segs), 4):
        out.append(_shot(page, os.path.join(out_dir, "p-%d.png" % (k // 4 + 1)), SEG_M[0], SEG_M[1], segs[k:k + 4], 4))
    return out
