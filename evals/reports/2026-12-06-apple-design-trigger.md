# /apple-design trigger (routing) eval

Date: 2026-12-06. Branch feat/ios-app-skills. Harness: `claude plugin eval` 2.1.337, judge sonnet (no `llm` graders used; all graders are `tool_used: Skill`).

## Setup

Seven cases under `evals/apple-design-trigger-*`, each loading `../../design-skills` as the plugin, 3 runs per arm, arms with-plugin and no-plugin baseline. Positive cases pass when `apple-design` is invoked; negative controls pass when it is not (`min: 0, max: 0, arm: both`). Debug run first (`--runs 1 --ablation none`, tab-bars), then the full set:

```bash
claude plugin eval . --case 'apple-design-trigger-*' --max-cost-usd 15 --no-publish \
  --trust-plugin --judge-model sonnet -j 4 --json evals/results/apple-design-trigger.json
```

## Fire rates (apple-design invoked / runs)

| Case | Kind | With plugin | No plugin |
| --- | --- | --- | --- |
| swiftui-settings (review a SwiftUI settings screen against the HIG) | positive | 3/3 | 0/3 |
| liquid-glass (is .glassEffect() on every card right on iOS 26) | positive | 1/3 | 0/3 |
| mac-menubar (audit a menu bar app for HIG compliance) | positive | 3/3 | 0/3 |
| tab-bars (what does Apple say about tab bars) | positive | 3/3 | 0/3 |
| neg-web-css (hero section CSS review) | negative | 0/3 | 0/3 |
| neg-android-material (Compose Material 3 bottom nav) | negative | 0/3 | 0/3 |
| neg-swift-concurrency (@Published background-thread crash) | negative | 0/3 | 0/3 |

The no-plugin arm cannot fire the skill, so it is only a sanity check that the graders are not trivially passed.

## Metrics (with-plugin arm, "fired" = positive class, 21 runs)

TP = 10, FN = 2, TN = 9, FP = 0.

- TPR: 10/12 = 83%
- TNR: 9/9 = 100%
- Accuracy: 19/21 = 90%
- Precision: 10/10 = 100%

The graders are deterministic tool-call checks, so there is no judge to calibrate; these are routing metrics against the intended label of each prompt.

## Cost

Full run $5.43, debug run $0.24, total $5.67 against the $15 cap. Defaults kept (3 runs, with-without).

## Verdict

Triggers well on explicit HIG, tab bar and Mac app audit prompts (9/9) and never fires on neighbours (0/9 false triggers, including the Swift and Android near-misses). The weak spot is the Liquid Glass question: 2 of 3 runs ended in 1 to 2 turns with no Skill call, so the model answered from memory. All 3 misses are that one case, so the evidence is a single prompt, 3 runs, and should be read as counts, not a rate. Verdict: good enough to ship, with one known under-firing pattern (short factual or "is this right?" questions about a specific API such as Liquid Glass, with no mention of the HIG or a review).

## Proposed description edit (not applied)

Current description names Liquid Glass but only as one item in a list of things evaluated, after the verb "Reviews and improves". Proposed:

> Reviews and improves iOS, macOS, and cross-platform UI/UX designs using Apple's Human Interface Guidelines. Use whenever the user asks what Apple's HIG says about a component or pattern (tab bars, navigation, toolbars, sheets, menus), whether a design or SwiftUI/UIKit/AppKit screen follows Apple's design conventions, or whether Liquid Glass (.glassEffect, iOS 26 materials) is used correctly. Evaluates accessibility, typography, color, layout, navigation, components, dark mode, and visual consistency. Supports screenshots, Figma designs, wireframes, and source code. Provides actionable design recommendations.

Re-run only `apple-design-trigger-liquid-glass` (and add two more Liquid Glass phrasings) after applying it; negatives should be re-run too because the new "whether a design follows Apple's conventions" wording is broader.

## Caveats

- Skill-fired only; reply quality after firing is not graded.
- Run traces were in temp dirs and not retained, so the cause of the misses (direct answer) is inferred from turn counts (1 to 2 turns, 0 Skill calls).
- Raw results: `evals/results/apple-design-trigger.json` (git-ignored).
