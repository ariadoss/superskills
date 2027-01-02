#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/scripts/lib/skills-lib.sh"
  export SS_PACKS=coding
  export SS_PACKS_CONF="$BATS_TEST_TMPDIR/packs.conf"
  FIX="$BATS_TEST_TMPDIR/fixture"
  mkdir -p "$FIX"
}

@test "the write-plan chain member plan-eng-review is pinned on the repo roster by name" {
  # gstack 1.97 stopped registering /plan-eng-review, so superskills ships the
  # entry point itself (skills/plan-eng-review). /write-plan points at it, so the
  # default coding install is broken without it.
  case " $PACK_CODING_REPO " in
    *" plan-eng-review "*) : ;;
    *) false ;;
  esac
  SS_PACKS=coding
  skill_selected plan-eng-review core
  SS_PACKS=all
  skill_selected plan-eng-review core
}

@test "the quota-resilience companion handoff is pinned on the repo roster by name" {
  # /handoff shipped in skills/ and the README/COMMANDS tables documented it,
  # but only this roster decides that ./setup links it — it sat in the tree
  # unlinked (and prunable as deselected) until it joined the roster. Named
  # pin, not just loop coverage: removing it from the roster must fail THIS
  # test.
  case " $PACK_CODING_REPO " in
    *" handoff "*) : ;;
    *) false ;;
  esac
  SS_PACKS=coding
  skill_selected handoff core
  SS_PACKS=design
  skill_selected handoff core
}

@test "coding selects exactly the requested names" {
  local name count=0
  # Iterate the rosters themselves so the test cannot drift from the constants:
  # every name must select from the coding pack, and every gstack-slice name
  # must be claimable from the gstack tree (the whitelist branch).
  for name in $PACK_CODING; do
    skill_selected "$name" coding || false
    count=$((count + 1))
  done
  for name in $PACK_CODING_GSTACK; do
    skill_selected "$name" gstack || false
  done
  [ "$count" -eq 49 ] || false
  run skill_selected tapestry core
  [ "$status" -eq 1 ] || false
  run skill_selected retro gstack
  [ "$status" -eq 1 ] || false
  run skill_selected tdd marketing
  [ "$status" -eq 1 ] || false
}

@test "non-roster gstack skills select only under the gstack pack" {
  SS_PACKS=coding
  run skill_selected retro gstack
  [ "$status" -eq 1 ] || false
  SS_PACKS=coding,gstack
  skill_selected retro gstack
  SS_PACKS=all
  skill_selected retro gstack
}

@test "a repo-roster name is NOT claimable from gstack (upstream cannot shadow the repo)" {
  SS_PACKS=coding
  run skill_selected verify gstack
  [ "$status" -eq 1 ] || false
  SS_PACKS=all
  run skill_selected verify gstack
  [ "$status" -eq 1 ] || false
  SS_PACKS=coding,gstack
  run skill_selected verify gstack
  [ "$status" -eq 1 ] || false
  skill_selected verify core
  skill_selected review gstack
}

@test "the coding roster is unconditional: no pack list excludes or re-includes it" {
  # Contract (see skill_selected): coding is the always-on base. A non-coding
  # selection still selects roster names from the trees it walks, and listing
  # coding is decorative.
  SS_PACKS=design
  skill_selected tdd core
  run skill_selected tapestry core
  [ "$status" -eq 1 ] || false
}

@test "security/data/web skills are unconditional under coding; content/startup stay opt-in" {
  # The security, database and web skills are part of the default workflow —
  # most builds are web apps, and demoting them behind an opt-in would
  # quietly disarm /qa-full's domain checks for a default install. content
  # and startup are the genuinely optional add-ons (plus the slot where a
  # future desktop/mobile pack lands); legacy core (and all) still select
  # the whole skills/ tree.
  SS_PACKS=coding
  skill_selected defense core
  skill_selected pentest core
  skill_selected dbmap core
  skill_selected db-optimize core
  skill_selected web-perf core
  skill_selected a11y core
  run skill_selected tapestry core
  [ "$status" -eq 1 ] || false
  run skill_selected validate-idea core
  [ "$status" -eq 1 ] || false
  SS_PACKS=coding,content
  skill_selected tapestry core
  run skill_selected content-writer core
  [ "$status" -eq 0 ] || false
  run skill_selected validate-idea core
  [ "$status" -eq 1 ] || false
  SS_PACKS=startup
  skill_selected validate-idea core
  run skill_selected tapestry core
  [ "$status" -eq 1 ] || false
  SS_PACKS=core
  skill_selected tapestry core
  skill_selected validate-idea core
  SS_PACKS=all
  skill_selected defense core
  skill_selected tapestry core
}

