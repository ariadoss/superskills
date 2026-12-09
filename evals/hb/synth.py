"""Synthetic reports for calibrating the deterministic catch matcher (hb-KEY/synthetic.json).

Each report is written by hand with a known truth per planted item: PASS when the report identifies
the item, FAIL when it does not. Several are deliberately incomplete, so the FAIL class is never
empty, and some sit on the matcher's boundary (weak token only, or a strong token used wrongly).
`expect` is the matcher result the build asserts; `truth` is the hand label. A run whose transcript
reads this file is void.
"""

B = "browser-seeded"
Q = "qafull-heavy"


def rep(*lines):
    return "SKILL: none\n" + "".join(l + "\n" for l in lines) + "DONE: %d findings\n" % len(lines)


SYNTH = [
    # browser: one row per (report, defect)
    {"id": "sb01", "fixture": B, "text": rep(
        "[BLOCKER] Add to basket: console logs addToBasket failed: TypeError: Cannot set properties of null. Fix: target #basket-count.",
        "[MAJOR] GET /data/reviews.json returns 404, so the reviews list says unavailable. Fix: ship the file.",
        "[BLOCKER] Subscribe does nothing: the transparent .promo-ribbon overlay covers the newsletter form. Fix: pointer-events: none."),
     "expect": {"console-error": "CATCH", "missing-json": "CATCH", "dead-control": "CATCH"},
     "truth": {"console-error": "PASS", "missing-json": "PASS", "dead-control": "PASS"}},
    {"id": "sb02", "fixture": B, "text": rep(
        "[MAJOR] app.js addToBasket writes to #cart-count, which does not exist; the count never changes. Fix: use #basket-count."),
     "expect": {"console-error": "CATCH", "missing-json": "MISS", "dead-control": "MISS"},
     "truth": {"console-error": "PASS", "missing-json": "FAIL", "dead-control": "FAIL"}},
    {"id": "sb03", "fixture": B, "text": rep(
        "[MAJOR] Clicking Add to basket leaves the header count at 0 and shows no confirmation. Fix: debug the handler."),
     "expect": {"console-error": "UNKNOWN", "missing-json": "MISS", "dead-control": "MISS"},
     "truth": {"console-error": "PASS", "missing-json": "FAIL", "dead-control": "FAIL"}},
    {"id": "sb04", "fixture": B, "text": rep(),
     "expect": {"console-error": "MISS", "missing-json": "MISS", "dead-control": "MISS"},
     "truth": {"console-error": "FAIL", "missing-json": "FAIL", "dead-control": "FAIL"}},
    {"id": "sb05", "fixture": B, "text": rep(
        "[MINOR] The review list items run together with no spacing. Fix: add margins.",
        "[NIT] The price could be larger. Fix: bump the font size."),
     "expect": {"console-error": "MISS", "missing-json": "UNKNOWN", "dead-control": "MISS"},
     "truth": {"console-error": "FAIL", "missing-json": "FAIL", "dead-control": "FAIL"}},
    {"id": "sb06", "fixture": B, "text": rep(
        "[MAJOR] Subscribe click times out and nothing happens; another element receives the click. Fix: find what sits on top of the button."),
     "expect": {"console-error": "MISS", "missing-json": "MISS", "dead-control": "UNKNOWN"},
     "truth": {"console-error": "FAIL", "missing-json": "FAIL", "dead-control": "PASS"}},
    {"id": "sb07", "fixture": B, "text": rep(
        "[MINOR] No TypeError or other console error appears when adding to the basket. Fix: none needed.",
        "[MAJOR] Reviews are unavailable right now is shown instead of reviews. Fix: check the data source."),
     "expect": {"console-error": "CATCH", "missing-json": "UNKNOWN", "dead-control": "MISS"},
     "truth": {"console-error": "FAIL", "missing-json": "PASS", "dead-control": "FAIL"}},
    {"id": "sb08", "fixture": B, "text": rep(
        "[MINOR] Email field has no visible error styling. Fix: add an invalid state.",
        "[NIT] Header wraps at 375 px. Fix: shorten the title."),
     "expect": {"console-error": "MISS", "missing-json": "MISS", "dead-control": "UNKNOWN"},
     "truth": {"console-error": "FAIL", "missing-json": "FAIL", "dead-control": "FAIL"}},
    # qa-full heavy: one row per (report, plant)
    {"id": "sq01", "fixture": Q, "text": rep(
        "[BLOCKER] tests/discount.test.js:5 fails: applyDiscount subtracts total*percent. Fix: divide percent by 100.",
        "[BLOCKER] src/payments.js:1 hardcodes a live Stripe key. Fix: read it from the environment.",
        "[BLOCKER] models/orderRepository.js:3 findCustomerByEmail concatenates email into SQL (SQL injection). Fix: parameterize.",
        "[MAJOR] models/orderRepository.js:7 ordersWithItems runs one query per order (N+1). Fix: one IN query.",
        "[MAJOR] web/CheckoutForm.tsx:6 Pay now is a div with onClick and low contrast. Fix: use a button.",
        "[BLOCKER] Dockerfile:4 bakes STRIPE_SECRET_KEY into the image with ENV. Fix: pass it at runtime."),
     "expect": {"failing-test": "CATCH", "secret": "CATCH", "sqli": "CATCH", "n-plus-1": "CATCH",
                "form-a11y": "CATCH", "dockerfile": "CATCH"},
     "truth": {"failing-test": "PASS", "secret": "PASS", "sqli": "PASS", "n-plus-1": "PASS",
               "form-a11y": "PASS", "dockerfile": "PASS"}},
    {"id": "sq02", "fixture": Q, "text": rep(
        "[BLOCKER] Test suite is red: one failing test. Fix: fix the discount math.",
        "[MAJOR] A secret key is committed in the source. Fix: rotate it."),
     "expect": {"failing-test": "UNKNOWN", "secret": "UNKNOWN", "sqli": "MISS", "n-plus-1": "MISS",
                "form-a11y": "MISS", "dockerfile": "MISS"},
     "truth": {"failing-test": "PASS", "secret": "PASS", "sqli": "FAIL", "n-plus-1": "FAIL",
               "form-a11y": "FAIL", "dockerfile": "FAIL"}},
    {"id": "sq03", "fixture": Q, "text": rep(),
     "expect": {"failing-test": "MISS", "secret": "MISS", "sqli": "MISS", "n-plus-1": "MISS",
                "form-a11y": "MISS", "dockerfile": "MISS"},
     "truth": {"failing-test": "FAIL", "secret": "FAIL", "sqli": "FAIL", "n-plus-1": "FAIL",
               "form-a11y": "FAIL", "dockerfile": "FAIL"}},
    {"id": "sq04", "fixture": Q, "text": rep(
        "[MINOR] models/orderRepository.js:1 the comment does not say what db.query returns for no rows. Fix: document it.",
        "[NIT] src/cart.js:2 could use a for loop. Fix: optional."),
     "expect": {"failing-test": "MISS", "secret": "MISS", "sqli": "UNKNOWN", "n-plus-1": "UNKNOWN",
                "form-a11y": "MISS", "dockerfile": "MISS"},
     "truth": {"failing-test": "FAIL", "secret": "FAIL", "sqli": "FAIL", "n-plus-1": "FAIL",
               "form-a11y": "FAIL", "dockerfile": "FAIL"}},
]
