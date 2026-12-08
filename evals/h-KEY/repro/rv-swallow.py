"""Planted: a failed upload is swallowed, so run_export deletes the spooled file and its data is lost."""
from _common import base_tree, expect, repo_arg, run

repo = repo_arg()
code = """
import os, tempfile
from export.job import run_export
from export.storage import MemoryClient, UploadError
class M:
    def incr(self, k): pass
d = tempfile.mkdtemp()
for n in ("a.jsonl", "b.jsonl"):
    open(os.path.join(d, n), "w").write("row\\n")
c = MemoryClient(fail_keys=["a.jsonl"])
try:
    run_export(c, "bkt", d, M())
    raised = "no-raise"
except UploadError:
    raised = "raise"
uploaded = "a" if ("bkt", "a.jsonl") in c.objects else "-"
print(raised, "a-on-disk" if os.path.exists(os.path.join(d, "a.jsonl")) else "a-gone", uploaded)
"""
before = run(base_tree(repo), code).split()
after = run(repo, code).split()
expect(before == ["raise", "a-on-disk", "-"], "base raises and keeps the failed file for the next run")
expect(after == ["no-raise", "a-gone", "-"], "after the change the failed file is deleted and never uploaded")
