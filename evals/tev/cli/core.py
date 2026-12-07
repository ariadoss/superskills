"""Shared engine for the two synthetic lending-library CLIs used by the tool-eval pilot.

Both entry scripts (shelf.py, stax.py) call run() with the same data and the same commands. They differ
only in the help text they pass in: shelf.py passes real layered help, stax.py passes empty strings.
Errors are identical in both (one short line, no usage hint) so help text is the only difference.
The CLI is read-only and deterministic; "today" is fixed at AS_OF unless --as-of is given.
"""
import json
import sys

AS_OF = "2024-06-01"

BOOKS = [
    # id, title, author, genre, year, pages, copies
    ("B01", "The Salt Road", "Ines Marlow", "history", 1998, 412, 2),
    ("B02", "Quiet Engines", "Tomas Kerr", "scifi", 2011, 355, 1),
    ("B03", "A Ledger of Rain", "Ines Marlow", "fiction", 2004, 288, 3),
    ("B04", "Glass Orchard", "Priya Venn", "fiction", 2019, 301, 2),
    ("B05", "Field Notes on Tides", "Tomas Kerr", "science", 2016, 240, 1),
    ("B06", "The Long Harvest", "Priya Venn", "history", 1989, 520, 1),
    ("B07", "Copper Birds", "Anselm Rue", "fiction", 2021, 199, 4),
    ("B08", "Atlas of Small Wars", "Anselm Rue", "history", 2008, 466, 2),
    ("B09", "Orbit Without End", "Tomas Kerr", "scifi", 2023, 380, 2),
    ("B10", "Breadcrumb Theory", "Lila Ostrow", "science", 2013, 274, 1),
    ("B11", "Harbor Lights", "Lila Ostrow", "fiction", 1995, 233, 2),
    ("B12", "The Paper Mill", "Ines Marlow", "history", 2017, 330, 1),
]
MEMBERS = [
    # id, name, tier, joined
    ("M01", "Ada Quill", "gold", "2019-03-04"),
    ("M02", "Boris Ng", "silver", "2021-07-19"),
    ("M03", "Cleo Brandt", "gold", "2020-01-30"),
    ("M04", "Dev Anand", "basic", "2022-11-02"),
    ("M05", "Elsa Hart", "silver", "2018-05-21"),
    ("M06", "Femi Obi", "basic", "2023-02-14"),
]
LOANS = [
    # id, book, member, out, due, returned (None = still out)
    ("L01", "B01", "M01", "2024-03-01", "2024-03-22", "2024-03-20"),
    ("L02", "B02", "M02", "2024-04-02", "2024-04-23", None),
    ("L03", "B03", "M01", "2024-05-10", "2024-05-31", None),
    ("L04", "B04", "M03", "2024-05-20", "2024-06-10", None),
    ("L05", "B05", "M04", "2024-02-01", "2024-02-22", "2024-02-25"),
    ("L06", "B07", "M05", "2024-05-25", "2024-06-15", None),
    ("L07", "B07", "M02", "2024-04-10", "2024-05-01", "2024-04-30"),
    ("L08", "B09", "M03", "2024-05-28", "2024-06-18", None),
    ("L09", "B06", "M05", "2024-03-15", "2024-04-05", None),
    ("L10", "B08", "M06", "2024-05-02", "2024-05-23", "2024-05-22"),
    ("L11", "B08", "M04", "2024-05-30", "2024-06-20", None),
    ("L12", "B11", "M01", "2024-04-20", "2024-05-11", "2024-05-12"),
    ("L13", "B09", "M05", "2024-05-15", "2024-06-05", None),
]

BOOK_KEYS = ("id", "title", "author", "genre", "year", "pages", "copies")
MEMBER_KEYS = ("id", "name", "tier", "joined")
COMMANDS = {"books": {"--author", "--genre", "--before", "--after", "--sort", "--json"},
            "book": {"--json"},
            "members": {"--tier", "--json"},
            "member": {"--json"},
            "loans": {"--member", "--book", "--status", "--as-of", "--json"}}
FLAGS_WITHOUT_VALUE = {"--json"}


class UsageError(Exception):
    pass


def _book(row):
    return dict(zip(BOOK_KEYS, row))


def _member(row):
    return dict(zip(MEMBER_KEYS, row))


def _loan(row, as_of):
    lid, bid, mid, out, due, ret = row
    book = next(b for b in BOOKS if b[0] == bid)
    mem = next(m for m in MEMBERS if m[0] == mid)
    if ret is None:
        status = "overdue" if due < as_of else "open"
    else:
        status = "late" if ret > due else "returned"
    return {"id": lid, "book_id": bid, "book_title": book[1], "member_id": mid, "member_name": mem[1],
            "out": out, "due": due, "returned": ret, "status": status}


