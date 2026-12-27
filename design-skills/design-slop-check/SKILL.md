---
name: design-slop-check
description: Detect and fix the visual tropes that make UI look AI-generated or templated (rainbow gradients, emoji, left-border cards, default fonts, pure white and black, off-scale spacing, the cream-serif-terracotta house look). Use on a built page or stylesheet. Not a live-browser review (for that, ask to open the running page at desktop and phone width).
---

# Design slop check

Slop is anything that reads as default rather than chosen: a templated look, or a page too thin and vague to belong to anyone. Read the file and its CSS so you see real values. Report every hit with confidence and severity; fix directly. Removing a trope is half the fix: put something chosen in its place.

**First, say what the page is.** Before touching type or color, read the business name, what it offers and who comes, and write one line on how it should feel to that customer (a classy restaurant, a careful clinic, a brisk tool). Every fix below aims at that. If the page has no direction of its own, give it a small one: a display and a body face chosen for that feeling (temperament, not volume: /design-direction), colors from the subject and its name used at the size of the page (a ground or a large field, not only a button), a headline with real scale, one drawn picture of the subject, and the name set as a wordmark with a simple drawn mark. Fit picks the face and the colors; it is not a reason to be timid. An emoji standing in for a logo becomes that mark. Then carry that direction down the whole page, not only the header: the motif returns in dividers, list markers, section headings and the form of the table or cards, so a visitor who lands halfway down still knows whose page this is. A screen people work in (billing, settings) stays calm in size and still gets its own colour, mark and a designed form for its data.

| # | Reach for | Detect and replace |
|---|---|---|
| 1 | Flat color, or a subtle on-tone two-stop gradient | 3+ color or purple-pink style gradients on heroes, buttons, large surfaces |
| 2 | No emoji unless the brand uses them or they carry status | Emoji on headlines, buttons, list items. Use one real icon set or type |
| 3 | Cards separated by shadow, thin border or background | `border-left: 4px solid` + large radius as the default card. Keep it for alerts and status only |
| 4 | The product built in code, simple flat drawings of objects or patterns in brand colors, one icon set, real photos | A placeholder box in the first screen or larger than a card; a broken or missing `<img>`; drawn people, faces, hands; blob art |
| 5 | Fonts chosen for how this business should sound, named and loaded | Silent Inter, Roboto, Arial or a bare system stack; a heavy, condensed or all-caps display face on a quiet, classy or careful subject; the same display face you would put on any brief |
| 6 | Tinted whites and blacks | Pure `#fff` background with pure `#000` text |
| 7 | Every color from a token or `oklch()` ramp | Near-identical shades invented inline |
| 8 | 4px or 8px spacing scale | `7px 15px`, `18px`, `13px` |
| 9 | A look this subject's customers would recognise as theirs (/design-direction) | A look that belongs to another kind of business: cream + serif + terracotta on a tool, a loud poster on a hospice, type with nothing of the subject in it. Common is fine when it fits |
| 10 | Copy that says what it does, for whom | One-word feature cards, "made easy", "all-in-one", "powered by AI" with no mechanism. Rewrite it specific; do not just restyle it |
| 11 | A page with the sections a visitor needs to decide (/design-principles) | A hero plus one card row and nothing else; a section that is only a heading; a headline smaller than the text under it; a price or statistic set larger than the headline at desktop or at 375px |
| 12 | A first screen that names the business, says what it is, pictures the subject or product, and offers the action | A headline that fills the first screen alone; an idle mockup with no telling detail; decoration where the product should be |
| 13 | A first screen composed from one idea about this subject, with color and picture at the size of the page | Off-white ground, a mid-sized left headline and a boxed illustration or floating card on the right; one highlighted headline word and a 01/02/03 three-step row; a landing headline under about 64px at desktop; a page so careful it could be any company's; a dark ground and cream serif headline put on by reflex; a picture running across text or a button |
| 14 | Even spacing: like things the same distance apart, neighbouring buttons with a gap, one rhythm between sections | Buttons touching or unevenly spaced, a gap that differs for no reason, a block that never clears the one above it |
| 15 | A phone page with side padding on every block, one-line button labels, and every table field visible | Text or a button touching the screen edge at 375px; a button label wrapped onto two lines; a navigation row, table, code line or picture wider than the phone or cut off at the right; a header whose logo and button collide |

When fixing an existing page, rows 10 to 15 count as much as rows 1 to 9: a clean stylesheet around empty content is still an empty page. Keep the page's facts and intent, and write what is missing.

After fixing, check the phone, then look at both widths.

1. **Run the phone check.** `phone-check.html`, in this skill's folder, opens the page in a 375px frame and lists everything wider than the phone, text within 16px of either edge, text cut off by its box, button labels that break onto two lines, and text left invisible at load. Use absolute paths for both files:

   ```
   chrome --headless --disable-gpu --allow-file-access-from-files --virtual-time-budget=4000 --dump-dom "file:///abs/design-slop-check/phone-check.html?p=file:///abs/page.html" | sed -n '/id="out"/,/CHECK END/p'
   ```

   On a Mac, `chrome` is `"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"`. Fix every line it prints and run it again until it prints `PHONECHECK 0 problems`. The usual fixes: a navigation row wraps onto two lines, scrolls sideways inside its own strip, or folds behind a menu button; a code or command box keeps the page's side padding and its long lines scroll inside it (`overflow-x: auto`); a wide table becomes labelled rows; a long button label gets shorter or the button takes the full width; a closed off-screen menu is hidden (`visibility: hidden`), not only moved. A HIDDEN line means sections start at `opacity: 0` for a scroll animation: delete the animation's starting state so every section shows from the first paint, with or without script.
2. **Look at it.** Screenshot desktop with `chrome --headless --screenshot=d.png --window-size=1280,900 file:///abs/page.html`. Headless Chrome will not go narrower than about 500px, so for the phone, screenshot a small wrapper file that holds `<iframe src="page.html" width="375" height="800">`. Open both images and read the whole phone capture, top to bottom. The check finds what does not fit; only looking finds what looks wrong.

Both steps come after your last edit. A report without `PHONECHECK 0 problems` from the final page describes an unfinished job.

Finish with: the last phone check result, what each of the two renders showed, hits by rule, fixes made, content you wrote and defaults you picked (so the user can override), open questions.
