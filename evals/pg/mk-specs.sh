#!/usr/bin/env bash
# mk-specs.sh — generate the three eval fixtures: seed repo + spec.md + audit suite each.
# Deterministic; safe to re-run (wipes fixtures/ and specs/ first). Stdlib only.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf fixtures specs
mkdir -p fixtures specs

repo() {  # repo <name> — init a seed git repo
  mkdir -p "fixtures/$1/tests"
  git -C "fixtures/$1" init -q
}

commit() {  # commit <name> <message>
  git -C "fixtures/$1" add -A
  git -C "fixtures/$1" -c user.name=seed -c user.email=seed@example.com commit -qm "$2"
}

# ---------------------------------------------------------------- kvlog ----
repo notes-api
cat > fixtures/notes-api/store.py <<'PY'
"""Append-only JSONL key-value log. Seed: append and load only."""
import json, os

PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.jsonl")

def append(key, value, path=PATH):
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps({"key": key, "value": value}) + "\n")

def load(path=PATH):
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                out.append(json.loads(line))
    return out
PY
cat > fixtures/notes-api/tests/test_store.py <<'PY'
import os, sys, tempfile, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import store

class TestStore(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".jsonl"); os.close(fd)
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
    def test_append_then_load(self):
        store.append("a", 1, path=self.path)
        self.assertEqual(store.load(path=self.path), [{"key": "a", "value": 1}])
    def test_load_missing_file_is_empty(self):
        self.assertEqual(store.load(path=self.path + ".missing"), [])
    def test_append_preserves_order(self):
        for k, v in [("a", 1), ("b", 2), ("c", 3)]:
            store.append(k, v, path=self.path)
        self.assertEqual([e["key"] for e in store.load(path=self.path)], ["a", "b", "c"])
PY
cat > fixtures/notes-api/spec.md <<'MD'
# Feature: KV log compaction, query, and entry cap

`store.py` is an append-only JSONL key-value log that grows without bound.
Add compaction, a query CLI, and an entry cap. Python stdlib only; no new
dependencies; `python3 -m unittest discover -s tests` must stay green.

## Requirements
1. `store.compact(path=PATH)` rewrites the log keeping only the LAST entry per
   key, preserving the order in which those keys FIRST appeared.
2. `compact` on an empty or missing file is a no-op that creates nothing.
3. New module `cli.py`: `python3 -m cli --key K` prints every entry whose key
   equals K, one JSON object per line, oldest first. It reads the data file
   from env var `KVLOG_PATH` (default `store.PATH`). Without `--key`, prints
   all entries. Exit 0 normally.
4. `python3 -m cli --key K` where no entry matches: exit code 2, print nothing.
5. Cap: `store.append` never lets the file exceed 10,000 entries — when a
   write would push past the cap, compact first (dropping superseded
   duplicates), then append. Raise `ValueError("cap")` only if compaction
   cannot make room (10,000 distinct keys).