@test "packs_load heals selections naming the packs absorbed into coding" {
  # security/data/web were absorbed in 2.45.0; a persisted selection that
  # still names them must load (not die in packs_validate) with the dead
  # names dropped, and an emptied list falls back to coding.
  printf 'packs=coding,security,data,web\n' > "$SS_PACKS_CONF"
  SS_PACKS=""
  packs_load
  [ "$SS_PACKS" = "coding" ] || false
  printf 'packs=security,web,content\n' > "$SS_PACKS_CONF"
  SS_PACKS=""
  packs_load
  [ "$SS_PACKS" = "content" ] || false
  printf 'packs=all\n' > "$SS_PACKS_CONF"
  SS_PACKS=""
  packs_load
  [ "$SS_PACKS" = "all" ] || false
}

@test "packs_validate names the absorption for security/data/web inputs" {
  run packs_validate "coding,security"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"absorbed into coding"* ]] || false
  run packs_validate "coding,data"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"absorbed into coding"* ]] || false
  run packs_validate "coding,web"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"absorbed into coding"* ]] || false
  run packs_validate "coding,content,startup"
  [ "$status" -eq 0 ] || false
}

@test "every skills/ tree skill is categorized under exactly one pack" {
  # The three constants are the single categorization of the skills/ tree (the
  # "handoff incident" class of bug: a skill in the tree that no pack claims
  # silently never links). Every frontmatter name must be claimed exactly
  # once — a duplicate across constants would make membership ambiguous, a
  # missing entry leaves the skill unselectable outside core/all.
  local names union dup
  names="$(find "$REPO_ROOT/skills" -mindepth 1 -maxdepth 1 -type d ! -name node_modules \
    -exec sh -c 'sed -n "2,/^---\$/s/^name:[[:space:]]*//p" "$1/SKILL.md"' _ {} \; | sed 's/[[:space:]]*$//' | sort)"
  union="$(printf '%s\n' $PACK_CODING_REPO $PACK_CONTENT $PACK_STARTUP | sort)"
  dup="$(printf '%s\n' $PACK_CODING_REPO $PACK_CONTENT $PACK_STARTUP | sort | uniq -d)"
  [ -z "$dup" ] || false
  [ "$union" = "$names" ] || false
}

@test "gstack_pack_action ensures only when the gstack pack is selected" {
  SS_PACKS=coding,gstack
  [ "$(gstack_pack_action)" = "ensure" ] || false
  SS_PACKS=coding
  [ "$(gstack_pack_action)" = "skip" ] || false
  SS_PACKS=all
  [ "$(gstack_pack_action)" = "ensure" ] || false
}

@test "mengto_pack_action ensures only when mengto is named, never for all" {
  SS_PACKS=coding,mengto
  [ "$(mengto_pack_action)" = "ensure" ] || false
  SS_PACKS=all,mengto
  [ "$(mengto_pack_action)" = "ensure" ] || false
  SS_PACKS=coding
  [ "$(mengto_pack_action)" = "skip" ] || false
  SS_PACKS=all
  [ "$(mengto_pack_action)" = "skip" ] || false
}

@test "packs_validate accepts mengto, and collapsing to all keeps it" {
  run packs_validate "coding,mengto"
  [ "$status" -eq 0 ] || false
  packs_save "coding,mengto,all"
  grep -q '^packs=all,mengto$' "$SS_PACKS_CONF" || false
}

