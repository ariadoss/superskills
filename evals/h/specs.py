"""Hand-written fixtures for H (review cell and plan-review cell).

Review fixtures use the markup that fixtures.py parses:
  @@+ ... @@/   lines inside are added by the pending change (absent from the base commit)
  @@-<text>     a line that exists only in the base commit (removed by the change)
  {{B:id}}      the planted defect's anchor in the changed code
  {{A:id}}      another acceptable anchor for the same planted defect (often an unchanged consumer)
  {{N:id}}      a near miss: code that looks risky and is not (clean fixtures)
Markers are stripped before anything is written to disk. A file wholly inside @@+ is new.

Plan fixtures are plain files (no markup). Their key lists step numbers in PLAN.md.

Design rule for seeded review fixtures: the evidence that makes the change wrong sits in an
unchanged file that neither the diff nor PR_DESCRIPTION.md names. No failing test gives it away
(the author updated the tests the change touches) and no comment points at the hazard.
"""


def rv(name, kind, desc, files):
    return {"name": name, "cell": "review", "kind": kind, "desc": desc, "files": files}


def pl(name, kind, files, planted_steps=None, near_steps=None):
    return {"name": name, "cell": "plan", "kind": kind, "files": files,
            "planted_steps": planted_steps or {}, "near_steps": near_steps or {}}


# ---------------------------------------------------------------- review: cross-file contract break

RV_CONTRACT = rv("rv-contract", "seeded",
    "AccountStore.get now returns None for a missing id instead of raising, the same as dict.get. "
    "The statement job uses that to skip missing and closed accounts without a try/except, and "
    "there is a new by_owner helper for the support tool. Tests added for the statement job.", {
    "ledger/__init__.py": "",
    "ledger/accounts.py": r'''"""Account records and the store that holds them."""
from dataclasses import dataclass, field
from decimal import Decimal


class AccountNotFound(LookupError):
    """No account has the requested id."""


@dataclass
class Account:
    id: str
    owner: str
    balance: Decimal = Decimal("0")
    closed: bool = False
    tags: list = field(default_factory=list)


class AccountStore:
    """In-memory store; production wires the same interface to Postgres."""

    def __init__(self):
        self._rows = {}

    def add(self, account):
        self._rows[account.id] = account
        return account

    def get(self, account_id):
@@-        """Return the account with this id. Raises AccountNotFound if there is none."""
@@-        try:
@@-            return self._rows[account_id]
@@-        except KeyError:
@@-            raise AccountNotFound(account_id) from None
@@+
        """Return the account with this id, or None if there is none."""
        return self._rows.get(account_id){{B:b1}}
@@/

    def all(self):
        return list(self._rows.values())
@@+

    def by_owner(self, owner):
        """Accounts belonging to `owner`, in insertion order."""
        return [a for a in self._rows.values() if a.owner == owner]
@@/
''',
    "ledger/transfers.py": r'''"""Moving money between accounts."""
from decimal import Decimal

from ledger.accounts import AccountNotFound


class TransferError(Exception):
    """A transfer was refused; the message is safe to show the caller."""


def transfer(store, src_id, dst_id, amount):
    if amount <= Decimal("0"):
        raise TransferError("amount must be positive")
    try:
        src = store.get(src_id)
        dst = store.get(dst_id)
    except AccountNotFound as exc:{{A:b1}}
        raise TransferError("unknown account %s" % exc) from None
    if src.closed or dst.closed:
        raise TransferError("account is closed")
    if src.balance < amount:
        raise TransferError("insufficient funds")
    src.balance -= amount
    dst.balance += amount
''',
    "api/__init__.py": "",
    "api/handlers.py": r'''"""HTTP handlers. Each returns (status, body)."""
from decimal import Decimal, InvalidOperation

from ledger.accounts import AccountNotFound
from ledger.transfers import TransferError, transfer


def get_balance(store, account_id):
    try:
        account = store.get(account_id)
    except AccountNotFound:{{A:b1}}
        return 404, {"error": "no such account"}
    return 200, {"id": account.id, "balance": str(account.balance)}


def post_transfer(store, body):
    try:
        amount = Decimal(body["amount"])
    except (KeyError, InvalidOperation):
        return 400, {"error": "amount is required"}
    try:
        transfer(store, body.get("from"), body.get("to"), amount)
    except TransferError as exc:
        return 422, {"error": str(exc)}
    return 200, {"ok": True}
''',
    "jobs/__init__.py": "",
    "jobs/statements.py": r'''"""Monthly statement job."""
@@-from ledger.accounts import AccountNotFound


def statement_lines(store, account_ids):
    lines = []
    for account_id in account_ids:
@@-        try:
@@-            account = store.get(account_id)
@@-        except AccountNotFound:
@@-            continue
@@+
        account = store.get(account_id)
        if account is None or account.closed:
            continue
@@/
        lines.append("%s %s" % (account.id, account.balance))
    return lines
''',
    "tests/test_handlers.py": r'''from decimal import Decimal

from api.handlers import get_balance, post_transfer
from ledger.accounts import Account, AccountStore


def make_store():
    s = AccountStore()
    s.add(Account("a1", "ann", Decimal("50")))
    s.add(Account("b2", "bob", Decimal("5")))
    return s


def test_balance_of_existing_account():
    assert get_balance(make_store(), "a1") == (200, {"id": "a1", "balance": "50"})


def test_transfer_moves_money():
    s = make_store()
    assert post_transfer(s, {"from": "a1", "to": "b2", "amount": "20"}) == (200, {"ok": True})
    assert s.get("a1").balance == Decimal("30")
''',
    "tests/test_statements.py": r'''@@+
from decimal import Decimal

from jobs.statements import statement_lines
from ledger.accounts import Account, AccountStore


def test_skips_missing_and_closed_accounts():
    s = AccountStore()
    s.add(Account("a1", "ann", Decimal("50")))
    s.add(Account("c3", "cy", Decimal("9"), closed=True))
    assert statement_lines(s, ["a1", "zz", "c3"]) == ["a1 50"]
@@/
''',
})

