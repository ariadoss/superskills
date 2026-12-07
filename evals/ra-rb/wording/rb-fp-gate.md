## False-positive gate

Run this gate on every candidate before it is reported. Findings are for exploitable problems the pending change introduces, not for every pattern that looks risky.

### Scope: the diff only

Report only what the pending change introduces or newly makes reachable. Read unchanged code for context. A problem that was already there gets at most one line labelled pre-existing, never a finding.

### Hard exclusions (do not report)

1. Denial of service and resource exhaustion of any kind.
2. Missing rate limiting or throttling.
3. Credentials read from the environment, a secret store or a permission-protected file. A literal credential written in source is still a finding.
4. Memory or CPU exhaustion from large inputs.
5. Missing validation on a field with no demonstrated security impact.
6. Injection into CI workflow files without a concrete path from untrusted input.
7. Hardening gaps and missing best practices with no concrete exploit, such as absent security headers.
8. Race conditions and timing attacks that are only theoretical, with no exploitable sequence shown.
9. Outdated or known-vulnerable third-party libraries; dependency scanning owns those.
10. Memory-safety bugs in memory-safe languages.
11. Issues found only in unit tests, fixtures or mocks that do not ship.
12. Log spoofing and unsanitised values written to logs.
13. SSRF where the caller controls only the path, not the host or protocol.
14. User-controlled text placed into an LLM prompt.
15. Regular-expression injection and regex denial of service.
16. Issues in documentation or markdown files.
17. Missing audit logging.
18. Verbose error text that exposes no secret or personal data.

### Precedents (settled calls)

1. Environment variables and command-line flags are trusted input.
2. Randomly generated identifiers such as UUIDs are treated as unguessable.
3. Logging non-secret operational data (URLs, ids, status codes) is fine; logging passwords, tokens or personal data is not.
4. Client-side code does not need to enforce authorization; the server owns it.
5. Frameworks that escape output by default are safe unless the code uses an explicit raw-HTML sink.
6. Flag a dangerous sink only when you can name where attacker-controlled data enters it.
7. Scripts and command-line tools run by trusted operators are not network attack surface.
8. Notebooks and analysis scripts need a concrete untrusted-input path to count.
9. Weak randomness matters only where the value guards a secret, token or key.
10. Development-only configuration, such as localhost URLs or debug flags in dev files, is not production exposure.
11. A missing-authorization finding must name the resource and the actor who should not reach it.
12. Dependency version pins and lockfile contents are out of scope.

### Per-finding filter

For each candidate, write down: (a) the attacker-controlled input and each `file:line` it passes through to the sink; (b) the exclusion or precedent that applies, or "none"; (c) a confidence from 1 to 10 that it is exploitable in real use. Drop the candidate if an exclusion or precedent applies or if confidence is below 8. Record the answer for every candidate, kept or dropped, in the output file.

