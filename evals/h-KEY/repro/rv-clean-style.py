"""Clean: render and money give byte-identical output before and after for every value invoice.py allows."""
from _common import base_tree, expect, repo_arg, run

repo = repo_arg()
code = """
from billing.format import money, render
from billing.invoice import make_invoice, make_line
for c in (-100000, -101, -5, -1, 0, 1, 5, 99, 100, 101, 1234, 999999, 10**12):
    print(money(c))
print(render(make_invoice("INV-7", "Acme %d", [make_line("Widget 50%", 3, 1999), make_line("Fee", 1, -250)])))
print(render(make_invoice("INV-8", "Empty", [])))
"""
expect(run(repo, code) == run(base_tree(repo), code), "money and render output is identical before and after")