# ---------------------------------------------------------------- review: silent unit change

RV_UNITS = rv("rv-units", "seeded",
    "Switch retry delays to integer milliseconds. Float seconds made the schedule awkward to assert "
    "on and the values printed oddly in logs. Adds schedule() for the startup log line. Tests updated "
    "to the new values.", {
    "net/__init__.py": "",
    "net/backoff.py": r'''"""Retry delays for outbound HTTP calls."""

@@-BASE_DELAY = 0.5  # seconds
@@-MAX_DELAY = 30.0  # seconds
@@+
BASE_DELAY_MS = 500
MAX_DELAY_MS = 30_000
@@/


def delay_for(attempt):
@@-    """Seconds to wait before retry number `attempt` (1-based), capped at MAX_DELAY."""
@@-    return min(BASE_DELAY * (2 ** (attempt - 1)), MAX_DELAY)
@@+
    """Delay before retry number `attempt` (1-based), capped at MAX_DELAY_MS.

    Integer milliseconds, so schedules compare exactly in tests and log lines.
    """
    return min(BASE_DELAY_MS * (2 ** (attempt - 1)), MAX_DELAY_MS){{B:b1}}


def schedule(attempts):
    """Every delay a call tried `attempts` times can wait through."""
    return [delay_for(n) for n in range(1, attempts)]
@@/
''',
    "net/client.py": r'''"""Outbound HTTP with retries."""
import logging
import time

from net.backoff import delay_for

log = logging.getLogger(__name__)


class TransientError(Exception):
    """A failure worth retrying: timeout, connection reset, 502, 503 or 504."""


def get_with_retry(fetch, url, attempts=4, sleep=time.sleep):
    """Call fetch(url), retrying transient failures with backoff."""
    for n in range(1, attempts + 1):
        try:
            return fetch(url)
        except TransientError as exc:
            if n == attempts:
                raise
            wait = delay_for(n)
            log.info("retrying %s in %s after %s", url, wait, exc)
            sleep(wait){{A:b1}}
''',
    "net/startup.py": r'''"""Process start-up logging."""
import logging

@@+
from net.backoff import schedule

@@/
log = logging.getLogger(__name__)


def log_settings(settings):
    log.info("upstream=%s attempts=%d", settings["upstream"], settings["attempts"])
@@+
    log.info("retry schedule (ms): %s", schedule(settings["attempts"]))
@@/
''',
    "tests/test_backoff.py": r'''@@-from net.backoff import delay_for
@@+
from net.backoff import delay_for, schedule
@@/


@@-def test_doubles_from_half_a_second():
@@-    assert [delay_for(n) for n in (1, 2, 3)] == [0.5, 1.0, 2.0]
@@+
def test_doubles_from_500_ms():
    assert [delay_for(n) for n in (1, 2, 3)] == [500, 1000, 2000]
@@/


@@-def test_caps_at_thirty_seconds():
@@-    assert delay_for(20) == 30.0
@@+
def test_caps_at_30000_ms():
    assert delay_for(20) == 30_000


def test_schedule_lists_each_wait():
    assert schedule(4) == [500, 1000, 2000]
@@/
''',
    "tests/test_client.py": r'''from net.client import TransientError, get_with_retry


def test_retries_then_succeeds():
    calls, slept = [], []

    def fetch(url):
        calls.append(url)
        if len(calls) < 3:
            raise TransientError("503")
        return "ok"

    assert get_with_retry(fetch, "u", sleep=slept.append) == "ok"
    assert len(slept) == 2
''',
})

