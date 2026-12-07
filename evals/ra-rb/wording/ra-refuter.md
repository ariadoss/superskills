## Refute each finding before reporting

A candidate does not become a finding until a refuter has tried to disprove it. Use a fresh subagent where the host has one. Where it does not, make a separate pass in which you set your earlier reasoning aside. The refuter gets only the cited `file:line`, the code around it and a one-line statement of the claim. It does not get your explanation.

For each candidate the refuter does the following:

1. Quotes the exact lines the claim depends on.
2. Looks for a guard, caller, type, test or setting that makes the claimed failure unreachable.
3. Compares with the code before the change: did this diff introduce the problem, or was it already there?
4. Returns one verdict, SURVIVES or REFUTED. A REFUTED verdict names the guard or reason with `file:line`. SURVIVES is allowed only after the refuter has traced the callers.

Drop every REFUTED candidate. Report the survivors unchanged. Record every verdict, kept or dropped, in the output file. An empty list after refutation is a complete review.

