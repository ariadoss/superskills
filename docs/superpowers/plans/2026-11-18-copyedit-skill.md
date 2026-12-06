# /copyedit: a deterministic copyedit pass with an LLM check

Name: `/copyedit` (confirmed by the owner 2026-11-18).

## Goal

A skill shaped like `/humanize`. Python finds and fixes the mechanical errors
with no judgment involved. The model's job is the reverse of humanize's: it
reviews what the fixer changed and confirms none of it was a mistake. Flag-only
rules go to the model as review candidates.

## What the reverse engineering found

ProWritingAid for Mac has no grammar or style rules locally. The 227 MB bundle
is 206 MB of Electron plus a 20 MB UI that sends text to their servers. Nothing
here copies their rules. The app gave us only a scope map (report names such as
Grammar, Sticky, Echoes, Clichés, Homonym, Consistency, Acronym) and its report
thresholds (average sentence length 11 to 18 words, no sentence over 30,
passive index 25, glue index 40, pronoun share 4 to 15 percent).
Those thresholds are numbers in a client config, so we treat them as starting
points, not as authority.

## The three-way sort

One test decides where a rule goes: can code both detect it and correct it with
zero judgment?

**Auto-fix** (code edits, writes a ledger, model reviews):
- doubled words ("the the"), with an exception list ("had had", "that that")
- a/an before a vowel or consonant sound, with an exception list ("an hour", "a unique")
- spacing around punctuation, stray space before a comma or period
- never-valid forms: "could of" → "could have", "alot", "irregardless"
- the dash and spaced-hyphen punctuation pass: reuse `emdash_fix.py`, do not copy it

**Flag only** (code finds it, a person or the model decides):
- passive voice, found by Python (be-verb plus past participle, with an irregular
  participle list). Never auto-converted: turning passive into active needs the
  actor, and "was written by" is the only safe case
- weak verbs (felt, seemed, appeared; is/was as the main verb), adverbs,
  weasel words, wordy phrases, "there is/there are" openers, "so" openers
- repeated sentence openers, runs of same-length sentences, long sentences
- its/it's, subject-verb agreement, comma splices: flagged, never fixed, because
  a regex cannot fix them safely
- clichés and Turkey City failures that show up as phrases (below)

**Stays in `edit-pipeline`** (needs judgment code does not have):
- show vs tell, scene energy, exposition pressure, voice and POV, all structure passes

Honest scope note: of the legacy `/full-edit` passes, only Pass 16 (the dash
rule) and a slice of `style-check` (verb strength, rhythm) can seed this. The
other sixteen passes are editorial judgment calls and belong where they are.

## Clichés map to Turkey City

Turkey City failures that leave a phrase fingerprint can be scanned:
"As you know, Bob" (characters telling each other what both know), stock
entrances, costume catalogues. The scanner flags the phrase shape and the model
decides if it is a real failure. The failures that need judgment (Idiot Plot,
Wet Coincidence, White Room) stay in `turkey-city.md`. The phrase lists seed
from proselint's cliché checks plus our own Turkey City patterns.

## Rule sources (fetched, not recalled)

| Source | Licence | Use |
|---|---|---|
| write-good (btford), rev `6940b034` | MIT | weasel words, wordy phrases, passive participle list, lexical illusions, "so" and "there is" |
| proselint (amperser), rev `dbed789c` | BSD-3-Clause | clichés, redundancy, hedging, uncomparables, nonwords, typography |
| Harper (Automattic) | Apache-2.0 | reference for rule ideas only, no code port |
| LanguageTool | LGPL-2.1 | **not used** (owner: overkill, 2026-11-18). The model covers judgment grammar |

Each ported list gets a `NOTICE.md` entry with upstream URL and revision. The
toolkit stays stdlib-only; spaCy remains optional, as in humanize.

## Where the code lives (decided 2026-11-18, by DRY/SOLID/KISS/YAGNI)

Owner instruction: pick by DRY, SOLID, KISS and YAGNI. Evidence:

