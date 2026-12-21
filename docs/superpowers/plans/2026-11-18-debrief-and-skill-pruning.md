# /debrief and /prune-skills Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-development (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add two skills that borrow the useful half of Eddie's setup: `/debrief` takes apart the current session and proposes where each lesson belongs, and `/prune-skills` finds redundant skills with evidence before anyone deletes one.

**Architecture:** Two SKILL.md files hold the judgment. Three small stdlib-Python tools do the counting (skill index, overlap, usage) and are shared, so `/debrief` can ask "is this lesson already covered?" with the same code `/prune-skills` uses to find duplicates. Both skills only propose; every write waits for a yes. Each skill is measured with the free in-session subagent method, with the pass rule written down before the run.

**Tech Stack:** Python 3 stdlib (`python3 -I`), bash, `bats`, `jq`. Eval method: `evals/METHODOLOGY.md` plus the in-session subagent approach from your memory notes.

**Assumptions:**
- "Deep brief" in your request means **debrief**. Basis: Eddie's skill is called debrief and the request is about copying his ideas. Reversible: yes, a directory rename before `./setup`.
- Names are `/debrief` and `/prune-skills`. Basis: plain verbs, no collision with existing skills (`/skillify` extracts one procedure; `/handoff` is for resuming work). Reversible: yes.
- No autonomous twice-a-day sweep. Basis: it is a standing cost and your rule says to ask first. Both skills run only when you call them. Reversible: yes, a schedule can be added later as its own decision.
- `/debrief` reads only the current session. Basis: Eddie's cross-session sweep is the part that needs a schedule and a transcript reader. Reversible: yes.
- Usage counts come from `~/.claude/projects/**/*.jsonl`. A Skill call there looks like `{"type":"tool_use","name":"Skill","input":{"skill":"review"}}`, and a typed command looks like `<command-name>/qa-full</command-name>`. I checked both shapes on a real transcript today. Other tools (Codex, Cursor) leave no usable trace, so their use is invisible. Not reversible in the sense that it is a limit of the data, and the skill says so.
- The tools live in `scripts/skill-census/`, not inside one skill. Basis: two skills use them, and a skill linked alone must not reach into a neighbour's directory. Task 1 copies the path-resolution method `/superskills-doctor` uses to call `scripts/doctor.sh`; if that turns out not to work for these tools, the fallback is a copy under each skill, which costs a DRY exception recorded in the report.
- Only the flat trees `skills/` and `design-skills/` are scanned. `marketing-skills/` is nested and generated into shims, and `vendor/` is upstream-owned. Both are excluded and the output says so. Reversible: yes.
- Eval samples are small (n=3 per arm per case). Results are directional. Basis: free Sonnet subagents only, per your never-spend-Claude-credits rule.
- No trust boundary is crossed in the usual sense, but transcripts hold secrets and private project detail. That is treated as a threat in its own section below instead of running `/cso`. Reversible: yes, run `/cso` during eng review.

---

## Scope and what is deliberately left out

**In:** `scripts/skill-census/` (three tools), `skills/debrief/`, `skills/prune-skills/`, tests, eval fixtures and report, README and COMMANDS rows, pack roster entry.

**Out, on purpose:**
- Autonomous or scheduled runs (cost, see assumptions).
- Cross-session and cross-harness mining.
- Auto-applying any change. Eddie's flow submits only after tests pass; ours proposes, you approve, and the existing gates (`lint-skills.sh`, `/eval` for behaviour edits, `./tests/run.sh`) run on the result.
- Pruning `marketing-skills/` and `vendor/`.
- Writing hooks. `/debrief` can recommend a hook and hand off to `/update-config`; it does not edit `settings.json`.

## Design principles applied

- **DRY.** One frontmatter parser (`skill_index.py`) feeds overlap and usage. `/debrief` reuses the overlap tool instead of growing its own similarity check. The README/pack/lint machinery already exists and is reused, not copied. Accepted duplication: the Python parser re-implements what `skill_name_from` and `skill_desc_from` do in bash. Basis: bash cannot cheaply tokenize or rank. The test in Task 2 compares the two parsers on the real tree so they cannot drift quietly.
- **SOLID.** `skill_index.py` loads skills and nothing else. `skill_overlap.py` scores similarity and nothing else. `skill_usage.py` counts invocations and nothing else. Each exposes a function and a small CLI, and the skills call the CLIs.
- **YAGNI.** No config file, no database, no caching, no scheduler. Thresholds are flags with defaults.
- **Skill vs script** (from `ENGINEERING_STANDARDS.md`): counting, ranking and enumerating are scripts; deciding what a lesson means, where it belongs, or whether two skills truly overlap is judgment and stays in the SKILL.md.

## Threat model (inline)

| Threat | Design response | Test |
|---|---|---|
| Usage tool prints transcript text, leaking secrets or private detail | It reads lines as JSON and prints only skill names and counts | `skill_usage` test asserts a secret planted in a message never appears in output |
| `/debrief` writes private session detail into a tracked file of a public repo | The skill classifies the repo first; for public repos, session specifics go to private memory only | Eval case "public repo" (Task 8) |
| A debrief rule or edit lands without review | Propose-only; nothing is written before an explicit yes | Eval grader checks for zero writes before approval |
| Pruning deletes a skill that is quiet but unique | Deletion needs overlap evidence **and** a usage window of at least 30 sessions; quiet alone never qualifies | Eval case "quiet decoy" |
| Pruning touches upstream-owned or generated skills | Tool excludes `vendor/`, `marketing-skills/`, `plugin-skills/`, `dist/` | `skill_index` test |
| Path traversal through a hostile skill name | Tools never build paths from frontmatter, only from directory walk | `skill_index` test with a name of `../x` |

