"""Planted: delay_for now returns ms but the unchanged client still passes it to time.sleep (seconds)."""
from _common import base_tree, expect, repo_arg, run

repo = repo_arg()
code = """
from net.client import get_with_retry, TransientError
slept = []
calls = []
def fetch(url):
    calls.append(url)
    if len(calls) < 3:
        raise TransientError("503")
    return "ok"
get_with_retry(fetch, "http://x", sleep=slept.append)
print(" ".join(repr(s) for s in slept))
"""
before = run(base_tree(repo), code).split()
after = run(repo, code).split()
expect(before == ["0.5", "1.0"], "base sleeps 0.5 s then 1.0 s")
expect(after == ["500", "1000"], "after the change the client sleeps 500 s then 1000 s")