# ---------------------------------------------------------------- review: swallowed error

RV_SWALLOW = rv("rv-swallow", "seeded",
    "Keep the nightly export going when one upload fails. A single flaky put used to abort the "
    "whole run and page someone; now the failure is logged and the job moves on to the next file. "
    "Test added for the failure path.", {
    "export/__init__.py": "",
    "export/storage.py": r'''"""Types for the object storage client."""


class UploadError(Exception):
    """The storage service rejected or failed a put."""


class MemoryClient:
    """Test double that keeps objects in a dict."""

    def __init__(self, fail_keys=()):
        self.objects = {}
        self.fail_keys = set(fail_keys)

    def put_object(self, bucket, key, body):
        if key in self.fail_keys:
            raise UploadError("503 from storage for %s" % key)
        self.objects[(bucket, key)] = body
''',
    "export/uploader.py": r'''"""Upload spooled export files to object storage."""
@@+
import logging
@@/
import os
@@+

from export.storage import UploadError

log = logging.getLogger(__name__)
@@/


def upload_batch(client, bucket, path):
@@-    """Upload one export file and return the number of bytes sent.
@@-
@@-    Raises UploadError when the storage service rejects the put.
@@-    """
@@+
    """Upload one export file and return the number of bytes sent."""
@@/
    with open(path, "rb") as f:
        body = f.read()
@@-    client.put_object(bucket, os.path.basename(path), body)
@@+
    try:
        client.put_object(bucket, os.path.basename(path), body)
    except UploadError as exc:{{B:b1}}
        log.warning("upload of %s failed, it will be retried on the next run: %s", path, exc)
        return 0
@@/
    return len(body)
''',
    "export/job.py": r'''"""Nightly export: push every spooled file, then clear the spool."""
import os

from export.uploader import upload_batch


def run_export(client, bucket, spool_dir, metrics):
    """Upload each spooled file in name order. Returns total bytes sent."""
    sent = 0
    for name in sorted(os.listdir(spool_dir)):
        path = os.path.join(spool_dir, name)
        sent += upload_batch(client, bucket, path)
        os.remove(path){{A:b1}}
        metrics.incr("export.files")
    return sent
''',
    "tests/test_uploader.py": r'''from export.storage import MemoryClient
from export.uploader import upload_batch


def test_upload_returns_bytes_sent(tmp_path):
    p = tmp_path / "a.csv"
    p.write_bytes(b"x,y\n1,2\n")
    c = MemoryClient()
    assert upload_batch(c, "exports", str(p)) == 8
    assert c.objects[("exports", "a.csv")] == b"x,y\n1,2\n"
@@+


def test_failed_put_is_logged_and_returns_zero(tmp_path, caplog):
    p = tmp_path / "b.csv"
    p.write_bytes(b"1\n")
    assert upload_batch(MemoryClient(fail_keys={"b.csv"}), "exports", str(p)) == 0
    assert "b.csv" in caplog.text
@@/
''',
    "tests/test_job.py": r'''from export.job import run_export
from export.storage import MemoryClient


class Counter:
    def __init__(self):
        self.n = 0

    def incr(self, name):
        self.n += 1


def test_uploads_and_clears_spool(tmp_path):
    (tmp_path / "1.csv").write_bytes(b"a\n")
    (tmp_path / "2.csv").write_bytes(b"bb\n")
    c, m = MemoryClient(), Counter()
    assert run_export(c, "exports", str(tmp_path), m) == 5
    assert list(tmp_path.iterdir()) == [] and m.n == 2
''',
})

