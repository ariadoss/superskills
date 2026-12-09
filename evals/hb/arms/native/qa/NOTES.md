# Upstream notes

Draft native `/qa` skill. Not copied from any single source.

- Coverage (load, console, network, interactive controls, forms, mobile width,
  severity tiers, report-only vs fix) modeled on gstack's `/qa` and `/qa-only`
  (`~/.claude/skills/gstack/qa/SKILL.md`, `qa-only/SKILL.md`). None of their
  gstack machinery is carried over: no preambles, telemetry, update checks or
  `$B` browse commands.
- Browser access uses the chrome-devtools MCP tools, following how
  `skills/web-perf/SKILL.md` and `skills/a11y/SKILL.md` already use them.
- Frontmatter and boundary-clause conventions from `ENGINEERING_STANDARDS.md`
  (skill-authoring section) and the house style of `skills/basic-review/SKILL.md`.
