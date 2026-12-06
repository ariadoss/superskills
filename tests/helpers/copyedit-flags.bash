# Shared bats helpers for the copyedit flag tests (load helpers/copyedit-flags).

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
  CLI="$TK/copyedit.py"
}

# py <script>: python with the toolkit importable; `found(text)` lists
# (rule_id, line, text) for every flag in text; `only(rule, text)` lists
# (line, text) for one rule.
py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
import flags, masking, copyedit, ledger
def found(text):
    return [(f.rule_id, f.line, f.text) for f in flags.find_flags(text)]
def only(rule, text):
    return [(l, t) for r, l, t in found(text) if r == rule]
$1"; }