- `skills/humanize/toolkit/` already has what copyedit needs: `mask_literals` /
  `unmask_literals` and `code_lines` (`mla_format.py`), `read_prose` /
  `write_prose` (`textio.py`), `fix_text` (`emdash_fix.py`).
- `scripts/export-humanize.sh` copies only `skills/humanize/toolkit/` (line 38)
  into the public repo, which must stay self-contained and pass its own bats.
  Moving helpers to `scripts/lib/` would break that export (option 2 rejected).
- The installed `~/.claude/skills/humanize/toolkit` is a symlink into this repo,
  so a sibling skill in the same repo can reach it by resolved path.

Decision: **`skills/copyedit/` depends one way on humanize's public functions.**

- DRY: no copies. Helpers stay where they are, one owner each.
- SOLID: humanize knows nothing of copyedit (no cycle). Copyedit imports only
  public names, never underscore names, through one shim module
  (`skills/copyedit/toolkit/humanize_link.py`) that is the only place that knows
  humanize's path. If humanize renames a function, one file and its test break.
- KISS: no new shared package, no change to humanize, its export, or its tests.
- YAGNI: extract to a shared library only when a third skill needs the same
  helpers. Two consumers do not justify moving public, exported code.

Cost accepted: copyedit cannot be exported standalone without also shipping
humanize's toolkit. Not needed now; revisit only if copyedit goes public.
Task 0 spike still confirms the import works under both the symlink install and
the plugin install.

## Public release constraints (owner, 2026-11-18)

`ariadoss/superskills` is public, so everything copyedit adds is public. It ships
generic style and grammar rules only.

- Rules are our own wording of general mechanics, or MIT/BSD lists with a
  `NOTICE.md` entry. Nothing is copied from `~/Sites/writing`, from private
  chapters, or from the owner's voice and style files. `/full-edit` and
  `edit-pipeline` were read as a map of what to cover, not as text to paste.
- Test fixtures are synthetic sentences written for the test. No real manuscript
  text, names or plot, including in the golden corpus.
- The hand check over `~/Sites/writing` stays a local step. Its ledger rows are
  never committed.
- The Turkey City phrase list is our own phrase patterns, not the lexicon's text.
- No links or references to private folders or private documents anywhere in
  shipped files: no `~/Sites/...` paths, no home-directory paths, no `@`-style
  mentions or file pointers to the owner's private projects, notes or plans
  (including `edit-pipeline`, `full-edit` and the writing repo by path). Shipped
  text points only to public things: this repo's own files and public upstream
  URLs in `NOTICE.md`. The pre-push audit greps for these.
- No research ships. This plan, the ProWritingAid reverse-engineering notes, the
  extracted app files, the REA output and the upstream clones stay out of every
  commit. Nothing in `skills/copyedit/`, its tests or its `NOTICE.md` mentions
  ProWritingAid or its report names, and no threshold number taken from its
  client config is shipped. Thresholds, if slice 2 adds them, are our own
  defaults with our own stated reason.
- This plan file holds that research and names local private paths, so it is
  never committed to the public repo (keep it local, or move it outside the tree).
- Before any push: grep the new files for `~/Sites/writing`, personal names and
  absolute home paths.
- Standalone export (public `ariadoss/copyedit`) stays deferred until wanted. See
  "Where the code lives" for the two ways to do it.

## Design constraints

- **Ledger.** Every fix writes one row: rule id, line, before, after. The model
  reviews the ledger, not the whole text.
- **Masking.** Code fences, inline code, URLs, front matter and quoted dialogue
  are masked before any rule runs and restored after.
- **Dialogue mask (owner answer D2, 2026-11-18).** Humanize's `mask_literals`
  (`mla_format.py:154`) protects code, comments, links and reference definitions,
  not dialogue or front matter. Copyedit adds a thin layer on top: paired double
  quotes, straight and curly, within one paragraph, plus YAML front matter. An
  unmatched quote masks nothing. Single-quoted and multi-paragraph speech are not
  protected (stated in SKILL.md).