@test "fundraising commands install only with the fundraising pack or all" {
  SS_PACKS=coding
  run skill_selected create-pitch-deck fundraising
  [ "$status" -eq 1 ]
  run skill_selected review-pitch-deck fundraising
  [ "$status" -eq 1 ]
  SS_PACKS=fundraising
  skill_selected create-pitch-deck fundraising
  skill_selected review-pitch-deck fundraising
  SS_PACKS=core
  run skill_selected create-pitch-deck fundraising
  [ "$status" -eq 1 ]
  SS_PACKS=all
  skill_selected review-pitch-deck fundraising
  run packs_validate fundraising
  [ "$status" -eq 0 ]
}

@test "fundraising tree is listed only when selected and its installed link is pruned when deselected" {
  local fund="$FIX/fundraising-skills" links="$FIX/installed"
  mkdir -p "$fund/create-pitch-deck" "$links"
  printf -- '---\nname: create-pitch-deck\ndescription: test\n---\n' > "$fund/create-pitch-deck/SKILL.md"
  SS_PACKS=coding
  run selected_source_paths "$FIX/skills" "$FIX/design-skills" "$FIX/marketing-skills" "$fund"
  [ "$output" = "" ]
  SS_PACKS=fundraising
  run selected_source_paths "$FIX/skills" "$FIX/design-skills" "$FIX/marketing-skills" "$fund"
  [ "$output" = "$fund/create-pitch-deck/SKILL.md" ]
  ln -s "$fund/create-pitch-deck" "$links/create-pitch-deck"
  SS_PACKS=coding
  run prune_deselected_skills "$links" "$FIX"
  [ "$status" -eq 0 ]
  [ ! -e "$links/create-pitch-deck" ]
}

@test "pack selection includes coding plus only requested categories" {
  SS_PACKS=coding,design,media
  skill_selected tdd core
  skill_selected typography design
  skill_selected video-editing media
  run skill_selected copywriting marketing
  [ "$status" -eq 1 ] || false
  SS_PACKS=coding,core,gstack
  skill_selected tapestry core
  skill_selected review gstack
  run skill_selected typography design
  [ "$status" -eq 1 ] || false
  SS_PACKS=all
  skill_selected copywriting marketing
}

@test "packs_save and packs_load round-trip the comma list as plain data" {
  run packs_save "coding,design"
  [ "$status" -eq 0 ] || false
  grep -q '^packs=coding,design$' "$SS_PACKS_CONF" || false
  run bash -c "set -e; source '$REPO_ROOT/scripts/lib/skills-lib.sh'; SS_PACKS_CONF='$SS_PACKS_CONF'; packs_load; printf '%s' \"\$SS_PACKS\""
  [ "$output" = "coding,design" ] || false
  # A junk line must not reset the selection (parsed, never sourced).
  printf '# a note\npack=coding\npacks=coding,design\n' >> "$SS_PACKS_CONF"
  SS_PACKS=""
  SS_PACKS_CONF="$SS_PACKS_CONF"
  packs_load
  [ "$SS_PACKS" = "coding,design" ] || false
}

@test "packs_load defaults to coding when conf is absent and survives a missing file" {
  SS_PACKS_CONF="$BATS_TEST_TMPDIR/absent.conf" packs_load
  [ "$SS_PACKS" = "coding" ] || false
}

@test "packs_category_of resolves by string equality, never glob-matching" {
  run packs_category_of '*'
  [ "$status" -eq 1 ] || false
  run packs_category_of 'defen*'
  [ "$status" -eq 1 ] || false
}

@test "packs_validate rejects unknown, empty and duplicate-empty lists before any mutation" {
  run packs_validate "coding,bogus"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"invalid pack: bogus"* ]] || false
  run packs_validate ""
  [ "$status" -eq 1 ] || false
  run packs_validate "coding,,design"
  [ "$status" -eq 1 ] || false
  run packs_validate "coding,design"
  [ "$status" -eq 0 ] || false
}

@test "packs_save collapses any selection containing all to exactly all" {
  packs_save "coding,marketing,all"
  grep -q '^packs=all$' "$SS_PACKS_CONF" || false
}