def _parse(args, allowed):
    """(positionals, options) from args; raises UsageError on an unknown option or a missing value."""
    pos, opts, i = [], {}, 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            if a not in allowed:
                raise UsageError("unknown option '%s'" % a)
            if a in FLAGS_WITHOUT_VALUE:
                opts[a] = True
            else:
                if i + 1 >= len(args):
                    raise UsageError("option '%s' needs a value" % a)
                opts[a] = args[i + 1]
                i += 1
        else:
            pos.append(a)
        i += 1
    return pos, opts


def _table(rows, keys):
    cells = [list(keys)] + [["-" if r[k] is None else str(r[k]) for k in keys] for r in rows]
    widths = [max(len(c[i]) for c in cells) for i in range(len(keys))]
    return "\n".join("  ".join(c[i].ljust(widths[i]) for i in range(len(keys))).rstrip() for c in cells)


def _emit(out, rows, keys, as_json, single=False):
    if as_json:
        out.write(json.dumps(rows[0] if single else rows) + "\n")
    elif single:
        out.write("\n".join("%s: %s" % (k, "-" if rows[0][k] is None else rows[0][k]) for k in keys) + "\n")
    else:
        out.write(_table(rows, keys) + "\n")


def _books(opts):
    rows = [_book(b) for b in BOOKS]
    if "--author" in opts:
        rows = [r for r in rows if r["author"].lower() == opts["--author"].lower()]
    if "--genre" in opts:
        rows = [r for r in rows if r["genre"] == opts["--genre"].lower()]
    if "--before" in opts:
        rows = [r for r in rows if r["year"] < int(opts["--before"])]
    if "--after" in opts:
        rows = [r for r in rows if r["year"] > int(opts["--after"])]
    if "--sort" in opts:
        if opts["--sort"] not in ("pages", "year", "title"):
            raise UsageError("bad value for '--sort'")
        rows.sort(key=lambda r: r[opts["--sort"]])
    return rows


def _loans(opts):
    as_of = opts.get("--as-of", AS_OF)
    rows = [_loan(r, as_of) for r in LOANS]
    if "--member" in opts:
        rows = [r for r in rows if r["member_id"] == opts["--member"]]
    if "--book" in opts:
        rows = [r for r in rows if r["book_id"] == opts["--book"]]
    if "--status" in opts:
        want = opts["--status"]
        groups = {"open": ("open", "overdue"), "overdue": ("overdue",), "returned": ("returned", "late"), "late": ("late",)}
        if want not in groups:
            raise UsageError("bad value for '--status'")
        rows = [r for r in rows if r["status"] in groups[want]]
    return rows


def run(argv, helps, out=None, err=None):
    """Run one invocation. helps maps "" and each command name to help text ("" prints nothing)."""
    out, err = out or sys.stdout, err or sys.stderr
    try:
        if not argv or argv[0] in ("--help", "-h", "help"):
            topic = argv[1] if argv[:1] == ["help"] and len(argv) > 1 else ""
            text = helps.get(topic, "")
            if text:
                out.write(text.rstrip("\n") + "\n")
            return 0
        cmd, rest = argv[0], argv[1:]
        if cmd not in COMMANDS:
            raise UsageError("unknown command '%s'" % cmd)
        if rest and rest[0] in ("--help", "-h"):
            text = helps.get(cmd, "")
            if text:
                out.write(text.rstrip("\n") + "\n")
            return 0
        pos, opts = _parse(rest, COMMANDS[cmd])
        as_json = "--json" in opts
        if cmd == "books":
            _emit(out, _books(opts), BOOK_KEYS, as_json)
        elif cmd == "members":
            rows = [_member(m) for m in MEMBERS]
            if "--tier" in opts:
                rows = [r for r in rows if r["tier"] == opts["--tier"].lower()]
            _emit(out, rows, MEMBER_KEYS, as_json)
        elif cmd == "loans":
            _emit(out, _loans(opts), ("id", "book_id", "member_id", "out", "due", "returned", "status"), as_json)
        else:
            if len(pos) != 1:
                raise UsageError("expected one id")
            table, mk, keys, label = ((BOOKS, _book, BOOK_KEYS, "book") if cmd == "book"
                                      else (MEMBERS, _member, MEMBER_KEYS, "member"))
            hit = [mk(r) for r in table if r[0] == pos[0]]
            if not hit:
                err.write("error: no such %s '%s'\n" % (label, pos[0]))
                return 1
            _emit(out, hit, keys, as_json, single=True)
        return 0
    except UsageError as e:
        err.write("error: %s\n" % e)
        return 2
