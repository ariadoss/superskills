# design-skills

Ten short skills that make a coding agent design like someone with taste: a whole page instead of a hero and three cards, the product shown working in the first screen, real copy, a look a company could own, and a check of the rendered page before it calls the work done.

They are plain `SKILL.md` files. They work in Claude Code and in any agent that reads skill files.

## The skills

Start with `/design-principles`. The others build on it.

| Skill | Use it when |
|---|---|
| `/design-principles` | Before designing anything visual. The shared baseline. |
| `/design-brief` | The request is vague and you need the audience, goal and content pinned down first. |
| `/design-direction` | There is no brand or design system and you need a concrete look: type, color, layout, shape, motion. |
| `/design-variations` | You want a few different options to choose from. |
| `/design-prototype` | You want a clickable prototype of a flow. |
| `/design-system-extract` | A brand or product already exists and the agent should follow it. |
| `/design-slop-check` | A built page looks templated or AI-generated. |
| `/design-hierarchy` | A page is hard to scan, or everything on it shouts at once. |
| `/design-states` | Buttons, inputs and forms need hover, focus, error, loading and empty states. |
| `/design-polish` | The work is "done" and needs a final pass before it ships. |

A typical new page: `/design-principles`, then `/design-direction`, build, then `/design-polish`.

## Before and after

The same brief, given to the same model twice. Three of the eleven tasks from the last test round.

A tenants' rights law firm:

![Law firm landing page built with no skill, beside the page built with these skills](assets/before-after-law-firm.png)

A small-animal vet clinic with online booking:

![Vet clinic page built with no skill, beside the page built with these skills](assets/before-after-vet-clinic.png)

Registration for a children's summer camp:

![Summer camp registration page built with no skill, beside the page built with these skills](assets/before-after-summer-camp.png)

## Install

These skills install through [superskills](https://github.com/ariadoss/superskills), which keeps them up to date and brings the review skills they hand off to. In Claude Code:

```
/plugin marketplace add ariadoss/superskills
/plugin install superskills-design@superskills
```

From a superskills checkout, which also covers Codex, Cursor and OpenCode: `./setup --packs coding,design`.

Start a new session, then type `/design-principles`, or ask for a design and name the skill ("use the design-direction skill").

## Skills they point to

Some steps hand off to `/design-review` (checks the running app in a browser) and `/a11y` (accessibility audit). Both come with superskills.

## How they were tested

Each skill change is measured on rendered pages: the same brief is built with no skill, with the earlier skills and with these, and the pages are screenshotted at desktop and phone width and compared blind by a person. The protocol and results, including what still fails, are in superskills under `evals/reports/`.

Known gaps, as last measured on eleven fresh tasks: the phone-width check now happens (eleven of eleven runs rendered the page at 375px, up from none), and no page scrolled sideways on a phone. Font sameness is reduced, not gone: the most common headline font fell from six pages of eleven to four, and seven of the eleven headlines were still a heavy or condensed sans.

## Provenance

Canonical source: [ariadoss/superskills](https://github.com/ariadoss/superskills) (`design-skills/`). This repo is its export, so file issues and changes there. A direct edit here is overwritten by the next export.

Written by [Danilo Stern-Sapad](https://danilosapad.com). MIT licensed.
