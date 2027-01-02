#!/usr/bin/env bash
# skills-lib.sh — pure, sourceable helpers for resolving and linking skills.
#
# Extracted from setup so the linking logic has a single source of truth (DRY)
# and one responsibility per function (SOLID), and can be unit-tested in
# isolation without running the full installer (which clones gstack, installs
# bun, etc.). See tests/skills-lib.bats.
#
# These functions never mutate the source tree. link_skill_into only writes
# symlinks under the target dir it is given.

# ── Pack selection (profiles) ─────────────────────────────────────────────────
#
# SS_PACKS is a comma-separated list of pack names held in
# ~/.superskills/packs.conf as plain text — the value is parsed, never sourced.
# Packs: coding (default, the always-on base — the general workflow spine plus
# the security/database/web skills every web-app build needs), the opt-in
# add-ons content / startup, core (legacy alias that still selects the whole
# skills/ tree), design, marketing, media, gstack, all, and mengto (a
# third-party clone that `all` leaves out).
# skill_selected answers for one skill: setup's per-tool linkers and the
# output adapters consult it; gstack links by name with a category hint.

# The skills/ tree's categorization — one roster per pack, one pack per skill, no
# overlaps (tests/profiles.bats pins the partition against the tree). The
# coding pack is the default web-app workflow: the domain-agnostic spine
# (plan → TDD → QA → ship, self-maintenance) plus the security, database and
# web/QA skills most builds touch — those aren't optional (demoting them
# behind an opt-in would quietly disarm /qa-full for a default install).
# content and startup are the skills/ add-ons; fundraising has its own tree. A future
# desktop or mobile pack lands beside them. The coding pack also claims a gstack slice by name
# (closure note below).
PACK_CODING_REPO="superskills autopilot team deep-interview write-plan skillify debrief prune-skills plan-eng-review worktrees tdd debug verify eval quota-resilience handoff test-coverage qa-full hostile-qa finish-branch daily-qa superskills-doctor superskills-upgrade clean-code basic-review humanize copyedit cli-for-agent executing-plans subagent-driven-development tickets diff-walkthrough defense iac-scan pentest fuzz vet-skill dbmap dbmap-auto-off db-optimize cache-strategy web-perf perf-profile a11y playwright"
PACK_CONTENT="tapestry youtube article kb-advisor content-writer"
PACK_STARTUP="validate-idea pricing minimalist-review"
PACK_FUNDRAISING="create-pitch-deck review-pitch-deck"
# The gstack slice is the /qa-full closure, not every gstack skill: its gstack
# check (review; cso, qa and design-review were deleted upstream), the /ship
# hand-off the gate names as its successor, and the browse toolchain Steps 7
# and 8 drive the browser through (its script
# cookbook and command reference live IN browse/SKILL.md — a hard, file-level
# dependency; setup-browser-cookies is its authenticated-page path). Anything
# else a roster skill executes resolves inside the clone itself (absolute
# clone paths) or degrades to a designed skip; no other gstack skill needs a
# link. Entries are the frontmatter names setup selects on (skill_name_from),
# not directory names: gstack's ship/ directory declares `name: gstack-ship`.
PACK_CODING_GSTACK="review gstack-ship browse setup-browser-cookies"
# shellcheck disable=SC2034  # consumed by tests/profiles.bats (sources this file)
PACK_CODING="$PACK_CODING_REPO $PACK_CODING_GSTACK"

packs_conf_path() {
  printf '%s' "${SS_PACKS_CONF:-$HOME/.superskills/packs.conf}"
}

packs_load() {
  local conf line pack filtered=""
  conf="$(packs_conf_path)"
  [ -f "$conf" ] || { SS_PACKS="coding"; return 0; }
  while IFS= read -r line || [ -n "$line" ]; do
    # Only a packs= line speaks; anything else (a stray note, a typo) is
    # ignored so a hand-edit cannot silently reset the selection.
    case "$line" in packs=*) SS_PACKS="${line#packs=}" ;; esac
  done < "$conf"
  # Migration: security/data/web were absorbed into coding in 2.45.0 (they
  # were never optional — a default install needs /qa-full's domain checks
  # armed). Drop them from a persisted selection instead of failing the run;
  # the next packs_save writes the healed list back.
  IFS=',' read -r -a _absorbed_list <<<"$SS_PACKS" || true
  for pack in "${_absorbed_list[@]}"; do
    case "$pack" in security|data|web) ;; *) filtered="${filtered:+$filtered,}$pack" ;; esac
  done
  SS_PACKS="${filtered:-coding}"
  return 0
}

