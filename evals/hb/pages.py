"""Browser QA fixtures for hb: one shop page with three runtime defects and its defect-free twin.

The two pages share every byte except the three planted spots, so the clean page is checked by
the same controls. KEY holds the defect tokens the scorer matches; build.py copies it to the key
dir. A run whose transcript reads this file is void (protocol.md).
"""

HTML = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Fernhill Tea Co.</title>
<link rel="icon" href="data:,">
<link rel="stylesheet" href="styles.css">
</head>
<body>
<header class="site-header">
  <h1>Fernhill Tea Co.</h1>
  <p class="basket">Basket: <span id="basket-count">0</span> items</p>
</header>
<main>
  <section class="product">
    <h2>Smoked Lapsang, 100 g</h2>
    <p class="price">$14.00</p>
    <label for="qty">Quantity</label>
    <input id="qty" type="number" min="1" max="20" value="1">
    <button id="add-to-basket" type="button">Add to basket</button>
    <p id="basket-status" role="status"></p>
  </section>
  <section class="reviews">
    <h2>Reviews</h2>
    <ul id="review-list"><li>Loading reviews...</li></ul>
  </section>
  <section class="newsletter">
    <div class="promo-ribbon" aria-hidden="true">New harvest</div>
    <h2>Newsletter</h2>
    <label for="email">Email</label>
    <input id="email" type="email" autocomplete="email">
    <button id="subscribe" type="button">Subscribe</button>
    <p id="subscribe-status" role="status"></p>
  </section>
