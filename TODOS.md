# TODOS

## Infrastructure

### Speed up tests/export-humanize.bats

**What:** Share one export across the read-only tests in `tests/export-humanize.bats` instead of re-running `scripts/export-humanize.sh` in each.

**Why:** Once `tests/run.sh` runs files in parallel, the suite takes as long as its slowest file. This one alone took 869 s of an 893 s parallel run (the serial total is 2,354 s).

**Context:** Measured 2026-12-21 during the eng review of `docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md` (ledger R15). The file has 19 tests, and at least 7 of them call the export, which does not finish until the exported tree's own bats suite passes, so each of those runs the humanize toolkit suite again. Start with `grep -n 'export-humanize.sh' tests/export-humanize.bats` and time a single export. Move the read-only checks onto one export made in `setup_file`. Tests that change a fake tree keep their own copies.

**Effort:** S
**Priority:** P3
**Depends on:** the parallel runner (Task 1 of that plan) landing first, so the gain can be measured.