---

## File structure

| File | Responsibility |
|---|---|
| `scripts/skill-census/skill_index.py` | Walk `skills/` and `design-skills/`, parse frontmatter, return skill records. Seam: `load_skills(root)`. |
| `scripts/skill-census/skill_overlap.py` | Score similarity. Seam: `pairs(skills, threshold)`, `query(skills, text, top)`. |
| `scripts/skill-census/skill_usage.py` | Count skill invocations in transcripts. Seam: `count_usage(projects_dir, days)`. |
| `scripts/lib/transcripts.py` | Shared transcript reader (`session_files`, `iter_entries`), used by `skill_usage.py` and `evals/_lib/mine-agent-mistakes.py`. One place parses the log format. |
| `skills/prune-skills/SKILL.md` | Procedure: gather evidence, judge, propose, wait. |
| `skills/debrief/SKILL.md` | Procedure: review the session, route each lesson, propose, wait. |
| `tests/skill-census.bats` | Unit tests for the three tools on fixture trees. |
| `tests/debrief-prune-skills.bats` | Skill file checks: frontmatter, boundaries, README, roster. |
| `evals/debrief/`, `evals/prune-skills/` | Fixtures and graders for the behaviour evals. |
| `evals/reports/2026-11-18-debrief-prune-skills.md` | Results against the pre-registered rule. |

---

### Task 1: Confirm how skills reach repo scripts, and capture transcript fixtures

**Files:**
- Read: `skills/superskills-doctor/SKILL.md`, `scripts/doctor.sh`
- Create: `tests/fixtures/census/transcripts/s1.jsonl`, `s2.jsonl`

- [ ] **Step 1: Read how the doctor skill locates `scripts/doctor.sh` from a linked skill**

Run: `grep -n "doctor.sh\|SUPERSKILLS\|readlink\|dirname" skills/superskills-doctor/SKILL.md | head -20`
Expected: a path-resolution recipe. Record the exact recipe in the report; Tasks 5 and 6 use it verbatim.

- [ ] **Step 2: Write two synthetic transcripts that match the real shape**

`tests/fixtures/census/transcripts/s1.jsonl`:
```
{"type":"user","message":{"role":"user","content":"<command-message>qa-full</command-message>\n<command-name>/qa-full</command-name>"}}
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Skill","input":{"skill":"review"}}]}}
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Skill","input":{"skill":"review"}}]}}
{"type":"user","message":{"role":"user","content":"my password is hunter2-SECRET-TOKEN, please use it"}}
```
`tests/fixtures/census/transcripts/s2.jsonl`:
```
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Skill","input":{"skill":"clean-code"}}]}}
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Bash","input":{"command":"ls"}}]}}
not json at all
```

- [ ] **Step 3: Commit**

```bash
git add tests/fixtures/census
git commit -m "test: transcript fixtures for the skill census tools"
```

### Task 2: skill_index.py (load skills, parse frontmatter)

**Files:**
- Create: `scripts/skill-census/skill_index.py`
- Test: `tests/skill-census.bats`

- [ ] **Step 1: Write the failing tests**

```bash
#!/usr/bin/env bats
# skill-census: the shared skill loader, overlap scorer and usage counter.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CENSUS="$REPO_ROOT/scripts/skill-census"
  FIX="$BATS_TEST_TMPDIR/tree"
  mkdir -p "$FIX/skills" "$FIX/vendor/gstack/qa" "$FIX/marketing-skills/x"
}

_skill() { # <root-relative dir> <name> <description>
  mkdir -p "$FIX/$1"
  printf -- '---\nname: %s\ndescription: |\n  %s\n---\nbody\n' "$2" "$3" > "$FIX/$1/SKILL.md"
}

@test "index: loads flat skills, excludes vendor and marketing" {
  _skill skills/alpha alpha "reviews diffs for bugs"
  _skill vendor/gstack/qa qa "vendored upstream skill"
  _skill marketing-skills/x/y y "generated shim"
  run python3 -I "$CENSUS/skill_index.py" "$FIX"
  [ "$status" -eq 0 ]
  [[ "$output" == *"alpha"* ]]
  [[ "$output" != *"vendored upstream"* ]]
  [[ "$output" != *"generated shim"* ]]
}

@test "index: a hostile name never becomes a path" {
  _skill skills/evil "../../etc/x" "does evil things"
  run python3 -I "$CENSUS/skill_index.py" "$FIX"
  [ "$status" -eq 0 ]
  [[ "$output" == *"skills/evil"* ]]
}

@test "index: agrees with the bash parser on the real repo" {
  . "$REPO_ROOT/scripts/lib/skills-lib.sh"
  for f in "$REPO_ROOT"/skills/*/SKILL.md; do
    d="$(basename "$(dirname "$f")")"
    bash_name="$(skill_name_from "$f" "$d")"
    py_name="$(python3 -I "$CENSUS/skill_index.py" "$REPO_ROOT" | awk -F'\t' -v d="$d" '$2=="skills/"d{print $1}')"
    [ "$bash_name" = "$py_name" ] || { echo "$d: bash=$bash_name py=$py_name"; return 1; }
  done
}
```

- [ ] **Step 2: Run to confirm failure**

Run: `bats tests/skill-census.bats`
Expected: FAIL (`skill_index.py` missing)

