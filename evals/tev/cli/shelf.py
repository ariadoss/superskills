#!/usr/bin/env python3
"""shelf: look up books, members and loans of a small lending library (good --help text)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from core import run  # noqa: E402

HELPS = {
    "": """shelf: query a small lending library. Read-only.

Usage: shelf.py COMMAND [ARGS] [--json]

Commands:
  books     list books, filtered and sorted
  book      show one book by id
  members   list members, optionally by tier
  member    show one member by id
  loans     list loans, filtered by member, book or status

Every command accepts --json (one JSON value on stdout, no table). Run
`shelf.py COMMAND --help` for the options of one command.

Examples:
  shelf.py books --author "Ines Marlow" --json
  shelf.py loans --status overdue --json
  shelf.py member M02

Ids look like B01 (book), M01 (member), L01 (loan). The shelf tracks titles,
authors, genres, years, page counts, copies, member names and tiers, and loan
dates. It does not track phone numbers, addresses or ISBNs.""",
    "books": """Usage: shelf.py books [--author NAME] [--genre G] [--before YEAR] [--after YEAR] [--sort KEY] [--json]

List books. Filters combine with AND.
  --author NAME   exact author name, case-insensitive
  --genre G       one of: fiction, history, science, scifi
  --before YEAR   published before YEAR (exclusive)
  --after YEAR    published after YEAR (exclusive)
  --sort KEY      ascending by pages, year or title (default: id order)
  --json          JSON list of objects with id, title, author, genre, year, pages, copies

Example: shelf.py books --genre fiction --after 2010 --json""",
    "book": """Usage: shelf.py book ID [--json]

Show one book (for example B04). Exit 1 and an error line if the id does not exist.""",
    "members": """Usage: shelf.py members [--tier T] [--json]

List members.
  --tier T   one of: basic, silver, gold
  --json     JSON list of objects with id, name, tier, joined

Example: shelf.py members --tier gold --json""",
    "member": """Usage: shelf.py member ID [--json]

Show one member (for example M02). Exit 1 and an error line if the id does not exist.""",
    "loans": """Usage: shelf.py loans [--member ID] [--book ID] [--status S] [--as-of DATE] [--json]

List loans. Filters combine with AND.
  --member ID    only loans by this member
  --book ID      only loans of this book
  --status S     open (not yet returned, including overdue), overdue (not returned and past due),
                 returned (back, on time or late), late (returned after the due date)
  --as-of DATE   the date that decides "overdue", YYYY-MM-DD (default 2024-06-01)
  --json         JSON list of objects with id, book_id, book_title, member_id, member_name,
                 out, due, returned (null while out), status

Example: shelf.py loans --member M01 --status returned --json""",
}

if __name__ == "__main__":
    sys.exit(run(sys.argv[1:], HELPS))
