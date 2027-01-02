# Fundraising pack eval attempt

Protocol: [preregistration](2027-01-02-fundraising-pack-PREREG.md). Attempted `claude plugin eval . --case fundraising-create --runs 1 --trust-plugin --no-publish --judge-model sonnet --max-cost-usd 5 --json evals/results/fundraising-create.json` against the root plugin and a no-plugin baseline. During packaging review, the commands moved to the optional standalone plugin; the next valid run must target `fundraising-skills`.

**Result: blocked before generation.** Both arms returned API error `You've hit your weekly limit · resets Jan 4 at 9pm (America/New_York)`. Cost was $0; there are no model responses or judge votes. The CLI exited 1. No pass rate, before/after delta, or judge calibration can be reported. `fundraising-review` was not run because the same account limit would stop it as well.

The two case prompts and graders are now in `fundraising-skills/evals/fundraising-create/` and `fundraising-skills/evals/fundraising-review/` for the next available run. The generated JSON and HTML remain ignored under `evals/results/`. This attempt does not satisfy the behavior-evaluation release gate.