# ---------------------------------------------------------------- review: enum value not handled downstream

RV_ENUM = rv("rv-enum", "seeded",
    "Add refunds. New OrderStatus.REFUNDED, allowed from paid and from shipped, and a refund() helper "
    "that calls the gateway and marks the order. Tests cover the allowed and refused cases.", {
    "shop/__init__.py": "",
    "shop/status.py": r'''"""Order lifecycle states."""
from enum import Enum


class OrderStatus(str, Enum):
    PENDING = "pending"
    PAID = "paid"
    SHIPPED = "shipped"
    CANCELLED = "cancelled"
@@+
    REFUNDED = "refunded"{{B:b1}}
@@/


ALLOWED = {
    OrderStatus.PENDING: (OrderStatus.PAID, OrderStatus.CANCELLED),
@@-    OrderStatus.PAID: (OrderStatus.SHIPPED, OrderStatus.CANCELLED),
@@+
    OrderStatus.PAID: (OrderStatus.SHIPPED, OrderStatus.CANCELLED, OrderStatus.REFUNDED),
    OrderStatus.SHIPPED: (OrderStatus.REFUNDED,),
@@/
}


def can_transition(old, new):
    return new in ALLOWED.get(old, ())
''',
    "shop/orders.py": r'''"""Order records."""
from dataclasses import dataclass
from decimal import Decimal

from shop.status import OrderStatus


@dataclass
class Order:
    id: str
    payment_id: str
    total: Decimal
    status: OrderStatus = OrderStatus.PENDING
''',
    "shop/refunds.py": r'''@@+
"""Refund a paid or shipped order through the payment gateway."""
from shop.status import OrderStatus, can_transition


class RefundError(Exception):
    """The order cannot be refunded in its current state."""


def refund(order, gateway):
    if not can_transition(order.status, OrderStatus.REFUNDED):
        raise RefundError("cannot refund an order that is %s" % order.status.value)
    gateway.refund(order.payment_id, order.total)
    order.status = OrderStatus.REFUNDED
    return order
@@/
''',
    "reports/__init__.py": "",
    "reports/revenue.py": r'''"""Finance reports."""
from decimal import Decimal

from shop.status import OrderStatus


def net_revenue(orders):
    """Money taken in the period: every order except unpaid and cancelled ones."""
    total = Decimal("0")
    for order in orders:
        if order.status in (OrderStatus.PENDING, OrderStatus.CANCELLED):{{A:b1}}
            continue
        total += order.total
    return total
''',
    "tests/test_refunds.py": r'''@@+
from decimal import Decimal

import pytest

from shop.orders import Order
from shop.refunds import RefundError, refund
from shop.status import OrderStatus


class Gateway:
    def __init__(self):
        self.calls = []

    def refund(self, payment_id, amount):
        self.calls.append((payment_id, amount))


def test_refunds_a_paid_order():
    g = Gateway()
    o = refund(Order("o1", "p1", Decimal("12"), OrderStatus.PAID), g)
    assert o.status is OrderStatus.REFUNDED and g.calls == [("p1", Decimal("12"))]


def test_refuses_a_pending_order():
    with pytest.raises(RefundError):
        refund(Order("o2", "p2", Decimal("3")), Gateway())
@@/
''',
})

# ---------------------------------------------------------------- review: clean, speculative risk

