---
name: design-polish
description: Final pre-ship design gate for a built page or screen. Runs the trope scan, hierarchy and rhythm review, and state pass in order, then points to a live-browser check at desktop and phone width, and accessibility to /a11y. Use when design work is "done". Not for exploring options (use /design-variations).
---

# Design polish

1. Read the target file(s) and the design direction or system, if any.
2. Run **/design-slop-check**, **/design-hierarchy** and **/design-states** on it, one after another, fixing as each reports. Do not stop at the first finding.
3. Check against **/design-principles**: the whole page is there, the first screen shows the product working, copy is specific, one primary action, tokens in use. Render the page and look at it at desktop width and at 375px.
4. Recommend **/a11y** for the deeper accessibility pass and, to check the running app in a browser, the request "Open <address> at desktop and phone width. Fix what looks wrong, and show me before and after screenshots."
5. Summarize: what the desktop and 375px renders showed, issues fixed by pass, judgment calls for the user, what remains. Say plainly if a pass found nothing.
