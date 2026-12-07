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

    nonblank is True when the decoded pixel bytes are not (almost) one repeated value.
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
                width, height = struct.unpack(">II", body[:8])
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
    counts = {}
    for b in raw:
        counts[b] = counts.get(b, 0) + 1
    modal = max(counts.values())
    nonblank = len(counts) >= 8 and (len(raw) - modal) / len(raw) > 0.005
    return (width, height, nonblank)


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
