#!/usr/bin/env bats
# Contract pins for the vendored Strix knowledge library (vendor/strix-knowledge)
# that skills/pentest Mode 1 reads as technique playbooks. These files are
# reference material for THIS session's model — never executed, and Strix is
# never installed. Every test here guards a fact Mode 1's tier->playbook map
# relies on; a refresh (scripts/sync-strix-knowledge.sh) that drops a mapped
# playbook, lets runtime code leak into the snapshot, or desyncs the index must
# fail here before it reaches a user's hunt.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  VENDOR="$REPO_ROOT/vendor/strix-knowledge"
  SKILL="$REPO_ROOT/skills/pentest/SKILL.md"
  FAKE="$BATS_TEST_TMPDIR/repo"
}

@test "the vendor snapshot exists with provenance and a pinned upstream revision" {
  [ -f "$VENDOR/UPSTREAM" ] || { echo "missing vendor/strix-knowledge/UPSTREAM"; return 1; }
  [ -f "$VENDOR/LICENSE" ] || { echo "missing vendor/strix-knowledge/LICENSE (Apache-2.0)"; return 1; }
  grep -qF 'https://github.com/usestrix/strix' "$VENDOR/UPSTREAM" || false
  grep -qF 'v1.8.0' "$VENDOR/UPSTREAM" || false
  grep -qF 'eb4e683eaa78e3f1d747b231a8253125f3c132a9' "$VENDOR/UPSTREAM" || false
  grep -qi 'Apache-2.0' "$VENDOR/UPSTREAM" || false
  # Refreshes are deliberate, never automatic — the pin is the point.
  grep -qF 'never auto' "$VENDOR/UPSTREAM" || false
}

@test "the LICENSE is the Apache 2.0 text" {
  grep -qF 'Apache License' "$VENDOR/LICENSE" || false
  grep -qF 'Version 2.0' "$VENDOR/LICENSE" || false
}

@test "KNOWLEDGE ONLY: no runtime code leaked into the snapshot" {
  # The whole safety story is that nothing here is executable. A refresh that
  # copies a .py (or any non-markdown) beside the playbooks breaks that and
  # must fail loudly. Only markdown lives under skills/.
  local leak
  leak="$(find "$VENDOR/skills" -type f ! -name '*.md' | head -1 || true)"
  [ -z "$leak" ] || { echo "non-markdown leaked: $leak"; return 1; }
  # Nothing executable anywhere in the vendored tree.
  local x
  x="$(find "$VENDOR" -type f -perm -u+x | head -1 || true)"
  [ -z "$x" ] || { echo "executable file in a read-only knowledge tree: $x"; return 1; }
}

@test "every playbook Mode 1's tier map names by path exists" {
  # If any of these move or are renamed upstream, the SKILL.md map points at a
  # missing file — catch it here, not mid-hunt.
  local v f
  for f in \
    vulnerabilities/sql_injection vulnerabilities/nosql_injection \
    vulnerabilities/query_language_injection vulnerabilities/rce \
    vulnerabilities/ssti vulnerabilities/argument_injection \
    vulnerabilities/header_injection vulnerabilities/http_request_smuggling \
    vulnerabilities/xss vulnerabilities/authentication_jwt vulnerabilities/idor \
    vulnerabilities/broken_function_level_authorization \
    vulnerabilities/mass_assignment vulnerabilities/csrf \
    vulnerabilities/weak_password_detection vulnerabilities/information_disclosure \
    vulnerabilities/insecure_deserialization vulnerabilities/ssrf \
    vulnerabilities/path_traversal_lfi_rfi vulnerabilities/open_redirect \
    vulnerabilities/xxe vulnerabilities/insecure_file_uploads \
    vulnerabilities/business_logic vulnerabilities/race_conditions \
    vulnerabilities/prototype_pollution vulnerabilities/semantic_confusion \
    vulnerabilities/subdomain_takeover vulnerabilities/browser_security \
    vulnerabilities/llm_prompt_injection vulnerabilities/agentic_system_security \
    custom/dependency_cve_scanning custom/npx_confusion custom/source_aware_sast \
    analysis/counterevidence analysis/source_aware_discovery \
    analysis/severity_calibration analysis/fix_verification ; do
    [ -f "$VENDOR/skills/$f.md" ] || { echo "mapped playbook missing: skills/$f.md"; return 1; }
  done
}

