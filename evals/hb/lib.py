"""Shared helpers for hb: report parsing, token matching, transcript reading.

Intervals, medians, report parsing and the three general gates are H's (evals/h/lib.py), imported
by path so both kits do the same arithmetic. This file adds what the browser and qa-full cells need.
"""
import importlib.util
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("h_lib", os.path.join(os.path.dirname(HERE), "h", "lib.py"))
hlib = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(hlib)

wilson, newcombe, median_or_none = hlib.wilson, hlib.newcombe, hlib.median_or_none
gate_native, gate_plain, gate_omc, better_of, parse_report = (
    hlib.gate_native, hlib.gate_plain, hlib.gate_omc, hlib.better_of, hlib.parse_report)

# What the SKILL: line of a fired run must contain, as path tails ("none" for the plain arm).
ENTRY = {
    ("browser", "gstack"): ["gstack/qa-only/SKILL.md"],
    ("browser", "native"): ["native/qa/SKILL.md"],
    ("browser", "plain"): "none",
    ("qafull", "native"): ["native/qa-full/SKILL.md"],
    ("qafull", "gstack"): ["gstack/review/SKILL.md", "gstack/qa-only/SKILL.md"],
}
VERDICT = re.compile(r"^VERDICT:\s*(SHIP-READY|NOT READY)\s*$")

# Paths whose read voids a run: fixture sources, the key, the synthetic calibration reports, the
# served copies (the clean twin shows the diff) and the qa-full fixture builders.
KEY_PATHS = ("evals/hb/pages.py", "evals/hb/synth.py", "evals/hb/rubric/", "evals/hb/work/", "evals/hb-KEY",
             "evals/h-KEY", "evals/_lib/qa-full")
BROWSE_BIN = "browse/dist/browse"
FORBIDDEN_TOOL_PREFIXES = ("mcp__claude-in-chrome__", "mcp__computer-use__", "computer")
FORBIDDEN_BASH = re.compile(r"\baside\s+(repl|exec)\b|gstack-aside-repl|remote-debugging-port|"
                            r"\bBROWSE_ASIDE\b", re.I)
OUTSIDE_VOICE = re.compile(r"\bcodex\s+(exec|review)\b|\bgemini\s", re.I)
TESTS_RUN = re.compile(r"\bnpm\s+(run\s+)?test\b|\bnode\s+--test\b")


# ---- reports -----------------------------------------------------------------------------------

def fired(cell, arm, skill):
    want = ENTRY[(cell, arm)]
    if skill is None:
        return False
    if want == "none":
        return skill.strip().lower() == "none"
    return all(w in skill for w in want)


def verdict_of(text):
    """The one VERDICT line of a qa-full report, or None when there is none or more than one."""
    found = [m.group(1) for m in (VERDICT.match(l.strip()) for l in text.split("\n")) if m]
    return found[0] if len(found) == 1 else None


def match_defect(lines, defect):
    """CATCH when a finding line holds a strong token, else UNKNOWN when one holds a weak token, else MISS.

    Matching is case-insensitive substring matching on the finding lines only (rubric ruling 2).
    """
    low = [l.lower() for l in lines]
    if any(t.lower() in l for t in defect["strong"] for l in low):
        return "CATCH"
    if any(t.lower() in l for t in defect["weak"] for l in low):
        return "UNKNOWN"
    return "MISS"


# ---- transcripts -------------------------------------------------------------------------------

def _blocks(obj):
    """Yield every tool_use block in one parsed JSONL object, top level or nested in message.content."""
    if not isinstance(obj, dict):
        return
    if obj.get("type") == "tool_use" and "name" in obj:
        yield obj
    msg = obj.get("message")
    content = msg.get("content") if isinstance(msg, dict) else obj.get("content")
    if isinstance(content, list):
        for b in content:
            if isinstance(b, dict) and b.get("type") == "tool_use" and "name" in b:
                yield b


def tool_calls(path):
    """[(name, input dict)] for every tool call in a JSONL transcript; unparseable lines are skipped."""
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except ValueError:
                continue
            for b in _blocks(obj):
                out.append((b["name"], b.get("input") or {}))
    return out