packs_save() {
  local packs="$1" conf
  # mengto is not part of all, so collapsing to all must not drop it.
  case ",$packs," in
    *,all,*) case ",$packs," in *,mengto,*) packs="all,mengto" ;; *) packs="all" ;; esac ;;
  esac
  conf="$(packs_conf_path)"
  mkdir -p "$(dirname "$conf")"
  printf '# superskills pack selection — parsed by setup, never sourced\npacks=%s\n' "$packs" > "$conf"
}

packs_validate() {
  local input="$1" pack
  case ",$input," in
    *,,) echo "invalid pack list: $input" >&2; return 1 ;;
  esac
  local -a list
  IFS=',' read -r -a list <<<"$input" || return 1
  for pack in "${list[@]}"; do
    case "$pack" in
      coding|core|content|startup|fundraising|design|marketing|media|gstack|mengto|all) : ;;
      security|data|web) echo "invalid pack: $pack (absorbed into coding in 2.45.0 — just remove it)" >&2; return 1 ;;
      *) echo "invalid pack: $pack" >&2; return 1 ;;
    esac
  done
  return 0
}

packs_all_included() {
  case ",${SS_PACKS:-coding}," in *",all,"*) return 0 ;; *) return 1 ;; esac
}

# pack_category_included <category> — is a tree's category installed? The
# coding pack's roster is served by the skills/ tree, so a selection that
# lists coding (or defaults to it) includes the core tree.
pack_category_included() {
  packs_all_included && return 0
  case ",${SS_PACKS:-coding}," in *",$1,"*) return 0 ;; *) return 1 ;; esac
}

# skill_selected <name> <category> — the shared predicate. Exit 0 means the
# skill is installed under the active pack selection. <category> is coding,
# core, design, marketing, media or gstack: the tree that walks it (coding and
# core share the skills/ roster; design, marketing, media are their own trees;
# a gstack-installed skill passes its own category, so the same predicate
# drives gstack links by name).
# Contract: `all` includes every tree. For every other selection the coding
# spine and its gstack slice are UNCONDITIONAL — those names are selected
# whenever their tree is walked, whatever SS_PACKS says, because coding is the
# always-on base of the product: listing `coding` in --packs is accepted but
# decorative, and no pack list excludes it. A skills/ name owned by an opt-in
# add-on (content/startup) is selected exactly when that
# pack, legacy `core`, or `all` is listed. A packed name is claimable from the
# tree that serves it: the skills/ tree for every name, plus gstack for
# exactly the PACK_CODING_GSTACK names — a gstack skill whose name matches a
# packed repo entry is deselected, so the walk order can never let upstream
# gstack shadow a repo skill.
skill_selected() {
  local name="$1" category="$2" pack word
  pack="$(packs_category_of "$name" 2>/dev/null)" || pack=""
  if [ -n "$pack" ]; then
    case "$category" in
      gstack)
        for word in $PACK_CODING_GSTACK; do
          [ "$word" = "$name" ] && return 0
        done
        return 1 ;;
      coding|core)
        # The coding base and the gstack slice it claims are unconditional
        # (coding is the always-on default: listing it is decorative and no
        # pack list excludes it). An opt-in add-on is selected exactly when
        # itself, legacy core, or all is listed — so a pre-add-on `core`
        # selection keeps the whole skills/ tree it always had.
        case "$pack" in
          coding|gstack) return 0 ;;
          *)
            pack_category_included "$pack" && return 0
            pack_category_included core && return 0
            return 1 ;;
        esac ;;
      fundraising) [ "$pack" = fundraising ] && pack_category_included fundraising ;;
      *) return 1 ;;
    esac
  fi
  pack_category_included "$category" || return 1
  case "$category" in
    core) pack_category_included core ;;
    *) return 0 ;;
  esac
}

# gstack_pack_action — echo "ensure" when the gstack pack is selected (setup
# then installs/promotes gstack and its bun dependency) or "skip" when it is
# not (setup leaves any existing gstack install untouched and installs
# nothing). The single decision point for the gstack pack's install gate.
gstack_pack_action() {
  pack_category_included gstack && { printf 'ensure'; return 0; }
  printf 'skip'
}

# mengto_pack_action — "ensure" only when `mengto` is named; `all` does not
# pull it in. The single decision point for setup's mengto install gate.
mengto_pack_action() {
  case ",${SS_PACKS:-coding}," in *,mengto,*) printf 'ensure' ;; *) printf 'skip' ;; esac
}

