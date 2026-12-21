#!/usr/bin/env bats
# Repository hygiene: .gitignore has no duplicate entries and ignores generated
# eval artifacts without shadowing any tracked file; the root carries no
# one-off QA note; finished plan and PREREG records are tracked.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test ".gitignore has no duplicate non-comment lines" {
  dupes="$(grep -vE '^[[:space:]]*(#|$)' "$REPO_ROOT/.gitignore" | sort | uniq -d)"
  [ -z "$dupes" ] || { echo "duplicate .gitignore lines: $dupes"; return 1; }
}

@test "generated eval artifacts are ignored" {
  cd "$REPO_ROOT"
  for p in \
    evals/bro-KEY/sheets-map.json \
    evals/da-KEY/calibration-pack-vs-fd.jsonl \
    evals/da-KEY/judgemap.json \
    evals/da-KEY/owner-picks-pack-vs-fd.json \
    evals/re-KEY/sheet-map.json \
    evals/ra-rb/judge-out/x.txt \
    evals/ra-rb/judge-prompts/x.txt \
    evals/ra-rb/repromap.json \
    evals/rc/vout/x.txt \
    evals/rc/vprompts/x.txt; do
    git check-ignore -q "$p" || { echo "not ignored: $p"; return 1; }
  done
}

@test "no tracked file is shadowed by an ignore pattern" {
  cd "$REPO_ROOT"
  shadowed="$(git ls-files -c -i --exclude-standard)"
  [ -z "$shadowed" ] || { echo "tracked but ignored: $shadowed"; return 1; }
}

@test "root one-off QA notes are not carried in the tree" {
  [ ! -e "$REPO_ROOT/qa.md" ] || false
}

@test "the three completed plan docs and the design preregistration are tracked" {
  cd "$REPO_ROOT"
  for f in \
    docs/superpowers/plans/2026-11-18-debrief-and-skill-pruning.md \
    docs/superpowers/plans/2026-11-19-suite-stamp-gate.md \
    docs/superpowers/plans/2026-12-06-markdown-ticket-board.md \
    evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md; do
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 || { echo "not tracked: $f"; return 1; }
  done
}
