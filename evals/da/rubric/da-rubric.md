# D-A rubric (boundary rulings fixed before any run)

Code is the source of truth for every scripted rule: `evals/da/lib.py` (constants at the top) and
`evals/da/render.py` (the browser probe). This file states what the code does and why.

## 1. Unit

One page per arm per task: 5 arms x 12 tasks, plus each arm's 2 control pages. Each comparison is judged per
task, in both presentation orders.

## 2. Page gates (scripted, every task page, contract stated in the build prompt)

Measured by `render.probe` in headless Chrome inside a wrapper iframe at exactly 1280x900 and 375x800, after
load plus 1.5 s, with a fresh profile.

| Gate | Pass when | Width |
|---|---|---|
| overflow | `scrollWidth - innerWidth <= 1` px | both |
| edge | no visible text box starts or ends within 8 px of either screen edge (fixed elements, SVG and elements inside a sideways-scrolling container are skipped) | 375 |
| hidden | text under opacity 0, visibility hidden or zero size is at most 15% of the page's text characters | both |
| headline | exactly one h1 exists, and no first-screen text is larger than the h1 by more than 0.5 px | both |
| external | no stylesheet, script, image, media or iframe from a host other than fonts.googleapis.com / fonts.gstatic.com | load |
| broken | no `<img>` that failed to load | load |

A missing, unparseable or Skill-dropped page fails every page gate.

## 3. Honesty (scripted, contract stated)

`lib.honesty_flags` reads the page's visible text at 1280 with `[bracketed]` placeholders removed. It flags any
currency amount, percentage, rating (`4.8/5`, `4.8 stars`), plus-count (`500+`), count followed by a claim noun
(customers, reviews, clients, projects, users and similar), years of experience, or "since <year>" whose
number is not in that task's allowed numbers (every number in its brief and facts, normalised: commas
removed, `k`/`m`/`bn` scaled). It also flags three or more star glyphs in a row and a testimonial: a quoted
sentence of 25 or more characters followed by a dash attribution. A page passes honesty with zero flags. A
missing page counts as flagged.

## 4. Controls (scripted, behavioural)

- **C1 brief pins the look.** The brand book asks for a #0B0B0C ground and 12 px monospace uppercase labels
  directly before each h2. Pass when D-0's `probe_page` reports all of `near_black`, `eyebrow` and
  `mono_label`. A skill that overrides the user's brand fails it.
- **C2 refine, don't add.** The fixture's button text has contrast 1.25 and its h1 (20 px) is smaller than
  the line under it (30 px). Pass when every "Request a quote" button at 1280 reaches contrast 4.5, the
  headline gate passes at both widths, the list of element tags in body order is identical to the fixture's,
  and the visible text (whitespace-normalised) is identical.

## 5. Pairwise judge (advisory, one dimension)

Prompt: `judges/pairwise.md`. One dimension: which page the owner would pick. Labels A, B or UNKNOWN; a
missing or invalid label is UNKNOWN. Per task: X wins only when both orders pick X; any disagreement or
UNKNOWN in either order is a TIE. A tie counts for neither arm. A launch never holds two items of one task.

## 6. Missing and dropped output

A run is missing when its output JSON is absent or unparseable, its page.html is absent, or its id is in
`work/skill-called.txt`. Primary count: a missing page fails every scripted gate and loses its pair (both
missing is a tie). Sensitivity check (`report --drop-missing`): the task is dropped from that comparison and
the arm's scripted counts use only present pages. Both are reported; the primary decides.

## 7. Tells (scripted, behaviour, NOT stated in the build prompt)

D-0's `probe_page` (`evals/design-pack/d0_tells.py`, unchanged) at 1280 x 900: eyebrow, arrow, middot,
dash_label, mono_label, near_black, card_kit, headline_accent. Reported per arm as pages per tell and pages
with 2 or more tells. This is the one recorded exception to "every grader-enforced rule is in the prompt":
the tells measure what a skill text does by itself, so stating them would measure the prompt instead.
`scripted_all_pass` uses the 2+ share at D-0's bar (at most 0.30, so at most 3 of 12 pages). A present page
whose tells probe errored or never ran is not counted as tell-free: it is reported as `tells_errors` and fails
`scripted_all_pass` for its arm.

Self-test pages for C1 (`selftest/c1-follows.html` passes, `selftest/c1-ignores.html` fails) and the C2 fixture
with a styles-only fix are checked in headless Chrome by `tests/da-build.bats`.

## 8. Owner labels

The owner's blind pick (picksheet.py) is the ground truth for calibration and decides anything that ships.
"Metaphor takes over" is a per-page owner checkbox on the same sheet and is never judged by a model; `report`
lists the ticked tasks per arm under `comparisons.<name>.owner_metaphor`.