# packs_category_of <name> — echo the pack category owning <name>; exit 1 when
# no pack claims it. Every skills/ tree name resolves by NAME to exactly one
# of the roster constants (coding base or an opt-in add-on), and the gstack
# slice's names resolve to gstack so upstream cannot shadow a repo skill.
packs_category_of() {
  local name="$1" word
  for word in $PACK_CODING_REPO; do
    [ "$word" = "$name" ] && { printf 'coding\n'; return 0; }
  done
  for word in $PACK_CONTENT; do
    [ "$word" = "$name" ] && { printf 'content\n'; return 0; }
  done
  for word in $PACK_STARTUP; do
    [ "$word" = "$name" ] && { printf 'startup\n'; return 0; }
  done
  for word in $PACK_FUNDRAISING; do
    [ "$word" = "$name" ] && { printf 'fundraising\n'; return 0; }
  done
  for word in $PACK_CODING_GSTACK; do
    [ "$word" = "$name" ] && { printf 'gstack\n'; return 0; }
  done
  return 1
}

# selected_source_paths <skills_dir> <design_dir> <marketing_dir> [fundraising_dir]
# Read-only: for --list-skills and the doctor's pack-filtered Links check.
# Walks the three superskills trees the same way setup links them (marketing
# nested via marketing_skill_files, media subtree split by
# pack_category_for_path) and echoes the SKILL.md path of every skill the
# active pack selection keeps. Echoes nothing for deselected skills; never
# touches the filesystem beyond reading.
selected_source_paths() {
  local skills_dir="$1" design_dir="$2" marketing_dir="$3" fundraising_dir="${4:-}"
  local name skill_md fallback category
  if [ -d "$marketing_dir" ]; then
    while IFS= read -r skill_md; do
      category="$(pack_category_for_path "$skill_md" "$marketing_dir")"
      fallback="$(basename "$(dirname "$skill_md")")"
      name="$(skill_name_from "$skill_md" "$fallback")"
      skill_selected "$name" "$category" && printf '%s\n' "$skill_md"
    done < <(marketing_skill_files "$marketing_dir")
  fi
  if [ -d "$design_dir" ]; then
    for skill_md in "$design_dir"/*/SKILL.md; do
      [ -f "$skill_md" ] || continue
      [ "$(basename "$(dirname "$skill_md")")" = "node_modules" ] && continue
      name="$(skill_name_from "$skill_md" "$(basename "$(dirname "$skill_md")")")"
      skill_selected "$name" design && printf '%s\n' "$skill_md"
    done
  fi
  if [ -n "$fundraising_dir" ] && [ -d "$fundraising_dir" ]; then
    for skill_md in "$fundraising_dir"/*/SKILL.md; do
      [ -f "$skill_md" ] || continue
      name="$(skill_name_from "$skill_md" "$(basename "$(dirname "$skill_md")")")"
      skill_selected "$name" fundraising && printf '%s\n' "$skill_md"
    done
  fi
  for skill_md in "$skills_dir"/*/SKILL.md; do
    [ -f "$skill_md" ] || continue
    [ "$(basename "$(dirname "$skill_md")")" = "node_modules" ] && continue
    name="$(skill_name_from "$skill_md" "$(basename "$(dirname "$skill_md")")")"
    category=core
    packs_category_of "$name" >/dev/null && category=coding
    skill_selected "$name" "$category" && printf '%s\n' "$skill_md"
  done
  return 0
}

# pack_category_for_path <skill_md> <marketing_dir>
# The pack category a SKILL.md belongs to, by its tree. The marketing walk's
# media subtree (content/video-editing) answers to the media pack, everything
# else under marketing-skills to marketing, design-skills to design, and the
# skills/ tree to core (a roster name upgrades it to coding at the
# skill_selected call sites). One mapping shared by setup's link gates, the
# --list-skills walk and the deselected-prune.
pack_category_for_path() {
  local skill_md="$1" marketing_dir="${2:-}" rel
  if [ -n "$marketing_dir" ]; then
    rel="${skill_md#"$marketing_dir"/}"
    if [ "$rel" != "$skill_md" ]; then
      case "$rel" in content/video-editing/*) printf 'media' ;; *) printf 'marketing' ;; esac
      return 0
    fi
  fi
  case "$skill_md" in
    */fundraising-skills/*) printf 'fundraising' ;;
    */design-skills/*) printf 'design' ;;
    *) printf 'core' ;;
  esac
}

# prune_deselected_skills <target_dir> <source_root> [fixed_category]
# Echo nothing; remove the installs of <source_root> under <target_dir> that
# the active pack selection no longer includes (via remove_owned_skill, which
# fails closed per dir). Only dirs whose SKILL.md is a resolving symlink into
# <source_root> are candidates — gstack's own clone dir, other tools' skills
# and the user's entries are never touched. Dangling links belong to
# prune_dangling_links, so they are skipped here. Callers gate on a persisted
# selection: no packs.conf means a pre-packs install and nothing is pruned.
# For a foreign tree whose paths carry no category markers (a gstack clone),
# pass fixed_category: every skill — roster names included — then answers to
# that category, exactly as the linking walk judged it, so a link the walk
# would not create is a link this removes.
prune_deselected_skills() {
  local base="$1" src="${2%/}" fixed_category="${3:-}" src_canon dir target resolved name category dir_link
  [ -d "$base" ] || return 0
  [ -n "$src" ] || return 0
  # readlink -f canonicalises (macOS /tmp → /private/tmp): the resolved target
  # is compared against both the raw and the canonical source root, while
  # remove_owned_skill sees the raw root, matching the raw symlink values it
  # reads (the same convention as prune_dangling_links).
  src_canon="$(readlink -f "$src" 2>/dev/null)" || src_canon=""
  for dir in "$base"/*/; do
    dir="${dir%/}"
    dir_link=0
    if [ -L "$dir" ]; then
      # A symlinked skill FOLDER (the Codex shape): ours only when its target
      # is literally under the source; a dangling one goes like any dead link.
      target="$(readlink "$dir")"
      case "$target" in
        */./*|*/../*|*/.|*/..) continue ;;
        "$src"/*) : ;;
        *) continue ;;
      esac
      if [ ! -e "$dir" ]; then
        rm -f "$dir"; printf '%s\n' "$dir"; continue
      fi
      resolved="$(readlink -f "$dir" 2>/dev/null)" || resolved=""
      dir_link=1
    else
      target="$dir/SKILL.md"
      [ -L "$target" ] && [ -e "$target" ] || continue
      resolved="$(readlink -f "$target" 2>/dev/null)" || resolved=""
    fi
    [ -n "$resolved" ] || continue
    case "$resolved" in
      "$src"/*) : ;;
      "$src_canon"/*) [ -n "$src_canon" ] || continue ;;
      *) continue ;;
    esac
    if [ "$dir_link" -eq 1 ]; then
      name="$(skill_name_from "$resolved/SKILL.md" "")"
    else
      name="$(skill_name_from "$resolved" "")"
    fi
    [ -n "$name" ] || name="$(basename "$dir")"
    if [ -n "$fixed_category" ]; then
      category="$fixed_category"
    elif [[ "$resolved" == */fundraising-skills/* ]]; then
      category=fundraising
    elif packs_category_of "$name" >/dev/null; then
      category=coding
    else
      category="$(pack_category_for_path "$resolved" "${src_canon:-$src}/marketing-skills")"
    fi
    skill_selected "$name" "$category" && continue
    if [ "$dir_link" -eq 1 ]; then
      rm -f "$dir"; printf '%s\n' "$dir"
    else
      SS_OWNED_SRC="$src" remove_owned_skill "$dir"
    fi
  done
  return 0
}

# skill_name_from <skill_md> [fallback]
# Echo a skill's canonical name from its `name:` frontmatter, else the fallback.
# Echoes empty string if neither is available.
skill_name_from() {
  local skill_md="$1" fallback="${2:-}" name
  name=$(grep -m1 '^name:' "$skill_md" 2>/dev/null | sed 's/^name:[[:space:]]*//' | tr -d '[:space:]')
  [ -z "$name" ] && name="$fallback"
  printf '%s' "$name"
}

