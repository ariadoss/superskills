"""Put a transcriber's word times onto the script's own words. Pure, no I/O.

A "word" is a whitespace-separated run of the script, punctuation and all.
Matching works on sub-tokens: "word-by-word" is three, "12" is "twelve".
"""
import difflib
import re

_BRACKETED = re.compile(r"\([^()]*\)|\[[^\[\]]*\]")
# Hyphens, slashes, the Unicode dashes, and the point inside a number.
_SPLIT = re.compile("[\\s\\-/\u2010-\u2015]+|(?<=[0-9])\\.(?=[0-9])")
_ONES = ("zero one two three four five six seven eight nine ten eleven twelve thirteen "
         "fourteen fifteen sixteen seventeen eighteen nineteen").split()
_TENS = "twenty thirty forty fifty sixty seventy eighty ninety".split()


def whisper_words(data):
    """[(text, start_s, end_s)] from whisper-cli's -ojf JSON, sound notes dropped."""
    items = data.get("transcription") or []
    texts = [item.get("text") or "" for item in items]
    # A note like "(clears throat)" spans items, so blank it in the joined text.
    # NUL keeps the length, so each item can be cut back out by position.
    joined, found = "".join(texts), 1
    while found:
        joined, found = _BRACKETED.subn(lambda m: "\0" * len(m.group()), joined)
    words, at, glue = [], 0, False
    for item, raw in zip(items, texts):
        kept = joined[at:at + len(raw)]
        at += len(raw)
        text = kept.replace("\0", "").strip()
        if not text:
            glue = False
            continue
        start = item["offsets"]["from"] / 1000.0
        end = item["offsets"]["to"] / 1000.0
        # No leading space: the rest of the word before it ("don" + "'t").
        if glue and not kept[0].isspace():
            before, first, _ = words[-1]
            words[-1] = (before + text, first, end)
        else:
            words.append((text, start, end))
        glue = True
    return words


def _number(n):
    if n < 20:
        return [_ONES[n]]
    if n < 100:
        return [_TENS[n // 10 - 2]] + ([_ONES[n % 10]] if n % 10 else [])
    size, name = (1000, "thousand") if n >= 1000 else (100, "hundred")
    return _number(n // size) + [name] + (_number(n % size) if n % size else [])


def _tokens(text):
    text = re.sub(r"(?<=[0-9]),(?=[0-9]{3})", "", text.casefold())
    out = []
    for part in _SPLIT.split(text):
        # Apostrophes (straight or curly) go with the rest of the punctuation.
        token = "".join(c for c in part if c.isalnum())
        if re.fullmatch(r"0|[1-9][0-9]{0,5}", token):
            out.extend(_number(int(token)))
        elif token:
            out.append(token)
    return out


def _share(tokens, start, end):
    """Split a time span over tokens in proportion to their letter counts."""
    total = sum(len(t) for t in tokens)
    spans, done = [], 0
    for token in tokens:
        first = start + (end - start) * done / total
        done += len(token)
        spans.append((first, start + (end - start) * done / total))
    return spans


def align(script_text, heard):
    """Return ([[word, start, end], ...], matched_count) for the script's words.

    A word with no letters or digits cannot be heard, so it counts as matched
    whenever anything at all was.
    """
    script = script_text.split()
    wanted, owner = [], []
    for index, word in enumerate(script):
        for token in _tokens(word):
            wanted.append(token)
            owner.append(index)
    got, times = [], []
    for text, start, end in heard:
        tokens = _tokens(text)
        got.extend(tokens)
        times.extend(_share(tokens, start, end))

    spans = [None] * len(wanted)
    hit = [False] * len(wanted)
    matcher = difflib.SequenceMatcher(None, wanted, got, autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":
            spans[i1:i2] = times[j1:j2]
            hit[i1:i2] = [True] * (i2 - i1)
        elif tag == "replace":
            spans[i1:i2] = _share(wanted[i1:i2], times[j1][0], times[j2 - 1][1])
        elif tag == "delete":
            if not times:
                start = end = 0.0
            else:
                start = times[j1 - 1][1] if j1 else times[0][0]
                end = times[j1][0] if j1 < len(times) else times[-1][1]
            spans[i1:i2] = _share(wanted[i1:i2], start, max(start, end))

    own = [[] for _ in script]
    for token_index, word_index in enumerate(owner):
        own[word_index].append(token_index)
    words, matched, last = [], 0, 0.0
    if heard:
        last = min(start for _, start, _ in heard)
    for word, mine in zip(script, own):
        if mine:
            start = min(spans[i][0] for i in mine)
            end = max(spans[i][1] for i in mine)
            matched += all(hit[i] for i in mine)
        else:
            start = end = last
            matched += any(hit)
        start = max(start, last)
        last = max(end, start)
        words.append([word, round(start, 3), round(last, 3)])
    return words, matched


def reply(words):
    """The character timing shape of an ElevenLabs with-timestamps reply."""
    characters, starts, ends = [], [], []
    for index, (word, start, end) in enumerate(words):
        if index:
            characters.append(" ")
            starts.append(words[index - 1][2])
            ends.append(start)
        step = (end - start) / len(word)
        for k, char in enumerate(word):
            characters.append(char)
            starts.append(start + step * k if k else start)
            ends.append(end if k == len(word) - 1 else start + step * (k + 1))
    return {"alignment": {"characters": characters,
                          "character_start_times_seconds": starts,
                          "character_end_times_seconds": ends}}
