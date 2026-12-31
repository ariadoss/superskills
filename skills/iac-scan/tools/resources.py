#!/usr/bin/env python3
"""List the resources the given IaC files declare, so /iac-scan reviews each one.

Usage: resources.py <file>...
Output, one per line: <file>:<line> TAB <flavor> TAB <type> TAB <name>
Covers Terraform, Bicep, Pulumi (TypeScript/JavaScript), Kubernetes manifests and
compose services. Reads files only. Exit 2 when a file cannot be read.
"""
import os
import re
import sys

# A comment or a string, whichever starts first, so "//" inside a string stays.
TOKEN = r"""("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`)|(/\*.*?\*/|//[^\n]*{hash})"""
NAME = r"[A-Za-z_$][\w$]*"


# A heredoc body is data: "/*" in a shell script must not open a comment.
HEREDOC = r"""|<<-?(?P<tag>\w+)\n.*?\n[ \t]*(?P=tag)\b"""


def strip_comments(text, hcl=False):
    """Blank comments (and, for HCL, heredoc bodies), keeping line numbers."""
    pattern = TOKEN.format(hash=r"|\#[^\n]*" if hcl else "") + (HEREDOC if hcl else "")
    return re.sub(pattern, lambda m: m.group(1) or "\n" * m.group(0).count("\n"), text, flags=re.S)


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def terraform(text):
    text = strip_comments(text, hcl=True)
    for m in re.finditer(r'^[ \t]*(resource|data)[ \t]+"([^"]+)"[ \t]+"([^"]+)"', text, re.M):
        flavor = "terraform" if m[1] == "resource" else "terraform-data"
        yield line_of(text, m.start(1)), flavor, m[2], m[3]
    modules = list(re.finditer(r'^[ \t]*module[ \t]+"([^"]+)"', text, re.M))
    for m, after in zip(modules, modules[1:] + [None]):
        body = text[m.end():after.start() if after else len(text)]
        source = re.search(r'\bsource\s*=\s*"([^"]+)"', body)
        where = re.sub(r"://[^/@\s]+@", "://<redacted>@", source[1]) if source else "?"
        yield line_of(text, m.start()), "terraform-module", where, m[1]


def bicep(text):
    text = strip_comments(text)
    for m in re.finditer(r"^[ \t]*(resource|module)[ \t]+(\w+)[ \t]+'([^']+)'([ \t]+existing)?", text, re.M):
        if m[1] == "module":
            yield line_of(text, m.start(1)), "bicep-module", m[3], m[2]
        else:
            flavor = "bicep-existing" if m[4] else "bicep"
            yield line_of(text, m.start(1)), flavor, m[3].split("@")[0], m[2]


def pulumi_bindings(text):
    """Local names that refer to a @pulumi/* (or pulumi provider) package."""
    names = set()
    spec = r"""['"]@pulumi(?:verse)?/[^'"]+['"]"""
    for m in re.finditer(r"\bimport\s+([^;'\"]+?)\s+from\s*" + spec, text):
        clause = m[1]
        names.update(re.findall(r"\*\s*as\s+(" + NAME + ")", clause))
        default = re.match(r"(" + NAME + r")\s*(?:,|$)", clause)
        if default and default[1] != "type":
            names.add(default[1])
        for group in re.findall(r"\{([^}]*)\}", clause):
            names.update(part.split()[-1] for part in group.split(",") if part.strip())
    for m in re.finditer(r"\b(?:const|let|var|import)\s+(" + NAME + r")\s*=\s*require\(\s*" + spec, text):
        names.add(m[1])
    return names


def pulumi(text):
    text = strip_comments(text)
    names = pulumi_bindings(text)
    if not names:
        return
    # The first argument: a whole string literal, else the expression up to a comma.
    argument = r"""(`(?:\\.|[^`\\])*`|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|[^,)\n]*)"""
    call = r"\bnew\s+(" + NAME + r"(?:\." + NAME + r")*)\s*(?:<[^>()]*>)?\(\s*" + argument
    for m in re.finditer(call, text):
        kind, arg = m[1], m[2].strip()
        parts = kind.split(".")
        # Config and assets are values, not resources.
        if parts[0] not in names or parts[-1] == "Config" or "asset" in parts:
            continue
        literal = re.match(r"""^(['"`])(.*)\1$""", arg)
        yield line_of(text, m.start()), "pulumi", kind, literal[2] if literal else "(%s)" % arg


def compose(text):
    inside, indent = False, None
    for number, line in enumerate(text.split("\n"), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        depth = len(line) - len(line.lstrip())
        if depth == 0:
            inside, indent = line.startswith("services:"), None
            continue
        if not inside:
            continue
        indent = depth if indent is None else indent
        key = re.match(r"""\s*['"]?([\w.-]+)['"]?\s*:""", line)
        if depth == indent and key:
            yield number, "compose", "service", key[1]


def kubernetes(text):
    start = 1
    for doc in re.split(r"^---.*$", text, flags=re.M):
        kind = re.search(r"^kind:[ \t]*(\S+)", doc, re.M)
        if kind and re.search(r"^apiVersion:", doc, re.M):
            name = re.search(r"^metadata:[ \t]*\{[^}]*?\bname:[ \t]*([^,}\s]+)", doc, re.M)
            if not name:
                block = re.search(r"^metadata:[ \t]*\n((?:[ \t]+.*\n?|[ \t]*\n)+)", doc, re.M)
                if block:
                    indent = re.match(r"\s*?([ \t]+)\S", block[1])
                    name = indent and re.search(r"^" + indent[1] + r"(?:name|generateName):[ \t]*(\S+)", block[1], re.M)
            yield start + doc.count("\n", 0, kind.start()), "kubernetes", kind[1], name[1].strip("'\"") if name else "?"
        start += doc.count("\n")


def parser_for(path):
    base = os.path.basename(path).lower()
    if base.endswith(".tf"):
        return terraform
    if base.endswith(".bicep"):
        return bicep
    if base.endswith((".ts", ".js", ".mts", ".cts", ".mjs", ".cjs")):
        return pulumi
    if base.endswith((".yml", ".yaml")):
        return compose if base.startswith(("compose", "docker-compose")) else kubernetes
    return None


def main(paths):
    found = 0
    for path in paths:
        parse = parser_for(path)
        if parse is None:
            print("resources: no inventory for %s; review it by hand" % path, file=sys.stderr)
            continue
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                text = handle.read()
        except OSError as error:
            print("resources: cannot read %s (%s)" % (path, error.strerror), file=sys.stderr)
            return 2
        for line, flavor, kind, name in parse(text):
            print("%s:%d\t%s\t%s\t%s" % (path, line, flavor, kind, name))
            found += 1
    if not found:
        print("resources: no declared resources found", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
