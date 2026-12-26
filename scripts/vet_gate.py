#!/usr/bin/env python3
"""vet_gate.py: pass or hold one repo's change between a vetted commit and HEAD.

Usage: python3 -I vet_gate.py --repo <git dir> --base <40 hex|-> --scanner <abs vet_scan.py>
                              [--path <prefix>]... [--accept <head sha>]
       (--batch-files N and --batch-bytes N shrink the scan batches, for tests)

"--base -" is the empty tree: every file at HEAD counts as changed. --path limits the
change to those prefixes. Exit 0 pass, 4 hold, 2 bad arguments. Prints one JSON object:

  verdict         "pass" or "hold"
  base            the --base argument, lowercased
  head            the commit that was scanned ("" if none could be resolved)
  changed         number of added, modified or retyped paths
  batches         number of scanner runs over the HEAD versions
  reasons         why it holds (kept when accepted)
  findings        every scanner finding in the changed text files: rule, severity, path, line,
                  snippet, note, plus new (not produced by the base version of that file) and
                  blocking (new and block-floor)
  skipped         scanner skips: [{path, reason}]
  skipped_binary  changed binary files; only media whose extension and first bytes agree, not
                  executable, do not hold
  accepted        the --accept sha when it turned a hold into a pass, else null

Holds that --accept <scanned HEAD> overrides: a new block-floor finding, a symlink, gitlink or
unknown file mode, an unsafe or case/NFC-colliding path, an unknown binary, a NUL in a text
file, a line in an oversized file that had to be cut to chunk it, and anything the scanner
skipped (an archive, a file too large and the like: the user accepting has read it, the scanner
has not).
Holds it never overrides, because the gate could not do its own job: a missing or in-repo scanner,
a missing base or HEAD, a git or scanner error, a truncated batch, a file the gate could
not write for the scanner, and "-" finding no text file to scan.
Known limits, accepted:
- VS007 reports once per file, so a new upload call in a file whose base already had that
  VS007 finding is not marked new.

Reads the repo's objects by id; never imports, enters, or runs anything from <repo>.
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
from collections import Counter
from pathlib import Path

EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
BATCH_FILES = 3000
BATCH_BYTES = 40_000_000
CHUNK = 900_000  # under the scanner's 1,000,000-byte file cap
OVERLAP = 8_192
SNIFF = 8_192
REGULAR = ("100644", "100755")
LINKS = {"120000": "symlink", "160000": "gitlink"}
BOMS = (b"\xff\xfe", b"\xfe\xff")  # UTF-16 text
ANY_BOM = (*BOMS, b"\xef\xbb\xbf")
WHOLE_FILE_RULES = {"install_hook_rule": "VS005", "exfil_rule": "VS007"}  # one chunk is not enough to judge
TWO_LINE_RULES = ("VS001", "VS004")  # the scanner also matches these across a line and the next
EOL = re.compile(rb"\r\n|\r|\n")
TEXT_EOL = re.compile(r"\r\n|\r|\n")  # the scanner's line numbering
PADDING = re.compile(r"([^\S\r\n])[^\S\r\n]{63,}")  # a long run of blanks within one line


class Git:
    """Read-only git on one repo, deaf to the caller's GIT_* variables, the repo's hooks,
    replace refs and any repository further up the tree."""

    def __init__(self, repo):
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env.update(GIT_NO_REPLACE_OBJECTS="1", GIT_CEILING_DIRECTORIES=str(repo.parent))
        self.cmd = ["git", "-C", str(repo), "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
                    "--literal-pathspecs"]

    def run(self, *args):
        return subprocess.run([*self.cmd, *args], capture_output=True, check=True, env=self.env).stdout

    def changes(self, base, head, prefixes):
        """[(old mode, new mode, old id, new id, path)] for every path added, modified or retyped."""
        fields = self.run("diff", "--raw", "-z", "--no-abbrev", "--no-renames", "--ignore-submodules=none",
                          base, head, "--", *prefixes).split(b"\0")
        rows = []
        for meta, path in zip(fields[0::2], fields[1::2]):
            old_mode, new_mode, old_id, new_id, status = meta.decode()[1:].split()
            if status != "D":
                rows.append((old_mode, new_mode, old_id, new_id, path.decode("utf-8", "surrogateescape")))
        return rows

    def blobs(self):
        """A reader: blob id -> bytes, over one `cat-file --batch` process."""
        return Blobs([*self.cmd, "cat-file", "--batch"], self.env)


class Blobs:
    def __init__(self, cmd, env):
        self.proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=env)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.proc.stdin.close()
        self.proc.stdout.close()
        self.proc.wait()

    def __call__(self, oid):
        self.proc.stdin.write(oid.encode() + b"\n")
        self.proc.stdin.flush()
        head = self.proc.stdout.readline().split()
        if len(head) != 3 or head[1] != b"blob":
            raise RuntimeError(f"blob {oid} is not readable")
        data = self.proc.stdout.read(int(head[2]))
        if len(data) != int(head[2]) or self.proc.stdout.read(1) != b"\n":
            raise RuntimeError(f"blob {oid} was cut short")
        return data


def is_binary(data):
    return data[:2] in BOMS or b"\x00" in data[:SNIFF]


def _starts(*prefixes):
    return lambda data: data.startswith(prefixes)


def _mp4(data):
    return data[4:8] == b"ftyp"


def _mp3(data):
    # ID3 tag, or a frame sync other than FF FE, which is the UTF-16 byte-order mark
    return data.startswith(b"ID3") or (data[:1] == b"\xff" and data[:2] not in BOMS
                                       and len(data) > 1 and data[1] >= 0xE0)


_PNG, _JPEG, _FONT = _starts(b"\x89PNG"), _starts(b"\xff\xd8\xff"), _starts(b"\x00\x01\x00\x00", b"true", b"OTTO")
MEDIA = {  # extension -> the test its first bytes must pass
    "png": _PNG, "apng": _PNG, "jpg": _JPEG, "jpeg": _JPEG, "gif": _starts(b"GIF8"),
    "webp": lambda data: data[:4] == b"RIFF" and data[8:12] == b"WEBP",
    "mp4": _mp4, "m4v": _mp4, "mov": _mp4, "mp3": _mp3,
    "woff2": _starts(b"wOF2"), "woff": _starts(b"wOFF"), "ttf": _FONT, "otf": _FONT,
}


def is_media(path, data):
    """Known image, audio, video or font: its extension and its first bytes agree."""
    test = MEDIA.get(path.rsplit(".", 1)[-1].lower()) if "." in path else None
    return bool(test and test(data))


def unsafe(path):
    parts = path.split("/")
    return any(p in ("", ".", "..") or p.lower() == ".git" for p in parts)


def collisions(paths):
    """Groups of paths a case-insensitive, normalizing file system would store as one."""
    groups = {}
    for p in paths:
        groups.setdefault(unicodedata.normalize("NFC", unicodedata.normalize("NFC", p).casefold()), []).append(p)
    return [g for g in groups.values() if len(g) > 1]


def unpadded(data):
    """An oversized file with each long run of blanks cut to one, so padding cannot push the
    two halves of a phrase further apart than the chunks overlap. Line numbers do not move."""
    if len(data) <= CHUNK:
        return data
    text = data.decode("utf-8", "surrogateescape")
    return PADDING.sub(r"\1", text).encode("utf-8", "surrogateescape")


def chunks(data):
    """Yield (part, lines before it, cut mid-line). Parts stay under CHUNK, break at a line end
    where the second half has one, and overlap by at least OVERLAP. A part cut mid-line may hide
    a long match on the seam. A later part that starts with a byte-order mark gets a space before
    it, so the scanner cannot take the mark as the part's encoding."""
    start = lines = 0
    while True:
        end = min(start + CHUNK, len(data))
        midline = False
        if end < len(data):
            cut = data.rfind(b"\n", start + CHUNK // 2, end) + 1
            midline = not cut
            end = cut or end - (data[end - 1:end + 1] == b"\r\n")
        part = data[start:end]
        yield b" " + part if start and part.startswith(ANY_BOM) else part, lines, midline
        if end == len(data):
            return
        nxt = end - OVERLAP
        nxt = data.rfind(b"\n", nxt - OVERLAP, nxt) + 1 or nxt
        nxt -= data[nxt - 1:nxt + 1] == b"\r\n"
        lines += len(EOL.findall(data, start, nxt))
        start = nxt


class Scanner:
    """The trusted scanner, run over batches of blob parts written to a private directory.
    Each part sits in its own numbered folder under its real path, so no two can overwrite."""

    def __init__(self, path, max_files, max_bytes):
        self.path, self.max_files, self.max_bytes = path, max_files, max_bytes
        spec = importlib.util.spec_from_file_location("vet_scan_trusted", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        self.module = module
        # The scanner owns which findings block: the floor of one finding alone.
        self.floor = lambda finding: module.floor([finding], [], False)

    def scan(self, files):
        """files: iterable of (path, bytes). Returns findings and skipped with real paths and
        line numbers, what could not be scanned whole, and the number of batches."""
        result = {"findings": [], "skipped": [], "truncated": False, "batches": 0, "unwritable": [], "midline": set()}
        parts, size = [], 0
        large = {}
        for path, data in files:
            data = unpadded(data)
            if len(data) > CHUNK:
                large[path] = data
            for part, offset, midline in chunks(data):
                if midline:
                    result["midline"].add(path)
                if parts and (len(parts) >= self.max_files or size + len(part) > self.max_bytes):
                    self._run(parts, result)
                    parts, size = [], 0
                parts.append((path, part, offset))
                size += len(part)
        if parts:
            self._run(parts, result)
        self._judge_whole(large, result)
        seen = {}
        for f in result["findings"]:  # the overlap reports a finding twice
            seen.setdefault((f["path"], f["line"], f["rule"], f["note"]), f)
        result["findings"] = [seen[k] for k in sorted(seen)]
        return result

    def _judge_whole(self, large, result):
        """Redo the rules that read a file as a whole, for the files the scanner saw in parts."""
        if not large:
            return
        rules = [rule for rule in self.module.RULES if rule.__name__ in WHOLE_FILE_RULES]
        ids = {WHOLE_FILE_RULES[rule.__name__] for rule in rules}
        result["findings"] = [f for f in result["findings"] if not (f["path"] in large and f["rule"] in ids)]
        texts = {path: self.module.decode_text(data) for path, data in large.items()}
        for rule in rules:
            result["findings"] += rule(texts)

    def _run(self, parts, result):
        result["batches"] += 1
        with tempfile.TemporaryDirectory(prefix="vet-gate-") as tmp:
            written = {}
            for i, (path, part, offset) in enumerate(parts):
                name = f"{i}/{path}"
                try:
                    target = Path(tmp) / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(part)
                except (OSError, ValueError):
                    result["unwritable"].append(path)
                    continue
                written[name] = (path, offset)
            res = subprocess.run([sys.executable, "-I", "-B", str(self.path), tmp], capture_output=True)
            if res.returncode not in (0, 1, 3):
                raise RuntimeError(f"scanner exited {res.returncode}")
            scan = json.loads(res.stdout)
        for f in scan["findings"]:
            path, offset = written[f["path"]]
            result["findings"].append({**f, "path": path, "line": f["line"] + offset})
        for s in scan["skipped"]:
            path = written[s["path"]][0] if s["path"] in written else s["path"]
            result["skipped"].append({"path": path, "reason": s["reason"]})
        if scan["skipped_overflow"]:
            result["skipped"].append({"path": "", "reason": f"{scan['skipped_overflow']} more not listed"})
        result["truncated"] |= bool(scan["truncated"])


def fingerprints(findings, texts):
    """(rule, path, the finding's source lines with whitespace collapsed) for each finding: the
    whole line, because the scanner's snippet is cut short, and for TWO_LINE_RULES the next one.
    VS005 takes the whole file: its line only names the hook, not what the hook runs."""
    lines = {}
    for f in findings:
        path = f["path"]
        if path not in lines:
            lines[path] = TEXT_EOL.split(texts[path].decode("utf-8", "replace"))
        first = f["line"] - 1
        source = lines[path][first:first + (2 if f["rule"] in TWO_LINE_RULES else 1)]
        if f["rule"] == "VS005":
            source = lines[path]
        yield f["rule"], path, tuple(" ".join(line.split()) for line in source)


def review(git, scanner, base, prefixes, report):
    """Fill `report` with the change's findings and every reason to hold it. False when the
    scanner never saw some of the content, which no --accept can stand in for."""
    hold = report["reasons"].append
    rows = git.changes(EMPTY_TREE if base == "-" else base, report["head"], prefixes)
    report["changed"] = len(rows)
    for group in collisions([r[4] for r in rows]):
        hold(f"paths collide on a case-insensitive file system: {group}")
    with git.blobs() as read:
        texts, old = {}, {}
        for old_mode, mode, old_id, new_id, path in rows:
            if unsafe(path):
                hold(f"unsafe path: {path!r}")
            elif mode in LINKS:
                hold(f"added or changed {LINKS[mode]}: {path!r}")
            elif mode not in REGULAR:
                hold(f"unknown file mode {mode}: {path!r}")
            else:
                data = read(new_id)
                if is_binary(data):
                    report["skipped_binary"].append(path)
                    if mode != "100644" or not is_media(path, data):
                        hold(f"binary that is not known, non-executable media: {path!r}")
                    continue
                if b"\x00" in data:
                    hold(f"NUL byte in a text file: {path!r}")
                texts[path] = data
                if old_mode in REGULAR:
                    old[path] = old_id
        if base == "-" and not texts:  # nothing vetted: a coverage gap, not acceptable
            raise RuntimeError(f"no files scanned under {prefixes or 'the whole tree'}")
        head = scanner.scan(texts.items())
        for f in head["findings"]:
            f["blocking"] = scanner.floor(f) == "block"
        suspects = {f["path"] for f in head["findings"]}
        before_texts = {p: read(old[p]) for p in sorted(suspects & old.keys())}
    before_texts = {p: d for p, d in before_texts.items() if not is_binary(d)}
    # Counted, not a set: a second copy of a known finding is new.
    before = Counter(fingerprints(scanner.scan(before_texts.items())["findings"], before_texts))
    for f, mark in zip(head["findings"], fingerprints(head["findings"], texts)):
        f["new"] = not before[mark]
        before[mark] -= not f["new"]
        f["blocking"] = f["blocking"] and f["new"]
        if f["blocking"]:
            hold(f"new block-floor finding {f['rule']} in {f['path']!r}")
    for path in sorted(head["midline"]):
        hold(f"oversized line, cannot chunk safely: {path!r}")
    for path in head["unwritable"]:
        hold(f"could not write for scanning: {path!r}")
    for s in head["skipped"]:
        hold(f"scanner skipped {s['path']!r}: {s['reason']}")
    if head["truncated"]:
        hold("scanner truncated a batch")
    report.update(findings=head["findings"], skipped=head["skipped"], batches=head["batches"])
    return not (head["unwritable"] or head["truncated"])


def decide(repo, base, scanner, prefixes=(), accept=None, max_files=BATCH_FILES, max_bytes=BATCH_BYTES):
    report = {"verdict": "hold", "base": base, "head": "", "changed": 0, "batches": 0, "reasons": [],
              "findings": [], "skipped": [], "skipped_binary": [], "accepted": None}
    fail = report["reasons"].append
    repo, scanner = Path(repo).resolve(), Path(scanner)
    if not scanner.is_absolute() or not scanner.is_file():
        fail(f"scanner missing or not absolute: {scanner}")
        return report
    scanner = scanner.resolve()
    try:
        if any(os.path.samefile(p, repo) for p in [scanner, *scanner.parents]):
            fail("scanner sits inside the scanned repo; refusing a forged tool")
            return report
        git = Git(repo)
        report["head"] = git.run("rev-parse", "--verify", "HEAD^{commit}").decode().strip()
        if base != "-":
            git.run("cat-file", "-e", f"{base}^{{commit}}")
    except (OSError, subprocess.CalledProcessError):
        fail(f"base commit {base} or HEAD not available in the repo")
        return report
    try:
        complete = review(git, Scanner(scanner, max_files, max_bytes), base, list(prefixes), report)
    except Exception as exc:  # fail closed: whatever went wrong, the change was not vetted
        fail(f"gate error: {type(exc).__name__}: {exc}")
        return report
    report["reasons"] = sorted(set(report["reasons"]))
    if not report["reasons"]:
        report["verdict"] = "pass"
    elif complete and accept == report["head"]:
        report.update(verdict="pass", accepted=accept)
    return report


def sha(value):
    if not re.fullmatch(r"[0-9a-fA-F]{40}", value):
        raise argparse.ArgumentTypeError("expected 40 hex characters")
    return value.lower()


def positive(value):
    if int(value) < 1:
        raise argparse.ArgumentTypeError("expected a positive number")
    return int(value)


def main(argv):
    ap = argparse.ArgumentParser(allow_abbrev=False)
    ap.add_argument("--repo", required=True)
    ap.add_argument("--base", required=True, type=lambda v: v if v == "-" else sha(v))
    ap.add_argument("--scanner", required=True)
    ap.add_argument("--path", action="append", default=[])
    ap.add_argument("--accept", type=sha)
    ap.add_argument("--batch-files", type=positive, default=BATCH_FILES)
    ap.add_argument("--batch-bytes", type=positive, default=BATCH_BYTES)
    args = ap.parse_args(argv)  # exits 2 on bad arguments
    sys.dont_write_bytecode = True
    report = decide(args.repo, args.base, args.scanner, args.path, args.accept,
                    args.batch_files, args.batch_bytes)
    print(json.dumps(report, indent=1))
    return 0 if report["verdict"] == "pass" else 4


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
