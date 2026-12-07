### Repo rules

Look for the rule files the project keeps for its tools (`AGENTS.md`,
`CLAUDE.md`, `.cursor/rules/`, `CONTRIBUTING.md`) and read those that cover the
changed paths. A finding is rule-backed only when such a file states an
invariant that the change breaks and the code alone would not make that
invariant obvious. Cite a rule-backed finding with the rule file and the
smallest line range of the rule, for example `AGENTS.md:12`, next to the code
location. A rule that is not in a file is not a rule.

### Severity

CRITICAL is a blocker that fails with no assumption about inputs or callers
beyond what the diff shows. HIGH fails under an input or state you can name.
MEDIUM and LOW need a stated assumption and are not blockers. Cite a range of
about 5 to 10 lines that overlaps the diff, never a whole file. State findings
plainly, without praise or reassurance, and do not stop at the first finding:
keep going until every changed hunk has been read.

