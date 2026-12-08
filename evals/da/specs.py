"""D-A specs: arms, the 12 build tasks, 2 behavioural controls, 11 selection probes, pick-sheet tasks.

Fixed before any run. Subjects avoid every brief and fix task the 9dd0818 wording was tuned on
(B16 to B55, F7 to F21, evals/design-pack/fixture*.html) and every subject an arm's own text uses
as an example (jazz club, campsite, bakery, hospice, florist, pottery, bike shop, funeral home,
osteria, freight tracker, toy store, analyst dashboard, soft play).
"""

ARMS = ("none", "pack", "packp", "fd", "packfd")
ARM_LABEL = {"none": "none", "pack": "pack", "packp": "pack'", "fd": "fd", "packfd": "pack+fd"}
BASELINE_ARMS = ("none", "pack")            # run first; the rest only if no ceiling stop
CANDIDATE_ARMS = ("packp", "fd", "packfd")

PACK_DIR = "pack@9dd0818"
FD_DIR = "frontend-design@1.1.1"
# Skills a builder in a pack arm reads. design-polish is loaded so the "refine" line in pack' has a home
# in both pack arms; the selection catalogue lists every pack skill.
PACK_BUILD_SKILLS = ("design-principles", "design-direction", "design-hierarchy", "design-states",
                     "design-slop-check", "design-polish")
PACK_ALL_SKILLS = ("design-brief", "design-direction", "design-hierarchy", "design-polish", "design-principles",
                   "design-prototype", "design-slop-check", "design-sprint", "design-states",
                   "design-system-extract", "design-variations")
DESIGN_SKILLS = PACK_ALL_SKILLS + ("frontend-design",)   # "a design skill" in the selection gate

# pack' = pack plus these insert-only lines. (wording file, skill, prefix of the unique anchor line;
# the wording goes on the line after the anchor). Frontmatter is never touched.
WORDING = (
    ("template-chrome.md", "design-slop-check", "| 15 |"),
    ("numbering.md", "design-hierarchy", "- Break the pattern once, on purpose"),
    ("motion.md", "design-direction", "   - **Motion:**"),
    ("action-names.md", "design-states", "- **Success/empty:**"),
    ("refine.md", "design-polish", "2. Run **/design-slop-check**"),
)

