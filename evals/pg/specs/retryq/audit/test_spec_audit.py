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