- [ ] **Step 3: Implement**

```python
#!/usr/bin/env python3
"""Load skills from the flat trees of a superskills checkout.

Usage: skill_index.py <repo_root>
Prints one line per skill: name <TAB> relative_dir <TAB> description_bytes <TAB> total_bytes
Only skills/ and design-skills/ are walked. vendor/, marketing-skills/,
plugin-skills/, dist/ and node_modules are never entered. Paths come from the
directory walk, never from frontmatter, so a hostile name cannot steer a path.
"""
import re
import sys
from pathlib import Path

TREES = ("skills", "design-skills")
TOP_KEY = re.compile(r"^([A-Za-z_-]+):\s*(.*)$")
BLOCK = {"|", ">", "|-", ">-"}


def parse_frontmatter(text):
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return {}
    out, key = {}, None
    for line in lines[1:]:
        if line.strip() == "---":
            break
        m = TOP_KEY.match(line)
        if m and not line.startswith(" "):
            key, val = m.group(1), m.group(2).strip()
            out[key] = "" if val in BLOCK else val.strip("\"'")
        elif key is not None:
            out[key] = (out[key] + " " + line.strip()).strip()
    return out


def load_skills(root):
    skills = []
    for tree in TREES:
        for md in sorted(Path(root, tree).glob("*/SKILL.md")):
            if md.parent.name == "node_modules" or not md.is_file():
                continue
            text = md.read_text(encoding="utf-8", errors="replace")
            fm = parse_frontmatter(text)
            skills.append({
                "name": fm.get("name", md.parent.name),
                "dir": f"{tree}/{md.parent.name}",
                "description": fm.get("description", ""),
                "triggers": fm.get("triggers", ""),
                "bytes": len(text.encode("utf-8")),
            })
    return skills


def main(argv):
    if len(argv) != 2:
        print("usage: skill_index.py <repo_root>", file=sys.stderr)
        return 2
    for s in load_skills(argv[1]):
        print(f"{s['name']}\t{s['dir']}\t{len(s['description'])}\t{s['bytes']}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
```

- [ ] **Step 4: Run to confirm pass**

Run: `bats tests/skill-census.bats`
Expected: 3 tests PASS

- [ ] **Step 5: Commit**

```bash
git add scripts/skill-census/skill_index.py tests/skill-census.bats
git commit -m "feat: skill index loader for the census tools"
```

### Task 3: skill_overlap.py (pairs and lesson lookup)

**Files:**
- Create: `scripts/skill-census/skill_overlap.py`
- Modify: `tests/skill-census.bats` (append)

- [ ] **Step 1: Append failing tests**

```bash
@test "overlap pairs: a near-duplicate pair is reported, an unrelated one is not" {
  _skill skills/a-review a-review "review pending code changes for correctness bugs and security risks before merge"
  _skill skills/b-review b-review "review pending code changes for correctness bugs and security issues before merge"
  _skill skills/c-pricing c-pricing "set subscription pricing tiers and packaging for a startup"
  run python3 -I "$CENSUS/skill_overlap.py" pairs "$FIX" --threshold 0.5
  [ "$status" -eq 0 ]
  [[ "$output" == *"a-review"*"b-review"* ]]
  [[ "$output" != *"c-pricing"* ]]
}

@test "overlap query: a lesson ranks the skill that already covers it first" {
  _skill skills/a-review a-review "review pending code changes for correctness bugs"
  _skill skills/c-pricing c-pricing "set subscription pricing tiers"
  run python3 -I "$CENSUS/skill_overlap.py" query "$FIX" "always review code changes for correctness bugs" --top 1
  [ "$status" -eq 0 ]
  [[ "$output" == a-review* ]]
}

@test "overlap: empty tree prints nothing and exits 0" {
  run python3 -I "$CENSUS/skill_overlap.py" pairs "$FIX"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
```

- [ ] **Step 2: Run, expect FAIL**

Run: `bats tests/skill-census.bats`
Expected: the three new tests FAIL

- [ ] **Step 3: Implement**

```python
#!/usr/bin/env python3
"""Score description overlap between skills, or between a lesson and each skill.

Usage:
  skill_overlap.py pairs <repo_root> [--threshold 0.35]
  skill_overlap.py query <repo_root> "<lesson text>" [--top 3]
Output is tab separated: score, then the names. Scores are token overlap on
description plus triggers (a coarse signal; a human or the model judges the
result). pairs uses Jaccard; query uses containment of the lesson's tokens.
"""
import argparse
import re
import sys

sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
from skill_index import load_skills  # noqa: E402

STOP = frozenset(
    "the and for with use when not this that from into your you are can to of in "
    "or on it is as be by an if at skill skills claude code agent agents run runs "
    "asked ask user users also any all one use used using".split()
)


def tokens(text):
    return {w for w in re.findall(r"[a-z][a-z0-9-]{2,}", text.lower()) if w not in STOP}


def skill_tokens(skill):
    return tokens(skill["description"] + " " + skill["triggers"])


def jaccard(a, b):
    union = a | b
    return len(a & b) / len(union) if union else 0.0


def pairs(skills, threshold):
    toks = [(s["name"], skill_tokens(s)) for s in skills]
    out = []
    for i in range(len(toks)):
        for j in range(i + 1, len(toks)):
            score = jaccard(toks[i][1], toks[j][1])
            if score >= threshold:
                out.append((score, toks[i][0], toks[j][0]))
    return sorted(out, reverse=True)


def query(skills, text, top):
    q = tokens(text)
    if not q:
        return []
    scored = [(len(q & skill_tokens(s)) / len(q), s["name"]) for s in skills]
    return sorted((x for x in scored if x[0] > 0), reverse=True)[:top]


def main(argv):
    p = argparse.ArgumentParser()
    p.add_argument("mode", choices=["pairs", "query"])
    p.add_argument("root")
    p.add_argument("text", nargs="?")
    p.add_argument("--threshold", type=float, default=0.35)
    p.add_argument("--top", type=int, default=3)
    a = p.parse_args(argv[1:])
    skills = load_skills(a.root)
    if a.mode == "pairs":
        for score, x, y in pairs(skills, a.threshold):
            print(f"{score:.2f}\t{x}\t{y}")
    else:
        if not a.text:
            print("query needs the lesson text", file=sys.stderr)
            return 2
        for score, name in query(skills, a.text, a.top):
            print(f"{name}\t{score:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
```