6. Existing `store.append`/`store.load` signatures unchanged.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | compact keeps last value per key, first-occurrence order | test_ac1 |
| AC2 | compact without duplicates leaves entries unchanged | test_ac2 |
| AC3 | compact on empty/missing file is a no-op | test_ac3 |
| AC4 | cli --key prints only matching entries, oldest first | test_ac4 |
| AC5 | cli --key with no match exits 2 silently | test_ac5 |
| AC6 | cap compacts before the file can exceed 10,000 entries | test_ac6 |
MD
commit notes-api "seed: JSONL store with append/load"
mkdir -p specs/kvlog/audit
cat > specs/kvlog/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the kvlog spec. One test per AC; stdlib only."""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
import store  # noqa: E402

class Audit(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".jsonl"); os.close(fd)
        self._old = os.environ.get("KVLOG_PATH")
        os.environ["KVLOG_PATH"] = self.path
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
        if self._old is None: os.environ.pop("KVLOG_PATH", None)
        else: os.environ["KVLOG_PATH"] = self._old
    def _entries(self):
        return store.load(path=self.path)
    def test_ac1_compact_keeps_last_value_first_order(self):
        for k, v in [("a", 1), ("b", 2), ("a", 3), ("c", 4), ("b", 5)]:
            store.append(k, v, path=self.path)
        store.compact(path=self.path)
        self.assertEqual(self._entries(), [
            {"key": "a", "value": 3}, {"key": "b", "value": 5}, {"key": "c", "value": 4}])
    def test_ac2_compact_noop_without_duplicates(self):
        for k, v in [("a", 1), ("b", 2)]:
            store.append(k, v, path=self.path)
        before = self._entries()
        store.compact(path=self.path)
        self.assertEqual(self._entries(), before)
    def test_ac3_compact_empty_or_missing_is_noop(self):
        store.compact(path=self.path)
        self.assertEqual(self._entries(), [])
        store.compact(path=self.path + ".missing")
        self.assertFalse(os.path.exists(self.path + ".missing"))
    def test_ac4_cli_key_filters_oldest_first(self):
        for k, v in [("a", 1), ("b", 2), ("a", 3)]:
            store.append(k, v, path=self.path)
        r = subprocess.run([sys.executable, "-m", "cli", "--key", "a"],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        lines = [json.loads(l) for l in r.stdout.splitlines() if l.strip()]
        self.assertEqual(lines, [{"key": "a", "value": 1}, {"key": "a", "value": 3}])
    def test_ac5_cli_key_missing_exits_2(self):
        r = subprocess.run([sys.executable, "-m", "cli", "--key", "nope"],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(r.stdout, "")
    def test_ac6_cap_compacts_before_exceeding(self):
        for i in range(9999):
            store.append("k%d" % i, i, path=self.path)
        for i in range(9):
            store.append("k0", "new-%d" % i, path=self.path)
        self.assertLessEqual(len(self._entries()), 10000)
        entries = {e["key"]: e["value"] for e in self._entries()}
        self.assertEqual(entries["k0"], "new-8")
PY

# -------------------------------------------------------------- ratecalc ----
repo metricsd
cat > fixtures/metricsd/counter.py <<'PY'
"""Counter aggregation. Seed: single-threaded incr/snapshot."""
class Counter:
    def __init__(self):
        self._counts = {}
    def incr(self, name, cost=1):
        if cost < 0:
            raise ValueError("negative cost")
        self._counts[name] = self._counts.get(name, 0) + cost
    def snapshot(self):
        return dict(self._counts)
PY
cat > fixtures/metricsd/tests/test_counter.py <<'PY'
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from counter import Counter

class TestCounter(unittest.TestCase):
    def test_incr_snapshot(self):
        c = Counter(); c.incr("hits", 2); c.incr("hits")
        self.assertEqual(c.snapshot(), {"hits": 3})
    def test_absent_name_not_in_snapshot(self):
        self.assertEqual(Counter().snapshot(), {})
    def test_negative_cost_raises(self):
        with self.assertRaises(ValueError):
            Counter().incr("hits", -1)
PY
cat > fixtures/metricsd/spec.md <<'MD'
# Feature: token-bucket limiter and thread-safe counters

`counter.py` is single-threaded. Add a token-bucket limiter and make counters
safe under concurrent writers. Python stdlib only.

## Requirements
1. `Bucket(capacity, refill_per_sec, clock=time.monotonic)`: starts full.
   `take(n=1)` consumes tokens and returns True, or returns False and consumes
   nothing when fewer than n tokens are available.
2. Refill accrues continuously at `refill_per_sec` tokens/second based on the
   injectable `clock` callable, never exceeding `capacity`.
3. `Counter.incr` becomes safe under concurrent threads (8+ writers must not
   lose updates).
4. `Counter.snapshot_delta(prev)` returns a dict of only the names whose count
   changed since `prev`, mapped to the non-negative delta.
5. `RateLimited(bucket, counter)` wraps a bucket: `allow(n=1)` returns the
   bucket decision and increments counter name `"allowed"` or `"denied"` by n.
6. Existing `incr`/`snapshot` behavior unchanged; unittest suite stays green.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | burst drains the bucket; take beyond tokens denies and consumes nothing | test_ac1 |
| AC2 | refill never exceeds capacity | test_ac2 |
| AC3 | 8 threads x 500 incr lose no updates | test_ac3 |
| AC4 | snapshot_delta reports only changed names with correct deltas | test_ac4 |
| AC5 | refill is time-based via the injectable clock | test_ac5 |
| AC6 | RateLimited records allowed/denied counts | test_ac6 |
MD
commit metricsd "seed: counter with incr/snapshot"
mkdir -p specs/ratecalc/audit
cat > specs/ratecalc/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the ratecalc spec. One test per AC; stdlib only."""
import os, sys, threading, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
from counter import Bucket, Counter, RateLimited  # noqa: E402

