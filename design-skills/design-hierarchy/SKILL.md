---
name: design-hierarchy
description: Review and fix visual hierarchy and rhythm (what is read first, spacing and type scales, repetition, palette discipline, alignment). Use on a built page, slide or screen that looks flat, chaotic or unfinished. Not a trope scan (use /design-slop-check).
---

# Design hierarchy and rhythm

Read the file and styles; note the medium (page, slide, mobile, dashboard). Report every issue with confidence and severity, then fix.

**Hierarchy**
- Name the primary, secondary, tertiary reads. If you cannot, it is broken.
- Size: headings clearly above body, primary CTA above secondary. Flag flat sizes and inconsistent ones. A price or statistic can be bold but never larger than the page headline; check at 375px, where the headline shrinks and a fixed-size figure does not.
- Color and weight: strongest signal on the most important element; flag everything-bold, everything-same-color, and loud unimportant elements.
- Position and density: key content in prime space, with room; crammed important content beside airy filler is reversed.
- 5-second test: a newcomer knows where to look and what to do.

**Rhythm**
- Spacing and type values snap to one scale; list the scale in use and flag outliers.
- Repeated items (cards, rows) are identical or clearly different, never nearly the same.
- Break the pattern once, on purpose (a background shift, a wider block). All-uniform is dull, all-different is chaotic.
- 3-5 colors plus tints; flag 8+ or near-duplicate shades.
- Sections are separated in one consistent way. Flag a few-pixel misalignment, buttons that touch, and like things spaced unevenly.

**Information** (prices, timetables, listings, invoices, settings: anything people come to look up)
- Write the two or three questions a visitor arrives with ("can I swim tonight?", "what will this cost me?", "is anything overdue?"). The page should answer them at a glance, before any reading or clicking.
- Arrange the data by those questions, not by how it is stored: group and order by what people look for, and put what they compare side by side in aligned columns, numbers right-aligned in tabular figures.
- Make the answer strong (dark, heavier, a size up) and the supporting detail quiet (lighter, smaller). Cut what repeats on every row, labels that state the obvious and leftover admin text.
- Mark what is current: today, open now, the next session, the plan they are on, the invoice that is due.
- If a drawing of the data answers faster than a table (a week grid for a timetable, a bar for usage against a limit), draw it in code.
- At 375px every field is still visible: a wide table becomes labelled rows or cards, never a table cut off at the right.

**Content**
- Hierarchy needs something to rank. If the first read is vague, or the page is too thin to have a second and third read, write the missing content (/design-principles) instead of restyling what is there.
- An empty or broken image box takes the eye for nothing: replace it with something real or remove it.

**Fix:** snap to the scale (define one if missing); add contrast where flat; swap signals where reversed. When unsure, go stronger; it is easier to dial back. Then run the phone check that ships with /design-slop-check (`design-slop-check/phone-check.html`; the command is in that skill) until it prints `PHONECHECK 0 problems`, render the page at desktop width and at 375px, and confirm the first read is the one you intended at both. A report without that result describes an unfinished job. Summarize fixes, judgment calls and what each render showed.