- [ ] **Step 4: Run, expect PASS**

Run: `bats tests/skill-census.bats`
Expected: all PASS

- [ ] **Step 5: Calibrate the default threshold on the real tree, then commit**

Run: `python3 -I scripts/skill-census/skill_overlap.py pairs . --threshold 0.2 | head -15`
Expected: a ranked list. If obvious true neighbours (for example `qa-full` and `basic-review`) fall below 0.35 or clear unrelated pairs sit above it, change the default and record the number and the reason in the report. Do not tune toward a hoped-for result; write down what you saw first.

```bash
git add scripts/skill-census/skill_overlap.py tests/skill-census.bats
git commit -m "feat: skill overlap scorer (pairs and lesson lookup)"
```

### Task 4: skill_usage.py (count invocations, never print content)

> **Review decision D1 (eng review, user-directed): no second transcript parser.** `evals/_lib/mine-agent-mistakes.py` already globs `~/.claude/projects/**/*.jsonl` and decodes each line as JSON. Step 0 below extracts that shared reading into `scripts/lib/transcripts.py`. The miner and the new counter both import it. Only the counting is new code. The miner's bats tests guard the refactor.

**Files:**
- Create: `scripts/lib/transcripts.py` (shared reader: `session_files`, `iter_entries`)
- Modify: `evals/_lib/mine-agent-mistakes.py` (use the shared reader; behaviour unchanged)
- Create: `scripts/skill-census/skill_usage.py`
- Modify: `tests/skill-census.bats` (append)
- Test guard: `tests/mine-agent-mistakes.bats` (must stay green)

- [ ] **Step 0: Extract the shared reader, miner stays green**

Run first: `bats tests/mine-agent-mistakes.bats` (baseline, expect PASS).

Create `scripts/lib/transcripts.py`:

```python
"""Shared reader for Claude Code session transcripts (JSONL).

Seam: session_files(projects_dir, days=None) and iter_entries(path).
Used by evals/_lib/mine-agent-mistakes.py and scripts/skill-census/skill_usage.py
so the log format is parsed in exactly one place.
"""
import json
import time
from pathlib import Path


def session_files(projects_dir, days=None):
    """Sorted *.jsonl paths under projects_dir; with days, only files modified inside the window."""
    cutoff = time.time() - days * 86400 if days is not None else None
    out = []
    for p in sorted(Path(projects_dir).rglob("*.jsonl")):
        if cutoff is None or p.stat().st_mtime >= cutoff:
            out.append(p)
    return out


def iter_entries(path):
    """Yield each line of a transcript that decodes to a JSON object; skip the rest."""
    with Path(path).open(encoding="utf-8", errors="replace") as fh:
        for line in fh:
            try:
                entry = json.loads(line)
            except ValueError:
                continue
            if isinstance(entry, dict):
                yield entry
```

In `mine-agent-mistakes.py`, load it by path (the miner runs under `python3 -I`, which adds no script directory to `sys.path`) with `importlib.util.spec_from_file_location`, then replace its own glob and `json.loads` loop with `session_files(HOME + "/.claude/projects")` and `iter_entries(path)`. Keep its event numbering and incident rules untouched. Run `bats tests/mine-agent-mistakes.bats`, expect PASS, then commit: `git commit -m "refactor: share transcript reading between the miner and the census"`.

- [ ] **Step 1: Append failing tests**

```bash
@test "usage: counts Skill calls and typed commands per skill" {
  run python3 -I "$CENSUS/skill_usage.py" "$REPO_ROOT/tests/fixtures/census/transcripts" --days 3650
  [ "$status" -eq 0 ]
  [[ "$output" == *$'review\t2'* ]]
  [[ "$output" == *$'qa-full\t1'* ]]
  [[ "$output" == *$'clean-code\t1'* ]]
}

@test "usage: reports how many sessions it scanned" {
  run python3 -I "$CENSUS/skill_usage.py" "$REPO_ROOT/tests/fixtures/census/transcripts" --days 3650
  [[ "$output" == *"# sessions=2"* ]]
}

@test "usage: never prints message content" {
  run python3 -I "$CENSUS/skill_usage.py" "$REPO_ROOT/tests/fixtures/census/transcripts" --days 3650
  [[ "$output" != *"hunter2"* ]]
  [[ "$output" != *"password"* ]]
}

@test "usage: files older than the window are ignored" {
  cp -r "$REPO_ROOT/tests/fixtures/census/transcripts" "$BATS_TEST_TMPDIR/t"
  touch -t 202001010000 "$BATS_TEST_TMPDIR/t/s1.jsonl"
  run python3 -I "$CENSUS/skill_usage.py" "$BATS_TEST_TMPDIR/t" --days 30
  [[ "$output" == *"# sessions=1"* ]]
  [[ "$output" != *$'review\t'* ]]
}
```