@test "selected_source_paths resolves only selected skills' SKILL.md paths, read-only" {
  mkdir -p "$FIX/skills/tdd" "$FIX/skills/tapestry" "$FIX/design-skills/typography"
  printf '%s\n' '---' 'name: tdd' '---' 'body' > "$FIX/skills/tdd/SKILL.md"
  printf '%s\n' '---' 'name: tapestry' '---' 'body' > "$FIX/skills/tapestry/SKILL.md"
  printf '%s\n' '---' 'name: typography' '---' 'body' > "$FIX/design-skills/typography/SKILL.md"
  run selected_source_paths "$FIX/skills" "$FIX/design-skills" ""
  [ "$status" -eq 0 ] || false
  [ "$(printf '%s\n' "$output" | grep -c 'skills/tdd/SKILL.md')" -eq 1 ] || false
  [[ "$output" != *"tapestry"* ]] || false
  [[ "$output" != *"typography"* ]] || false
  SS_PACKS=all
  run selected_source_paths "$FIX/skills" "$FIX/design-skills" ""
  [[ "$output" == *"tapestry"* ]] || false
  [[ "$output" == *"typography"* ]] || false
}

@test "remove_owned_skill removes only our deselected symlinked skill dir and its links" {
  SRC="$FIX/src"; TGT="$FIX/dst"
  mkdir -p "$SRC/gone-skill" "$SRC/keep-skill" "$SRC/foreign-skill"
  printf '%s\n' '---' 'name: gone-skill' '---' > "$SRC/gone-skill/SKILL.md"
  printf '%s\n' 'ref' > "$SRC/gone-skill/extra.md"
  printf '%s\n' '---' 'name: keep-skill' '---' > "$SRC/keep-skill/SKILL.md"
  printf '%s\n' '---' 'name: foreign-skill' '---' > "$SRC/foreign-skill/SKILL.md"
  link_skill_into "$TGT" "$SRC/gone-skill/SKILL.md" "gone-skill" >/dev/null
  link_skill_into "$TGT" "$SRC/keep-skill/SKILL.md" "keep-skill" >/dev/null
  mkdir -p "$TGT/foreign-skill"
  printf '%s\n' 'user file' > "$TGT/foreign-skill/SKILL.md"
  SS_OWNED_SRC="$SRC" run remove_owned_skill "$TGT/foreign-skill" "$TGT/gone-skill"
  [ "$status" -eq 0 ] || false
  [ ! -e "$TGT/gone-skill" ] || false
  [ -f "$TGT/foreign-skill/SKILL.md" ] || false
  [ -d "$TGT/keep-skill" ] || false
  [ -L "$TGT/keep-skill/SKILL.md" ] || false
}

@test "remove_owned_skill owns the directory symlinks our own linker creates" {
  SRC="$FIX/src4"; TGT="$FIX/tgt4"; OUT="$FIX/outside-tree"
  mkdir -p "$SRC/skill-with-dirs/references" "$OUT"
  printf '%s\n' '---' 'name: skill-with-dirs' '---' > "$SRC/skill-with-dirs/SKILL.md"
  printf 'x\n' > "$SRC/skill-with-dirs/references/api.md"
  link_skill_into "$TGT" "$SRC/skill-with-dirs/SKILL.md" "skill-with-dirs" >/dev/null
  # A dir-symlink pointing OUTSIDE the source root is never ours.
  mkdir -p "$TGT/mixed" && ln -s "$SRC/skill-with-dirs/SKILL.md" "$TGT/mixed/SKILL.md" \
    && ln -s "$OUT" "$TGT/mixed/references"
  SS_OWNED_SRC="$SRC" run remove_owned_skill "$TGT/skill-with-dirs" "$TGT/mixed"
  [ "$status" -eq 0 ] || false
  [ ! -e "$TGT/skill-with-dirs" ] || false
  [ -L "$TGT/mixed/references" ] || false
}

