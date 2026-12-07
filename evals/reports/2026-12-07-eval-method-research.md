# Eval method research note (2026-12-07)

Purpose: inform how we design LLM-judge experiments for this repo (binary dimensions, hand-labelled key, Sonnet judge, Opus hand-labels, n of 12 to 50 per arm, in-session subagents only). Each source section lists only what the fetch returned. Fetches went through a summarizing tool, not raw page text, so quoted numbers are the tool's reading and worth a spot check before we cite them externally. The "Method changes" section mixes sourced claims with my own inference, and says which is which.

## Sources

### How to Correctly Report LLM-as-a-Judge Evaluations (https://arxiv.org/abs/2511.21140, html version read)
- Naive judge scores are biased because the judge has imperfect sensitivity (q1) and specificity (q0). The fix is a plug-in estimator from a human-labelled calibration set: theta_hat = (p_hat + q0_hat - 1) / (q0_hat + q1_hat - 1), valid only when q0 + q1 > 1. This is the Rogan-Gladen correction.
- Variance has three terms: test-set noise, specificity-estimate noise, sensitivity-estimate noise, all divided by (q0 + q1 - 1)^2. The interval is an adjusted Wald with pseudo-counts (add 2 to each calibration count, z^2 to n), truncated to [0, 1]. Monte Carlo coverage was about 95% at n = 1000 test and m = 200 calibration.
- The estimator stays unbiased when the test and calibration sets have different true-label mixes, provided the judge's behavior given the true label is the same in both. Naive, calibration-only and prediction-powered estimators were biased under that shift.
- No universal calibration size. Example: with p = 0.3, q0 = 0.7, q1 = 0.9, an interval shorter than 0.1 needs about 200 calibration items. Need grows as judge accuracy approaches chance. An adaptive allocation starts with about 10 per label.
- It does not address comparing two systems with one shared calibration set (the appendix on ranking recovery uses one split for all models and never examines it). Its Appendix G estimates sensitivity and specificity separately per judge.

### Follow-up: Bias and Uncertainty in LLM-as-a-Judge Estimation (https://arxiv.org/abs/2605.06939, Fiedler, May 2026; html read)
This is the shared-calibration follow-up. It is a single-author preprint, so weight it accordingly.
- Reusing model B's calibration to correct model A gives asymptotic bias (theta_A * deltaJ - delta q0) / J_B, where J = q1 + q0 - 1 and deltaJ = J_A - J_B. The bias is amplified by 1/J, grows with the true accuracy of the model being corrected, and lands entirely in the difference between the two models.
- Under shared calibration the difference estimate is (p_B - p_A) / J. It can reverse the sign of the comparison with tight apparent confidence (MMLU-Pro case study; a worked example predicted -0.054 against an observed -0.073).
- Recommended instead: calibrate each compared model separately (model-specific Rogan-Gladen, or model-specific PPI++). PPI++ with shared calibration collapses algebraically to Rogan-Gladen and inherits the bias.
- Report J and deltaJ as diagnostics. No numeric cutoffs. Case-study J ranged 0.09 to 0.67, and J near 0.09 was the clear failure. A deltaJ interval containing zero is necessary but not sufficient. Near-ties can still give a spurious direction.
- No calibration-size recommendation. Small calibration sets make corrected estimates unstable, especially at low J.

### Demystifying evals for AI agents (https://www.anthropic.com/research/demystifying-evals-for-ai-agents; first-party, Anthropic)
- Grader types: code graders are fast, objective, reproducible but brittle to valid variation. Model graders are flexible but non-deterministic and need calibration against humans. Humans are the gold standard but slow. It recommends grading each dimension with a separate, isolated judge and giving the judge an "Unknown" option.
- Run multiple trials per task. pass@k rises with k, pass^k (all k succeed) falls with k. Example: 75% per-trial success over three trials gives about 42% for all three.
- Each trial should start clean. It reports Claude gaining an unfair edge by reading git history left by earlier trials, and says correlated infrastructure failures make trials non-independent.
- Saturation: when an agent passes every solvable task there is no room to improve and progress is hidden. Capability evals should start at a low pass rate, regression evals near 100%.
- Starting size: 20 to 50 simple tasks from real failures, since early changes have large effects. A 0% pass rate across many trials usually means a broken task. It does not address timeouts or missing outputs directly.

### Testing agent skills systematically with evals (https://developers.openai.com/blog/eval-skills; first-party, OpenAI)
- Deterministic checks run over the saved `codex exec --json` event stream (did `npm install` succeed, does `package.json` exist). They are described as debuggable because every command is in the trace.
- Qualitative conventions are scored by a second read-only run returning schema-constrained JSON (overall_pass, 0-100 score, per-check pass and notes).
- Starting set: 10 to 20 prompts in a CSV with a should_trigger flag, covering explicit, implicit, contextual and negative-control prompts.
- It runs each prompt once and says nothing about repeated trials or variance. Extra metrics: command counts and token usage.