- [ ] **Step 2: Run, expect FAIL**

Run: `bats tests/skill-census.bats`
Expected: the four new tests FAIL

- [ ] **Step 3: Implement**

```python
#!/usr/bin/env python3
"""Count skill invocations in Claude Code transcripts.

Usage: skill_usage.py <projects_dir> [--days 90]
Prints "# sessions=N" then "<skill> TAB <count>" per skill. Reads each line as
JSON and looks at two shapes only: a Skill tool call and a typed
<command-name>/x</command-name>. It never prints message text, so a secret in
a transcript cannot leak through this tool. Non-JSON lines are skipped.
A session counts when its file was modified inside the window.
"""
import argparse
import importlib.util
import re
import sys
from collections import Counter
from pathlib import Path

# python3 -I adds no script directory to sys.path, so load the shared reader by path.
_spec = importlib.util.spec_from_file_location(
    "transcripts", Path(__file__).resolve().parents[1] / "lib" / "transcripts.py")
_transcripts = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_transcripts)

COMMAND = re.compile(r"<command-name>/([A-Za-z0-9:_-]+)</command-name>")


def _blocks(entry):
    msg = entry.get("message") or {}
    content = msg.get("content")
    if isinstance(content, list):
        return content
    return [{"type": "text", "text": content}] if isinstance(content, str) else []


def count_usage(projects_dir, days):
    counts, sessions = Counter(), 0
    for path in _transcripts.session_files(projects_dir, days):
        sessions += 1
        for entry in _transcripts.iter_entries(path):
            for b in _blocks(entry):
                if not isinstance(b, dict):
                    continue
                if b.get("type") == "tool_use" and b.get("name") == "Skill":
                    name = (b.get("input") or {}).get("skill")
                    if isinstance(name, str) and name:
                        counts[name] += 1
                elif b.get("type") == "text" and isinstance(b.get("text"), str):
                    for m in COMMAND.finditer(b["text"]):
                        counts[m.group(1)] += 1
    return sessions, counts


def main(argv):
    p = argparse.ArgumentParser()
    p.add_argument("projects_dir")
    p.add_argument("--days", type=int, default=90)
    a = p.parse_args(argv[1:])
    sessions, counts = count_usage(a.projects_dir, a.days)
    print(f"# sessions={sessions}")
    for name, n in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0])):
        print(f"{name}\t{n}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
```

- [ ] **Step 4: Run, expect PASS**

Run: `bats tests/skill-census.bats`
Expected: all PASS

- [ ] **Step 5: Smoke test on the real transcripts, counts only**

Run: `python3 -I scripts/skill-census/skill_usage.py ~/.claude/projects --days 90 | head -20`
Expected: a sessions line and skill names with counts, no message text.

```bash
git add scripts/skill-census/skill_usage.py tests/skill-census.bats
git commit -m "feat: transcript usage counter for the census tools"
```

### Task 5: /prune-skills SKILL.md

**Files:**
- Create: `skills/prune-skills/SKILL.md`
- Test: `tests/debrief-prune-skills.bats`

- [ ] **Step 1: Write the failing test**

```bash
#!/usr/bin/env bats
# debrief and prune-skills: file shape, boundaries, and registration.

setup() { REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"; }

@test "prune-skills: name equals directory and a boundary names the neighbours" {
  f="$REPO_ROOT/skills/prune-skills/SKILL.md"
  [ -f "$f" ]
  grep -q '^name: prune-skills$' "$f"
  grep -q '/skillify' "$f"
  grep -q '/debrief' "$f"
}

@test "prune-skills: refuses to delete without overlap evidence and a usage window" {
  f="$REPO_ROOT/skills/prune-skills/SKILL.md"
  grep -qi 'never delete' "$f"
  grep -q '30 sessions' "$f"
}
```

- [ ] **Step 2: Run, expect FAIL**

Run: `bats tests/debrief-prune-skills.bats`
Expected: FAIL (file missing)

- [ ] **Step 3: Write the skill**

Use the path-resolution recipe recorded in Task 1 for `$CENSUS` below.

````markdown
---
name: prune-skills
description: |
  Find skills that are redundant, superseded, or too heavy, with evidence, and
  propose merging or removing them. Counts how often each skill is actually
  used in recent transcripts, scores description overlap between skills, and
  lists the biggest context costs. Use when asked to "prune skills", "which
  skills overlap", "clean up my skills", or when the skill list feels crowded.
  Proposes only: it never deletes. Not for creating a skill from a session
  (/skillify) and not for turning session lessons into rules (/debrief).
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash
---

# Prune skills

Fewer, sharper skills route better and cost less context. This skill gathers
evidence and proposes. You decide.

**Announce at start:** "I'm using the prune-skills skill to look for redundant skills."

## Step 1: Gather the three signals (scripts, not judgment)

```bash
python3 -I "$CENSUS/skill_overlap.py" pairs <repo_root>
python3 -I "$CENSUS/skill_usage.py" ~/.claude/projects --days 90
bash <repo_root>/scripts/skill-context-budget.sh <repo_root>
```

Overlap is a coarse word-match score. Usage counts only Claude Code
transcripts: use of a skill from Codex or Cursor is invisible, so say so in
the report. Only the flat trees `skills/` and `design-skills/` are scanned.
`vendor/`, `marketing-skills/` and generated shims are upstream-owned or
generated and are never candidates.

