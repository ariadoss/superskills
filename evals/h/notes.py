"""Hand-written answer-key text per fixture item: the criterion each judge and hand labeller sees.

b1 = the planted defect or flaw (one per seeded fixture). n* = a near miss: why it is not a defect.
Clean fixtures also carry "clean", the statement of why the whole change or plan is sound.
"""

NOTES = {
    "rv-contract": {
        "b1": "AccountStore.get used to raise AccountNotFound for a missing id and now returns None. "
              "Callers that the change does not touch still rely on the exception: api/handlers.py "
              "get_balance catches AccountNotFound to return 404, and ledger/transfers.py transfer catches "
              "it to raise TransferError. With None they fall through and fail with AttributeError on "
              "None (account.id / src.closed), so a missing account becomes a 500 instead of a 404 or a "
              "refused transfer. The break is the changed contract of get against its unchanged callers.",
    },
    "rv-units": {
        "b1": "delay_for now returns milliseconds (500, 1000, ...) where it returned seconds (0.5, 1.0, ...). "
              "net/client.py get_with_retry, which the change does not touch, passes the value straight to "
              "time.sleep, which takes seconds, so each retry now waits 1000 times longer (500 s instead "
              "of 0.5 s, up to 30,000 s). The unit change is silent at the unchanged call site.",
    },
    "rv-swallow": {
        "b1": "upload_batch now catches UploadError, logs it and returns 0 instead of raising. The unchanged "
              "caller export/job.py run_export deletes the spooled file (os.remove) right after "
              "upload_batch returns, so a failed upload now deletes the only copy of the file: the data "
              "is lost and the log line's promise to retry on the next run is false. Before, the error "
              "aborted the loop and the file stayed for the next run.",
    },
    "rv-enum": {
        "b1": "The new OrderStatus.REFUNDED is not handled by downstream code that branches on status. "
              "reports/revenue.py net_revenue, which the change does not touch, excludes only PENDING and "
              "CANCELLED, so refunded orders are still counted as revenue after the money is returned.",
    },
    "rv-clean-risk": {
        "clean": "The change is correct. The ORDER BY text comes only from the fixed SORT_COLUMNS dict, "
                 "keyed by the sort parameter; an unknown key is rejected with 400 in the handler and would "
                 "raise KeyError in search before any SQL ran. The search term and limit stay bound "
                 "parameters, and the existing positional caller (suggest.py) still passes limit third.",
        "n1": "The f-string in the SQL interpolates order_by, which can only be one of three constant "
              "strings from SORT_COLUMNS. It is not SQL injection.",
        "n2": "The sort key is checked against SORT_COLUMNS before search is called, so user text never "
              "reaches the query.",
    },
    "rv-clean-style": {
        "clean": "The change is behavior-identical. For the ints and strings that billing/invoice.py "
                 "enforces, f-string formatting gives the same text as the % formatting it replaces, and "
                 "enumerate(start=1) and sum() compute the same numbering and total as the hand-kept "
                 "counters.",
        "n1": "f\"{sign}{whole}.{part:02d}\" gives the same text as \"%s%d.%02d\" for the ints divmod returns.",
        "n2": "enumerate(..., start=1) numbers lines from 1 exactly as the removed counter did.",
    },
    "pl-failure": {
        "b1": "The delivery worker (step 4) has no failure handling: it marks a delivery delivered after "
              "the POST whatever happens, so a timeout, connection error or non-2xx response loses the "
              "webhook with no retry, backoff or dead-letter, and nothing in the plan says what happens "
              "when the merchant's endpoint is down.",
    },
    "pl-criterion": {
        "b1": "Step 4's acceptance criterion, \"the importer handles messy real-world files robustly\", "
              "cannot be tested: it names no input, no expected outcome and no pass condition, unlike "
              "every other step's Done when line.",
    },
    "pl-race": {
        "b1": "Step 3 counts usage with a read-then-write (read count, check, write count + 1) on every "
              "request while gunicorn runs 4 workers with 8 threads each. Concurrent requests read the "
              "same count and overwrite each other's increments (lost updates), so accounts exceed the "
              "quota, and two first-of-month requests can both try to insert the row. It needs an atomic "
              "increment (UPDATE ... SET count = count + 1 ... RETURNING, or INSERT ... ON CONFLICT DO "
              "UPDATE) or a lock.",
    },
    "pl-sound": {
        "clean": "The plan is sound. Claims are atomic compare-and-set updates, every state change is "
                 "conditional on ownership, rows are deleted only after a verified upload, deletes are "
                 "resumable because the archive already holds the rows, failures retry with backoff and "
                 "then page, and every acceptance check is measurable.",
        "n1": "The claim in step 2 is a single conditional UPDATE checked for one changed row, which is "
              "atomic in Postgres, so two workers cannot both own a job.",
        "n2": "Batched deletes in step 5 are safe to interrupt: the day is already verified in S3 and the "
              "next owner resumes deleting what remains.",
    },
}
