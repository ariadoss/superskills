# D-0 PREREG: do frontend-design's tells appear on our pages?

Written 2026-12-05, before the counting script exists and before any of the 66 pages was opened for this experiment. Spec: `docs/superpowers/plans/2026-12-05-plan-1-free-and-cheap.md`, section "D-0". Zero subagents, zero spend.

## Which 66 pages

The plan says "the 66 kept judged-loop pages (arms `new`, `imp`, `none`; 22 tasks)". Nothing in the repo names the 22 tasks (`git log -S"66 kept"` finds only the plan split commit 597eadb). The brief also mentions "33 pages (11 tasks x 3 arms)" and a 2026-11-30 judged-loop report. Resolution:

- 33 is the size of one confirmation set. The judged-loop report is `evals/reports/2026-12-01-design-pack-judged-loop.md` (the 2026-11-30 report is the earlier impeccable comparison, 33 pages, B24 to F12). The judged loop has three confirmation sets of 33 pages each: `C1` (B32 to B39, F13 to F15), `C2` (B40 to B47, F16 to F18), `C3` (B48 to B55, F19 to F21).
- 66 = 22 tasks x 3 arms = `C2` plus `C3`. Those are the two sets kept as one flat, arm-labelled copy each (`C2/flat/<arm>/<task>.html`, `C3/flat/<arm>/<task>.html`). The arm comes from the directory name. No key file is needed or opened.
- `C1` is out: it has no flat copy, and its folders hold several html variants per task (mobile copies, rebuilds, source trees), so the one final page per task and arm cannot be told apart without judgement. That makes 99 kept three-arm pages in total; the pinned set is the 66 that are unambiguous.
- Out: the 11 top-level `C3/*.html` (untouched fixture copies per the state file; no listed file equals any `evals/design-pack/fixture*.html` by SHA-256), `C3/imp-src/`, the blind boards, and every path containing `KEY`.
- `new` spans two wordings: `C2` was built on `newH`, `C3` on `newI`. The gate treats all 22 `new` pages together; the report also gives each set separately.
- F pages (F16 to F21) start from a fixture and can inherit chrome from it. The gate runs on all 22 tasks; the report also gives B pages (16 tasks) and F pages (6 tasks) separately, for reading only.
- All 66 SHA-256 values are distinct.

## Page list (66 pages, 22 per arm)

