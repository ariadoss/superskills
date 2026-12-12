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