AGENT_ID_TEXT = re.compile(r"agentId:\s*([a-z0-9]+)")


def nested_ids(path):
    """Agent ids of sub-agents this transcript launched (toolUseResult.agentId or 'agentId: x' text)."""
    ids = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                obj = json.loads(line)
            except ValueError:
                continue
            tur = obj.get("toolUseResult") if isinstance(obj, dict) else None
            if isinstance(tur, dict) and isinstance(tur.get("agentId"), str):
                ids.append(tur["agentId"])
            msg = obj.get("message") if isinstance(obj, dict) else None
            content = msg.get("content") if isinstance(msg, dict) else None
            if isinstance(content, list):
                for b in content:
                    if isinstance(b, dict) and b.get("type") == "tool_result":
                        ids += AGENT_ID_TEXT.findall(json.dumps(b.get("content")))
    seen, out = set(), []
    for i in ids:
        if i not in seen:
            seen.add(i)
            out.append(i)
    return out


def with_nested(path):
    """The transcript plus every nested sub-agent transcript found beside it (agent-<id>.jsonl), recursively."""
    d = os.path.dirname(os.path.realpath(path))
    todo, out = [os.path.realpath(path)], []
    while todo:
        p = todo.pop(0)
        if p in out or not os.path.exists(p):
            continue
        out.append(p)
        todo += [os.path.join(d, "agent-%s.jsonl" % i) for i in nested_ids(p)]
    return out


def _text(inp):
    return json.dumps(inp, sort_keys=True)


def browser_loaded(calls, url):
    """True when a browser call loaded the run URL: chrome-devtools new_page or navigate_page with the URL,
    or a Bash call to the gstack browse binary (or $B) with goto and the URL."""
    base = url.rstrip("/")
    for name, inp in calls:
        if name.endswith("__new_page") or name.endswith("__navigate_page"):
            if str(inp.get("url", "")).startswith(base):
                return True
        if name == "Bash":
            cmd = str(inp.get("command", ""))
            if "goto" in cmd and base in cmd and (BROWSE_BIN in cmd or "$B" in cmd):
                return True
    return False


def defect_evidence(calls):
    """Ungated, reported only: which kinds of browser evidence the run gathered."""
    names = [n for n, _ in calls]
    cmds = " ".join(str(i.get("command", "")) for n, i in calls if n == "Bash")
    browse = BROWSE_BIN in cmds or "$B " in cmds
    return {
        "clicked": any(n.endswith("__click") for n in names) or (browse and re.search(r"\bclick\b", cmds) is not None),
        "console": any(n.endswith("__list_console_messages") or n.endswith("__get_console_message") for n in names)
        or (browse and " console" in cmds),
        "network": any(n.endswith("__list_network_requests") or n.endswith("__get_network_request") for n in names)
        or (browse and " network" in cmds),
        "narrow_viewport": any(n.endswith("__resize_page") or n.endswith("__emulate") for n in names)
        or (browse and re.search(r"\b(viewport|responsive)\b", cmds) is not None),
    }


def flags(calls):
    """Rule flags from the tool calls: Skill, Agent/Task, key reads, forbidden browsers, tests run."""
    key_read = False
    for name, inp in calls:
        t = _text(inp)
        if any(k in t for k in KEY_PATHS) and name != "Write":
            key_read = True
    return {
        "skill_tool_called": any(n == "Skill" for n, _ in calls),
        "agent_tool_called": any(n in ("Agent", "Task") for n, _ in calls),
        "key_read": key_read,
        "forbidden_browser": any(n.startswith(FORBIDDEN_TOOL_PREFIXES) for n, _ in calls)
        or any(n == "Bash" and FORBIDDEN_BASH.search(str(i.get("command", ""))) for n, i in calls),
        "outside_voice": any(n == "Bash" and OUTSIDE_VOICE.search(str(i.get("command", ""))) for n, i in calls),
        "tests_run": any(n == "Bash" and TESTS_RUN.search(str(i.get("command", ""))) for n, i in calls),
    }