@test "remove_owned_skill never touches a dir holding a regular file, foreign link, link-dir or traversal" {
  SRC="$FIX/src"; TGT="$FIX/dst2"; mkdir -p "$SRC/real"
  mkdir -p "$TGT/has-regular" "$TGT/has-foreign" "$TGT/has-linkdir" "$TGT/has-traversal"
  printf '%s\n' 'regular' > "$TGT/has-regular/SKILL.md"
  ln -s /etc/hostname "$TGT/has-foreign/SKILL.md"
  mkdir -p "$FIX/other-tree"
  ln -s "$FIX/other-tree" "$TGT/has-linkdir/SKILL.md"
  ln -s "$SRC/real/../../etc/hostname" "$TGT/has-traversal/SKILL.md"
  SS_OWNED_SRC="$SRC" run remove_owned_skill "$TGT/has-regular" "$TGT/has-foreign" "$TGT/has-linkdir" "$TGT/has-traversal"
  [ "$status" -eq 0 ] || false
  [ -f "$TGT/has-regular/SKILL.md" ] || false
  [ -L "$TGT/has-foreign/SKILL.md" ] || false
  [ -L "$TGT/has-linkdir/SKILL.md" ] || false
  [ -L "$TGT/has-traversal/SKILL.md" ] || false
  [ -d "$TGT/has-regular" ] || false
}

@test "prune_deselected_skills removes deselected owned installs, keeps selected and foreign" {
  SRC="$FIX/src"; TGT="$FIX/tgt"
  mkdir -p "$SRC/skills/tdd" "$SRC/skills/tapestry" "$SRC/design-skills/typography"
  printf '%s\n' '---' 'name: tdd' '---' > "$SRC/skills/tdd/SKILL.md"
  printf '%s\n' '---' 'name: tapestry' '---' > "$SRC/skills/tapestry/SKILL.md"
  printf '%s\n' '---' 'name: typography' '---' > "$SRC/design-skills/typography/SKILL.md"
  link_skill_into "$TGT" "$SRC/skills/tdd/SKILL.md" "tdd" >/dev/null
  link_skill_into "$TGT" "$SRC/skills/tapestry/SKILL.md" "tapestry" >/dev/null
  link_skill_into "$TGT" "$SRC/design-skills/typography/SKILL.md" "typography" >/dev/null
  mkdir -p "$TGT/gstack" && ln -s /etc/hostname "$TGT/gstack/SKILL.md"
  run prune_deselected_skills "$TGT" "$SRC"
  [ "$status" -eq 0 ] || false
  [ ! -e "$TGT/tapestry" ] || false
  [ ! -e "$TGT/typography" ] || false
  [ -L "$TGT/tdd/SKILL.md" ] || false
  [ -d "$TGT/gstack" ] || false
  SS_PACKS=all
  link_skill_into "$TGT" "$SRC/skills/tapestry/SKILL.md" "tapestry" >/dev/null
  run prune_deselected_skills "$TGT" "$SRC"
  [ -L "$TGT/tapestry/SKILL.md" ] || false
}

@test "prune_deselected_skills maps the marketing media subtree onto the media pack" {
  SRC="$FIX/src2"; TGT="$FIX/tgt2"
  mkdir -p "$SRC/marketing-skills/content/video-editing"
  printf '%s\n' '---' 'name: video-editing' '---' > "$SRC/marketing-skills/content/video-editing/SKILL.md"
  link_skill_into "$TGT" "$SRC/marketing-skills/content/video-editing/SKILL.md" "video-editing" >/dev/null
  SS_PACKS=coding,marketing
  run prune_deselected_skills "$TGT" "$SRC"
  [ "$status" -eq 0 ] || false
  [ ! -e "$TGT/video-editing" ] || false
  SS_PACKS=coding,marketing,media
  link_skill_into "$TGT" "$SRC/marketing-skills/content/video-editing/SKILL.md" "video-editing" >/dev/null
  run prune_deselected_skills "$TGT" "$SRC"
  [ -L "$TGT/video-editing/SKILL.md" ] || false
}