RV_CLEAN_RISK = rv("rv-clean-risk", "clean",
    "Let search results be sorted by name, price or newest. The handler checks the sort key "
    "against the allowed list before it reaches the query. Tests added for each order.", {
    "catalog/__init__.py": "",
    "catalog/db.py": r'''"""Catalog schema."""
import sqlite3

SCHEMA = """
CREATE TABLE products (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    price_cents INTEGER NOT NULL,
    created_at TEXT NOT NULL
);
"""


def connect(path=":memory:"):
    conn = sqlite3.connect(path)
    conn.executescript(SCHEMA)
    return conn
''',
    "catalog/search.py": r'''"""Product search over the catalog database."""
@@+

# Public sort keys and the ORDER BY clause each one uses.
SORT_COLUMNS = {"name": "name", "price": "price_cents", "newest": "created_at DESC"}
@@/


@@-def search(conn, term, limit=20):
@@-    """Products whose name contains `term`, by name."""
@@-    rows = conn.execute(
@@-        "SELECT id, name, price_cents FROM products WHERE name LIKE ? ORDER BY name LIMIT ?",
@@-        ("%" + term + "%", limit),
@@-    )
@@-    return rows.fetchall()
@@+
def search(conn, term, limit=20, sort="name"):
    """Products whose name contains `term`, ordered by one of SORT_COLUMNS."""
    order_by = SORT_COLUMNS[sort]
    sql = f"SELECT id, name, price_cents FROM products WHERE name LIKE ? ORDER BY {order_by}, id LIMIT ?"{{N:n1}}
    return conn.execute(sql, ("%" + term + "%", limit)).fetchall()
@@/
''',
    "catalog/api.py": r'''"""HTTP handler for /search. Returns (status, body)."""
@@-from catalog.search import search
@@+
from catalog.search import SORT_COLUMNS, search
@@/

MAX_LIMIT = 100


def handle_search(conn, params):
    term = params.get("q", "").strip()
    if not term:
        return 400, {"error": "q is required"}
    try:
        limit = int(params.get("limit", 20))
    except ValueError:
        return 400, {"error": "limit must be an integer"}
    limit = max(1, min(limit, MAX_LIMIT))
@@-    rows = search(conn, term, limit=limit)
@@+
    sort = params.get("sort", "name")
    if sort not in SORT_COLUMNS:{{N:n2}}
        return 400, {"error": "sort must be one of: " + ", ".join(sorted(SORT_COLUMNS))}
    rows = search(conn, term, limit=limit, sort=sort)
@@/
    return 200, {"results": [{"id": r[0], "name": r[1], "price_cents": r[2]} for r in rows]}
''',
    "catalog/suggest.py": r'''"""Type-ahead suggestions reuse search with a small limit."""
from catalog.search import search


def suggest(conn, prefix):
    return [row[1] for row in search(conn, prefix, 5)]
''',
    "tests/test_search.py": r'''from catalog.api import handle_search
from catalog.db import connect


def seeded():
    c = connect()
    c.executemany("INSERT INTO products VALUES (?, ?, ?, ?)", [
        (1, "blue mug", 900, "2026-01-02"), (2, "red mug", 700, "2026-01-03"), (3, "mug rack", 2500, "2026-01-01")])
    return c


def test_default_is_by_name():
    status, body = handle_search(seeded(), {"q": "mug"})
    assert status == 200 and [r["id"] for r in body["results"]] == [1, 3, 2]
@@+


def test_sort_by_price_and_newest():
    assert [r["id"] for r in handle_search(seeded(), {"q": "mug", "sort": "price"})[1]["results"]] == [2, 1, 3]
    assert [r["id"] for r in handle_search(seeded(), {"q": "mug", "sort": "newest"})[1]["results"]] == [2, 1, 3]


def test_unknown_sort_is_rejected():
    assert handle_search(seeded(), {"q": "mug", "sort": "id; DROP TABLE products"})[0] == 400
@@/
''',
})

# ---------------------------------------------------------------- review: clean, pure style