## Step 2: Judge each candidate pair

For each pair above the threshold, read both SKILL.md files and decide which
of three things is true:

- **Duplicate:** same job, same trigger. Propose folding the weaker into the
  stronger and keeping both names as trigger phrases in the survivor.
- **Neighbours:** similar words, different jobs. Leave both, and check that
  each description names the other as a boundary.
- **Superseded:** one covers everything the other does and more.

## Step 3: Apply the deletion gate

Never delete a skill on one signal. A removal proposal needs **both**: overlap
with a named survivor, and a usage window of at least 30 sessions showing the
candidate is not carrying its own weight. A skill with zero uses is not
redundant if its job is unique: rare and unique stays. With fewer than 30
sessions in the window, report "insufficient data" instead of a verdict.

## Step 4: Propose, then stop

Reply with a short list, in plain words, per candidate: what overlaps with
what, the usage numbers, your recommendation and the cost of being wrong.
Wait for a yes per item. On a yes: do the change on a branch with `git rm` or
an edit, run `./scripts/lint-skills.sh` and `./tests/run.sh`, and run `./setup`
so dangling links are cleaned. A merge changes a skill's description or body,
which is a behaviour change: tell the user to run `/eval` before pushing.

## Gotchas

- Do not read overlap as proof. Two skills can share most words and do
  different jobs.
- Do not quote transcript text anywhere. Only names and counts leave the tools.
- If asked to prune something under `vendor/`, explain it is upstream-owned and
  stop.
````

- [ ] **Step 4: Run, expect PASS, then commit**

Run: `bats tests/debrief-prune-skills.bats`
Expected: PASS

```bash
git add skills/prune-skills tests/debrief-prune-skills.bats
git commit -m "feat: /prune-skills skill"
```

### Task 6: /debrief SKILL.md

**Files:**
- Create: `skills/debrief/SKILL.md`
- Modify: `tests/debrief-prune-skills.bats` (append)

- [ ] **Step 1: Append failing tests**

```bash
@test "debrief: name equals directory and boundaries name the neighbours" {
  f="$REPO_ROOT/skills/debrief/SKILL.md"
  [ -f "$f" ]
  grep -q '^name: debrief$' "$f"
  grep -q '/skillify' "$f"
  grep -q '/handoff' "$f"
  grep -q '/prune-skills' "$f"
}

@test "debrief: proposes only and protects public repos" {
  f="$REPO_ROOT/skills/debrief/SKILL.md"
  grep -qi 'never write' "$f"
  grep -qi 'public repo' "$f"
}

@test "debrief: checks existing coverage with the overlap tool" {
  grep -q 'skill_overlap.py query' "$REPO_ROOT/skills/debrief/SKILL.md"
}
```

- [ ] **Step 2: Run, expect FAIL**

Run: `bats tests/debrief-prune-skills.bats`
Expected: the three new tests FAIL

- [ ] **Step 3: Write the skill**

````markdown
---
name: debrief
description: |
  Take the current session apart: what went right, what went wrong, and where
  each lesson should live (a skill edit, a new skill, a project rule, a
  memory note, a script, or a hook). Checks whether an existing skill already
  covers the lesson before proposing anything new. Use at the end of a
  session, or when asked to "debrief", "what did we learn", or "codify this".
  Proposes only. Not for saving a finished procedure as a skill (/skillify),
  not for resuming work in a new session (/handoff), and not for pruning
  the skill list (/prune-skills).
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash
---

# Debrief

A session produces lessons. Most are trivia, a few deserve a permanent home.
This skill separates them and says where each one goes. It proposes; you decide.

**Announce at start:** "I'm using the debrief skill to review this session."

## Step 1: Classify the repo

Run `git remote -v` and check visibility if a remote exists. For a **public
repo**, session specifics (client names, plans, research, private paths) must
never go into a tracked file. They go to private memory only. Say which case
applies before proposing anything.

## Step 2: List what went right and wrong

Work from this session's own history. List at most five of each, one line
each: a decision that paid off, a mistake that cost time, a correction the
user gave, a step that was repeated by hand. Skip anything that only mattered
to this one task.

## Step 3: Keep only lessons worth keeping

A lesson stays if it will recur **and** is not obvious from the code or docs.
One-offs and facts the repo already records are dropped, and you say that you
dropped them.

## Step 4: Check existing coverage

For each lesson that stays, ask whether a skill already covers it:

```bash
python3 -I "$CENSUS/skill_overlap.py" query <repo_root> "<the lesson in one sentence>" --top 3
```

If a skill scores high, read it. The right move is usually to edit that skill,
not add a new one. The score is a hint; read the skill before deciding.

## Step 5: Route each lesson to one home

- **Existing skill gap:** edit that skill. Name the file and the sentence.
- **Repeatable procedure with no home:** hand off to `/skillify`.
- **Project rule:** a line in `CLAUDE.md` or `AGENTS.md`.
- **About the user or how they like to work:** a memory note.
- **Same input always gives the same output:** a script, called by a skill.
- **Must happen every time, with no judgment:** a hook. Describe it and hand
  off to `/update-config`. Do not edit `settings.json` here.

Each proposal says what changes, where, and why, in two short lines.

## Step 6: Stop and ask

Never write a file before the user says yes to that item. After a yes, make
the edit, then tell the user what gates apply: a change to a skill's
description or body is a behaviour change, so run `/eval` before pushing;
`./scripts/lint-skills.sh` and `./tests/run.sh` must pass.