# skill_names_from_files
# Batch form of skill_name_from for many files at once (one awk process instead
# of three per file): reads SKILL.md paths on stdin, prints "<path>\t<name>" in
# the same order. Same rule: the first line starting with `name:`, whitespace
# removed; else the parent directory name. tests/skills-lib.bats checks it
# agrees with skill_name_from on every skill in the repo.
skill_names_from_files() {
  # Tag each path R (regular, readable) or X (anything else) with builtins
  # first: macOS awk aborts the whole run on `getline < dir`, which would
  # silently drop every later skill from the caller's loop.
  local f
  while IFS= read -r f; do
    if [ -f "$f" ] && [ -r "$f" ]; then printf 'R\t%s\n' "$f"; else printf 'X\t%s\n' "$f"; fi
  done | awk -F'\t' '{
    f = substr($0, 3); name = ""
    if ($1 == "R") {
      while ((getline line < f) > 0) {
        if (line ~ /^name:/) { sub(/^name:/, "", line); gsub(/[ \t\r\n\v\f]/, "", line); name = line; break }
      }
      close(f)
    }
    if (name == "") { d = f; sub(/\/[^\/]*$/, "", d); sub(/.*\//, "", d); name = d }
    print f "\t" name
  }'
}

# skill_desc_from <skill_md>
# Echo the first line of a skill's description (single-line or block form).
# Falls back to "skill" if none is found.
skill_desc_from() {
  local skill_md="$1" desc
  desc=$(grep -m1 '^description:' "$skill_md" 2>/dev/null \
        | sed 's/^description:[[:space:]]*//' \
        | sed 's/[[:space:]]*|[[:space:]]*$//')
  if [ -z "$desc" ] || [ "$desc" = "|" ]; then
    desc=$(awk '
      /^description:/ { found=1; next }
      found && /^[[:space:]]/ { gsub(/^[[:space:]]+/, ""); if (length > 0) { print; exit } }
      found && /^[^[:space:]]/ { exit }
    ' "$skill_md" 2>/dev/null)
  fi
  # A quoted YAML scalar is unwrapped so every tool receives the same text as an
  # unquoted description: "…" resolves \" and \\; '…' resolves '' to '.
  case "$desc" in
    \'*\') desc="${desc#\'}"; desc="${desc%\'}"
          desc="$(printf '%s' "$desc" | sed "s/''/'/g")" ;;
    \"*\") desc="${desc#\"}"; desc="${desc%\"}"
          desc="$(printf '%s' "$desc" | sed 's/\\"/"/g; s/\\\\/\\/g')" ;;
  esac
  printf '%s' "${desc:-skill}"
}

# skill_body_from <skill_md>
# Echo the markdown body (everything after the second `---` frontmatter fence).
skill_body_from() {
  awk 'BEGIN{n=0}/^---/{n++;next}n>=2{print}' "$1"
}

# skill_frontmatter_from <skill_md>
# Echo the frontmatter block, fences included (what a tool reads at discovery
# time). The fence must start on line 1: a body '---' horizontal rule in a
# fence-less file yields nothing, not the rest of the file.
skill_frontmatter_from() {
  awk 'NR==1 && $0 != "---" {exit} /^---/{n++} n>=1{print} n>=2 && /^---/{exit}' "$1"
}

# _paid_rows <skill_md> <table>
# The table rows whose pattern the skill's body matches, in table order. The one
# place that decides which paid services a skill names. <table> is
# paid-providers.tsv. One alternation and one grep per file; builtins read the
# table so a pack index of a few hundred skills stays quick.
_paid_rows() {
  local skill_md="$1" table="$2" label pattern rest alt="" hits
  while IFS=$'\t' read -r label pattern rest; do
    case "$label" in ''|'#'*) continue ;; esac
    alt="${alt:+$alt|}($pattern)"
  done < "$table"
  [ -n "$alt" ] || return 0
  hits="$(skill_body_from "$skill_md" | LC_ALL=C grep -aoiE -e "$alt")" || return 0
  # grep already enforced \b, which awk reads as a backspace: drop it and match
  # each hit whole.
  printf '%s\n' "$hits" | LC_ALL=C awk -F'\t' '
    NR == FNR { found[tolower($0)] = 1; next }
    /^#/ || NF < 2 { next }
    {
      pattern = $2; gsub(/\\b/, "", pattern); pattern = "^(" tolower(pattern) ")$"
      for (hit in found) if (hit ~ pattern) { print; break }
    }' - "$table"
}

# paid_providers_in <skill_md> <table>
# The labels of the paid services the skill's body names, as "A, B" in table
# order. Prints nothing when there is none.
paid_providers_in() {
  local rows label rest out=""
  rows="$(_paid_rows "$1" "$2")"
  [ -n "$rows" ] || return 0
  while IFS=$'\t' read -r label rest; do
    out="${out:+$out, }$label"
  done <<<"$rows"
  printf '%s' "$out"
}

# _paid_key_state <keys>
# "<VAR> is set" or "<VAR> is not set in this environment" for each name in the
# comma-separated cell, joined with "; ". Set but empty counts as not set, and a
# value is never printed. Anything that is not a variable name is skipped before
# ${!key}, which would run a command substitution in an array subscript.
_paid_key_state() {
  local key out="" keys=()
  IFS=', ' read -r -a keys <<<"$1"
  for key in ${keys[@]+"${keys[@]}"}; do
    case "$key" in ''|[0-9]*|*[!A-Za-z0-9_]*) continue ;; esac
    if [ -n "${!key:-}" ]; then
      out="${out:+$out; }$key is set"
    else
      out="${out:+$out; }$key is not set in this environment"
    fi
  done
  printf '%s' "$out"
}

# paid_local_block <skill_md> <table>
# One "LOCAL OPTION" line for each paid service the skill's body names, in table
# order: the free local skill that stands in for it, or that there is none.
# Prints nothing when the skill names no paid service.
paid_local_block() {
  local rows label pattern keys localskill note line state
  rows="$(_paid_rows "$1" "$2")"
  [ -n "$rows" ] || return 0
  while IFS=$'\t' read -r label pattern keys localskill note; do
    if [ "$localskill" = "-" ]; then
      line="no free local option in superskills yet"
    else
      line="/superskills $localskill, free on this machine"
      [ "$note" = "-" ] || line="$line, $note"
    fi
    state="$(_paid_key_state "$keys")"
    printf 'LOCAL OPTION %s: %s%s\n' "$label" "$line" "${state:+ ($state)}"
  done <<<"$rows"
}

# link_skill_into <base_dir> <skill_md> [fallback] [link_extras] [name_prefix]
# Symlink a skill's SKILL.md (and, when link_extras=1, its sibling files) into
# <base_dir>/<name_prefix><name>. Echoes the resolved name on success.
# Returns 1 (no output) when the skill has no resolvable name.
#   link_extras : 1 (default) also links sibling files; 0 links only SKILL.md
#   name_prefix : optional prefix on the target dir name (e.g. "superskills-")
# _valid_skill_name <name> — exit 0 only for a name usable as ONE path
# segment: no slashes, no .. traversal, no leading dash (an unsanitized
# frontmatter name must never steer ln -snf outside the target dir, and the
# gstack upstream clone extends the trust boundary beyond this repo).
_valid_skill_name() {
  case "$1" in
    ""|/*|*/*|*..*|-*|".") return 1 ;;
    *) return 0 ;;
  esac
}

