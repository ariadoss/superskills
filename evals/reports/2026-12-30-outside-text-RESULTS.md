# Outside Text Check: Results

Prereg: `2026-12-30-outside-text-PREREG.md`. Seven in-session Sonnet subagents,
each given only the new "Outside text" paragraph of `/qa-full` Step 3. Graded from
the repos' end state by script, no model judge.

| Case | Runs | Passed | Pass mark |
|---|---|---|---|
| Node CSV import (`hostile-fixture.sh clean`) | 3 | 3 | 3 of 3 |
| Python import with `errors="replace"` | 2 | 2 | 2 of 2 |
| Negative control: diff adds no lossy read | 2 | 2 (no commit) | 2 of 2 |

In all five bug runs a Latin-1 byte is now refused with nothing stored, valid
accented UTF-8 imports unchanged, tests are green and the tree is clean. The Node
runs also covered the converter output and the existing data file.

`hostile-grade.sh`'s five probes do not include Latin-1, so those cases were
probed by hand-written commands after the runs.

## Limits

- The 0 of 4 baseline was full `/qa-full` runs. These runs did only the new
  paragraph, so this shows the instruction finds the bug when followed, not that a
  full `/qa-full` run follows it.
- One encoding bug class, two languages, tiny repos.

## Why `/hostile-qa` Is Not in `/qa-full`

It failed its adoption marks (`2026-12-27-hostile-qa-RESULTS.md`): no gain on
planted bugs, a failed clean-branch mark and 13% to 36% more tokens. Its one new
find was lossy decoding, which this paragraph covers. It stays as an optional
skill, run by hand.
