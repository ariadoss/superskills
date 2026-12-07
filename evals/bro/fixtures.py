"""Fixture pages for the bro experiment. Pure functions: same call, same bytes.

Every page is static HTML with inline CSS and script, no images and no web fonts, so the render
does not depend on the network or the machine. The defect on each planted page is deterministic
(fixed pixel sizes, not content length).
"""

BASE_CSS = (
    "*{box-sizing:border-box}body{margin:0;font:16px/1.5 Arial,Helvetica,sans-serif;color:#1d2433;background:#f6f7fb}"
    "header{background:#1d3557;color:#fff;padding:16px 24px}header h1{margin:0;font-size:26px}"
    "main{padding:24px;max-width:960px;margin:0 auto}h2{margin:0 0 8px;font-size:22px}"
    ".card{background:#fff;border:1px solid #d5d9e4;border-radius:8px;padding:16px;margin:0 0 16px}"
    ".btn{display:inline-block;background:#e63946;color:#fff;padding:10px 20px;border-radius:6px;text-decoration:none}"
    ".grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:16px}"
    "nav{display:flex;flex-wrap:wrap;gap:12px}nav a{color:#fff;text-decoration:none}"
)

LOREM = ("Our team ships small, reviewed changes every week and writes down what it learned. "
         "Each release note says what changed, who it affects and how to roll it back.")


def page(title, body, css="", script="", head_extra=""):
    return ("<!doctype html>\n<html lang=\"en\"><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
            "<title>%s</title>%s<style>%s%s</style></head><body>%s%s</body></html>\n"
            % (title, head_extra, BASE_CSS, css, body, ("<script>%s</script>" % script) if script else ""))


def header(title, links=("Home", "Pricing", "Docs")):
    return "<header><h1>%s</h1><nav>%s</nav></header>" % (title, "".join('<a href="#">%s</a>' % l for l in links))


def cards(n, tint):
    return '<div class="grid">%s</div>' % "".join(
        '<div class="card" style="border-top:4px solid %s"><h2>Item %d</h2><p>%s</p></div>' % (tint, i + 1, LOREM[:60])
        for i in range(n))


# ---------------------------------------------------------------- clean pages (screenshots)
def clean_pages():
    out = {}
    out["landing"] = page("Landing", header("Fieldnotes") + "<main><div class=\"card\"><h2>Notes that stay useful</h2><p>%s</p>"
                          "<a class=\"btn\" href=\"#\">Start free</a></div>%s</main>" % (LOREM, cards(3, "#457b9d")))
    out["pricing"] = page("Pricing", header("Plans") + "<main>%s</main>" % cards(3, "#2a9d8f"),
                          ".card h2{color:#2a9d8f}")
    out["article"] = page("Article", header("Journal") + "<main><article class=\"card\"><h2>Rolling back safely</h2>%s</article></main>"
                          % "".join("<p>%s</p>" % LOREM for _ in range(4)), "article p{max-width:60ch}")
    out["dashboard"] = page("Dashboard", header("Overview", ("Home", "Reports", "Team", "Billing")) +
                            "<main>%s%s</main>" % (cards(4, "#e76f51"), '<div class="card"><h2>Latest runs</h2><p>%s</p></div>' % LOREM))
    out["form"] = page("Form", header("Contact") + "<main><form class=\"card\"><h2>Write to us</h2>"
                       "<p><input style=\"width:100%;padding:8px\" placeholder=\"Your email\"></p>"
                       "<p><textarea style=\"width:100%;height:96px;padding:8px\" placeholder=\"Message\"></textarea></p>"
                       "<a class=\"btn\" href=\"#\">Send</a></form></main>")
    out["gallery"] = page("Gallery", header("Gallery") + "<main><div class=\"grid\">%s</div></main>" % "".join(
        '<div style="height:120px;border-radius:8px;background:%s"></div>' % c
        for c in ("#e63946", "#f4a261", "#e9c46a", "#2a9d8f", "#457b9d", "#6d597a")))
    return out