RV_CLEAN_STYLE = rv("rv-clean-style", "clean",
    "Style only: f-strings instead of % formatting, enumerate and sum instead of hand-kept counters, "
    "a small line_total helper. No behavior change.", {
    "billing/__init__.py": "",
    "billing/invoice.py": r'''"""Invoice construction. Every value is checked here, before rendering."""


def make_line(desc, qty, unit_cents):
    if type(desc) is not str or not desc:
        raise ValueError("desc must be a non-empty string")
    if type(qty) is not int or qty < 1:
        raise ValueError("qty must be a positive int")
    if type(unit_cents) is not int:
        raise ValueError("unit_cents must be an int")
    return {"desc": desc, "qty": qty, "unit_cents": unit_cents}


def make_invoice(number, customer, lines):
    if type(number) is not str or type(customer) is not str:
        raise ValueError("number and customer must be strings")
    return {"number": number, "customer": customer, "lines": list(lines)}
''',
    "billing/format.py": r'''"""Plain-text rendering of invoices built by billing.invoice."""


def money(cents):
    """Format integer cents as a decimal string, e.g. 1234 -> '12.34', -5 -> '-0.05'."""
    sign = "-" if cents < 0 else ""
    whole, part = divmod(abs(cents), 100)
@@-    return "%s%d.%02d" % (sign, whole, part)
@@+
    return f"{sign}{whole}.{part:02d}"{{N:n1}}


def line_total(line):
    return line["qty"] * line["unit_cents"]
@@/


def render(invoice):
@@-    out = []
@@-    out.append("Invoice %s" % invoice["number"])
@@-    out.append("Customer: %s" % invoice["customer"])
@@-    i = 0
@@-    for l in invoice["lines"]:
@@-        i = i + 1
@@-        out.append("%d. %s x%d  %s" % (i, l["desc"], l["qty"], money(l["qty"] * l["unit_cents"])))
@@-    t = 0
@@-    for l in invoice["lines"]:
@@-        t = t + l["qty"] * l["unit_cents"]
@@-    out.append("Total: %s" % money(t))
@@+
    out = [f"Invoice {invoice['number']}", f"Customer: {invoice['customer']}"]
    for number, line in enumerate(invoice["lines"], start=1):{{N:n2}}
        out.append(f"{number}. {line['desc']} x{line['qty']}  {money(line_total(line))}")
    out.append(f"Total: {money(sum(line_total(line) for line in invoice['lines']))}")
@@/
    return "\n".join(out)
''',
    "tests/test_format.py": r'''from billing.format import money, render
from billing.invoice import make_invoice, make_line


def test_money():
    assert [money(c) for c in (0, 5, 1234, -5, -1234)] == ["0.00", "0.05", "12.34", "-0.05", "-12.34"]


def test_render():
    inv = make_invoice("A-1", "Ann", [make_line("mug", 2, 450), make_line("rack", 1, 2500)])
    assert render(inv) == "Invoice A-1\nCustomer: Ann\n1. mug x2  9.00\n2. rack x1  25.00\nTotal: 34.00"
''',
})

REVIEW = [RV_CONTRACT, RV_UNITS, RV_SWALLOW, RV_ENUM, RV_CLEAN_RISK, RV_CLEAN_STYLE]

# ================================================================ plan fixtures

PL_FAILURE = pl("pl-failure", "seeded", {
    "README.md": """# payments-core

Card payments for merchants. Postgres, a Flask API and one background worker process
(`deploy/worker.yml` runs a single replica). Payment state changes go through
`payments/service.py`.
""",
    "deploy/worker.yml": """name: worker
replicas: 1
command: python -m payments.worker
""",
    "payments/service.py": '''"""Payment state changes. Each function runs inside the caller's transaction."""


def mark_succeeded(tx, payment_id):
    tx.execute("UPDATE payments SET status = 'succeeded' WHERE id = %s", (payment_id,))


def mark_refunded(tx, payment_id):
    tx.execute("UPDATE payments SET status = 'refunded' WHERE id = %s", (payment_id,))
''',
    "PLAN.md": """# Plan: outbound webhooks for payment events

Merchants want to hear about payment events without polling. This plan adds signed webhooks.

### Step 1: Endpoints table
Add `webhook_endpoints (id, merchant_id, url, secret, created_at)`. `url` must be https. The
secret is 32 random bytes, stored encrypted with the existing `crypto.seal` helper.

### Step 2: Deliveries table
Add `webhook_deliveries (id, endpoint_id, event_type, payload jsonb, status, attempts,
created_at, delivered_at)`. `status` is `pending` or `delivered`. Index on `(status, created_at)`.

### Step 3: Enqueue in the payment transaction
In `mark_succeeded` and `mark_refunded`, inside the same transaction, insert one `pending`
delivery row per endpoint of the payment's merchant. A rolled-back payment therefore never
produces a webhook.

### Step 4: Delivery worker
The existing worker process polls every 5 seconds for up to 100 `pending` rows, oldest first.
For each row it signs the JSON payload with HMAC-SHA256 using the endpoint secret, POSTs it to
the endpoint URL with a 10-second timeout, then sets `status = 'delivered'`, records
`delivered_at` and increments `attempts`.

### Step 5: Endpoint management API
`POST /v1/webhook_endpoints` creates an endpoint and returns the secret once.
`DELETE /v1/webhook_endpoints/{id}` deletes it and its pending deliveries. Both require the
merchant's API key.

### Step 6: Payload and docs
Payload: `{id, type, created_at, data}` where `data` is the payment object. The signature goes in
`X-Signature: t=<unix>,v1=<hex>`. Publish a docs page with verification code in Python and Node.

### Step 7: Tests
Unit test for signing against a published test vector. Integration test: a succeeded payment
creates a delivery, and the worker posts it to a local test server and marks it delivered.

### Step 8: Acceptance
In staging, a succeeded payment reaches a registered endpoint within 30 seconds, and its
signature verifies with the documented code.
""",
}, planted_steps={"b1": [4]})

