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