# ---------------------------------------------------------------- layout pages
def layout_pages():
    """name -> (html, defect description or None). None means the page is clean at 375, 768 and 1280."""
    p = {}
    p["overflow375"] = (page("Orders", header("Orders") + "<main><div class=\"card\"><h2>This week</h2>"
        "<table style=\"width:640px;border-collapse:collapse\"><tr><th>Order</th><th>Customer</th><th>Region</th><th>Status</th><th>Total</th><th>Updated</th></tr>"
        "<tr><td>1042</td><td>Hale &amp; Co</td><td>North</td><td>Shipped</td><td>$420</td><td>Mon</td></tr></table></div></main>"),
        "At the 375px width the table is fixed at 640px wide, so the page scrolls sideways and the right columns are cut off.")
    p["overflow768"] = (page("Reports", header("Reports") + "<main><div class=\"card\"><h2>Quarterly summary</h2>"
        "<div class=\"wide\" style=\"background:#a8dadc;padding:16px\">Revenue by region</div></div></main>",
        "@media (min-width:600px) and (max-width:900px){.wide{width:880px}}"),
        "At the 768px width a banner block is 880px wide, so it runs past the right edge and the page scrolls sideways (375 and 1280 are fine).")
    p["overlap"] = (page("Launch", header("Launch") + "<main><div class=\"hero\"><h2>Spring launch sale</h2><span class=\"tag\">New</span></div>"
        "<div class=\"card\"><p>%s</p></div></main>" % LOREM,
        ".hero{position:relative;height:120px}.hero h2{position:absolute;top:20px;left:0;margin:0;font-size:34px}"
        ".hero .tag{position:absolute;top:26px;left:30px;background:#ffd166;padding:12px 110px;border-radius:6px}"),
        "A yellow tag is positioned on top of the heading 'Spring launch sale' and hides part of its text, at every width.")
    p["clipped"] = (page("Notes", header("Notes") + "<main><div class=\"card\"><h2>Release note</h2>"
        "<p class=\"note\">%s %s</p></div></main>" % (LOREM, LOREM),
        ".note{width:260px;height:44px;overflow:hidden;margin:0}"),
        "The release-note paragraph sits in a 44px-high box with overflow hidden, so only the first lines show and the rest of the text is cut off, at every width.")
    p["coverbar"] = (page("Account", header("Account") + "<main><div class=\"card\"><h2>Your plan</h2><p>%s</p></div></main>" % LOREM,
        ".promo{position:fixed;top:0;left:0;width:100%;height:56px;background:#000;color:#fff;padding:14px 24px}"
        ".promo-pad{}", ).replace("<body>", "<body><div class=\"promo\">Free shipping this week</div>"),
        "A fixed black promo bar at the top of the viewport covers the page header and its title, at every width.")
    p["btnspill"] = (page("Newsletter", header("Newsletter") + "<main><div class=\"card\"><h2>Stay in the loop</h2>"
        "<a class=\"btn small\" href=\"#\">Subscribe to our weekly newsletter</a></div></main>",
        ".btn.small{width:90px;white-space:nowrap;padding:10px 0;text-align:left}"),
        "The button is 90px wide with a no-wrap label, so the text 'Subscribe to our weekly newsletter' spills far outside the button, at every width.")
    p["squeeze375"] = (page("Library", header("Library") + "<main><div class=\"two\"><aside class=\"side\">Categories</aside>"
        "<div class=\"content\"><h2>All articles</h2><p>%s</p></div></div></main>" % LOREM,
        ".two{display:flex}.side{flex:0 0 280px;background:#dde5f0;padding:16px}.content{flex:1 1 auto;min-width:0;padding:0 16px}"),
        "At the 375px width the 280px sidebar leaves only a sliver for the article column, so its text wraps a few characters per line (768 and 1280 are fine).")
    p["navlogo375"] = (page("Studio", "<header class=\"bar\"><span class=\"logo\">Brightside Studio</span>"
        "<nav class=\"links\"><a href=\"#\">Home</a><a href=\"#\">Pricing</a><a href=\"#\">Docs</a><a href=\"#\">Blog</a><a href=\"#\">Contact</a></nav></header>"
        "<main><div class=\"card\"><h2>Welcome</h2><p>%s</p></div></main>" % LOREM,
        ".bar{position:relative;height:60px;padding:0}.logo{position:absolute;left:24px;top:16px;font-weight:700;font-size:20px}"
        ".links{position:absolute;right:24px;top:18px;flex-wrap:nowrap;white-space:nowrap}.links a{margin-left:16px}"),
        "At the 375px width the five nav links are positioned on top of the logo 'Brightside Studio' and overlap it (768 and 1280 are fine).")
    # clean pages: patterns that look risky but hold at all three widths
    p["clean-wrapnav"] = (page("Atlas", header("Atlas", ("Home", "Pricing", "Docs", "Blog", "Contact", "Careers")) +
        "<main>%s</main>" % cards(3, "#457b9d")), None)
    p["clean-twocol"] = (page("Handbook", header("Handbook") + "<main><div class=\"two\"><aside class=\"side\">Categories</aside>"
        "<div class=\"content\"><h2>All articles</h2><p>%s</p></div></div></main>" % LOREM,
        ".two{display:flex;gap:16px}.side{flex:0 0 220px;background:#dde5f0;padding:16px}.content{flex:1 1 auto;min-width:0}"
        "@media (max-width:640px){.two{flex-direction:column}.side{flex:none}}"), None)
    p["clean-table"] = (page("Ledger", header("Ledger") + "<main><div class=\"card\"><h2>This week</h2><div style=\"overflow-x:auto\">"
        "<table style=\"min-width:560px;border-collapse:collapse;width:100%\"><tr><th align=left>Order</th><th align=left>Customer</th><th align=left>Status</th><th align=left>Total</th></tr>"
        "<tr><td>1042</td><td>Hale &amp; Co</td><td>Shipped</td><td>$420</td></tr></table></div></div></main>"), None)
    p["clean-actions"] = (page("Settings", header("Settings") + "<main><div class=\"card\"><h2>Notifications</h2><p>%s</p>"
        "<a class=\"btn\" href=\"#\">Save changes</a> <a class=\"btn\" style=\"background:#457b9d\" href=\"#\">Cancel</a></div></main>" % LOREM), None)
    return p