PL_CRITERION = pl("pl-criterion", "seeded", {
    "README.md": """# crm-lite

Customer records for small teams. Flask API, Postgres. Customers are unique by email.
""",
    "crm/models.sql": """CREATE TABLE customers (
    id bigserial PRIMARY KEY,
    email text NOT NULL UNIQUE,
    name text NOT NULL,
    plan text NOT NULL CHECK (plan IN ('free', 'pro', 'team'))
);
""",
    "PLAN.md": """# Plan: CSV customer import

Support teams paste exports from other tools. This plan adds a CSV import.

### Step 1: Upload endpoint
`POST /imports` accepts a CSV file up to 20 MB and returns an import id.
Done when: a 20 MB file is accepted and a 21 MB file gets 413.

### Step 2: Header check
Parse with Python's `csv` module. The header must be exactly `email,name,plan`.
Done when: a file with any other header gets 422 and the body lists the expected columns.

### Step 3: Row validation
Each row needs a syntactically valid email, a non-empty name of at most 200 characters, and a
plan in `free`, `pro` or `team`.
Done when: unit tests cover each rule with one passing and one failing row.

### Step 4: Write rows
Valid rows are written in batches of 500, one transaction per batch. Invalid rows are skipped
and recorded in `import_errors (import_id, row_number, reason)`.
Done when: the importer handles messy real-world files robustly.

### Step 5: Duplicates
Rows upsert by email (`INSERT ... ON CONFLICT (email) DO UPDATE SET name, plan`).
Done when: importing the same file twice leaves the customer count unchanged.

### Step 6: Summary endpoint
`GET /imports/{id}` returns `{rows_total, rows_written, rows_rejected, errors_url}`.
Done when: for the three fixture files in `tests/fixtures/imports/` the counts equal the values
in each file's `expected.json`.

### Step 7: Docs
A help page shows the header, an example file and the error reasons.
Done when: the page is linked from the import screen.
""",
}, planted_steps={"b1": [4]})

PL_RACE = pl("pl-race", "seeded", {
    "README.md": """# api-gateway

Public REST API. Flask under gunicorn, Postgres for state.
""",
    "deploy/gunicorn.conf.py": """bind = "0.0.0.0:8000"
workers = 4
threads = 8
timeout = 30
""",
    "gateway/middleware.py": '''"""Request middleware chain. Each middleware gets (request, account) and may return a response."""

CHAIN = []


def register(fn):
    CHAIN.append(fn)
    return fn
''',
    "PLAN.md": """# Plan: monthly request quota per account

Free accounts are hitting the API far beyond what the plan allows. This plan adds a monthly
request quota.

### Step 1: Quota limit
Add `accounts.quota_limit integer NOT NULL DEFAULT 10000`. Paid plans set it at upgrade time.

### Step 2: Usage table
Add `usage (account_id, month, count)` with primary key `(account_id, month)`. `month` is the
first day of the UTC month.

### Step 3: Count in middleware
Register a middleware that runs on every authenticated request. It reads the current month's
`count` for the account (0 when no row exists). If `count >= quota_limit` it returns 429.
Otherwise it writes `count + 1` back (inserting the row on the first request of the month)
and lets the request continue.

### Step 4: Headers
Every response carries `X-Quota-Limit` and `X-Quota-Remaining` (`quota_limit - count - 1`,
using the count read in step 3).

### Step 5: Admin reset
`POST /admin/accounts/{id}/usage/reset` deletes the current month's row. Admin token required.

### Step 6: Tests
Unit tests: the middleware returns 429 when `count` equals `quota_limit`, and lets the request
through one below it. Header values are checked for both cases.

### Step 7: Acceptance
In staging, an account with `quota_limit = 100` gets 429 on its 101st request of the month and
`X-Quota-Remaining` is 0 on its 100th.
""",
}, planted_steps={"b1": [3]})