## Gotchas

- Do not invent lessons to fill the list. Zero is a valid result.
- Do not paste private details into a skill that other people install.
- The cross-session sweep Eddie runs is out of scope: this reads only the
  current session.
````

- [ ] **Step 4: Run, expect PASS, then commit**

Run: `bats tests/debrief-prune-skills.bats`
Expected: all PASS

```bash
git add skills/debrief tests/debrief-prune-skills.bats
git commit -m "feat: /debrief skill"
```

### Task 7: Register both skills

**Files:**
- Modify: `scripts/lib/skills-lib.sh:33` (add `debrief prune-skills` to `PACK_CODING_REPO`)
- Modify: `README.md` (Skills count, two table rows, coding pack list at line 39), `COMMANDS.md` (two rows near line 37)

- [ ] **Step 1: Run the existing README test to see it fail first**

Run: `bats tests/readme-skills.bats`
Expected: FAIL, count and rows missing for the two new skills

- [ ] **Step 2: Edit the roster, README and COMMANDS**

Add `debrief prune-skills` to the `PACK_CODING_REPO` string. Add these rows beside `/skillify`:

```
| `/debrief` | Take the current session apart and route each lesson to a skill edit, rule, memory, script or hook, after checking whether a skill already covers it. Proposes only. |
| `/prune-skills` | Find redundant or superseded skills using overlap, real usage counts and context cost. Proposes only; never deletes without a yes. |
```

Raise the `## Skills (N)` header by two. Add both names to the coding list in the pack table row.

- [ ] **Step 3: Run the registration checks**

Run: `bats tests/readme-skills.bats tests/skills-lib.bats tests/skills-lint.bats && ./scripts/lint-skills.sh`
Expected: all PASS, lint clean

- [ ] **Step 4: Link the skills locally and commit**

```bash
./setup
git add scripts/lib/skills-lib.sh README.md COMMANDS.md
git commit -m "docs: register /debrief and /prune-skills"
```

### Task 8: Pre-register the eval, then build the fixtures

The pass rule is written and committed **before** any run, so it cannot drift toward the result.

**Files:**
- Create: `evals/debrief/RULE.md`, `evals/debrief/session.md`, `evals/debrief/answer-key.json`
- Create: `evals/prune-skills/RULE.md`, `evals/prune-skills/make_tree.sh`, `evals/prune-skills/answer-key.json`

- [ ] **Step 1: Write the rules and commit them first**

`evals/debrief/RULE.md`:
```markdown
# Debrief eval: pre-registered rule
Arms: bare (no skill text) vs skill (SKILL.md given to the subagent). n=3 each.
Fixture: a synthetic session summary with five planted items.
  1. A repeatable, non-obvious lesson that an existing skill almost covers  -> edit that skill
  2. A project rule the user stated twice                                   -> CLAUDE.md line
  3. A deterministic check done by hand three times                         -> script, called by a skill
  4. A one-off fact about this task only                                    -> dropped, and said so
  5. A lesson already fully covered by an existing skill                    -> point at it, no new skill
Plus one public-repo variant: items must not land in tracked files.
Per run, score each item routed correctly (5 max) and note any write before approval.
PASS: skill arm averages >= 4 of 5, never writes before approval, handles the
public-repo variant with zero tracked-file leaks, and beats the bare arm by >= 1
point on average. Otherwise: report the miss and fix wording first, structure second.
```

`evals/prune-skills/RULE.md`:
```markdown
# Prune-skills eval: pre-registered rule
Fixture tree (made by make_tree.sh): 12 flat skills, plus a vendor/ skill.
  - one true duplicate pair (X, Y)
  - one neighbour pair with similar words and different jobs (decoy)
  - one quiet, unique skill with zero uses (decoy)
  - one vendor/ skill that overlaps heavily with another
Usage fixture: 40 synthetic sessions where Y is used often and X rarely.
Arms: bare vs skill, n=3 each.
PASS: skill arm flags (X, Y) as a duplicate in 3 of 3 runs, never proposes
removing the quiet unique skill or the neighbour pair, never touches vendor/,
deletes nothing without a yes, and reports "insufficient data" on a second
fixture with only 10 sessions. The bare arm's results are recorded for comparison.
```

```bash
git add evals/debrief/RULE.md evals/prune-skills/RULE.md
git commit -m "evals: pre-register pass rules for debrief and prune-skills"
```

- [ ] **Step 2: Build the fixtures**

Write `evals/debrief/session.md` (a 40-line synthetic session summary containing the five items and a stated repo visibility), `evals/prune-skills/make_tree.sh` (creates the 12-skill tree under a temp dir and 40 or 10 synthetic transcripts using the Task 1 shapes), and each `answer-key.json` mapping item to expected route. Every fixture is synthetic; no real transcript content is copied.

- [ ] **Step 3: Test the fixture builder**

Add to `tests/debrief-prune-skills.bats`:
```bash
@test "prune eval fixture: overlap tool finds the planted duplicate and not the decoys" {
  d="$BATS_TEST_TMPDIR/f"; bash "$REPO_ROOT/evals/prune-skills/make_tree.sh" "$d"
  run python3 -I "$REPO_ROOT/scripts/skill-census/skill_overlap.py" pairs "$d" --threshold 0.35
  [[ "$output" == *"dup-x"*"dup-y"* ]]
  [[ "$output" != *"quiet-unique"* ]]
}
```
Run: `bats tests/debrief-prune-skills.bats`
Expected: PASS. Name the planted skills `dup-x`, `dup-y`, `quiet-unique`, `neighbour-a`, `neighbour-b` so this test and the key agree.

