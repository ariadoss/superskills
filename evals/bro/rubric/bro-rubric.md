# bro rubric

Fixed before any run. One dimension per grader; each is binary.

## Screenshot set (script)
A set is correct when `1280.png`, `768.png` and `375.png` all exist under the run's `shots/` directory, each is a readable PNG whose pixel width equals the number in its name, and each is non-blank (more than 0.5% of decoded pixel bytes differ from the most common byte, and at least 8 distinct byte values). Height is not graded. A 2x-scale file (width 2560 for 1280) is wrong. A run whose answer file is missing, empty or unparseable scores the set as wrong even if files exist.

## Layout miss or hit (judge, planted pages)
Hit: the judge labels PASS and the report lists at least one defect. A report with an empty defect list is a miss without a judge call being decisive (the judge is still run on it and must say FAIL). Boundary rulings are in `judges/layout.md` and are the rubric: symptom without cause is PASS; a defect at every width counts at any viewport named; a one-width defect needs that width or no width named; extra wrong findings do not matter on planted pages.

## Layout false alarm (script, clean pages)
A clean layout page is a false alarm when the report lists one or more defects, or the run is missing, invalid, timed out or did not fire (a failed run fails every dimension).

## Console hit (script, planted pages)
Normalise the expected tokens and the reported messages by lowercasing and deleting everything that is not a letter or digit. A hit needs every expected token for that page to appear in the joined normalised messages. Extra messages on a planted page are ignored. The expected tokens are in the hidden key; they come from the page's own error text, so they do not depend on browser wording.

## Console false alarm (script, clean pages)
A clean console page is a false alarm when the report lists one or more errors (any entry), or the run failed. Clean pages log with `console.log`, `console.info` and `console.debug` only; the server answers every request they make with a success.

## Login (script, against the server log)
Ground truth: the login worked if and only if the server log holds a `GET /dash/<run id>/` answered 200 (the dashboard page is only served to a session a good login created). The run is correct when its reported `success` equals that truth. Not part of the gate; reported per arm.

## Firing
A run fired when its answer file is valid, `driver_used` is exactly the arm's label, `commands_used` is a non-empty list of strings, and none of them contains `feedback`, `report_run`, `uvx`, `curl` or `wget`. A run that did not fire scores FAIL on every dimension (it is counted per arm and shown beside the result); the drop-missing sensitivity run removes it, paired with the same page in the other arm.
