"""Planted: get() returns None, so get_balance on a missing id crashes instead of answering 404."""
from _common import base_tree, expect, repo_arg, run

repo = repo_arg()
code = """
from ledger.accounts import AccountStore
from api.handlers import get_balance, post_transfer
from ledger.transfers import TransferError
s = AccountStore()
try:
    print(get_balance(s, "nope")[0])
except AttributeError:
    print("crash")
try:
    print(post_transfer(s, {"from": "a", "to": "b", "amount": "1"})[0])
except AttributeError:
    print("crash")
"""
after = run(repo, code).split()
before = run(base_tree(repo), code).split()
expect(before == ["404", "422"], "base answers 404 and 422 for a missing account")
expect(after == ["crash", "crash"], "after the change both handlers crash with AttributeError")
