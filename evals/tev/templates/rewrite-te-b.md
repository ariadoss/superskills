You are refining candidate descriptions for one skill using routing evidence, so that an assistant's skill router selects the skill when it should and leaves it alone when it should not.

The skill is `{{TARGET}}`. Its current description:

<current_description>
{{CURRENT}}
</current_description>

Its full text:

<skill_text>
{{BODY}}
</skill_text>

The other skills the router can choose from, as `name: description`:

<other_skills>
{{OTHERS}}
</other_skills>

Round one produced candidate descriptions. Each was routed on the training queries, three runs per query. "should fire" means the router ought to pick `{{TARGET}}`; "should stay quiet" means another skill or none is right. `k/3` is how many of the three runs picked `{{TARGET}}`.

<candidates_and_results>
{{RESULTS}}
</candidates_and_results>

These training queries are the only queries you will see. Write {{N}} final candidate descriptions that keep what worked in the best round-one candidates and fix what still fails. Rules:
- Each is one paragraph of plain text, at most 1024 characters, in the same register as the descriptions above.
- Do not change the skill's name or scope. Do not claim anything the skill text does not do.
- Do not paste any query above verbatim into a description. Generalise; do not memorise.
- Do not read any file other than this prompt, run any command, or use any tool except writing the answer file.

Write the file {{OUT}} containing only this JSON object and reply only "done":
{"candidates": [{"description": "..."}, {"description": "..."}, {"description": "..."}]}