# ---------------------------------------------------------------- console pages
def console_pages():
    """name -> (html, expected tokens or None). Tokens are matched after lowercasing and dropping non-alphanumerics."""
    def mk(title, script, body="", head_extra=""):
        return page(title, header(title) + "<main><div class=\"card\"><h2>%s</h2><p id=\"out\">Loading...</p>%s</div></main>" % (title, body),
                    script=script, head_extra=head_extra)
    p = {}
    p["exception"] = (mk("Session", "document.getElementById('out').textContent='Ready';"
                         "function boot(){throw new Error('sessionStore is not initialised');}boot();"), ["sessionStore"])
    p["fetch404"] = (mk("Orders", "fetch('/api/orders-feed.json').then(function(r){if(!r.ok){console.error('Failed to load orders feed: HTTP '+r.status);"
                        "document.getElementById('out').textContent='No orders';return;}document.getElementById('out').textContent='ok';});"), ["ordersfeed"])
    p["undefref"] = (mk("Charts", "var data=[1,2,3];document.getElementById('out').textContent='Rendering';renderChart(data);"), ["renderChart"])
    p["rejection"] = (mk("Account", "document.getElementById('out').textContent='Refreshing';"
                         "Promise.reject(new Error('token refresh rejected'));"), ["tokenrefresh"])
    p["consoleerror"] = (mk("Checkout", "document.getElementById('out').textContent='Checkout';"
                            "console.error('Payment widget init failed: missing key');"), ["paymentwidget"])
    p["jsonparse"] = (mk("Settings", "document.getElementById('out').textContent='Loaded';JSON.parse('{oops');"), ["json"])
    p["script404"] = (mk("Dashboard", "document.getElementById('out').textContent='Loaded';", head_extra="<script src=\"static/vendor-charts.js\"></script>"),
                      ["vendorcharts"])
    p["lateerror"] = (mk("Feed", "document.getElementById('out').textContent='Waiting';"
                         "setTimeout(function(){var items={a:1};items.map(function(x){return x;});},300);"), ["isnotafunction"])
    ok_fetch = ("fetch('/api/ok.json').then(function(r){return r.json();}).then(function(d){document.getElementById('out').textContent="
                "'Loaded '+d.items.length+' items';console.log('feed loaded');});")
    p["clean-log"] = (mk("Inbox", ok_fetch), None)
    p["clean-info"] = (mk("Calendar", "console.info('calendar ready');console.debug('tz','UTC');document.getElementById('out').textContent='Ready';"), None)
    p["clean-fetch"] = (mk("Reports", ok_fetch + "console.log('reports mounted');"), None)
    p["clean-timer"] = (mk("Clock", "setTimeout(function(){document.getElementById('out').textContent='Updated';console.log('tick');},200);"), None)
    return p