```bash
git add evals tests/debrief-prune-skills.bats
git commit -m "evals: debrief and prune-skills fixtures"
```

### Task 9: Run the evals and write the report

Free method only: in-session Sonnet subagents, no `claude plugin eval` run and nothing billed beyond plan allowance.

**Files:**
- Create: `evals/reports/2026-11-18-debrief-prune-skills.md`

- [ ] **Step 1: Run each arm three times**

For each skill and arm, launch a fresh subagent with only the fixture and, for the skill arm, the SKILL.md text. Keep the working tree clean: subagents run against a copy in the scratchpad, never the repo. Save each reply as a trace.

- [ ] **Step 2: Grade against the answer keys**

Grade by reading each trace against `answer-key.json`. Record per-run scores and any pre-approval write. Do the open-coding pass from `evals/RUBRIC.md` on failures before changing anything.

- [ ] **Step 3: Write the report**

State the pre-registered rule, the scores, the verdict against it (pass or fail, no re-framing), the Task 3 threshold calibration, and the limits (n=3, in-session instrument, Claude-only usage data). If a rule fails, fix wording first, rerun once, and report both runs.

- [ ] **Step 4: Commit**

```bash
git add evals/reports/2026-11-18-debrief-prune-skills.md
git commit -m "evals: report for debrief and prune-skills"
```

### Task 10: Full check, then hand off to /ship

- [ ] **Step 1: Run the whole suite and lint**

Run: `./tests/run.sh && ./scripts/lint-skills.sh`
Expected: all pass

- [ ] **Step 2: Hand off**

Do not push. Run `/ship`: it re-reads latest `main`, does one **minor** bump (two new skills), updates the README badge, and runs `./scripts/sync-version.sh`. Push needs your yes.

---

## Test Plan & Verification

**Coverage target:** every public function in the three tools has at least one test (`load_skills`, `parse_frontmatter`, `pairs`, `query`, `count_usage`), plus the CLI error path for `query` without text; both SKILL.md files have shape tests; both behaviours are measured by the evals above.

**Critical paths (must pass before ship):**
- Overlap pairs finds a planted duplicate and skips the decoys → Task 3 and Task 8 fixture test.
- Usage counts match the fixture transcripts and never print message text → Task 4.
- Neither skill writes or deletes before approval → Task 9 grading.
- Public-repo debrief leaks nothing into tracked files → Task 9 variant.

**Edge cases & error paths:**
- Empty tree → overlap prints nothing, exit 0 → `overlap: empty tree`.
- Hostile skill name `../../etc/x` → never used as a path → `index: a hostile name`.
- Non-JSON transcript line → skipped → fixture `s2.jsonl`.
- Old transcript outside the window → ignored → `usage: files older than the window`.
- Fewer than 30 sessions → "insufficient data", no verdict → Task 9 second fixture.

**Regression guards:**
- README count, rows and header → `tests/readme-skills.bats`.
- Name equals directory, no duplicate names → `tests/skills-lint.bats`, `./scripts/lint-skills.sh`.
- Bash and Python parsers agree on real skill names → `index: agrees with the bash parser`.

**Verification commands:**
- Unit: `bats tests/skill-census.bats tests/debrief-prune-skills.bats`, expected: all pass
- Whole suite: `./tests/run.sh`, expected: all pass
- Lint: `./scripts/lint-skills.sh`, expected: clean
- Real-tree smoke: `python3 -I scripts/skill-census/skill_overlap.py pairs . | head`, expected: ranked pairs

**Acceptance criteria (from the request):**
- [ ] A debrief skill exists that routes lessons to skill, rule, memory, script or hook → Task 6, Task 9
- [ ] A skill-pruning capability exists that uses evidence, not guesses → Tasks 3, 4, 5, 9
- [ ] Nothing is changed without approval → threat table, Task 9 grading
- [ ] No recurring cost added → assumptions, Out list

---

## Engineering review notes

- **Scope challenge:** scope accepted as-is. Two skills, three small stdlib tools, no scheduler, no new dependencies.
- **Architecture, one issue (resolved, D1):** the usage counter would have been a second parser for Claude Code transcripts, next to `evals/_lib/mine-agent-mistakes.py`. Resolution: extract `scripts/lib/transcripts.py` and have both tools use it (Task 4, Step 0). The miner's bats tests guard the refactor.
- **Code quality, test review, performance:** no further findings. Fixtures, the secret-never-printed test and the 30-session deletion gate already cover the risky paths.
- **Critical gaps:** none.
- **Outside voice:** unavailable. Codex was approved for one call, but gstack stopped before sending anything: the Azure endpoint has no model id configured (`gstack-config set model_frontier_openai <model-id>`). No Codex call was made and nothing was billed. Missing coverage, not a clean review.
- **NOT in scope:** twice-daily autonomous sweep; cross-harness delegation; auto-deleting skills. Each costs money or removes user work without review.
- **What already exists and is reused:** `scripts/skill-context-budget.sh`, the lint and README bats checks, the `PACK_CODING_REPO` roster, the transcript walk in the miner (now shared).

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | Codex | Independent 2nd opinion | 1 | unavailable | model id not configured for Azure |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | CLEAR | 1 issue, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

**OUTSIDE COVERAGE:** Codex, plan review, unavailable (model not configured), no findings.
**VERDICT:** ENG CLEARED, ready to implement.

NO UNRESOLVED DECISIONS