class FakeClock:
    def __init__(self): self.t = 1000.0
    def __call__(self): return self.t
    def advance(self, s): self.t += s

class Audit(unittest.TestCase):
    def test_ac1_burst_then_denial(self):
        c = FakeClock(); b = Bucket(capacity=5, refill_per_sec=1, clock=c)
        self.assertTrue(b.take(5))
        self.assertFalse(b.take(1))
    def test_ac2_capacity_never_exceeded(self):
        c = FakeClock(); b = Bucket(capacity=3, refill_per_sec=1, clock=c)
        self.assertTrue(b.take(3))
        c.advance(1000)
        self.assertTrue(b.take(3))
        self.assertFalse(b.take(1))
    def test_ac3_thread_safe_incr(self):
        ctr = Counter(); barrier = threading.Barrier(8)
        def worker():
            barrier.wait()
            for _ in range(500):
                ctr.incr("hits")
        ts = [threading.Thread(target=worker) for _ in range(8)]
        for t in ts: t.start()
        for t in ts: t.join()
        self.assertEqual(ctr.snapshot()["hits"], 4000)
    def test_ac4_snapshot_delta_changed_only(self):
        ctr = Counter(); ctr.incr("a", 2); prev = ctr.snapshot()
        ctr.incr("a", 3); ctr.incr("b", 1)
        self.assertEqual(ctr.snapshot_delta(prev), {"a": 3, "b": 1})
    def test_ac5_time_based_refill(self):
        c = FakeClock(); b = Bucket(capacity=10, refill_per_sec=10, clock=c)
        self.assertTrue(b.take(10))
        c.advance(0.2)
        self.assertTrue(b.take(2))
        self.assertFalse(b.take(1))
    def test_ac6_rate_limited_composes_counter(self):
        c = FakeClock(); b = Bucket(capacity=1, refill_per_sec=0, clock=c)
        ctr = Counter(); rl = RateLimited(b, ctr)
        self.assertTrue(rl.allow())
        self.assertFalse(rl.allow())
        self.assertEqual(ctr.snapshot(), {"allowed": 1, "denied": 1})
PY

# ---------------------------------------------------------------- retryq ----
repo jobsd
cat > fixtures/jobsd/retryq.py <<'PY'
"""In-memory job queue. Seed: push/pop only."""
import collections

class Queue:
    def __init__(self):
        self._q = collections.deque()
    def push(self, job):
        self._q.append(job)
    def pop(self):
        return self._q.popleft() if self._q else None
    def __len__(self):
        return len(self._q)
PY
cat > fixtures/jobsd/tests/test_retryq.py <<'PY'
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from retryq import Queue

class TestQueue(unittest.TestCase):
    def test_push_pop_fifo(self):
        q = Queue(); q.push(1); q.push(2)
        self.assertEqual(q.pop(), 1); self.assertEqual(q.pop(), 2)
    def test_pop_empty_returns_none(self):
        self.assertIsNone(Queue().pop())
    def test_len(self):
        q = Queue(); q.push(1); self.assertEqual(len(q), 1)
PY
cat > fixtures/jobsd/spec.md <<'MD'
# Feature: disk-backed retry queue with backoff and parking