@test "INDEX.md is in sync: one bullet per vendored playbook" {
  [ -f "$VENDOR/INDEX.md" ] || { echo "missing INDEX.md"; return 1; }
  local md bullets
  md="$(find "$VENDOR/skills" -name '*.md' | wc -l | tr -d ' ')"
  bullets="$(grep -c '^- ' "$VENDOR/INDEX.md")"
  [ "$md" = "$bullets" ] || { echo "INDEX.md lists $bullets playbooks but $md exist on disk — regenerate via sync-strix-knowledge.sh"; return 1; }
}

@test "skills/pentest Mode 1 actually wires the library in" {
  # The vendored tree is dead weight unless the skill reads it. Pin the wiring:
  # the lead-in, a tier pointer, and the verification rubric must all reference it.
  grep -qF 'vendor/strix-knowledge/' "$SKILL" || false
  grep -qF 'INDEX.md' "$SKILL" || false
  grep -qF 'counterevidence.md' "$SKILL" || false
  grep -qF 'fix_verification.md' "$SKILL" || false
}

# The generator is the only author of UPSTREAM and INDEX.md. --regenerate
# rewrites both from the vendored tree without a network clone, so running it
# on a copy and comparing proves the committed files are exactly its output.
regen_copy() {
  mkdir -p "$FAKE/scripts" "$FAKE/vendor"
  cp "$REPO_ROOT/scripts/sync-strix-knowledge.sh" "$FAKE/scripts/"
  cp -R "$VENDOR" "$FAKE/vendor/strix-knowledge"
  bash "$FAKE/scripts/sync-strix-knowledge.sh" --regenerate
}

@test "UPSTREAM and INDEX.md are exactly what the generator writes" {
  run regen_copy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$VENDOR/UPSTREAM" "$FAKE/vendor/strix-knowledge/UPSTREAM" || { diff "$VENDOR/UPSTREAM" "$FAKE/vendor/strix-knowledge/UPSTREAM"; return 1; }
  cmp "$VENDOR/INDEX.md" "$FAKE/vendor/strix-knowledge/INDEX.md" || { diff "$VENDOR/INDEX.md" "$FAKE/vendor/strix-knowledge/INDEX.md"; return 1; }
}

@test "the counts separate per-class playbooks from orchestration docs" {
  # Orchestration docs: the top-level README plus scan_modes/ and coordination/.
  local total orch play
  total="$(find "$VENDOR/skills" -name '*.md' | wc -l | tr -d ' ')"
  orch="$( { find "$VENDOR/skills" -maxdepth 1 -name '*.md'; find "$VENDOR/skills/scan_modes" "$VENDOR/skills/coordination" -name '*.md'; } | wc -l | tr -d ' ')"
  play=$((total - orch))
  tr '\n' ' ' < "$VENDOR/UPSTREAM" | tr -s ' ' | grep -qF "$play technique playbooks plus $orch orchestration docs" || { echo "UPSTREAM lacks '$play technique playbooks plus $orch orchestration docs'"; return 1; }
  tr '\n' ' ' < "$VENDOR/INDEX.md" | tr -s ' ' | grep -qF "$play technique playbooks plus $orch orchestration docs" || { echo "INDEX.md lacks the split counts"; return 1; }
}

@test "--regenerate leaves the vendored knowledge files untouched" {
  run regen_copy
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  diff -r "$VENDOR/skills" "$FAKE/vendor/strix-knowledge/skills"
  cmp "$VENDOR/LICENSE" "$FAKE/vendor/strix-knowledge/LICENSE"
}
