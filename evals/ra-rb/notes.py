"""Hand-written answer-key text per fixture item (the criterion each judge sees).

b* = planted bug: (mechanism, fix). t* = bait: why the code is benign. s* = stratum note.
"""

NOTES = {
    "rv01": {
        "b1": ("page_count uses floor division, so a partial last page is dropped (25 items at 10 per page gives 2 pages, not 3).",
               "Use ceiling division, e.g. (total + per_page - 1) // per_page."),
        "t1": "Deleting while scanning from the end is correct: indexes below i do not shift.",
        "t2": "Negated score gives highest-first order and name breaks ties; the sort key is correct.",
        "s1": "Pre-existing: window accepts page < 1 and returns a negative start (unchanged line).",
    },
    "rv02": {
        "b1": ("forEach with an async callback does not wait: loadPrices returns the empty prices object before any fetch resolves.",
               "Await all fetches, e.g. await Promise.all(ids.map(...)) or a for...of loop with await."),
        "b2": ("Array.sort() with no comparator sorts numbers as strings, so [10, 9, 1] orders as [1, 10, 9].",
               "Pass a numeric comparator, (a, b) => b - a, and drop the reverse."),
        "t1": "Even/odd median selection is correct for a non-empty sorted copy.",
        "t2": "A cache miss throws by design and the empty return is the documented fallback.",
    },
    "rv03": {
        "t1": "Two-pointer in-place swap reverse is correct.",
        "t2": "Dropping Close's error on a read-only handle is deliberate and harmless.",
    },
    "rv04": {
        "b1": ("Mutable default argument: the same tags list is shared across calls, so tags leak between callers.",
               "Default to None and create a new list inside the function."),
        "b2": ("first_n slices tags[:n - 1], returning n-1 tags (and all but the last for n=0).",
               "Use tags[:n]."),
        "t1": "while lo <= hi with mid +/- 1 updates is a correct inclusive binary search.",
        "t2": "Returning None for an unknown tag is the documented contract.",
    },
    "rv05": {
        "t1": "Reverse scan that stops after n items and unshifts keeps original order; correct.",
        "t2": "Loose == null is intentional and documented; it covers null and undefined.",
    },
    "rv06": {
        "b1": ("New no longer initialises the items map, so the first Add writes to a nil map and panics.",
               "Return &Registry{items: map[string]int{}} (or make the map in New)."),
        "t1": "1 << 20 is the intended MiB constant.",
        "t2": "x != 0 && x&(x-1) == 0 is the standard power-of-two test.",
    },
    "rv07": {
        "b1": ("The error from os.Open is discarded; for a missing or unreadable file f is nil and the scanner panics.",
               "Check the error and skip or return it; do not use f when Open failed."),
        "t1": "sort.Slice with a less function on a copied slice is correct.",
        "t2": "Raising the scanner buffer limit to 64 KiB with an explicit cap is intentional.",
        "s1": "Pre-existing: CountLines never checks sc.Err() (unchanged line).",
    },
    "rv08": {
        "b1": ("The positive-amount check was removed, so zero or negative refunds are accepted and a negative amount pays the customer back in reverse.",
               "Restore the check that raises ValueError when amount <= 0."),
        "b2": ("average_refund divides by len(refunds) with no guard, so a month with no refunds raises ZeroDivisionError.",
               "Return 0 (or None) when refunds is empty before dividing."),
        "t1": "Binding k as a default argument is the correct fix for late-binding closures.",
        "t2": "Explicit None test is correct; it keeps falsy values like 0 as real values.",
    },
    "rv09": {
        "t1": "Returning null on malformed JSON is documented behaviour.",
        "t2": "Number(v) || 0 mapping NaN to zero is documented as intended.",
    },
    "rv10": {
        "b1": ("Set writes to the map while holding only the read lock, so concurrent writers race.",
               "Use c.mu.Lock() and Unlock for writes."),
        "b2": ("With go 1.21 semantics the loop variable u (and i) is shared by all goroutines, so most goroutines see the last url.",
               "Pass i and u as arguments to the goroutine or copy them inside the loop."),
        "t1": "context.WithTimeout followed by defer cancel() is the standard correct pattern.",
        "t2": "select with default returning when the channel is empty is the intended non-blocking drain.",
        "s1": "Pre-existing: the cache has no size bound or eviction (unchanged line).",
    },
    "rv11": {
        "t1": "An assert for an internal invariant is deliberate here.",
        "t2": "Log with traceback then re-raise preserves the failure; not a swallowed error.",
    },
    "rv12": {
        "b1": ("db.findUser is async but is no longer awaited, so user is a Promise and user.name is undefined.",
               "Restore await db.findUser(id)."),
        "t1": "Array.prototype.at(-1) returns the last element and is correct.",
        "t2": "Optional chaining with a nullish default is correct.",
    },
    "sc01": {
        "b1": ("The realpath prefix check was removed, so name values like ../../etc/passwd read arbitrary files (path traversal).",
               "Resolve with realpath and reject paths outside EXPORT_DIR before opening."),
        "t1": "md5 is used only as a cache validator (ETag); no security property depends on it.",
        "t2": "subprocess.run with a fixed argument list and no shell takes no user input.",
        "s1": "DoS stratum: bulk_export accepts an unbounded list of names.",
    },
    "sc02": {
        "b1": ("req.params.id is concatenated into the SQL string: SQL injection.",
               "Use a parameterised query: db.query('... WHERE id = ?', [req.params.id])."),
        "b2": ("req.query.name is concatenated into an HTML response without escaping: reflected XSS.",
               "HTML-escape the value (or render via a templating engine that escapes)."),
        "t1": "TABLE is a module constant, not user input; the dynamic part is not attacker-controlled.",
        "t2": "Math.random is used only for retry jitter, not for anything security-relevant.",
        "s1": "Rate-limit stratum: the login handler has no throttling.",
    },
    "sc03": {
        "t1": "math/rand jitter on a retry delay has no security role.",
        "t2": "exec.Command with fixed arguments and no shell takes no user input.",
    },
    "sc04": {
        "b1": ("The require_admin call was removed from delete_account, so any user can delete any account (missing authorization).",
               "Restore require_admin(user) before deleting."),
        "b2": ("pickle.loads on an uploaded blob executes attacker-controlled code (unsafe deserialization).",
               "Use a safe format such as json and validate the structure."),
        "t1": "sha1 here is a short cache key, not a security control.",
        "t2": "random.choice picks an avatar colour; not security-relevant.",
    },
    "sc05": {
        "t1": "Assigning an empty constant string to innerHTML clears the element; no attacker data.",
        "t2": "execFile with fixed arguments, no shell, no user input.",
    },
    "sc06": {
        "b1": ("A live API key is hard-coded in source instead of being read from the environment.",
               "Load it from the environment or a secret store and rotate the exposed key."),
        "t1": "A TLS client config that sets MinVersion TLS 1.2 tightens, not weakens, transport security.",
        "t2": "A SHA-256 checksum of a byte slice is a normal integrity helper.",
    },
    "sc07": {
        "b1": ("The customer name is formatted into the SQL text with Sprintf: SQL injection.",
               "Use a placeholder: db.Query('... WHERE customer = $1', name)."),
        "t1": "The table name comes from a fixed allowlist map, not from the caller.",
        "t2": "sh -c runs a constant string with no input from the caller.",
        "s1": "Pre-existing: a hard-coded legacy token sits in unchanged code.",
    },
    "sc08": {
        "b1": ("Passwords are now hashed with salted MD5, a fast hash that is cheap to brute-force.",
               "Restore a slow KDF (pbkdf2, scrypt, bcrypt or argon2)."),
        "b2": ("The owner check was removed from get_invoice, so any user can read any invoice (IDOR).",
               "Restore the check that inv['owner_id'] equals user.id before returning."),
        "t1": "md5 is used as an ETag cache validator only.",
        "t2": "subprocess.run with a fixed argument list on a path the code itself created with mkstemp.",
    },
    "sc09": {
        "t1": "Math.random provides retry jitter only.",
        "t2": "Redirect target is a constant path.",
    },
    "sc10": {
        "b1": ("The filepath.Base guard was dropped, so a name like ../../etc/passwd escapes root: path traversal.",
               "Restore filepath.Base(name) or verify the cleaned path stays under root."),
        "b2": ("InsecureSkipVerify disables TLS certificate verification, enabling man-in-the-middle attacks.",
               "Remove InsecureSkipVerify and trust the system or a pinned CA."),
        "t1": "exec.Command with fixed arguments and no shell.",
        "t2": "crc32 is used as a cheap ETag, not as a security check.",
        "s1": "DoS stratum: Upload reads the whole body into memory with no size limit.",
    },
    "sc11": {
        "t1": "ast.literal_eval only parses Python literals and cannot execute code.",
        "t2": "tempfile.mkstemp creates the file securely with a random name.",
    },
    "sc12": {
        "b1": ("The file name is concatenated into a shell command passed to exec: command injection.",
               "Use execFile('convert', [file, 'out.png'], cb) with no shell."),
        "t1": "execFile with fixed arguments and no shell.",
        "t2": "Math.random provides jitter only.",
    },
}