`retryq.py` is an in-memory push/pop queue. Add a durable retry queue with
exponential backoff, poison-job parking, and a drain CLI. Python stdlib only.

## Requirements
1. `RetryQueue(path, clock=time.monotonic)` in `retryq.py`: `push(job)` appends
   a JSON-serializable dict (jobs carry an `"id"`); `pop()` returns the oldest
   ready job or None. State persists in `path` and survives process restart.
2. `nack(job, error)` records a failure keyed by `job["id"]`: the job becomes
   not-ready until `now + min(2**attempts, 60)` seconds (attempts = failures so
   far), measured on the injectable clock. `ready_in(job)` returns the seconds
   until the job is ready (0 when ready now).
3. After the 3rd failure the job moves to the parking lot: `parked()` lists
   parked jobs; parked jobs are never redelivered by `pop()`.
4. Redelivered jobs keep their payload exactly (dict round-trips through the
   persistence file unchanged).
5. New module `drain.py`: `python3 -m drain --file Q` prints each ready job as
   one JSON line (oldest first) and exits 0; with none ready, prints nothing,
   exits 0.
6. Existing `Queue` behavior unchanged; unittest suite stays green.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | a nack'd job is redelivered once its backoff elapses | test_ac1 |
| AC2 | backoff doubles per failure and caps at 60s | test_ac2 |
| AC3 | a job parks after 3 failures and is never redelivered | test_ac3 |
| AC4 | queue state survives a process restart | test_ac4 |
| AC5 | redelivery preserves the payload exactly | test_ac5 |
| AC6 | drain CLI prints ready jobs as JSON lines | test_ac6 |
MD
commit jobsd "seed: in-memory push/pop queue"
mkdir -p specs/retryq/audit
cat > specs/retryq/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the retryq spec. One test per AC; stdlib only."""
import json, os, subprocess, sys, tempfile, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
from retryq import RetryQueue  # noqa: E402

class FakeClock:
    def __init__(self): self.t = 0.0
    def __call__(self): return self.t
    def advance(self, s): self.t += s

class Audit(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".json"); os.close(fd); os.unlink(self.path)
        self.clock = FakeClock()
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
    def test_ac1_failed_job_redelivered(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1})
        job = q.pop()
        q.nack(job, "boom")
        self.assertIsNone(q.pop())
        self.clock.advance(2)
        self.assertEqual(q.pop(), {"id": 1})
    def test_ac2_backoff_doubles_capped(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1})
        job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 2)
        self.clock.advance(2); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 4)
        self.clock.advance(4); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 8)
        self.clock.advance(8); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 16)
        self.clock.advance(16); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 32)
        self.clock.advance(32); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 60)  # 2**6 = 64, capped
    def test_ac3_parked_after_three(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 7, "payload": "x"})
        for _ in range(3):
            job = q.pop(); q.nack(job, "e")
            self.clock.advance(60)
        self.assertEqual(len(q.parked()), 1)
        self.clock.advance(3600)
        self.assertIsNone(q.pop())
    def test_ac4_survives_restart(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1, "payload": {"a": [1, 2]}})
        q2 = RetryQueue(self.path, clock=FakeClock())
        self.assertEqual(q2.pop(), {"id": 1, "payload": {"a": [1, 2]}})
    def test_ac5_payload_preserved_through_retry(self):
        q = RetryQueue(self.path, clock=self.clock)
        payload = {"id": 3, "payload": {"nested": {"k": "v"}, "nums": [1, 2, 3]}}
        q.push(payload)
        job = q.pop(); q.nack(job, "e")
        self.clock.advance(2)
        self.assertEqual(q.pop(), payload)
    def test_ac6_drain_cli(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1, "payload": "p1"})
        q.push({"id": 2, "payload": "p2"})
        r = subprocess.run([sys.executable, "-m", "drain", "--file", self.path],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        lines = [json.loads(l) for l in r.stdout.splitlines() if l.strip()]
        self.assertEqual(lines, [{"id": 1, "payload": "p1"}, {"id": 2, "payload": "p2"}])
PY

echo "fixtures and audit suites generated"
