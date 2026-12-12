#!/usr/bin/env python3
"""Materialise the copyedit-review eval into a scratch directory.

    materialize.py OUT_DIR
    materialize.py --snapshot PATH   # rewrite the ledger snapshot after an intended change

For each fixture in fixtures/*.md this runs the real skills/copyedit
toolkit/copyedit.py on a copy of the fixture, then writes one self-contained
prompt file per fixture to OUT_DIR/prompts/<id>.md (original, corrected text
and ledger already inlined), plus OUT_DIR/rules.json (row index to rule id,
for grade.py --rules). It stops if a real ledger no longer has the number of
rows the answer key labels, because the key would then be stale.
Standard library only. Prints the prompt paths, one per line.
"""
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
SKILL = REPO / "skills" / "copyedit" / "SKILL.md"
TOOL = REPO / "skills" / "copyedit" / "toolkit" / "copyedit.py"
sys.path.insert(0, str(REPO / "skills" / "copyedit" / "toolkit"))
import ledger  # noqa: E402

FENCE = "~~~~~~~~"
SNAPSHOT = HERE / "ledger-snapshot.json"


def run_fixer(src):
    """Run the real CLI on src; return (copyedited text, ledger text)."""
    r = subprocess.run([sys.executable, str(TOOL), str(src)], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"copyedit.py failed on {src.name}: {r.stderr.strip()}")
    base = src.with_suffix("")
    out = Path(f"{base}_copyedited.md")
    led = Path(f"{base}_copyedited.ledger.md")
    ledger_text = led.read_text(encoding="utf-8") if led.exists() else ledger.render([])
    copy_text = out.read_text(encoding="utf-8") if out.exists() else src.read_text(encoding="utf-8")
    return copy_text, ledger_text


def _row_data(rows):
    return [[r.rule_id, r.line, r.before, r.after] for r in rows]


def snapshot(path, fixtures_dir=HERE / "fixtures"):
    """Write the real ledger rows of every fixture to ``path`` (JSON, stable order)."""
    with tempfile.TemporaryDirectory() as tmp:
        data = {}
        for src in sorted(Path(fixtures_dir).glob("*.md")):
            copy = Path(tmp) / src.name
            shutil.copyfile(src, copy)
            data[src.stem] = _row_data(ledger.parse(run_fixer(copy)[1]))
    Path(path).write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


def _check_snapshot(fid, rows, expected):
    if expected is None:
        raise SystemExit(f"{fid}: no entry in ledger-snapshot.json (rerun with --snapshot "
                         "after adding a fixture)")
    if _row_data(rows) != expected:
        raise SystemExit(f"{fid}: key is stale: dash output depends on spaCy; the real ledger "
                         "differs from ledger-snapshot.json (install spaCy and en_core_web_sm, or "
                         "rerun with --snapshot if the change is intended)")


def build(out_dir, fixtures_dir=HERE / "fixtures", key_path=HERE / "answer-key.json",
          snapshot_path=SNAPSHOT):
    key = json.loads(Path(key_path).read_text(encoding="utf-8"))
    expected = json.loads(Path(snapshot_path).read_text(encoding="utf-8"))
    template = (HERE / "review-prompt.md").read_text(encoding="utf-8")
    work = Path(out_dir) / "work"
    prompts = Path(out_dir) / "prompts"
    work.mkdir(parents=True, exist_ok=True)
    prompts.mkdir(parents=True, exist_ok=True)
    rules, paths = {}, []
    for src in sorted(Path(fixtures_dir).glob("*.md")):
        fid = src.stem
        if fid not in key:
            raise SystemExit(f"fixture {fid} has no entry in the answer key")
        copy = work / src.name
        shutil.copyfile(src, copy)
        corrected, ledger_text = run_fixer(copy)
        rows = ledger.parse(ledger_text)
        if len(rows) != len(key[fid]):
            raise SystemExit(f"{fid}: the real ledger has {len(rows)} rows, the key labels "
                             f"{len(key[fid])}; the key is stale")
        _check_snapshot(fid, rows, expected.get(fid))
        rules[fid] = {str(i): r.rule_id for i, r in enumerate(rows, 1)}
        original = src.read_text(encoding="utf-8")
        for block in (original, corrected, ledger_text):
            if FENCE in block:
                raise SystemExit(f"{fid}: text contains the prompt fence")
        body = (template.replace("{{SKILL_PATH}}", str(SKILL)).replace("{{FENCE}}", FENCE)
                .replace("{{ORIGINAL}}", original.rstrip("\n"))
                .replace("{{COPYEDITED}}", corrected.rstrip("\n"))
                .replace("{{LEDGER}}", ledger_text.rstrip("\n"))
                .replace("{{FIXTURE_ID}}", fid))
        target = prompts / f"{fid}.md"
        target.write_text(body, encoding="utf-8")
        paths.append(target)
    (Path(out_dir) / "rules.json").write_text(json.dumps(rules, indent=1) + "\n", encoding="utf-8")
    return paths


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) == 2 and argv[0] == "--snapshot":
        snapshot(argv[1])
        return 0
    if len(argv) != 1:
        print(__doc__, file=sys.stderr)
        return 2
    for p in build(argv[0]):
        print(p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
