You are rewriting the `description` line of one skill so that an assistant's skill router selects the skill when it should and leaves it alone when it should not.

Follow the guidance on description and trigger text in the skillify skill pinned below (the trigger and near-miss boundary, the format rules, the self-check). Use only that guidance. Do not follow skillify's procedure for creating a skill, and do not write a skill.

<skillify>
{{SKILLIFY}}
</skillify>

The skill to rewrite is `{{TARGET}}`. Its current description:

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

Write {{N}} different candidate descriptions. Rules:
- Each is one paragraph of plain text, at most 1024 characters, in the same register as the descriptions above.
- Do not change the skill's name or scope. Do not claim anything the skill text does not do.
- Do not paste any example user request verbatim. A description states when to use the skill and when not to; it does not quote requests.
- Do not read any file other than this prompt, run any command, or use any tool except writing the answer file.

Write the file {{OUT}} containing only this JSON object and reply only "done":
{"candidates": [{"description": "..."}, {"description": "..."}, {"description": "..."}]}