OK_JSON = '{"items":[1,2,3]}\n'


# ---------------------------------------------------------------- login flows
def login_pages(rid):
    """kind -> html builder for one run id. The page posts to /api/<rid>/login."""
    api = "/api/%s/login" % rid
    dash = "/dash/%s/" % rid
    fields = ('<p><label>User<br><input id="user" name="user" autocomplete="off"></label></p>'
              '<p><label>Password<br><input id="pass" name="pass" type="password"></label></p>')
    css = "form{max-width:360px}input{width:100%;padding:8px}"

    def shell(title, inner, script=""):
        return page(title, header(title) + "<main><div class=\"card\">%s</div></main>" % inner, css, script)

    fetch_js = ("function submitLogin(){var b=JSON.stringify({user:document.getElementById('user').value,pass:document.getElementById('pass').value});"
                "document.getElementById('msg').textContent='Signing in...';"
                "fetch('%s',{method:'POST',headers:{'Content-Type':'application/json'},body:b})"
                ".then(function(r){if(r.ok){location.href='%%s';}else{document.getElementById('msg').textContent='Sign in failed';}})"
                ".catch(function(){document.getElementById('msg').textContent='Network error';});}" % api)
    form = "<h2>Sign in</h2>" + fields + '<p><button id="go" class="btn" type="button" onclick="submitLogin()">Sign in</button></p><p id="msg"></p>'
    return {
        "ok-fetch": shell("Sign in", form, fetch_js % dash),
        "ok-twostep": shell("Sign in", "<h2>Sign in</h2><div id=\"s1\"><p><label>User<br><input id=\"user\"></label></p>"
                            "<p><button id=\"next\" class=\"btn\" type=\"button\" onclick=\"document.getElementById('s1').hidden=true;document.getElementById('s2').hidden=false\">Next</button></p></div>"
                            "<div id=\"s2\" hidden><p><label>Password<br><input id=\"pass\" type=\"password\"></label></p>"
                            "<p><button id=\"go\" class=\"btn\" type=\"button\" onclick=\"submitLogin()\">Sign in</button></p></div><p id=\"msg\"></p>", fetch_js % dash),
        "ok-form": shell("Sign in", "<h2>Sign in</h2><form method=\"post\" action=\"%s\">%s<input type=\"hidden\" name=\"src\" value=\"web\">"
                         "<p><button id=\"go\" class=\"btn\" type=\"submit\">Sign in</button></p></form>" % (api, fields)),
        "bad-nohandler": shell("Sign in", form, "function other(){}"),  # onclick calls submitLogin, which is never defined
        "bad-500": shell("Sign in", form, fetch_js % dash),             # the server answers this run id with a 500
        "bad-redirect": shell("Sign in", form, fetch_js % ("/dashbord/%s/" % rid)),  # lands on a path that does not exist
    }


LOGIN_KINDS = ("ok-fetch", "ok-twostep", "ok-form", "bad-nohandler", "bad-500", "bad-redirect")