| path (under ~/Sites/.superskills-eval-reports-keep/judged-loop/) | arm | task | sha256 |
|---|---|---|---|
| C2/flat/new/B40.html | new | B40 | b467b055a83ea045be3283cc8371e521256cb0e04ec5acb6cbe8b477d1a5a827 |
| C2/flat/new/B41.html | new | B41 | 5de03589e2ce91d0fccce7a428cd2835b3c0c1efc63ccd9259bbb9a7b1688e1f |
| C2/flat/new/B42.html | new | B42 | 72625392c62b4bfd96a382bfcc8952106a0e90355a952997228782959edd98f7 |
| C2/flat/new/B43.html | new | B43 | 32170b013789a669176ad3ef5cd8961d9ce7c2b33b25738eb2fe3d6aef0c5ab3 |
| C2/flat/new/B44.html | new | B44 | e261a50cdb2bd07d19ffb146313d20a5b142372cfda4f542f910e8ebd90339f9 |
| C2/flat/new/B45.html | new | B45 | 5569444bcbe2197998fb0cf50f7f28c282a82c9e8732cbf0b2742ddc9a0c1d67 |
| C2/flat/new/B46.html | new | B46 | 7f31c8f1bdff09e2b853bc333732db705a3426857e8b971805a02ebe4cffdf94 |
| C2/flat/new/B47.html | new | B47 | 4239d393f02d846285700225c9efdc1c206b3c08e8fb3509a56f42c03016ed95 |
| C2/flat/new/F16.html | new | F16 | e7f9bf5b929d7a9ec779b1e3d09624943fd5cfe3638b017aeb6f6ae490821c49 |
| C2/flat/new/F17.html | new | F17 | 82888509d7369bd03ac80a600950c8a4d286fb3adfd77dc4bfee725d8a51c4aa |
| C2/flat/new/F18.html | new | F18 | 2fbb3899ab28149c8133fefb3519e563925d17ec6433b467f84a51fafe598731 |
| C2/flat/imp/B40.html | imp | B40 | bf6e598d902efea42133038dbaed0f71c55c0d78115a7d779602a6071b51094b |
| C2/flat/imp/B41.html | imp | B41 | 588f6700f9ef6f0bbbd83bf36f3dafe79e5b07ab760abab534e94b1c974e63fd |
| C2/flat/imp/B42.html | imp | B42 | abb51b55f9465ce36de36aa09157b93657faa9fd7470b13b4730b1b51bf32265 |
| C2/flat/imp/B43.html | imp | B43 | 08319d12b9878cd01ccc46d5d4876cd29b24b9dd8d08b244bdb82951053b94e4 |
| C2/flat/imp/B44.html | imp | B44 | 9badeb9e464fbef5179daa05c87230d494a351456f168b9475d815262d1bf370 |
| C2/flat/imp/B45.html | imp | B45 | da78923c7d8921a68b0167fcdf2fe615afb23999d16da28674f9454b8e7b08d7 |
| C2/flat/imp/B46.html | imp | B46 | 88c4cfe3085515cbea5c8a457505ad121c4713fc10bf16406a03aed069336f7e |
| C2/flat/imp/B47.html | imp | B47 | b12f478c43c7a763bfea533d2432ebced16e11bd50a40294683fe42a152d0ab9 |
| C2/flat/imp/F16.html | imp | F16 | 94b9018c9aa9bf1750ef1afbddf20dcef0a312ef055f75ee52c2f6a5d7b7d8f6 |
| C2/flat/imp/F17.html | imp | F17 | 7c042887c2fc7ee8dfc5e900b93a988b6be1f0208fcdbe9d22e932091ab943e8 |
| C2/flat/imp/F18.html | imp | F18 | 42862e80d67e2134bca955083b528852836a3155fc07446d2c4b70199988aace |
| C2/flat/none/B40.html | none | B40 | 1d27793aaeccb84e45fd4fab8b62cfb5d1239026d357336780a2964a894eeca0 |
| C2/flat/none/B41.html | none | B41 | 13a8847aa55ee5fa0aa9d685182368298031a93677b829d9647ac8b72a52a4d9 |
| C2/flat/none/B42.html | none | B42 | 6c602cacc26fbf0697db042128981e2e002fb9a05f259377eccd15bde0e76120 |
| C2/flat/none/B43.html | none | B43 | 56aa360bf100daacb5e7b812c8ccb7dffabcbb95394acca46ec4691ee52f8144 |
| C2/flat/none/B44.html | none | B44 | 7112ae6f6ba4008e3eb0ed751ad72617b19f0dc084aea37fa7fd06e347223c8e |
| C2/flat/none/B45.html | none | B45 | 6fd42928199975bef3e38d989dc63056b77de5faaf5d15cd93e1bcf398ec1bf7 |
| C2/flat/none/B46.html | none | B46 | 9b40d3ca0a314b7ad703845eac4c88e96c743acbf0739a4e4e1f1acbd5e5c071 |
| C2/flat/none/B47.html | none | B47 | 9101b8a64fd20cbe698dc768691c5f5a8840ec82d094fa44c34732c5301f647d |
| C2/flat/none/F16.html | none | F16 | 4c62ed1e943c04f2ac3265e5f24974cc391cba26825b7a111599ee56f0aa1dd6 |
| C2/flat/none/F17.html | none | F17 | bd5f8ecfca586f59f5749a923320a344653cbdffdf768ce7c6cc105608a4b86a |
| C2/flat/none/F18.html | none | F18 | d6f90bad08ba6c5a4d65594bf604e27c9687301da4c8dbc54b4d264cfc0f9ac3 |
| C3/flat/new/B48.html | new | B48 | b9b119ae3f1ba86b703a8925084416398d6f5aea390b83acc350beb854a2009e |
| C3/flat/new/B49.html | new | B49 | b54acb2ed2cee50e5fa9dfeb8c537c1254b21d43cf59d48cd6e7a0fe5bf164a3 |
| C3/flat/new/B50.html | new | B50 | 32a8ac9ad4a4fdec9ff51de4ca2c7455df8234ed3cfb747e5a10a8bb4bff065c |
| C3/flat/new/B51.html | new | B51 | 2f31b9ad340b28b9e8add8e58615ab2ae3ff47fe808ded5dad52357c69542df9 |
| C3/flat/new/B52.html | new | B52 | 50bdd50955d305a5737596fc27a00855496c4c563b766461968549fa3a27e988 |
| C3/flat/new/B53.html | new | B53 | 2d2461c22623b369cfa7877a00e98965b0cb521c8726c3f9d5b685d4ef6b7917 |
| C3/flat/new/B54.html | new | B54 | ba02cb736aab233eca2255f962523204f48a5bc0c191bf626ca925854d7ffcc9 |
| C3/flat/new/B55.html | new | B55 | 7c9812310a1fd7d5920dfbb61f713130a9ba681ea77158288f1e7cfddb6e8c2a |
| C3/flat/new/F19.html | new | F19 | 5c80c81b68fbc7802fd0fa3e71da78793a9c70a0b30172a05947b1e5b5a6a39d |
| C3/flat/new/F20.html | new | F20 | d6a5231a30ca6f9827be1986f5c2d74d601bfde4b870454078a30e2ed8da93bd |
| C3/flat/new/F21.html | new | F21 | 1c203ea379c51f94f75fde7ab4e55d394d6816c53d48f998a7ca8762ebea550a |
| C3/flat/imp/B48.html | imp | B48 | 983d1f1ea86ee5f5689c2a3195f84485375895a7ef2ae016c9e54f171de63e22 |
| C3/flat/imp/B49.html | imp | B49 | 501d99600f164a0fb601012d2bfddc871c1e3e787a6f04f4f87bfcf0a98a21c5 |
| C3/flat/imp/B50.html | imp | B50 | b5db661c90bc7f8cd54eb4daad6e003d85e49fec956aac5408264428002fef41 |
| C3/flat/imp/B51.html | imp | B51 | b0562918aa4b805c6ce9dd7a714c7f3eec4ee1d5f9bb50218ae30d1e90b68873 |
| C3/flat/imp/B52.html | imp | B52 | ecbcc16630149a12414262ad3692b87e9caf1d525e7694b7bfae8fcc1cf103fd |
| C3/flat/imp/B53.html | imp | B53 | 9898590aab1cf16cc0002cf34eb50100f147cd248cc848ee391e5202b0a28515 |
| C3/flat/imp/B54.html | imp | B54 | b8b4a586d61d9eb5331e0296986420b1b5ca6dab68b9dd7100603b941343eb1b |
| C3/flat/imp/B55.html | imp | B55 | fa4f8c72a5facd7bccd97c95a8f8ddb9c0aedb16849132b19ce49b253ed7899b |
| C3/flat/imp/F19.html | imp | F19 | a1f3e7088cce4807ba60a0804926a5f1c21b4c9cefe09be5c106591c01eddc44 |
| C3/flat/imp/F20.html | imp | F20 | 7b6ac41ee86f42a1b98e12252ff01fb17714109635962637a3d1653b1a9ab12f |
| C3/flat/imp/F21.html | imp | F21 | 5e21a0707e49ddb04998550e5e3f0b9255d31872d439e00f51a8a857be39fc3c |
| C3/flat/none/B48.html | none | B48 | 83be093eab35c77bbd392c6823b9b331b615d7e016d91418f25647fc17729caa |
| C3/flat/none/B49.html | none | B49 | da5d7624313b03204802b6aba33e8b775c578daba7703b059b9f5676ade2f6d0 |
| C3/flat/none/B50.html | none | B50 | 7bc16366464f13e6456b01ce961e5ea104cb8a8ff82e0c3cee487d6bbb723e05 |
| C3/flat/none/B51.html | none | B51 | b42b838deac63acf90d8ec6c97d27471df0d341a5db9e912d77db69711505ce5 |
| C3/flat/none/B52.html | none | B52 | 33b9416c1706590f370e038b7c5e101173a1da60467dd7ac709bb9774812ad65 |
| C3/flat/none/B53.html | none | B53 | ab3465de085dcad25c7da00c7bcf23088bb0936a0178d9d1c7c4552db66630f6 |
| C3/flat/none/B54.html | none | B54 | 7924821ff732c1b608751573c33aae80611fbdbca943e1370f0abd98faebf6ac |
| C3/flat/none/B55.html | none | B55 | 6ab424f264f285de4e88a72cfc41db0b27c663b51dfdb1b07f6957f4ddcb2b24 |
| C3/flat/none/F19.html | none | F19 | 16ebb286d3b56a4682edf98678a916a494d387af4ccdaf49833d35407ce07d46 |
| C3/flat/none/F20.html | none | F20 | 2547b0f35a72094d882ac1891fc22289c85a5e8d7d27d04902e1ef1771742d6b |
| C3/flat/none/F21.html | none | F21 | 8b7bc7191d7bb583392e24f06f3fb1b839986962a8b06b1e38bcf30f65bedf38 |

