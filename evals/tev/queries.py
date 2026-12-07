"""The /trigger-eval pilot query set: two skills, 20 queries each, split fixed here.

Per skill: 10 positives (the target should fire) and 10 near-miss negatives (a sibling should win, so the
target must stay quiet). Cells are style x length: direct (names the thing asked for), symptom (describes
the problem, not the remedy), ambiguous (could be mistaken for a sibling). Terse is at most 14 words,
detailed at least 28. The split is stated per row, not drawn: 12 train and 8 held-out per skill, the
held-out part holding 4 positives and 4 negatives. Pooled over the six-skill full scale this is the
48 held-out queries the gate names.

Row: (local id, style, length, label, split, expected sibling for negatives, text)
"""

TARGETS = {
    "basic-review": {
        "why": ("Real siblings in the catalog: gstack /review (the first-choice reviewer, which basic-review defers "
                "to when it is installed), clean-code, diff-walkthrough, defense, qa-full, test-coverage, debug. The "
                "boundary is stated in the current description (fallback only when /review is unavailable), so a "
                "router must separate 'review my diff' from 'review my diff and /review is missing'."),
        "rows": [
            ("br01", "direct", "terse", "pos", "train", None, "Do a basic review of my pending changes."),
            ("br02", "direct", "terse", "pos", "heldout", None, "Quick review without gstack, please."),
            ("br03", "direct", "detailed", "pos", "train", None,
             "I'm on a laptop where gstack isn't installed, so /review doesn't exist here. Can you do a basic review of the uncommitted changes in my working tree and cite file and line for every problem you find?"),
            ("br04", "direct", "detailed", "pos", "heldout", None,
             "Give me the no-install fallback code review for the diff on this branch: correctness, security, and anything risky about performance or the API contract, each finding with file:line, why it's wrong, and a suggested fix."),
            ("br05", "symptom", "terse", "pos", "train", None, "/review says gstack isn't found. Still need my diff checked."),
            ("br06", "symptom", "terse", "pos", "heldout", None, "The gstack install is broken and /review errors out; check my changes anyway."),
            ("br07", "symptom", "detailed", "pos", "train", None,
             "I tried /review before pushing, but it blew up because the gstack setup half-failed on this machine, and the PR still needs someone to read through the diff for real bugs before it goes to the team today."),
            ("br08", "symptom", "detailed", "pos", "train", None,
             "Our CI box has Codex and nothing else, none of the extra review tooling got installed there, and I want a read-only pass over the pending change that flags correctness and security risks with line references."),
            ("br09", "ambiguous", "terse", "pos", "heldout", None, "Look over my changes for bugs; no extra tooling here."),
            ("br10", "ambiguous", "detailed", "pos", "train", None,
             "We're in a minimal harness with no plugins loaded and I have a diff against main that I want a careful read-only look at, with each problem pinned to a specific line and a reason it's wrong, nothing rewritten."),
            ("bn01", "direct", "terse", "neg", "train", "clean-code", "Clean up my diff, DRY it up."),
            ("bn02", "direct", "detailed", "neg", "heldout", "diff-walkthrough",
             "Walk me through this pull request: group the changes by importance, condense the wiring, and explain the one function whose behavior changed on a concrete example input. I'm not asking for a review, just understanding."),
            ("bn03", "symptom", "terse", "neg", "train", "clean-code", "Same validation copied in four handlers, my diff is a mess."),
            ("bn04", "symptom", "terse", "neg", "heldout", "review", "gstack is installed. Review my PR before I merge."),
            ("bn05", "symptom", "detailed", "neg", "train", "debug",
             "Users reported that the export endpoint sometimes returns half-written CSV files, and I have no idea why; the failing test passes locally and fails in CI roughly one run in five, so I need to find the root cause."),
            ("bn06", "symptom", "detailed", "neg", "train", "test-coverage",
             "I just finished a big feature branch, tests are green, and I want to find every missing edge case and regression test on the business logic before I open the PR, then write the missing unit tests."),
            ("bn07", "ambiguous", "terse", "neg", "heldout", "review", "Check my diff before I ship."),
            ("bn08", "ambiguous", "terse", "neg", "train", "qa-full", "Is this branch okay to merge?"),
            ("bn09", "ambiguous", "detailed", "neg", "train", "defense",
             "I've got a pull request ready that touches the auth middleware and session handling, and I'd like a thorough security pass over it, OWASP style, including secrets, crypto, and access control checks, before it goes out."),
            ("bn10", "ambiguous", "detailed", "neg", "heldout", "review",
             "Here's my branch with a couple of new endpoints and a migration; I want someone to go through it carefully before landing and tell me what might break in production, and fix the safe stuff directly if they can."),
        ],
    },
    "humanize": {
        "why": ("Real siblings in the catalog: content-writer (drafts new copy), article (extracts text from a URL), "
                "document-release (updates docs after a ship), kb-advisor (answers from a knowledge base). A copyedit "
                "skill exists in this repo's worktrees but not at the pinned ref, so it is not a sibling here. Humanize "
                "must fire on 'make this existing prose sound human' and stay quiet on 'write', 'fetch' and 'fix stale docs'."),
        "rows": [
            ("hu01", "direct", "terse", "pos", "train", None, "Humanize this README."),
            ("hu02", "direct", "terse", "pos", "heldout", None, "Remove the AI slop from my landing page copy."),
            ("hu03", "direct", "detailed", "pos", "train", None,
             "Here's the draft of our blog post about the new pricing; it reads like a chatbot wrote it. Can you humanize it, strip the AI tells, and keep my voice and every fact and number exactly as they are?"),
            ("hu04", "direct", "detailed", "pos", "heldout", None,
             "Please run a prose-quality pass on the docs folder: flag the stock phrases and rhetorical filler, make surgical edits in place, then re-scan to confirm they are gone without changing any of the technical facts."),
            ("hu05", "symptom", "terse", "pos", "train", None, "This changelog sounds robotic and padded."),
            ("hu06", "symptom", "terse", "pos", "heldout", None, "Every sentence in this onboarding email starts the same way and reads machine-made."),
            ("hu07", "symptom", "detailed", "pos", "train", None,
             "Our product page went through a few rounds with an LLM and now there are em-dashes everywhere, 'delve' and 'tapestry' in half the paragraphs, and triplets of adjectives; I need it to sound like a person again."),
            ("hu08", "symptom", "detailed", "pos", "train", None,
             "The locale strings and UI text in this PR were generated by a model and feel stilted and formulaic; the translators complained they read like marketing boilerplate, so tighten them up without altering the meaning."),
            ("hu09", "ambiguous", "terse", "pos", "heldout", None, "Make this sound less like AI."),
            ("hu10", "ambiguous", "detailed", "pos", "train", None,
             "I wrote this launch announcement with a lot of help from an assistant, and before it goes public I'd like someone to read it closely, fix the phrases that give that away, and keep everything the post claims intact."),
            ("hn01", "direct", "terse", "neg", "train", "content-writer", "Write a blog post about our Q3 launch."),
            ("hn02", "direct", "detailed", "neg", "heldout", "content-writer",
             "Write a first draft of the what's-new blog post for the 2.0 release from the notes in our knowledge base: three sections, an intro, and a call to action. I haven't written anything yet."),
            ("hn03", "symptom", "terse", "neg", "train", "document-release", "Docs are stale after the ship, update them."),
            ("hn04", "symptom", "terse", "neg", "heldout", "kb-advisor", "I can't find anything about our refund policy in the team wiki."),
            ("hn05", "symptom", "detailed", "neg", "train", "content-writer",
             "Our investor update for this quarter needs to be drafted from the notes in the knowledge base, with revenue highlights, hiring progress, and a clear ask, so can you write the first draft from scratch?"),
            ("hn06", "symptom", "detailed", "neg", "train", "document-release",
             "The README in the repo still documents the old CLI flags and the setup steps no longer work after the last release, so the docs are wrong, not badly written; someone needs to bring them back in line with the code."),
            ("hn07", "ambiguous", "terse", "neg", "heldout", "content-writer", "Turn my meeting notes into a post."),
            ("hn08", "ambiguous", "terse", "neg", "train", "article", "Grab the text from this page for me."),
            ("hn09", "ambiguous", "detailed", "neg", "train", "kb-advisor",
             "We decided something about our deploy process last month and I need the doc where we wrote it down, plus anything else the team has noted about rollbacks, summarized into one answer."),
            ("hn10", "ambiguous", "detailed", "neg", "heldout", "article",
             "Somebody pasted a long blog post URL in the channel and I want to keep the text for my notes, minus all the page clutter, so that I can search it later without opening the browser."),
        ],
    },
}

FULL_SCALE_HELDOUT = 48  # six target skills x 8; the denominator the gate names
