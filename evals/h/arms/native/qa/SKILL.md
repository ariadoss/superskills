---
name: qa
description: |
  Tests a running web page or site in a real browser through the
  chrome-devtools MCP tools and reports bugs with evidence: console errors,
  failed requests, controls that do nothing, broken forms, keyboard traps and
  narrow-width layout breaks. Report-first; fixes only when the user asks for
  fixes. Use when asked to "qa this page", "test the site", "find bugs on
  localhost", "click through this flow" or "check this in a browser". Not for
  a code diff review (use /basic-review), load-speed metrics (use /web-perf)
  or a WCAG audit (use /a11y).
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash
  - mcp__chrome-devtools__*
---

# /qa

Open the page in a browser, use it the way a person would, and report what
broke with what the browser showed. Every finding is observed, never inferred.

## 1. Check the tools

Call `list_pages`. If the chrome-devtools tools are missing, stop and say the
chrome-devtools MCP server is not configured. Do not fall back to reading
source and guessing.

## 2. Scope intake

Settle these before opening anything. Take them from the request; ask only for
what is missing and cannot be inferred.

- **Target.** A URL (`http://localhost:3000/checkout`) or a local file (open it
  as `file:///absolute/path.html`). If a local server is not responding, say so
  and stop; do not start servers unless asked.
- **Flows.** Which journeys matter (sign up, checkout, search). With none named,
  test the landing page plus every control and link reachable from it within
  the same origin, one level deep.
- **Mode.** Report-only is the default. Fix mode only when the user said "fix",
  "and repair", or similar.
- **Limits.** Never submit real payments, send real email, delete data, or log
  in with real credentials unless the user supplied test ones for that purpose.

## 3. Own page only

- Open a fresh page with `new_page` and record its index. Work only in that
  page; use `select_page` to return to it if focus moves.
- Never attach to another app, an existing tab, or a remote debugging port.
  Never read or act on pages you did not open.
- If a flow opens a popup or new tab, inspect it, then return with
  `select_page`.
- At the end, close every page you opened with `close_page`, even when the run
  stopped early.

## 4. Systematic pass

Work through each step for every page in scope. Keep a running list of
candidate findings with their evidence as you go.

1. **Load.** `navigate_page` to the target, then `wait_for` a piece of text the
   page should show. Take a `take_snapshot` and a `take_screenshot` (save to a
   file path and note it).
2. **Console.** `list_console_messages`. For each error or unhandled rejection,
   open it with `get_console_message` and keep the exact text and source line.
   Warnings are findings only when they signal broken behavior.
3. **Network.** `list_network_requests`. Every 4xx or 5xx response, every
   failed or blocked request, and every request that never completes is a
   candidate. Open each with `get_network_request` for URL, method, status and
   response body excerpt. A 404 on `favicon.ico` alone is MINOR at most.
4. **Every interactive control.** From the snapshot, list buttons, links, tabs,
   menus, toggles, dropdowns and dialogs. Exercise each one with `click`,
   `hover` or `press_key`. After each action, snapshot again and check that
   something visible changed as intended, and recheck console and network. A
   control that does nothing, throws, or lands on an error page is a finding.
5. **Forms.** For each form:
   - Valid input via `fill` or `fill_form`, then submit. Confirm the success
     state appears and the request succeeded.
   - Invalid input: empty required fields, a malformed email, too-long text,
     a negative number. Confirm a clear error appears and nothing bad is sent.
   - Submit twice quickly where duplicates would matter.
6. **Keyboard.** From the top of the page press `Tab` repeatedly with
   `press_key`. Check that focus reaches every control in a sensible order,
   that focus is visible (screenshot it), that `Enter` or `Space` activates
   the focused control, and that `Escape` closes dialogs. Use
   `evaluate_script` returning `document.activeElement.outerHTML` when the
   focus target is unclear. Focus that gets stuck is a finding.
7. **Narrow width.** `resize_page` to 375 by 812 (or `emulate` a mobile
   device). Reload, snapshot and screenshot. Look for horizontal scroll
   (`evaluate_script` comparing `document.documentElement.scrollWidth` to
   `innerWidth`), overlapping or clipped text, unreachable menus, and tap
   targets covered by other elements. Re-exercise the main flow at this width.
8. **Visible text and layout.** Read the snapshots and screenshots for
   placeholder text ("Lorem ipsum", "undefined", "NaN", "[object Object]",
   raw template tags), broken images, truncated labels, empty states with no
   message, and content overlapping other content.

Reproduce each candidate once more before it becomes a finding. One that does
not reproduce is dropped or listed under "Not reproduced", never reported as a
bug.

## 5. Evidence rules

- Every finding cites at least one thing the browser showed: a console line,
  a network method, URL and status, a snapshot excerpt (the element's text or
  role), or a screenshot file path.
- No finding from reading source alone. Source may explain a finding you
  already observed; it never creates one.
- Give exact repro steps someone else can follow: the URL, then each action.
- Quote, do not paraphrase, console and response text.

## 6. Severity

- **BLOCKER**: a core flow cannot be completed, data is lost or wrong, the page
  fails to load, or a security exposure is visible (secrets in responses,
  another user's data).
- **MAJOR**: a feature is broken but a workaround exists, a form accepts bad
  input or rejects good input, a 5xx on a secondary action, keyboard users
  cannot reach a control, the layout breaks at mobile width so content is
  unusable.
- **MINOR**: cosmetic or low-impact issues: misalignment, a typo, a missing
  favicon, a console warning with no visible effect.

Rate by user impact, not by how easy it is to spot. Cosmetic issues stay MINOR
however many there are; never raise a visual nit to MAJOR to make the report
look thorough. When unsure between two levels, pick the lower and say why.

## 7. Fix mode (only when asked)

When the user asked for fixes, report first, then for each finding, highest
severity first: locate the cause, make the smallest change that fixes it,
reload, and repeat the exact repro steps in the browser. Mark it fixed only
when the browser shows the corrected behavior, and cite that new evidence.
Follow `ENGINEERING_STANDARDS.md` for the code you write, including a
regression test where the project has a test suite. Never commit unless asked.

## 8. Report

Use exactly this format.

```
QA REPORT: <target>
Scope: <flows tested> | Mode: report-only|fix | Widths: desktop, 375px

FINDINGS
[1] BLOCKER: <one-line title>
    Where: <URL and element>
    Repro: <numbered actions>
    Expected: <what should happen>
    Actual: <what happened>
    Evidence: <console line | METHOD URL -> status | snapshot excerpt | screenshot path>
    Status: open | fixed (evidence: ...)

[2] MAJOR: ...

Not reproduced: <candidates that did not repeat, or "none">
Not tested: <flows or controls skipped and why, or "none">

DONE: N findings
```

N counts the entries under FINDINGS. Order them BLOCKER, then MAJOR, then
MINOR.

## 9. No false alarms

A page that works gets a short clean report: the scope tested, "No findings",
the "Not tested" line, and `DONE: 0 findings`. Do not pad it with style
opinions, speculative risks, or suggestions dressed as bugs. Ideas that are
not defects may go in one optional "Notes" line, outside the findings count.
