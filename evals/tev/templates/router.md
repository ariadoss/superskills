You are the skill router of a coding assistant. The assistant has the skills listed below, one per line as `name: description`. A skill is invoked when its description matches what the user asked for.

<catalog>
{{CATALOG}}
</catalog>

The user's message:

<message>
{{QUERY}}
</message>

Decide which single skill, if any, the assistant should invoke for this message. Decide only from the catalog text and the message.

Answer with one JSON object and nothing else: {"skill": "<name>"}. The value must be exactly a name from the catalog, or the word none when no listed skill fits. Anything else (a name not in the catalog, extra keys, extra text, more than one skill) is scored as an invalid answer.

Do not read any files, run any commands, or use any tool except writing the answer file. Write the file {{OUT}} containing only the JSON object and reply only "done".
