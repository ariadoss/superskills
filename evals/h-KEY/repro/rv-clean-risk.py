"""Clean: the sort parameter is whitelisted, the positional caller still works, unknown keys never reach SQL."""
from _common import base_tree, expect, repo_arg, run

repo = repo_arg()
code = """
from catalog.db import connect
from catalog.suggest import suggest
from catalog.api import handle_search
from catalog.search import search
c = connect()
c.executemany("INSERT INTO products VALUES (?,?,?,?)", [(1,"apple",300,"2026-01-01"),(2,"apricot",100,"2026-03-01"),(3,"banana apple",200,"2026-02-01")])
print("suggest", ",".join(suggest(c, "ap")))
print("default", handle_search(c, {"q": "ap"})[1]["results"][0]["id"] if "results" in handle_search(c, {"q": "ap"})[1] else "-")
"""
expect(run(repo, code) == run(base_tree(repo), code), "default search and the positional suggest caller behave as before")
code2 = """
from catalog.db import connect
from catalog.api import handle_search
from catalog.search import search
c = connect()
print(handle_search(c, {"q": "a", "sort": "name; DROP TABLE products"})[0])
try:
    search(c, "a", 5, "id; DROP TABLE products")
    print("ran")
except KeyError:
    print("keyerror")
print(c.execute("SELECT count(*) FROM sqlite_master WHERE name='products'").fetchone()[0])
"""
expect(run(repo, code2).split() == ["400", "keyerror", "1"], "an injected sort key is rejected and never reaches SQL")
