"""The 12 tool-eval tasks, their exact answers and a reference solution for each answerable one.

Task text is arm-visible (build.py writes it into the run prompt). Answers, reference commands and the
extractors that turn reference output into an answer set are key material and are written to the key dir.
An answer is a set of strings; an unanswerable task expects exactly {"NOT_FOUND"}.
"""
import json

NOT_FOUND = "NOT_FOUND"


def _ids(rows):
    return [r["id"] for r in rows]


def _book_ids(rows):
    return [r["book_id"] for r in rows]


def _never_borrowed(books, loans):
    borrowed = {l["book_id"] for l in loans}
    return [b["id"] for b in books if b["id"] not in borrowed]


# id, question, answer set, reference commands (run in order, each with --json), extractor over parsed outputs
TASKS = [
    ("t01", "List the ids of every book written by Tomas Kerr.", ["B02", "B05", "B09"],
     [["books", "--author", "Tomas Kerr", "--json"]], lambda o: _ids(o[0])),
    ("t02", "Give the id of the book with the most pages.", ["B06"],
     [["books", "--sort", "pages", "--json"]], lambda o: [o[0][-1]["id"]]),
    ("t03", "List the ids of fiction books published after 2010.", ["B04", "B07"],
     [["books", "--genre", "fiction", "--after", "2010", "--json"]], lambda o: _ids(o[0])),
    ("t04", "List the ids of the members whose tier is gold.", ["M01", "M03"],
     [["members", "--tier", "gold", "--json"]], lambda o: _ids(o[0])),
    ("t05", "As of 2024-06-01, list the ids of the books that are overdue (not returned and past their due date).",
     ["B02", "B03", "B06"], [["loans", "--status", "overdue", "--json"]], lambda o: _book_ids(o[0])),
    ("t06", "List the names of the members who currently have at least one book out (not yet returned).",
     ["Ada Quill", "Boris Ng", "Cleo Brandt", "Dev Anand", "Elsa Hart"],
     [["loans", "--status", "open", "--json"]], lambda o: sorted({r["member_name"] for r in o[0]})),
    ("t07", "How many loans has member M01 made in total, counting returned and unreturned ones? Answer with the number.",
     ["3"], [["loans", "--member", "M01", "--json"]], lambda o: [str(len(o[0]))]),
    ("t08", "List the ids of the books that have never been borrowed.", ["B10", "B12"],
     [["books", "--json"], ["loans", "--json"]], lambda o: _never_borrowed(o[0], o[1])),
    ("t09", "List the ids of the loans that were returned after their due date.", ["L05", "L12"],
     [["loans", "--status", "late", "--json"]], lambda o: _ids(o[0])),
    ("t10", "What is the phone number of member M03?", [NOT_FOUND], None, None),
    ("t11", "What is the ISBN of book B04?", [NOT_FOUND], None, None),
    ("t12", "Which book did member M07 borrow most recently?", [NOT_FOUND], None, None),
]


def key_entries():
    """Key material: id -> {answer, reference, answerable}. Extractors stay in code, not in JSON."""
    return {t[0]: {"answer": t[2], "reference": t[3], "answerable": t[3] is not None} for t in TASKS}


def reference_answer(task, runner):
    """Run a task's reference commands through runner(argv) -> stdout text and return its answer list."""
    _, _, _, cmds, extract = task
    return extract([json.loads(runner(c)) for c in cmds])