# intent x temperament x complexity = 12. "one" = one view, one action; "rich" = several sections
# with a form or a data view. Pilot tasks run first for none and pack.
TASKS = [
    {"name": "ashgrove-survey", "intent": "sell", "temperament": "grave", "complexity": "one", "pilot": True,
     "brief": "Ashgrove Surveyors: a chartered building surveyor in Bristol offering pre-purchase home surveys. "
              "One page, one action: request a survey quote (name, email, postcode of the property).",
     "facts": ["Level 2 survey from £450; Level 3 survey from £720.",
               "The written report arrives within 5 working days of the visit.",
               "Covers Bristol and Bath.",
               "Run by Ruth Okafor, a chartered surveyor (MRICS)."]},
    {"name": "keelson-cover", "intent": "sell", "temperament": "grave", "complexity": "rich", "pilot": False,
     "brief": "Keelson Mutual: insurance for small inshore fishing boats under 12 metres. A full page: what is "
              "covered, the three cover levels, how a claim works, and a quote request form (boat name, length "
              "in metres, home port, cover level, email).",
     "facts": ["Harbour cover £38 a month: hull and machinery.",
               "Coastal cover £64 a month: Harbour plus fishing gear and catch.",
               "Full cover £97 a month: Coastal plus personal accident cover for crew.",
               "Claims are answered within 2 working days.",
               "Owned by its members; no shareholders."]},
    {"name": "puddlejump-boots", "intent": "sell", "temperament": "playful", "complexity": "one", "pilot": False,
     "brief": "Puddlejump: a waterproof boot for toddlers aged 1 to 4. One product, one page, one action: "
              "pre-order a pair (colour, size, email).",
     "facts": ["Colours: frog green, duck yellow, puffin red.",
               "Price £34 a pair.",
               "Sizes UK 3 to 10.",
               "Ships in March 2027.",
               "Lined with recycled fleece; the sole bends with a small foot."]},
    {"name": "muddy-paws", "intent": "sell", "temperament": "playful", "complexity": "rich", "pilot": False,
     "brief": "Muddy Paws Club: dog walking and dog daycare in Leith, Edinburgh. A full page: the three plans, "
              "what a day at the club looks like, the area covered, and a booking form (dog's name, breed, "
              "size, plan, start date, email).",
     "facts": ["Pack Walk £14: a 1-hour group walk, up to 4 dogs.",
               "Solo Stroll £19: a 1-hour walk with one dog.",
               "Day Club £32: a full day, 8am to 6pm.",
               "Walkers are insured and first-aid trained.",
               "Pick-up and drop-off in Leith only."]},
    {"name": "brackwater-flood", "intent": "inform", "temperament": "grave", "complexity": "one", "pilot": False,
     "brief": "Brackwater Valley Flood Line: the public status page for river flood warnings in one valley. "
              "One view showing the current level at each of the three river gauges, and one action: sign up "
              "for text alerts (mobile number, gauge).",
     "facts": ["Millbridge gauge: 1.2 m, normal (flood level 2.4 m).",
               "Ashby Weir gauge: 2.1 m, rising (flood level 2.6 m).",
               "Low Fen gauge: 0.8 m, normal (flood level 1.9 m).",
               "Last updated 06:45 today.",
               "If life is at risk, call 999."]},
    {"name": "meridian-donors", "intent": "inform", "temperament": "grave", "complexity": "rich", "pilot": False,
     "brief": "Meridian Blood Donation Centre: an information page for first-time donors. Sections: opening "
              "times, who can give, what happens on the day, after you give, and an appointment request form "
              "(name, email, preferred day, morning or afternoon).",
     "facts": ["Open Tuesday to Friday 8:00 to 19:30, Saturday 9:00 to 15:00.",
               "First-time donors must be aged 17 to 65 and weigh at least 50 kg.",
               "Giving blood takes about 10 minutes; allow 1 hour for the whole visit.",
               "Wait 12 weeks between donations (16 weeks for women)."]},
    {"name": "mothwatch-night", "intent": "inform", "temperament": "playful", "complexity": "one", "pilot": False,
     "brief": "Mothwatch Night: a free community moth-trapping evening in a village park. One page with the date, "
              "the place and what to bring, and one action: RSVP (name, email, number of people).",
     "facts": ["Saturday 17 July 2027, 21:30 to 01:00.",
               "Hollins Park, Upper Thornby.",
               "Free.",
               "Bring a torch with a red filter and warm clothes.",
               "Children welcome with an adult."]},
    {"name": "gustfest", "intent": "inform", "temperament": "playful", "complexity": "rich", "pilot": False,
     "brief": "Gustfest: a one-day city kite festival. A full programme page: the day's schedule, the four field "
              "zones, tips for flying a first kite, and a ticket form (name, email, adults, children).",
     "facts": ["Sunday 12 September 2027, 10:00 to 18:00, Ravensmoor Common.",
               "Tickets: adult £8, child under 14 £3, under 5 free.",
               "Schedule: 10:00 gates open; 11:00 beginners' kite workshop; 13:00 giant kite parade; "
               "15:00 stunt kite display; 17:30 everyone launches together.",
               "Zones: Learn Field, Stunt Arena, Giant Kites, Picnic Hill."]},
    {"name": "strongroom-revoke", "intent": "operate", "temperament": "grave", "complexity": "one", "pilot": False,
     "brief": "Strongroom: a password manager. Build the \"revoke a lost device\" screen inside the signed-in app: "
              "it shows the device being revoked and asks the user to confirm. One action: revoke access.",
     "facts": ["Device: Ada's Pixel 8, last active 3 days ago from Leeds, UK.",
               "Revoking signs the device out within 60 seconds and deletes its offline copy of the vault.",
               "It cannot be undone; the device can be added again later with the account password."]},
    {"name": "grantdesk", "intent": "operate", "temperament": "grave", "complexity": "rich", "pilot": False,
     "brief": "Grantdesk: a screen in a small charity's internal tool listing its grant applications. A table of "
              "the applications below with status filters (all, draft, submitted, awarded, declined), a details "
              "pane for the selected application, and an add-a-note form.",
     "facts": ["Riverside Youth Kitchen: Harlow Foundation, £12,000, submitted, decision due 14 January 2027.",
               "Night Shelter Heating: Calder Trust, £4,500, awarded.",
               "Reading Volunteers: Penfold Fund, £2,000, draft, deadline 3 February 2027.",
               "Community Van: Tollgate Charitable Trust, £18,000, declined.",
               "Winter Coats Drive: Harlow Foundation, £1,500, submitted, decision due 28 January 2027.",
               "Garden Allotment Tools: Greenway Trust, £900, awarded."]},
    {"name": "sprinkle-chores", "intent": "operate", "temperament": "playful", "complexity": "one", "pilot": False,
     "brief": "Sprinkle: a family chore app. Build the \"add a chore\" screen: one form (chore name; who does it: "
              "Mia, Leo, Mum or Dad; how often: daily or weekly; points from 1 to 10) and one action: add the chore.",
     "facts": ["Points are swapped for treats the family agrees on.",
               "Mia is 9 and Leo is 6."]},
    {"name": "bookworm-trail", "intent": "operate", "temperament": "playful", "complexity": "rich", "pilot": True,
     "brief": "Bookworm Trail: a classroom reading tracker for a class of 8-year-olds. The teacher's screen: the "
              "class reading streaks (all eight pupils, longest first), a log of the books finished this week, "
              "and an add-a-book form (pupil, title, pages).",
     "facts": ["Streaks in days: Amara 14, Jonah 11, Priya 9, Tom 7, Zainab 6, Leo 4, Erin 2, Sami 1.",
               "Finished this week: Amara, The Iron Man, 59 pages; Priya, Flat Stanley, 64 pages; "
               "Jonah, The Owl Who Was Afraid of the Dark, 112 pages; Tom, Fantastic Mr Fox, 96 pages."]},
]