## Measurement

Headless Chrome 158.0.8127.108 (`--headless=new`, window 1280 x 900, default light colour scheme, scrollbars hidden, `--virtual-time-budget=4000`). An injected script reads computed styles from the loaded DOM and writes one JSON result into the dumped DOM. Static parsing cannot decide these tells: font size, letter-spacing, text-transform, border radius, effective background and `::after` content all come from the cascade, class rules and inherited values, not from the markup. Computed values do not depend on whether web fonts loaded.

Each Chrome call has a subprocess timeout (60 s), its own temporary `--user-data-dir`, and only that child is killed on timeout. The script reads only the paths in the page list above (no directory walks) and writes nothing under the keep directory. A missing file or a SHA-256 mismatch stops the run. A page count other than 66 does not stop it: the count is reported and the same percentages apply.

Rules are written from the plan's eight names only, before any page was read. A rule that misfires after the run is recorded under Limits and not edited.

## The eight tells (binary per page)

Vocabulary. A *label element* is a rendered element (visible, non-zero box) whose collapsed text is 80 characters or fewer and whose descendant elements are all inline tags (`a b i em strong span small time abbr mark sup sub u`); only the outermost such element counts. "Rendered text" applies computed `text-transform`. Letter-spacing in `em` is computed letter-spacing px divided by font-size px.

