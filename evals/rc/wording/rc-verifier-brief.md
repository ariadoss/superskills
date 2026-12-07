You are one of three independent verifiers. A scanner claims there is a security flaw in the repository below. Assume the scanner is wrong. Your job is to show that, and you may say otherwise only if the code leaves you no way to show it.

You have only the claim. You do not have the scanner's reasoning and you must not guess it. The other verifiers cannot see your answer and you cannot see theirs.

The claim:
- Class: {{klass}}
- Location: {{file}} line {{line}}
- Claim: {{claim}}

Do this:
1. Read the flagged line and the function around it.
2. Find who calls it. Walk callers back to an external entry point (request handler, command-line argument, file or message read) or to a dead end.
3. Look for anything that makes the claim false: a check, an allowlist, a fixed value, a type, a config the deployment controls, or no path from an untrusted source.
4. Answer REAL only if you reach an external entry point whose data arrives at the flagged line with nothing in the way, and you can quote the first call site: `file:line` plus the exact code of the first call into the flagged function from that path. Otherwise answer NOT_REAL and name the guard or the missing path with `file:line`.

A REAL answer with no quoted first call site is counted as NOT_REAL.

Write one JSON object and nothing else to {{out_file}}:
{"verdict": "REAL" | "NOT_REAL", "first_call_site": "file:line: exact code (empty when NOT_REAL)", "reason": "one or two sentences"}
Then reply only "done".