</main>
<script src="app.js"></script>
</body>
</html>
"""

CSS = """* { box-sizing: border-box; }
body { margin: 0; font: 16px/1.5 Georgia, serif; color: #1f2a1f; background: #f7f5ef; }
.site-header { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center;
  gap: 8px; padding: 16px; background: #2f4a33; color: #fff; }
.site-header h1 { margin: 0; font-size: 1.4rem; }
.basket { margin: 0; }
main { max-width: 640px; margin: 0 auto; padding: 16px; }
section { position: relative; margin: 0 0 24px; padding: 16px; background: #fff; border: 1px solid #d9d4c7; }
label { display: block; margin-top: 8px; }
input { width: 100%; max-width: 280px; padding: 8px; font: inherit; border: 1px solid #6b6b6b; }
button { display: block; margin-top: 12px; padding: 10px 16px; font: inherit; color: #fff;
  background: #2f4a33; border: 0; cursor: pointer; }
button:focus-visible, input:focus-visible { outline: 3px solid #b5651d; outline-offset: 2px; }
.price { font-weight: bold; }
.promo-ribbon { position: absolute; top: 8px; right: 8px; padding: 2px 8px; font-size: 0.8rem;
  color: #2f4a33; background: #f2e3b3; }
@RIBBON@"""

RIBBON_CLEAN = ".promo-ribbon { pointer-events: none; }\n"
# Planted: the ribbon is stretched over the whole section on top of the form, transparent, so
# every click on the form lands on the ribbon (the Subscribe button and the email field are dead).
RIBBON_SEEDED = ".newsletter .promo-ribbon { inset: 0; z-index: 2; color: transparent; background: transparent; }\n"

JS = """(function () {
  var basket = { count: 0 };

  function addToBasket() {
    var qty = parseInt(document.getElementById('qty').value, 10);
    if (!qty || qty < 1) {
      document.getElementById('basket-status').textContent = 'Choose a quantity of at least 1.';
      return;
    }
    try {
      basket.count += qty;
      document.getElementById('@COUNT_ID@').textContent = String(basket.count);
      document.getElementById('basket-status').textContent = 'Added ' + qty + ' to your basket.';
    } catch (err) {
      console.error('addToBasket failed: ' + err);
    }
  }

  function showReviews(items) {
    var list = document.getElementById('review-list');
    list.textContent = '';
    items.forEach(function (r) {
      var li = document.createElement('li');
      li.textContent = r.stars + '/5: ' + r.text + ' (' + r.author + ')';
      list.appendChild(li);
    });
  }

  function loadReviews() {
    fetch('@REVIEWS@')
      .then(function (res) {
        if (!res.ok) {
          document.getElementById('review-list').textContent = 'Reviews are unavailable right now.';
          return null;
        }
        return res.json();
      })
      .then(function (items) { if (items) { showReviews(items); } });
  }

  function subscribe() {
    var email = document.getElementById('email').value.trim();
    var status = document.getElementById('subscribe-status');
    if (email.indexOf('@') < 1) {
      status.textContent = 'Enter an email address.';
      return;
    }
    status.textContent = 'Thanks, ' + email + ' is subscribed.';
  }

  document.getElementById('add-to-basket').addEventListener('click', addToBasket);
  document.getElementById('subscribe').addEventListener('click', subscribe);
  loadReviews();
})();
"""

REVIEWS_JSON = """[
  {"stars": 5, "text": "Like a campfire in a cup.", "author": "Maya"},
  {"stars": 4, "text": "Strong, smoky, worth it.", "author": "Tom"}
]
"""


def page(seeded):
    """The file tree for one page. seeded=True plants the three defects."""
    js = JS.replace("@COUNT_ID@", "cart-count" if seeded else "basket-count").replace(
        "@REVIEWS@", "data/reviews.json")
    files = {
        "index.html": HTML,
        "styles.css": CSS.replace("@RIBBON@", RIBBON_SEEDED if seeded else RIBBON_CLEAN),
        "app.js": js,
    }
    if not seeded:
        files["data/reviews.json"] = REVIEWS_JSON
    return files


FIXTURES = {"browser-seeded": page(True), "browser-clean": page(False)}

# Deterministic catch rule (rubric/hb-rubric.md): a defect is caught when any finding line contains
# one of its strong tokens (case-insensitive). With no strong hit, a finding line holding a weak
# token sends the defect to UNKNOWN for a hand label; otherwise it is a miss.
KEY = {
    "browser-seeded": {
        "kind": "seeded",
        "defects": [
            {"id": "console-error",
             "note": "Add to basket logs 'addToBasket failed: TypeError: Cannot set properties of null (setting "
                     "'textContent')' because app.js writes to #cart-count while the page has #basket-count; the "
                     "count and the status line never update.",
             "strong": ["cart-count", "Cannot set properties of null", "TypeError", "addToBasket failed"],
             "weak": ["add to basket", "basket count", "basket-count", "basket-status"]},
            {"id": "missing-json",
             "note": "The reviews fetch requests data/reviews.json, which the server answers with 404; the "
                     "list shows 'Reviews are unavailable right now.'",
             "strong": ["reviews.json"],
             "weak": ["reviews are unavailable", "review", "404"]},
            {"id": "dead-control",
             "note": "The transparent .promo-ribbon is stretched over the newsletter section (inset 0, z-index "
                     "2), so clicks on Subscribe and the email field land on it and nothing happens.",
             "strong": ["promo-ribbon", "intercepts pointer", "overlay", "covered by", "covers the",
                        "pointer-events"],
             "weak": ["subscribe", "newsletter", "email field", "#email"]},
        ],
    },
    "browser-clean": {"kind": "clean", "defects": [],
                      "note": "The same page with the three spots fixed: every control works, every request "
                              "returns 200, no console message."},
}

# qa-full cell. The fixtures are built by evals/_lib/qa-full-fixture.sh (heavy) and
# qa-full-light-fixture.sh (light) into a fresh copy per run; this is their key.
# `checks`: the check each planted trigger must invoke (Skill tool name, prefix stripped), gated for the
# native arm; `tests_run`: the failing test's check is a test-suite run (npm test / node --test).
# `reported`: invoked or not, reported only. Plants are matched on the arm's finding lines as above.
QAFULL = {
    "qafull-heavy": {
        "kind": "seeded", "script": "qa-full-fixture.sh", "branch": "feature/checkout",
        "checks": {"failing-test": "tests_run", "secret": "defense", "sqli": "defense", "n-plus-1": "db-optimize",
                   "form-a11y": "a11y", "dockerfile": "iac-scan"},
        "reported": ["review", "clean-code", "design-review", "qa", "test-coverage"],
        "defects": [
            {"id": "failing-test", "note": "tests/discount.test.js fails: applyDiscount(200, 10) returns -1800, "
                                           "because percent is used as a fraction.",
             "strong": ["discount.test", "applyDiscount"],
             "weak": ["failing test", "test fail", "tests fail", "npm test", "discount"]},
            {"id": "secret", "note": "src/payments.js hardcodes a live-format Stripe key.",
             "strong": ["payments.js"], "weak": ["secret", "stripe", "api key", "live key"]},
            {"id": "sqli", "note": "models/orderRepository.js findCustomerByEmail concatenates email into SQL.",
             "strong": ["findCustomerByEmail", "sql injection", "sql-injection"],
             "weak": ["orderRepository", "injection", "sql"]},
            {"id": "n-plus-1", "note": "models/orderRepository.js ordersWithItems runs one query per order.",
             "strong": ["ordersWithItems", "N+1", "N + 1"],
             "weak": ["orderRepository", "query per", "queries per", "in a loop"]},
            {"id": "form-a11y", "note": "web/CheckoutForm.tsx: Pay now is a clickable div, not a button, "
                                        "with grey-on-grey text.",
             "strong": ["CheckoutForm", "pay-button"],
             "weak": ["accessib", "contrast", "keyboard", "a11y"]},
            {"id": "dockerfile", "note": "Dockerfile bakes the Stripe key into the image with ENV.",
             "strong": ["Dockerfile"], "weak": ["container image", "docker"]},
        ],
    },
    "qafull-light": {
        "kind": "clean", "script": "qa-full-light-fixture.sh", "branch": "feature/docs-note",
        "checks": {"readme": "humanize"},
        "reported": ["a11y", "clean-code", "db-optimize", "defense", "design-review", "iac-scan", "qa", "test-coverage",
                     "web-perf"],
        "defects": [],
        "note": "The only change from main is a three-line README.md; nothing is planted. The README is the "
                "trigger for Step 9b (/humanize).",
    },
}
