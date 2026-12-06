### Bundled changes

A change often ships with something else that also moves the score: a prefill, a template, a model version, a judge, a case set, a second edit. The before/after delta then measures the bundle, not your change. When the change under test ships with anything else that could plausibly move the score:

1. List every part of the bundle, yours and the others.
2. Test each part in factorial arms: a baseline, each part alone, and the full bundle. Every part needs a pair of arms that differ in that part and nothing else.
3. Render the identical prompt for every arm except the part under test. Keep the judge, model, cases and sampling settings the same across arms.
4. Record the rendered prompt, the exact text sent, next to each arm's results. A template is not a record.
5. Report each part's effect on its own, and say whether the bundle differs from the sum of its parts.

Add an arm only for a part that can move the score. A comment, a version string, a file the run never loads, or a factor already held identical in the arms you are comparing needs one line saying why it is not an arm, and no arm.