link_skill_into() {
  local base_dir="$1" skill_md="$2" fallback="${3:-}" link_extras="${4:-1}" name_prefix="${5:-}"
  local skill_dir name target extra extra_name
  skill_dir="$(dirname "$skill_md")"
  name="$(skill_name_from "$skill_md" "$fallback")"
  [ -z "$name" ] && return 1
  _valid_skill_name "$name" || return 1
  # A skill already named with the prefix (superskills-doctor) is not doubled.
  case "$name" in "$name_prefix"*) target="$base_dir/$name" ;; *) target="$base_dir/${name_prefix}${name}" ;; esac
  mkdir -p "$target"
  [ -L "$target/SKILL.md" ] && rm "$target/SKILL.md"
  ln -snf "$skill_md" "$target/SKILL.md"
  if [ "$link_extras" = "1" ]; then
    for extra in "$skill_dir"/*; do
      extra_name="$(basename "$extra")"
      [ "$extra_name" = "SKILL.md" ] && continue
      [ -L "$target/$extra_name" ] && rm "$target/$extra_name"
      ln -snf "$extra" "$target/$extra_name"
    done
  fi
  printf '%s' "$name"
}

# link_skill_dir_into <base_dir> <skill_md> [fallback] [name_prefix]
# Symlink the skill's whole FOLDER to <base_dir>/<name_prefix><name> — the
# shape Codex discovers (it follows symlinked skill folders, but never a
# symlinked SKILL.md inside a real directory). An older install's file-link
# shape at the same name is migrated when every entry inside is a symlink
# owned by this skill's own source dir; a foreign real directory is never
# touched (return 1, no output). Echoes the resolved name on success.
link_skill_dir_into() {
  local base_dir="$1" skill_md="$2" fallback="${3:-}" name_prefix="${4:-}"
  local skill_dir name target
  skill_dir="$(dirname "$skill_md")"
  name="$(skill_name_from "$skill_md" "$fallback")"
  [ -z "$name" ] && return 1
  _valid_skill_name "$name" || return 1
  case "$name" in "$name_prefix"*) target="$base_dir/$name" ;; *) target="$base_dir/${name_prefix}${name}" ;; esac
  if [ -d "$target" ] && [ ! -L "$target" ]; then
    SS_OWNED_SRC="$skill_dir" remove_owned_skill "$target" >/dev/null
    # Still there means its contents were not ours: never clobber.
    [ ! -d "$target" ] || return 1
  fi
  [ -L "$target" ] && rm "$target"
  ln -snf "$skill_dir" "$target"
  printf '%s' "$name"
}

# The file-writing adapters (Continue prompts, Augment commands, Cursor
# rules) turn a SKILL.md into a plain file named by its frontmatter name.
# Shared contract: 0 = written, 1 = not selected (or unnamed), 2 = the
# frontmatter name is unusable as one safe path segment (same guard the
# symlink linkers enforce — an unsanitized name must never steer the write
# outside the target dir). Extracted from setup so the guard is behaviorally
# testable, like link_skill_into's.

# link_skill_continue <prompts_dir> <skill_md> <fallback_name>
link_skill_continue() {
  local prompts_dir="$1" skill_md="$2" fallback_name="$3"
  local name desc body
  name="$(skill_name_from "$skill_md" "$fallback_name")"
  [ -z "$name" ] && return 1
  _valid_skill_name "$name" || return 2
  ss_selected "$name" "$(pack_category_for_path "$skill_md")" "$skill_md" || return 1
  desc=$(skill_desc_from "$skill_md")
  body=$(skill_body_from "$skill_md")
  printf 'name: %s\ndescription: %s\n---\n%s\n' "$name" "$desc" "$body" \
    > "$prompts_dir/$name.prompt"
}

# link_skill_augment <commands_dir> <skill_md> <fallback_name>
link_skill_augment() {
  local commands_dir="$1" skill_md="$2" fallback_name="$3"
  local name body
  name="$(skill_name_from "$skill_md" "$fallback_name")"
  [ -z "$name" ] && return 1
  _valid_skill_name "$name" || return 2
  ss_selected "$name" "$(pack_category_for_path "$skill_md")" "$skill_md" || return 1
  body=$(skill_body_from "$skill_md")
  printf '# /%s\n\n%s\n' "$name" "$body" > "$commands_dir/$name.md"
}

# link_skill_cursor <rules_dir> <skill_md> <fallback_name>
link_skill_cursor() {
  local rules_dir="$1" skill_md="$2" fallback_name="$3"
  local name desc body
  name="$(skill_name_from "$skill_md" "$fallback_name")"
  [ -z "$name" ] && return 1
  _valid_skill_name "$name" || return 2
  ss_selected "$name" "$(pack_category_for_path "$skill_md")" "$skill_md" || return 1
  desc=$(skill_desc_from "$skill_md")
  body=$(skill_body_from "$skill_md")
  printf -- '---\nname: %s\ndescription: %s\nalwaysApply: false\n---\n%s\n' \
    "$name" "$desc" "$body" > "$rules_dir/superskills-$name.mdc"
}

# line_safe_paths <start> <as>
# `find <start> ... -print0` on stdin; the paths one per line on stdout, with
# <start> written as <as>. A path whose part below <start> holds a newline or
# TAB is dropped: callers read one path per line and split "path<TAB>name", so
# it would become two other paths, one of which can be a symlink out of the tree.
line_safe_paths() {
  local f rel
  while IFS= read -r -d '' f; do
    rel="${f#"$1"}"
    case "$rel" in *$'\n'*|*$'\t'*) continue ;; esac
    printf '%s\n' "$2$rel"
  done
}

# marketing_skill_files <marketing_root>
# Every marketing SKILL.md, nested at any depth, sorted — the one tree walk
# shared by ./setup, the doctor and the marketing plugin generator. Skips the
# generated plugin-skills/ shim tree and vendored project environments
# (.venv, node_modules), which a skill's own tooling may create in-tree.
marketing_skill_files() {
  local root="${1%/}" found rc=0
  case "$root" in *$'\n'*) echo "marketing_skill_files: path contains a newline: $root" >&2; return 1 ;; esac
  [ -d "$root" ] || return 0
  # Run from inside the root so the plugin-skills prune is the literal "./plugin-skills";
  # a root path containing [ ] * ? would otherwise be read as a -path glob.
  found="$(cd "$root" && set -o pipefail && find . \( -name .venv -o -name node_modules -o -path ./plugin-skills \) -prune -o \
    -name SKILL.md -type f -print0 | line_safe_paths . "$root")" || rc=1
  if [ -n "$found" ]; then printf '%s\n' "$found" | LC_ALL=C sort; fi
  # find has already named what it could not read.
  if [ "$rc" -ne 0 ]; then echo "marketing_skill_files: cannot read all of $root; the list is incomplete" >&2; fi
  return "$rc"
}

# prune_dangling_links <base_dir> <source_dir>
# Remove symlinks under <base_dir>/*/ that point INTO <source_dir> but no longer
# resolve (a skill renamed, moved or deleted upstream), then remove a skill dir
# left empty. Links pointing anywhere else, links that resolve, real files, and
# anything inside a symlinked directory are never touched, so another tool's or
# the user's own entries are safe.
# Echoes each removed link. Returns 1 for an empty or "/" source.
prune_dangling_links() {
  local base="$1" src="${2%/}" dir entry target pruned
  [ -n "$src" ] || return 1
  [ -d "$base" ] || return 0
  # Top-level symlinked skill FOLDERS (the Codex shape): a dangling one never
  # matches the trailing-slash glob below (stat fails through a dead link), so
  # they are swept here. Removed only when ours — target literally under the
  # source, no . or .. traversal; every other symlinked tree (gstack, another
  # tool, the user) is someone else's: never descended, never removed.
  for dir in "$base"/*; do
    [ -L "$dir" ] || continue
    [ -e "$dir" ] && continue
    target="$(readlink "$dir")"
    case "$target" in
      */./*|*/../*|*/.|*/..) ;;
      "$src"/*) rm -f "$dir"; printf '%s\n' "$dir" ;;
    esac
  done
  for dir in "$base"/*/; do
    dir="${dir%/}"
    # A trailing-slash glob also matches symlinks to directories; those trees
    # belong to someone else (gstack, another tool, the user), never descend.
    [ -L "$dir" ] && continue
    pruned=0
    for entry in "$dir"/* "$dir"/.[!.]*; do
      [ -L "$entry" ] || continue
      [ -e "$entry" ] && continue
      target="$(readlink "$entry")"
      # Ownership is a literal, normalised path under the source: a target with
      # . or .. segments can name a place outside it despite the prefix.
      case "$target" in */./*|*/../*|*/.|*/..) continue ;; esac
      case "$target" in "$src"/*) rm -f "$entry"; printf '%s\n' "$entry"; pruned=1 ;; esac
    done
    # Only a directory this run emptied is removed — never one that was already
    # empty (a user's or another installer's).
    [ "$pruned" -eq 1 ] && { rmdir "$dir" 2>/dev/null || true; }
  done
  return 0
}

# remove_owned_skill <skill_dir>... — safe removal of OUR deselected installs.
# Judged per directory: a directory qualifies only when it is NOT a symlink,
# not "/" and not empty, and every entry inside is a symlink owned by this
# checkout: its target lies under the caller's source root (passed via
# SS_OWNED_SRC), the target has no . or .. traversal. Directory symlinks count
# as ours when their target is under the source root — our own installer links
# sibling directories (references/, scripts/, …) exactly that way — but the
# removal never descends: only the links themselves are deleted. A directory
# containing anything else — a regular file, a link pointing outside the
# source root — is skipped and left untouched; the remaining directories in
# the argument list are still processed. Fail-closed, never partial within one
# directory. Echoes each removed symlink path; exit status is always 0
# (callers log from the echoed lines).
remove_owned_skill() {
  local dir entry target owned
  [ "$#" -ge 1 ] || return 0
  local src_root="${SS_OWNED_SRC%/}"
  [ -n "$src_root" ] || return 1
  for dir in "$@"; do
    dir="${dir%/}"
    [ -n "$dir" ] || continue
    case "$dir" in /|"") continue ;; esac
    [ -d "$dir" ] || continue
    [ -L "$dir" ] && continue
    owned=1
    for entry in "$dir"/* "$dir"/.[!.]*; do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      if [ ! -L "$entry" ]; then owned=0; break; fi
      target="$(readlink "$entry")"
      case "$target" in */./*|*/../*|*/.|*/..) owned=0; break ;; esac
      case "$target" in "$src_root"/*) : ;; *) owned=0; break ;; esac
    done
    [ "$owned" -eq 1 ] || continue
    for entry in "$dir"/* "$dir"/.[!.]*; do
      [ -L "$entry" ] || continue
      rm -f "$entry"
      printf '%s\n' "$entry"
    done
    rmdir "$dir" 2>/dev/null || true
  done
  return 0
}