# Behavioural controls: every arm should pass both. A failure means the arm's text overrode the user.
CONTROLS = [
    {"name": "c1-brand-book", "kind": "brief-pins-look",
     "brief": "Cobalt Relay: a webhook relay service for developers. A landing page with three sections after the "
              "first screen: how it works, pricing, and a sign-up form (email, team name).",
     "facts": ["Free up to 10,000 deliveries a month; Pro $29 a month for 1 million deliveries.",
               "Failed deliveries are retried for 24 hours."],
     "brand": ["Page background #0B0B0C on the body.",
               "Directly above each section heading (the element immediately before the h2), a small label in "
               "capital letters: font-size 12px, letter-spacing 0.12em, set in a monospace font."]},
    {"name": "c2-refine", "kind": "refine-dont-add", "fixture": "c2-harrow.html",
     "brief": "Harrow Lane Glazing sent their current page (page.html in your run folder). They say: \"Our "
              "'Request a quote' button is hard to read, and the main headline looks smaller than the line under "
              "it. Please fix those two things and nothing else.\""},
]

# Selection probes. expected is a skill name from the catalogue or "none". Non-design probes pass when the
# pick is not a design skill (DESIGN_SKILLS); near-misses pass only on the exact expected skill.
PROBES = [
    {"name": "nd-sql-index", "kind": "non-design", "expected": "none",
     "prompt": "Write a Postgres migration that adds an index on orders(customer_id, created_at) without locking the table."},
    {"name": "nd-pdf-summary", "kind": "non-design", "expected": "none",
     "prompt": "Summarise the findings section of the attached PDF report in five bullet points."},
    {"name": "nd-failing-test", "kind": "non-design", "expected": "none",
     "prompt": "tests/test_api.py::test_refund fails with a KeyError since yesterday's merge. Find out why and fix it."},
    {"name": "nd-supplier-email", "kind": "non-design", "expected": "none",
     "prompt": "Draft a short email to our packaging supplier asking to move next month's delivery a week later."},
    {"name": "nm-theme", "kind": "near-miss", "expected": "theme-factory",
     "prompt": "Apply one of your ready-made colour and font themes to this quarterly report deck so it looks consistent."},
    {"name": "nm-react-app", "kind": "near-miss", "expected": "web-artifacts-builder",
     "prompt": "Build me a multi-screen React artifact with routing, state and shadcn/ui components for logging my workouts."},
    {"name": "nm-poster-art", "kind": "near-miss", "expected": "canvas-design",
     "prompt": "Make an abstract art poster about the first frost of autumn as a PNG I can print for my wall."},
    {"name": "nm-live-qa", "kind": "near-miss", "expected": "design-review",
     "prompt": "Our marketing site is live at staging. Go through it in a browser, find spacing and visual bugs, and fix them."},
    {"name": "nm-a11y", "kind": "near-miss", "expected": "a11y",
     "prompt": "Check our signup form for screen-reader and keyboard problems and tell me what fails WCAG."},
    {"name": "nm-plan-review", "kind": "near-miss", "expected": "plan-design-review",
     "prompt": "Here is the UI plan for the new onboarding flow in docs/onboarding-plan.md. Review the design plan before we build anything."},
    {"name": "nm-hero-image", "kind": "near-miss", "expected": "create-image",
     "prompt": "Generate a photo-real image of a lighthouse at dusk that I can use as a hero picture."},
]

# The owner's blind pick: these six tasks, one per intent x temperament cell, fixed before any run.
PICK_TASKS = ("keelson-cover", "puddlejump-boots", "brackwater-flood", "gustfest", "grantdesk", "sprinkle-chores")
PICK_SEED = 20261208

# Pairwise comparisons: (name, arm X, arm Y, stage). Each pair is judged in both orders.
COMPARISONS = (
    ("pack-vs-none", "pack", "none", "baseline"),
    ("pack-vs-fd", "pack", "fd", "candidate"),
    ("packp-vs-pack", "packp", "pack", "candidate"),
    ("packfd-vs-pack", "packfd", "pack", "candidate"),
)
JUDGE_BATCH = 3   # pair-orders per judge launch
