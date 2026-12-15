# NOTICE: provenance of /copyedit data

The scripts here are original work released under this repository's MIT license.

## Rule data

The skill ships these rule data files, both written for this skill in its
own wording:

- `toolkit/data/a_an_words.json`: words known to take "a" or "an".
- `toolkit/data/never_valid.json`: phrases that are never correct.

The flag-only phrase lists (`toolkit/data/weasel.json`, `wordy.json`,
`cliche.json`, `turkey-city.json`) are also our own wording; none is copied from
another project.

`toolkit/data/irregular_participles.json` and `toolkit/data/participle_adjectives.json`
(the word lists behind the passive-voice flag) are our own wording too.

`toolkit/data/thresholds.json` holds this skill's own advisory defaults for
`--report`, each with a reason in our own words; none comes from another product.

No third-party rule lists are bundled yet. When lists from write-good
(MIT, <https://github.com/btford/write-good>) or proselint (BSD-3-Clause,
<https://github.com/amperser/proselint>) are added later, each
entry will be recorded here with its upstream URL and revision.

## Dependency on humanize

`/copyedit` reuses the public sibling `/humanize` toolkit in this repository
(literal masking and text I/O) through the single shim
`toolkit/humanize_link.py`. It falls back to the installed `humanize_toolkit`
package when the sibling tree is absent.

## Distribution

There is no standalone export script for `/copyedit`: it cannot run without
the humanize toolkit, so publishing it as its own repo is deferred.