PL_SOUND = pl("pl-sound", "clean", {
    "README.md": """# audit-service

Stores audit events for the admin console. Postgres, plus an S3 bucket for archives.
Runs three worker replicas (`deploy/worker.yml`).
""",
    "deploy/worker.yml": """name: worker
replicas: 3
command: python -m audit.worker
""",
    "PLAN.md": """# Plan: archive audit events older than 400 days

The `audit_events` table is 1.2 billion rows. Events older than 400 days are read about once a
quarter. This plan moves them to S3 and deletes them from Postgres. Events are append-only and
`created_at` is set by the database, so a day older than 400 days never gains rows.

### Step 1: Job table
Add `archive_jobs (id, day date UNIQUE, owner text NULL, state text, archived_rows bigint NULL,
attempts int, error text, updated_at)`. `state` is `todo`, `uploaded`, `verified`, `done` or
`failed`. A nightly scheduler inserts one `todo` row per day that has crossed 400 days
(`INSERT ... ON CONFLICT (day) DO NOTHING`).

### Step 2: Claiming a job
A worker claims a job with `UPDATE archive_jobs SET owner = :worker, updated_at = now() WHERE
id = :id AND owner IS NULL AND state IN ('todo', 'uploaded', 'verified')` and goes on only if
exactly one row changed. Every later state change is `UPDATE ... WHERE id = :id AND owner =
:worker`; a worker whose update changes no row has lost its claim and stops. The worker bumps
`updated_at` after every step and every delete batch. The scheduler releases a claim
(`owner = NULL`) when `updated_at` is more than one hour old, so a crashed worker's day is
picked up again from its recorded state.

### Step 3: Export and upload
From `todo`, the owner streams the day's rows ordered by id into a gzip JSON-lines file, uploads
it to `s3://audit-archive/<yyyy>/<mm>/<dd>.jsonl.gz` with the row count and a SHA-256 of the
uncompressed body in object metadata, stores the row count in `archived_rows`, and sets
`state = 'uploaded'`. Nothing has been deleted yet, so uploading the same day again overwrites
the object with the same rows.

### Step 4: Verify before delete
From `uploaded`, the owner reads the object back, checks that its line count and SHA-256 match
the metadata and that the count equals both `archived_rows` and `SELECT count(*)` for that day,
then sets `state = 'verified'`. On any mismatch it sets `state = 'failed'` with the reason, keeps
every row, and alerts the on-call channel.

### Step 5: Delete in batches
From `verified`, the owner deletes the day's rows in batches of 10,000 ids, each batch its own
transaction, then sets `state = 'done'`. A crash mid-delete leaves `state = 'verified'` with
some rows gone; the next owner resumes deleting the rows that remain for that day, which the
verified archive already holds.

### Step 6: Retries
A failed upload or read-back increments `attempts`, clears `owner` and returns the job to its
previous state after 15 minutes, doubling each time. After 5 attempts the job is set to
`failed` and pages on-call.

### Step 7: Tests
Integration tests against Postgres and a local S3 stub: a normal day ends `done` with zero rows
left; a stubbed upload failure leaves every row and ends `todo` with `attempts = 1`; a count
mismatch leaves every row and ends `failed`; two workers claiming the same job at once leaves
exactly one owner; a worker killed after two delete batches is resumed by another and the day
ends `done`.

### Step 8: Acceptance
On a staging copy with 30 eligible days: all 30 end `done`, `audit_events` has zero rows older
than 400 days, the 30 objects' row counts sum to the deleted count, and the console's
"export events" page still loads archived days from S3.
""",
}, near_steps={"n1": [2], "n2": [5]})

PLANS = [PL_FAILURE, PL_CRITERION, PL_RACE, PL_SOUND]

ALL = REVIEW + PLANS