- **Ledger coordinates.** Rows record the original text's line and the original
  "before" string, never positions in masked text.
- **Import guard.** Copyedit gets the same stdlib-only import allowlist test as
  humanize (`tests/humanize-toolkit.bats:306`), with `humanize_link` as the one
  permitted cross-skill import, plus a test that fails if humanize's public
  helper names change.
- **a/an** auto-fixes only a known-safe word list; every other case is flag-only.
- **Idempotent.** Running twice changes nothing the second time.
- **Never overwrite the source.** Output goes to `<name>_copyedited.md`, like humanize.
- **The model never rewrites.** It confirms or reverts individual ledger rows.
- Fiction mode keeps deliberate fragments, dialect and spelling variants.

## Tasks (each starts with a failing bats test)

Delivery (owner answer D1, 2026-11-18): two slices. **Slice 1** is Tasks 0 to 3,
7 and 8 (fixer, ledger, model review, SKILL.md, NOTICE). **Slice 2** is Tasks 4
to 6 (passive detector, write-good and proselint flags, cliché and Turkey City
list, `--report`), built after slice 1 has been run over real chapters.

0. Spike: confirm how one skill can import another's helpers under the symlink
   install. Pick the option above with the user.
1. Mask/unmask layer and ledger format. Tests: masked spans survive byte-for-byte; ledger rows match edits.
2. Auto-fix rules, one at a time: doubled words, a/an, spacing, never-valid forms. Tests per rule include its exceptions.
3. Idempotency test over the whole fix set.
4. Passive-voice detector (flag only) with the participle list. Tests: true passives, "is tired" style false positives.
5. Flag-only rules from write-good and proselint, then the cliché and Turkey City phrase list.
6. Thresholds config (sentence length, passive share, glue index), measured in a `--report` mode that never edits.
7. `SKILL.md`, with the model-review step and the three-round limit.
8. `NOTICE.md`, export script decision, `./scripts/sync-marketing-manifest.sh` if needed, `./setup`.
9. Eval, owner-approved 2026-11-18, run after slice 1 is built. Question: does the
   model-review step catch deliberately wrong fixer rows, and leave correct ones
   alone? Method: `/eval` design (binary dimensions, synthetic ledgers with seeded
   wrong rows and clean controls, hand-labelled key, calibrated judge), run with
   in-session subagents so it spends no billed API calls. `claude plugin eval`
   is not used. Report TPR, TNR, accuracy and precision against thresholds set
   before the run. Fixtures are synthetic and public-safe.
10. Pre-push audit: grep for research and private terms (see Public release
    constraints) and run `./tests/run.sh`.

## Test Plan & Verification

- Target: at least 90 percent of lines on new modules, every error path covered.
- `./tests/run.sh` (bats) green before any commit.
- Golden fixtures: a corpus with known errors and a corpus of clean text. Clean text must produce an empty ledger.
- False-positive guard: run over `~/Sites/writing` chapters and read every ledger row once by hand.
- No VERSION bump, commit or push until asked. Bump at `/ship` time against the latest `main`.

## Open questions

None. Name (`/copyedit`), code location (one-way dependency on humanize) and
LanguageTool (not used) are settled above.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | not run | n/a |
| Outside Review | Codex via Azure | Independent 2nd opinion | 1 | unavailable | no plan-review model set for the Azure endpoint |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | issues_open (all mapped to plan edits) | 4 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | not needed | no UI |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | not run | n/a |

Decisions: D1 two slices, fixer first. D2 dialogue mask is paired double quotes only. D3 outside voice on a scrubbed copy (could not run). Code location: one-way dependency on humanize, decided by the owner's DRY/SOLID/KISS/YAGNI instruction.

OUTSIDE COVERAGE: Codex, plan review, unavailable. Fix: `gstack-config set model_frontier_openai <model-id-your-endpoint-serves>`, then re-run.

VERDICT: ENG review has open items, all already written into this plan as constraints. Build slice 1 once the owner is ready. Eng review is not CLEAR until those are built and tested.

NO UNRESOLVED DECISIONS
