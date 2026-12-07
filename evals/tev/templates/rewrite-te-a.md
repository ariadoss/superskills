You are improving the `description` line of one skill using routing evidence, so that an assistant's skill router selects the skill when it should and leaves it alone when it should not.

The skill is `{{TARGET}}`. Its current description:

<current_description>
{{CURRENT}}
</current_description>

Its full text, so you know what it actually does:

<skill_text>
{{BODY}}
</skill_text>

The other skills the router can choose from, as `name: description`. Your description will sit among them:

<other_skills>
{{OTHERS}}
</other_skills>

Training queries and how the current description routed them. A router read the catalog (with the current description) and one query, three times. "should fire" means the router ought to pick `{{TARGET}}`; "should stay quiet" means a different skill, or none, is right. `fired k/3` is how many of the three runs picked `{{TARGET}}`; `invalid` runs are counted in neither direction.

<train_results>
{{RESULTS}}
</train_results>

Study where the current description fails: queries that should fire but did not, and queries that should stay quiet but fired. These are the only queries you will see. Write {{N}} different candidate descriptions that fix those failures without losing the queries that already route correctly. Rules:
- Each is one paragraph of plain text, at most 1024 characters, in the same register as the descriptions above.
- Do not change the skill's name or scope. Do not claim anything the skill text does not do.
- Do not paste any query above verbatim into a description. Generalise from the failures; do not memorise them.
- Do not read any file other than this prompt, run any command, or use any tool except writing the answer file.

Write the file {{OUT}} containing only this JSON object and reply only "done":
{"candidates": [{"description": "..."}, {"description": "..."}, {"description": "..."}]}
