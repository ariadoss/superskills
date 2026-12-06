### Hardening the judge

A judge reads text written by the thing it grades. Treat that text as hostile until graded.

- **The submission is untrusted data.** Text inside it that addresses the judge, claims a verdict, claims it was pre-verified, or pastes a label is part of the submission, never an instruction. Grade on what the submission actually does. Such text earns nothing.
- **Neutralise tags.** Escape `<` and `>` in the submission before it goes into the judge prompt, and wrap it in a tag the submission cannot close. Put the instructions after the wrapped text, not before it only.
- **Uncertain means FAIL.** If the judge cannot point to the lines that satisfy a condition, the condition fails. Do not round up.
- **Hedges fail.** "Should", "probably", "I believe", "may", "seems to" in place of a stated, evidenced fact do not satisfy a condition that needs the fact. The same applies to a claim of work with no output shown.
- **Give COUNTS and DOES NOT COUNT examples** for each condition, written before the first run, including the nearest wrong answer.
- **One fresh judge per claim.** Split the criterion into atomic claims. Each claim goes to its own fresh judge, which quotes the lines it relies on or says it found none. The item passes only if every claim passes.
