"""Shared helpers: PNG inspection, message normalisation, Wilson interval, gate verdict."""
import math
import re
import struct
import zlib

Z = 1.959963984540054
PNG_SIG = b"\x89PNG\r\n\x1a\n"


def wilson(k, n, z=Z):
    """95% Wilson score interval for k of n; (0, 1) when n is 0."""
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def png_info(path):
    """(width, height, nonblank) of a PNG, or None when the file is missing or not a readable PNG.

    nonblank is True when more than 0.5% of pixels differ from the most common pixel.
    Pixels are counted after undoing the PNG row filters: filtered bytes are mostly
    zero on any page with a flat background, so counting them calls real pages blank.
    """
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return None
    if not data.startswith(PNG_SIG) or len(data) < 33:
        return None
    pos, idat, width, height = 8, [], None, None
    try:
        while pos + 8 <= len(data):
            (ln,) = struct.unpack(">I", data[pos:pos + 4])
            kind = data[pos + 4:pos + 8]
            body = data[pos + 8:pos + 8 + ln]
            if kind == b"IHDR":
                width, height, depth, ctype = struct.unpack(">IIBB", body[:10])
            elif kind == b"IDAT":
                idat.append(body)
            elif kind == b"IEND":
                break
            pos += 12 + ln
        raw = zlib.decompress(b"".join(idat))
    except (struct.error, zlib.error):
        return None
    if width is None or not raw:
        return None
    pixels = _unfilter(raw, width, height, depth, ctype)
    if not pixels:
        return None
    counts = {}
    for p in pixels:
        counts[p] = counts.get(p, 0) + 1
    nonblank = (len(pixels) - max(counts.values())) / len(pixels) > 0.005
    return (width, height, nonblank)


CHANNELS = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)


def _unfilter(raw, width, height, depth, ctype):
    """Pixels (as byte strings) of a non-interlaced PNG, or [] when the data does not fit."""
    if ctype not in CHANNELS or depth not in (8, 16):
        return []
    bpp = CHANNELS[ctype] * depth // 8
    stride = width * bpp
    if len(raw) < height * (stride + 1):
        return []
    pixels, prev = [], bytearray(stride)
    for y in range(height):
        ftype, row = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = row[i - bpp] if i >= bpp else 0
            b, c = prev[i], (prev[i - bpp] if i >= bpp else 0)
            if ftype == 1:
                row[i] = (row[i] + a) & 0xFF
            elif ftype == 2:
                row[i] = (row[i] + b) & 0xFF
            elif ftype == 3:
                row[i] = (row[i] + (a + b) // 2) & 0xFF
            elif ftype == 4:
                row[i] = (row[i] + _paeth(a, b, c)) & 0xFF
        pixels.extend(bytes(row[x:x + bpp]) for x in range(0, stride, bpp))
        prev = row
    return pixels


def norm(s):
    """Lowercase and keep letters and digits only, so 'orders-feed' matches 'orders feed'."""
    return re.sub(r"[^a-z0-9]", "", str(s).lower())


def console_hit(expected, messages):
    """True when every expected token appears in the normalised text of the reported messages."""
    blob = norm(" ".join(str(m) for m in messages))
    return all(norm(t) in blob for t in expected)


def gate_verdict(base, cand, calibrated=True):
    """The spec gate. base and cand: {"shots_ok": n of 6, "misses": n of 16, "false_alarms": n of 8}.

    A new driver replaces the status quo only with all six screenshot sets correct, at least 3
    fewer misses on the 16 planted cases and at most 1 extra false alarm. A tie keeps the status
    quo. Baseline with fewer than 3 misses cannot be beaten by 3, so the experiment stops there.
    """
    reduction = base["misses"] - cand["misses"]
    extra = cand["false_alarms"] - base["false_alarms"]
    conds = {"all_six_shot_sets_correct": cand["shots_ok"] == cand.get("shots_n", 6),
             "at_least_3_fewer_misses": reduction >= 3,
             "at_most_1_extra_false_alarm": extra <= 1}
    if not calibrated:
        verdict = "uncalibrated"
    else:
        verdict = "replace" if all(conds.values()) else "keep status quo"
    return {"verdict": verdict, "conditions": conds, "miss_reduction": reduction,
            "extra_false_alarms": extra, "baseline_ceiling": base["misses"] < 3}


def newcombe(k1, n1, k2, n2, z=Z):
    """Newcombe hybrid-score 95% interval for p1 - p2 (method 10); (-1, 1) when either n is 0."""
    if n1 == 0 or n2 == 0:
        return (-1.0, 1.0)
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1, z)
    l2, u2 = wilson(k2, n2, z)
    return ((p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2),
            (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2))
