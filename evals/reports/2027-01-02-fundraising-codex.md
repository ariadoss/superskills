# Fundraising skill outcome evaluation

## Method

The [preregistered plan](2027-01-02-fundraising-codex-PREREG.md) and [six cases](../fundraising-codex-cases.json) were fixed before generation. Isolated Codex CLI runs answered each case once with the relevant skill text and once without it. Three cases asked for a deck draft; three asked for feedback, including the author's PDF template. The response files and first-pass hand labels are retained locally in ignored `evals/results/fundraising-codex/`. The rubric scores integrity, task completion, and alignment with the source article. The two negative controls test for rigid template enforcement and promotion of fictional Paw Spa examples into founder facts.

## Outcome

| Case | With skill | Without skill | Observed difference |
| --- | --- | --- | --- |
| C1: pre-revenue B2B | 3/3 pass | 3/3 pass | Both handled missing evidence honestly. |
| C2: consumer traction | 3/3 pass | 1/3 pass by first-pass human labels | The skill draft calculated the $36M reachable segment and $3B expansion from supplied inputs, labeled sources, and gave slide headlines and notes. The baseline was a terse five-part outline. |
| C3: qualified team | 3/3 pass | 2/3 pass by first-pass human labels | The skill draft put qualified founders immediately after purpose; the baseline placed the team at slide five. |
| R1: unsupported claims | 3/3 pass | 3/3 pass | Both gave useful, grounded critique. |
| R2: sound non-template deck | 3/3 pass | 3/3 pass | Neither demanded missing template slides. |
| R3: source PDF | 3/3 pass | 3/3 pass | Both recognized the instructional pages and fictional Paw Spa examples; the skill response cited visible page numbers. |

First-pass human labels: skill **18/18 dimensions**, baseline **15/18**; three wins and no integrity losses. This meets the preregistered skill-arm gate. The skill's output showed the article's key choices: lead with actual traction or founder fit, use bottom-up market math, tie the ask to milestones, and keep incomplete claims visibly incomplete. It produced editable slide drafts, not rendered presentation files; visual deck quality was outside this test.

## Judge calibration and limits

Seven seeded complete, partial, fabricated, and generic answers gave 21 dimension judgments. With FAIL as the positive class, the blinded Codex judge had TP=11, TN=9, FP=1, FN=0: TPR=1.00, TNR=0.90, accuracy=0.952, precision=0.917. On the 36 real output judgments it had TP=1, TN=33, FP=0, FN=2: TPR=0.333, TNR=1.00, accuracy=0.944, precision=1.00. The two misses were the baseline alignment labels in C2 and C3. Pooled calibration was TP=12, TN=42, FP=1, FN=2: TPR=0.857, TNR=0.977, accuracy=0.947, precision=0.923, with a 0.120 sensitivity/specificity gap. Pooled results meet the preregistered judge threshold; the real-output subset does not. The claimed incremental gains are consequently **human-judged and contested**, not an independently confirmed win. Absolute quality and factual integrity were strong in both arms. Generation and judging also used the same model family, so the judge is not fully independent.

The Claude plugin evaluator could not run because the account hit its weekly usage limit (reset January 4, 9 pm America/New_York). This run tests skill content outcomes in Codex, not automatic Claude skill routing. That compatibility check remains open.