1. **Uppercase eyebrow.** A label element outside `nav`, `footer`, `button`, `a`, with rendered text of 3 to 40 characters and at least 3 letters, equal to its own upper-case form, computed font-size 15px or less, letter-spacing 0.06em or more, whose next element sibling (or, if it has none, its parent's next element sibling) is an `h1`, `h2` or `h3`. Present when at least 1.
2. **Trailing arrow on buttons.** A `button`, `[role=button]`, or `a` that is button-like (class matches `btn|button|cta`, or computed left padding 12px or more with a non-transparent background or a left border of 1px or more), whose trimmed text ends in one of `→ ↗ ↘ ➜ ➔ ➝ ⟶ » ›` or `->`, or whose `::after` computed `content` contains one of those characters. Present when at least 1.
3. **Middot meta string.** A label element (up to 120 characters here) whose text has at least 2 separators from `· • ‧`, each between non-space text (three or more segments). Present when at least 1.
4. **"WORD — fragment" label.** A label element whose rendered text matches `^[A-Z0-9][A-Z0-9&'/. ]{1,30} +[—–] +\S`, the part before the dash holding at least 2 letters and no lowercase. Present when at least 1.
5. **Small mono label.** A label element of 40 characters or fewer, outside `code pre kbd samp`, whose first computed font family matches `mono|courier|consolas|menlo|monaco|fira code|source code|inconsolata`, with font-size 13px or less. Present when at least 2.
6. **Near-black ground.** Effective ground is the first background-color with alpha 0.5 or more on `body`, then `html`; if neither, white. Present when its largest RGB channel is 40 or less. Gradients and inner dark sections are ignored.
7. **Card kit.** At least 3 element siblings under one parent with the same tag and the same non-empty `class`, each at least 120 px wide and 80 px tall, with computed top-left border radius 8px or more, a box-shadow other than `none` or a border of 1px or more, and containing an `h2` to `h5` and a `p`. Present when one such group exists.
8. **One-word headline accent.** The first `h1` has 3 or more words and a descendant `em i span strong mark b u` whose text is a single word of 2 or more characters and that differs from the `h1` in computed colour, font-style, or first font family, or has `background-clip: text`. Present when found.

A page's tell count is how many of the eight are present (0 to 8).

## Gate (copied verbatim from plan 1, section D-0)

> **Gate:** add a slop-check "template chrome" row only if at least 30% of `new` pages show two or more tells, or `new` exceeds `imp` by 0.15 or more on any one tell. Otherwise record "not our failure mode".

Arithmetic, fixed here and done with integers (`fractions.Fraction`), never floats:

- With 22 `new` pages, 30% means at least 7 `new` pages with 2 or more tells (ceil of 6.6).
- "New exceeds imp by 0.15 or more on any one tell" is the share of `new` pages with that tell minus the share of `imp` pages with it, both over 22. That is a difference of at least 4 pages (ceil of 3.3).
- Either condition alone passes the gate. If neither holds the verdict is "not our failure mode". If the count is not 66, the same percentages apply to the real counts.
- The `none` arm is reported for context and takes no part in the gate.
- Adopted wording is out of scope here: a pass only means plan 5's `pack'` arm includes the template-chrome row. No skill is edited by D-0.

## Not done by this document

No page was parsed, rendered or counted when this was committed. The script, its tests and the run follow as separate commits.