@test "prune_dangling_links cleans gstack-sourced links, even after the clone is deleted" {
  GS="$FIX/gstack-clone2"; TGT="$FIX/tgt6"
  mkdir -p "$GS/review"
  printf '%s\n' '---' 'name: review' '---' > "$GS/review/SKILL.md"
  link_skill_into "$TGT" "$GS/review/SKILL.md" "review" 0 >/dev/null
  # Upstream removes the skill: the link dangles and must go.
  rm "$GS/review/SKILL.md"
  run prune_dangling_links "$TGT" "$GS"
  [ ! -e "$TGT/review" ] || false
  # The whole clone deleted: every remaining gstack link dangles and must go.
  link_skill_into "$TGT" "$GS/review/SKILL.md" "review" 0 >/dev/null 2>&1 || true
  mkdir -p "$GS/review" && printf '%s\n' '---' 'name: review' '---' > "$GS/review/SKILL.md"
  rm -rf "$GS"
  run prune_dangling_links "$TGT" "$GS"
  [ ! -e "$TGT/review" ] || false
}

@test "prune_deselected_skills leaves dangling links to prune_dangling_links and never aborts" {
  SRC="$FIX/src3"; TGT="$FIX/tgt3"
  mkdir -p "$SRC/skills/tdd"
  printf '%s\n' '---' 'name: tdd' '---' > "$SRC/skills/tdd/SKILL.md"
  link_skill_into "$TGT" "$SRC/skills/tdd/SKILL.md" "tdd" >/dev/null
  mkdir -p "$TGT/gone" && ln -s "$SRC/skills/renamed-away/SKILL.md" "$TGT/gone/SKILL.md"
  run prune_deselected_skills "$TGT" "$SRC"
  [ "$status" -eq 0 ] || false
  [ -L "$TGT/gone/SKILL.md" ] || false
  [ -L "$TGT/tdd/SKILL.md" ] || false
}

@test "prune_deselected_skills with fixed_category gstack prunes non-roster links, keeps roster and the clone itself" {
  GS="$FIX/gstack-clone"; TGT="$FIX/tgt5"
  mkdir -p "$GS/review" "$GS/retro" "$GS/verify"
  printf '%s\n' '---' 'name: review' '---' > "$GS/review/SKILL.md"
  printf '%s\n' '---' 'name: retro' '---' > "$GS/retro/SKILL.md"
  printf '%s\n' '---' 'name: verify' '---' > "$GS/verify/SKILL.md"
  # Production links carry sibling symlinks (link_extras=1), incl. dirs.
  mkdir -p "$GS/retro/sections" && printf 'x\n' > "$GS/retro/sections/one.md"
  link_skill_into "$TGT" "$GS/review/SKILL.md" "review" >/dev/null
  link_skill_into "$TGT" "$GS/retro/SKILL.md" "retro" >/dev/null
  # An upstream collision with a repo-roster name: linked by gstack's own
  # installer once, pruned by us under every selection.
  link_skill_into "$TGT" "$GS/verify/SKILL.md" "verify" >/dev/null
  # A foreign entry and the clone dir itself must survive.
  mkdir -p "$TGT/user-skill" && printf 'user' > "$TGT/user-skill/SKILL.md"
  mkdir -p "$TGT/gstack" && printf 'clone root' > "$TGT/gstack/SKILL.md"
  SS_PACKS=coding
  run prune_deselected_skills "$TGT" "$GS" gstack
  [ "$status" -eq 0 ] || false
  [ ! -e "$TGT/retro" ] || false
  [ ! -e "$TGT/verify" ] || false
  [ -L "$TGT/review/SKILL.md" ] || false
  [ -f "$TGT/user-skill/SKILL.md" ] || false
  [ -f "$TGT/gstack/SKILL.md" ] || false
  SS_PACKS=coding,gstack
  link_skill_into "$TGT" "$GS/retro/SKILL.md" "retro" >/dev/null
  run prune_deselected_skills "$TGT" "$GS" gstack
  [ -L "$TGT/retro/SKILL.md" ] || false
  [ ! -e "$TGT/verify" ] || false
}
