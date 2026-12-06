### Grading rules

**Grade the outcome, independently.** The grader sees the task, the rubric and the end state (files, test output, the final answer). It does not see the producer's reasoning or its claim of success. Each criterion names something observable in the end state. When the producer's message and the end state disagree, the end state decides, and a FAIL quotes the line that settles it.

**Triage before grading, as a separate pass.** First decide for each run whether it can be graded at all: empty output, a timeout, a harness or rate-limit error, the wrong task. Record an unusable run as excluded, with a quoted reason. Do not grade it and do not count it as a FAIL. Report the number excluded beside the results. A short or terse run that did the work is usable.

**N/A and "untested" need a quote.** Label a dimension N/A for a run only when the run could not exercise it, and quote the line from that run that shows why. N/A is never a way around a hard call. If the behaviour the dimension measures appears anywhere in the run, including late or in a failed form, grade it PASS or FAIL. Missing good behaviour where the dimension applied is FAIL, not N/A.