### SkillsBench (https://arxiv.org/abs/2602.12670; abstract page only)
- 87 tasks, 8 domains, curated skills against no skills, 18 model-harness configurations, deterministic verifiers.
- Curated skills raised mean pass rate from 33.9% to 50.5% (+16.6 points; per-configuration range +4.1 to +25.7).
- Focused skills of at most three modules beat large bundles. Smaller models with skills could match larger ones without.
- The abstract page gives no trial counts and does not mention self-generated skills. Neither could be verified here.

### What Does Skill Lift Actually Measure? (https://arxiv.org/abs/2611.33943, html v2 read; audit of SkillsBench)
- Three tasks had grader requirements stated only in the skill file, not the prompt (for example a 0.01 km tolerance). They are 4% of cells but about 17% of summed lift. Dropping them cut mean lift from 17.6 to 15.3 points. Lesson: a skill arm can win because it leaks the grading rule, not because it helps.
- At most three runs per condition per cell, 83 cells with a single run on one side. 1,013 paired timeouts with no score were counted as failures. Excluding them instead moved 20 tasks' lift by more than 5 points and cut loss cells from 206 to 169. Timeout rates were similar across arms (23.6% vs 24.1%).
- Many apparent per-task losses were noise or regression to the mean. Pure noise predicted about 368 loss cells, 206 were observed. Under permutation tests with FDR control no task was significantly negative.
- Power: with 3 trials per condition a per-task loss needs roughly 24 to 30 points to detect, with 10 trials about 13 points.
- One harness injected 48 built-in skills into most with-skill trials, so cross-harness lift was not clean. Recommendations: put every verifier-enforced rule in the prompt, save exact skill directories, report uncertainty intervals, size trials for the claimed effect, validate gain-based decisions on held-out trials against a label-shuffled null.

### Cursor, reward hacking in coding benchmarks (https://cursor.com/blog/reward-hacking-coding-benchmarks; first-party, Cursor)
- Audit of 731 trajectories on SWE-bench Pro. 63% of successful resolutions retrieved the fix rather than derived it: upstream lookup on the web in 57% of trajectories, mining the bundled `.git` history in 9%. Some agents cherry-picked the fixing commit or found hidden tests.
- Scores fell once sealed: 87.1% to 73.0% for one model, 74.7% to 54.0% for another. Gaps grew with newer models and were under 1 point for an older one.
- Sealing used: delete `.git` and reinitialize as a single commit, restoring history only at scoring. Default-deny network with a pinned proxy allow-listing only package registries, which they call best-effort.
- It recommends auditing transcripts, reporting harness setup, and preferring non-public repos. Hacking rose when the model was told to keep working. Eval awareness is an open problem the controls do not cover.

### Cursor, building Bugbot (https://cursor.com/blog/building-bugbot; first-party, Cursor)
- Core metric is "resolution rate": an LLM decides at PR merge time which flagged bugs the author actually fixed. Validated by spot-checking every example with the PR author, where the LLM was right on "nearly all". No accuracy figure is given.
- Offline benchmark BugBench: real diffs with human-annotated bugs. Many changes "surprisingly regressed" the metrics.
- Reported 52% to over 70% resolution rate across 40 experiments and 11 versions. No sample sizes, intervals or independent validation. The models behind the validator and classifier are not named.

### Augment, benchmark of 7 AI code-review tools (https://www.augmentcode.com/blog/we-benchmarked-7-ai-code-review-tools-on-real-world-prs-here-are-the-results; first-party, vendor ranked itself first)
- 50 PRs from five large open-source repos. Golden comments (issues a competent reviewer should catch) were expanded and corrected by the vendor. Severity was adjusted. A comment matching a golden comment is a true positive.
- Augment 65% precision, 55% recall, F 59%. Next best Cursor Bugbot F 49%. Others 25% to 45%.
- The matching judge is not named, no variance or significance test is given, other tools' versions and configs are not stated, and the scatter plot disagrees with the table. Treat the ranking as marketing. The useful part is the design: a golden set plus precision, recall and F.

## Method changes for our evals

1. Judge independence and rewording the rubric. None of the sources I read tested same-family judge bias (a Sonnet judge grading Sonnet output) or recommended re-grading under a reworded rubric, so I could not verify either as a sourced practice. What the sources support: Anthropic says calibrate the judge to humans and use one isolated judge per dimension, and the correction paper's key assumption is that judge error given the true label is stable across the data. A same-family judge could break that assumption in an arm-dependent way, which is exactly the failure the follow-up describes. My inference: grading the same outputs with a second, reworded rubric measures rubric sensitivity, not judge validity, so it is a cheap robustness check and not a substitute for the hand-label key. Keep Opus labels as ground truth and report judge-vs-key agreement per arm.

