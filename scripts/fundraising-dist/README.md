# Fundraising Pitch Deck Skills

Two free AI skills for creating and reviewing an early-stage investor pitch deck. They turn founder-supplied facts into a short investor story and give slide-specific feedback on an existing deck.

The approach comes from Danilo Stern-Sapad's [guide to pitching investors and writing a pitch deck](https://hyperion360.com/blog/the-art-and-science-of-pitching-investors-how-to-create-a-pitch-deck-and-raise-like-a-pro/). The guide explains why the pitch should be a conversation, how to lead with the strongest evidence, and how to connect the fundraising ask to milestones. The skills also draw on his [simple early-stage deck template](https://docs.google.com/presentation/d/1K2JOkGaNsUDS2DQLHKI4UHIVX7UnNkqGda-U_k6zJh0/edit?usp=sharing). Its Paw Spa numbers and people are examples, not facts to reuse.

## Skills

| Skill | Use it for |
| --- | --- |
| [`/create-pitch-deck`](create-pitch-deck/SKILL.md) | Draft a slide-by-slide investor deck from company facts, with evidence, speaker notes, and open gaps. |
| [`/review-pitch-deck`](review-pitch-deck/SKILL.md) | Review an existing deck for story, market math, unsupported claims, slide clarity, and the ask. |

Both skills label missing evidence instead of inventing traction, market figures, founder credentials, or round terms. A deck can be short and omit template slides that do not help its specific story.

## Install

These skills are an optional pack in [Superskills](https://github.com/ariadoss/superskills). In Claude Code:

```text
/plugin marketplace add ariadoss/superskills
/plugin install superskills-fundraising@superskills
```

For Codex, Cursor, OpenCode, and other checkout installs, run `./setup --packs fundraising` from a Superskills checkout. The coding pack is included automatically.

Then ask your agent to use `/create-pitch-deck` with your company brief, or `/review-pitch-deck` with an existing deck. Include the source and date for any metrics you want investors to see.

## Source and license

The canonical skill files live in [Superskills' fundraising pack](https://github.com/ariadoss/superskills/tree/main/fundraising-skills). This repository is a byte-identical export of those skills. File issues and changes in Superskills so the next export preserves them. MIT licensed.

Superskills updates this repository when it publishes a new version.
