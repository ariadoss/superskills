#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/humanize_link.py: the one shim through which
# /copyedit reaches the humanize toolkit.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
  HTK="$REPO_ROOT/skills/humanize/toolkit"
  NAMES="mask_literals unmask_literals code_lines read_prose write_prose fix_text"
}

@test "all six names import from the repo path and are callable" {
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link as h
for n in sys.argv[2:]:
    assert callable(getattr(h, n)), n
masked, spans = h.mask_literals("a `code` b")
assert h.unmask_literals(masked, spans) == "a `code` b"
assert "`code`" not in masked
' "$TK" $NAMES
  [ "$status" -eq 0 ]
}

@test "the sibling humanize toolkit is the source when it is present" {
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link as h
assert h.SOURCE == "sibling", h.SOURCE
' "$TK"
  [ "$status" -eq 0 ]
}

@test "import works through a symlinked copy of skills/copyedit (simulated install)" {
  mkdir -p "$BATS_TEST_TMPDIR/skills"
  ln -s "$REPO_ROOT/skills/copyedit" "$BATS_TEST_TMPDIR/skills/copyedit"
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link as h
assert h.SOURCE == "sibling", h.SOURCE
assert h.fix_text("plain text") == "plain text"
' "$BATS_TEST_TMPDIR/skills/copyedit/toolkit"
  [ "$status" -eq 0 ]
}

@test "falls back to an installed humanize_toolkit when the sibling is absent" {
  # A copy of the shim alone, with no skills/humanize next to it.
  mkdir -p "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit" "$BATS_TEST_TMPDIR/site/humanize_toolkit"
  cp "$TK/humanize_link.py" "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit/"
  S="$BATS_TEST_TMPDIR/site/humanize_toolkit"
  : > "$S/__init__.py"
  printf 'def mask_literals(t):\n    return ("stub", [])\ndef unmask_literals(t, s):\n    return t\ndef code_lines(l):\n    return []\n' > "$S/mla_format.py"
  printf 'def read_prose(p):\n    return ""\ndef write_prose(p, t):\n    return None\n' > "$S/textio.py"
  printf 'def fix_text(t):\n    return "stub-fixed"\n' > "$S/emdash_fix.py"
  run env PYTHONPATH="$BATS_TEST_TMPDIR/site" python3 -B -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link as h
assert h.SOURCE == "package", h.SOURCE
assert h.fix_text("x") == "stub-fixed"
assert h.mask_literals("x") == ("stub", [])
' "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit"
  [ "$status" -eq 0 ]
}

@test "with no sibling and no package the import fails with a clear message" {
  mkdir -p "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit"
  cp "$TK/humanize_link.py" "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit/"
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link
' "$BATS_TEST_TMPDIR/lone/skills/copyedit/toolkit"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q "humanize" || false
}

@test "humanize still defines every public name the shim needs (breaks loudly on rename)" {
  for pair in mla_format:mask_literals mla_format:unmask_literals mla_format:code_lines textio:read_prose textio:write_prose emdash_fix:fix_text; do
    mod="${pair%%:*}"; name="${pair##*:}"
    grep -qE "^def $name\(" "$HTK/$mod.py" || { echo "humanize $mod.py lost def $name"; return 1; }
  done
}

@test "the shim's own exported list matches the six names" {
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
import humanize_link as h
assert sorted(h.__all__) == sorted(sys.argv[2:]), h.__all__
' "$TK" $NAMES
  [ "$status" -eq 0 ]
}

@test "importing the shim leaves sys.path untouched" {
  run python3 -B -I -c '
import sys
sys.path.insert(0, sys.argv[1])
before = list(sys.path)
import humanize_link
assert sys.path == before, sys.path
' "$TK"
  [ "$status" -eq 0 ]
}

@test "copyedit toolkit imports only stdlib plus humanize_link" {
  # Every import in skills/copyedit/toolkit must be stdlib, a sibling module of
  # the toolkit, or humanize_link (the single cross-skill import).
  mods="$(ls "$TK"/*.py | xargs -n1 basename | sed 's/\.py$//' | paste -sd'|' -)"
  run bash -c "grep -hE '^[[:space:]]*(import|from) ' '$TK'/*.py | sed -E 's/^[[:space:]]+//' \
    | grep -vE '^(import|from) (re|sys|json|os|argparse|collections|pathlib|__future__|typing|unicodedata|itertools|functools|textwrap|string|tempfile|shutil|bisect|importlib|importlib\.util|difflib|dataclasses|hashlib|$mods)([. ]|\$)' \
    | grep -vE '^from \.' || true"
  [ -z "$output" ] || { echo "non-stdlib imports: $output"; return 1; }
}

@test "no other copyedit module imports humanize directly" {
  run bash -c "grep -lE '^[[:space:]]*(import|from) +(humanize_toolkit|mla_format|textio|emdash_fix)' '$TK'/*.py | grep -v humanize_link.py || true"
  [ -z "$output" ] || { echo "direct humanize imports in: $output"; return 1; }
}

@test "copyedit.py without the humanize toolkit exits 1 with one clean line, no traceback" {
  mkdir -p "$BATS_TEST_TMPDIR/lone2/skills/copyedit"
  cp -R "$TK" "$BATS_TEST_TMPDIR/lone2/skills/copyedit/"
  printf 'The the cat.\n' > "$BATS_TEST_TMPDIR/x.md"
  run python3 -B -I "$BATS_TEST_TMPDIR/lone2/skills/copyedit/toolkit/copyedit.py" --stdout "$BATS_TEST_TMPDIR/x.md"
  [ "$status" -eq 1 ]
  [[ "$output" == "copyedit.py: "*"humanize"* ]] || false
  [[ "$output" != *"Traceback"* ]] || false
}