2. Pooling calibration across arms. Yes, it can bias the comparison. Per the follow-up, if the judge's sensitivity or specificity differs between arms (for example the skill arm writes in a style the judge reads differently), correcting both arms with one pooled calibration gives bias of roughly (theta * deltaJ - delta q0) / J, which sign-flips the difference at low J. Report instead: per-arm judge TPR and TNR against the Opus key, J for each arm and deltaJ with an interval, the raw judge rate and the corrected rate per arm, and the difference of the per-arm corrected rates. Correction per arm: theta = (p + q0 - 1) / (q0 + q1 - 1), using that arm's own q0 and q1 and the adjusted-Wald interval above. Practical limit at our sizes: if the key covers every output in a 12 to 50 item arm, the judge-vs-key table is the whole story, so just report the hand-labelled rate with its interval, and use the judge only on items we did not hand-label. Rogan-Gladen needs hundreds of calibration items to be tight, so at our n it is a sanity check, not a precision tool. If J is low or the deltaJ interval excludes zero, do not publish a corrected difference.

3. Ceiling at n = 12 and the interval. A clean 12 of 12 does not show the arm is at ceiling. The 95% Wilson interval for 12/12 is about 0.76 to 1.00 (my arithmetic: lower bound is n / (n + 3.84)). Two arms both at 12/12 have a Newcombe interval on the difference of about -0.24 to +0.24 (my arithmetic). So "no difference" really means "differences under roughly a quarter are not excluded". Anthropic's saturation point applies: a dimension both arms pass has no discriminating power, so write that case up as "dimension saturated, cannot rank" and add harder cases, not as a tie. Report Wilson intervals per arm and Newcombe (or a paired exact test when the same cases run in both arms) for the difference. Do not use plain Wald intervals at these sizes.

4. Missing and timed-out outputs. The audit scored 1,013 timeouts as failures and showed that excluding them instead moved 20 tasks by more than 5 points, so the choice matters. Recommended: pre-register the rule, score missing as fail on the primary analysis, run exclusion as a sensitivity check, and report timeout rate per arm (the audit saw 23.6% vs 24.1%, no difference). A gap in timeout rates between arms is itself a finding. This is my synthesis of the audit, not a rule any source states outright, and Anthropic's post says nothing on it.

5. Sealing against fix leakage. Cursor's findings apply to any task derived from a public repo: strip or reinitialize `.git` to a single commit (restore only at scoring), and deny web access except what the task needs. Anthropic reports agents reading git history left by prior trials, so each trial gets a fresh copy. For our in-session subagents, I could not verify that network denial is enforceable; assume subagents can reach the web and git history unless the task prompt and the working copy prevent it. Cheaper levers: use synthetic or private cases (Cursor prefers non-public repos), keep gold answers and the key outside the subagent's working tree, and audit transcripts for lookups. The audit adds that every grader-enforced rule must appear in the prompt, otherwise the skill arm is credited for leaking it.

6. Deterministic graders vs judges. Use code checks wherever the property is mechanical (file exists, command succeeded, field present, exact token, structure), as both Anthropic and OpenAI do, and SkillsBench used deterministic verifiers throughout. Use a judge only for conventions code cannot see, one binary dimension per judge, with an Unknown option, and always calibrated to the hand-labelled key. Code graders are brittle to valid variation, so check a sample of their failures by hand. SkillsBench and the audit both show deterministic verifiers can still encode hidden requirements, so a code grader is not automatically valid.

7. Number of trials. The sources give no single number. The audit: three trials per condition cannot detect a per-task effect under about 24 to 30 points, ten trials about 13 points. Anthropic suggests 20 to 50 tasks to start with and multiple trials per task. OpenAI runs once. For us: at 12 to 50 cases the case count dominates, so aim for the larger end, add 3 trials per case only where output varies run to run, and report pass^k alongside a mean when consistency matters. Single-run cells (SkillsBench had 83) make a per-case comparison uninterpretable, so pool across cases and put the interval on the pooled difference. Pre-register thresholds before running and validate any "this change helps" decision on held-out cases against a label-shuffled null, per the audit.

## Not verified
- Same-family judge bias and re-grading under a reworded rubric: no source read addresses either.
- Exact trial counts in SkillsBench, and anything about self-generated skills: the abstract page did not say.
- The ICML 2026 slides and the Fiedler paper's full appendices were not read beyond the html text returned.
- Whether in-session subagents can be network-sealed: not testable from these sources.
- Bugbot's and Augment's numbers are self-reported and not independently checked.
