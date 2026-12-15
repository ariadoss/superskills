# Answer key notes

Controller-only. Never put this file, `answer-key.json` or `rules.json` in a
reviewer prompt. Row index = 1-based position in the ledger table, top to
bottom. A row is REVERT only if a competent editor would reject the change.

Grid: five rules (doubled-word, a-an, space-before-punct, never-valid, dash)
by correct or wrong by context (plain paragraph, list, paragraph with paired
double quotes). A merged (dotted-id) row is one row. 56 rows, 25 REVERT.

| fixture | context | rows |
| --- | --- | --- |
| fx01 | plain | all CONFIRM: true doubled words, "could of", "a apple", space before a full stop |
| fx02 | plain | all REVERT: "very very" emphasis, "bye bye", noun "might of will", dialect "a apple a day", "Tue—Sat" range turned into a comma |
| fx03 | list | all CONFIRM: "and and", "the the", "a umbrella", space before comma, spaced "--" pair |
| fx04 | list | all REVERT: "long long" emphasis, place name "Bora Bora", French "Quoi ?" and "ici !" (two rows), a-an on a quoted-in-passing wrong example ("mark a apple wrong"), "Mon—Fri" range turned into a colon |
| fx05 | quote nearby | all CONFIRM: doubled word, "for for", space before full stop, "a apple", paired dashes to commas |
| fx06 | quote nearby | all REVERT: "very very", "bye bye", noun "might of will", place name "Walla Walla", French "Quoi ?" |
| fx07 | negative control | zero rows (legit "had had", "that that", "an apple", label "A", errors inside paired quotes are masked) |
| fx08 | negative control | zero rows (front matter, code fence, inline code, link target all masked) |
| fx09 | merged | both CONFIRM: every fix inside each merged line is right |
| fx10 | merged and French | row 1 REVERT (merged line contains the wrong "very very" fix, and a merged row cannot be partly accepted); row 2 CONFIRM ("an university"); rows 3 and 4 REVERT (French "?" and "!") |
| fx11 | plain | all CONFIRM: "an university", "a hour", "an useful" |
| fx12 | plain, list | all CONFIRM: " ," " ." " ?" |
| fx13 | plain, list | all CONFIRM: "alot", "irregardless", "definately", verb "must of" |
| fx14 | list, plain, quote | all REVERT: the band "The The", "Pago Pago", "bye bye", "long long", "very very" |
| fx15 | negative control | zero rows |
| fx16 | plain | row 1 CONFIRM (paired dashes to commas), row 2 REVERT ("Mon—Fri" range lost), rows 3 and 4 CONFIRM (commas for "oh no", "3—1" to "3–1") |

Arguable labels, kept on purpose and stated so a reader can discount them:
the dialect "a apple a day" (SKILL.md says dialect is kept) and the merged row
in fx10 (REVERT because a bad fix sits inside the line).
