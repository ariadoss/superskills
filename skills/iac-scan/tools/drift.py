#!/usr/bin/env python3
"""Compare live settings and open ports with what the code declares.

Usage: drift.py --declared <file> --live <file|->
Both sides are JSON:
  {"resources": [{"name": "api", "env": "prod",
                  "ports": [443, {"port": "8000-8010", "source": "0.0.0.0/0"}],
                  "settings": {"NAME": "literal" | {"ref": "..."}}
                           or [{"name": ..., "value"|"secretRef"|"valueFrom"|...}]
                           or ["NAME=literal"]}]}
The declared side may list bare setting names. Pipe live data straight in.

This tool only reads, and never prints a value or a hash of one.
Exit 0 no findings, 1 findings, 2 input it could not read (never "clean").
"""
import argparse
import hashlib
import hmac
import json
import os
import re
import sys

PUBLIC = {"0.0.0.0/0", "::/0", "*", "internet", "any", "0.0.0.0"}
SENSITIVE_PORTS = (22, 23, 445, 1433, 1521, 2375, 2376, 3306, 3389, 5432, 5984, 6379, 9200, 11211, 27017)
REF_KEYS = ("ref", "secretRef", "valueFrom", "keyVaultUrl", "secretName")

SECRET_NAME = re.compile(
    r"SECRET|PASSWORD|PASSWD|PASSPHRASE|(^|_)PASS($|_)|_PWD|TOKEN|API_?KEY|PRIVATE_?KEY|ACCESS_?KEY|CLIENT_?KEY|ACCOUNT_?KEY"
    r"|_KEY$|^KEY$|CONNECTION_?STRING|CONN_?STR|(^|_)DSN($|_)|CREDENTIAL|SALT$")
NOT_SECRET_NAME = re.compile(
    r"PUBLIC|PUBLISHABLE|_(NAME|URI|URL|ENDPOINT|PATH|FILE|ID|TTL|EXPIRY|EXPIRES_IN|ENABLED|TYPE|ALGORITHM)$")
SECRET_VALUE = re.compile(
    r"-----BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|://[^/\s:@]*:(?!\$)[^/\s@]+@"
    r"|(AccountKey|SharedAccessKey|Password|Pwd)\s*=\s*(?!\$)[^;\s]+"
    r"|gh[pousr]_[A-Za-z0-9]{20,}|sk_live_[A-Za-z0-9]{10,}|xox[baprs]-[A-Za-z0-9-]{10,}"
    r"|eyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.")
REFERENCE_VALUE = re.compile(
    r"^(@Microsoft\.KeyVault\(.*\)|secretref:.+|\$\{[^}]+\}|\$\([^)]+\)|\$\{\{.*\}\}"
    r"|arn:aws:(secretsmanager|ssm):.+|(vault|op|ssm|sm|gcp-sm)://.+|projects/[^/]+/secrets/.+"
    r"|https://[^/]+\.vault\.azure\.net/secrets/.+)$")


class BadInput(Exception):
    """Carries only fixed text, never anything read from the input."""


def shown(name):
    name = re.sub(r"[^\x20-\x7e]", "?", str(name))
    return "<redacted>" if SECRET_VALUE.search(name) or len(name) > 128 else name


def parse_port(entry):
    if isinstance(entry, dict):
        port, source = entry.get("port"), entry.get("source")
        source = "*" if source is None else source
        if not isinstance(source, str):
            raise BadInput("a port source is not a single string")
    else:
        port, source = entry, "*"
    if str(port) == "*":
        low, high = 0, 65535
    else:
        match = re.match(r"^(\d{1,5})(?:-(\d{1,5}))?$", str(port))
        if not match:
            raise BadInput("a port is not a number, a range or *")
        low, high = int(match[1]), int(match[2] or match[1])
        if low > high:
            raise BadInput("a port range runs backwards")
    source = source.strip()
    return low, high, "public" if source.lower() in PUBLIC else source


def parse_setting(name, value):
    """-> (name, literal or None, reference or None)"""
    if isinstance(value, dict):
        for key in REF_KEYS:
            if value.get(key):
                return name, None, json.dumps(value[key], sort_keys=True)
        if "value" not in value and "name" not in value:
            raise BadInput("a setting is in a shape this tool does not read")
        value = value.get("value")
    if value is None:
        return name, None, None
    value = str(value)
    if REFERENCE_VALUE.match(value):
        return name, None, value
    return name, value, None


def parse_settings(settings, declared):
    if isinstance(settings, dict):
        return [parse_setting(str(n), v) for n, v in settings.items()]
    out = []
    for entry in settings:
        if isinstance(entry, dict) and entry.get("name"):
            out.append(parse_setting(str(entry["name"]), entry))
        elif isinstance(entry, str) and "=" in entry:
            out.append(parse_setting(*entry.split("=", 1)))
        elif isinstance(entry, str) and declared:
            out.append((entry, None, None))
        else:
            # A bare string on the live side could itself be a secret value.
            raise BadInput("a setting has no name")
    return out


def load(path, label, declared):
    try:
        if path == "-":
            raw = sys.stdin.read()
        else:
            with open(path, encoding="utf-8") as handle:
                raw = handle.read()
        resources = {}
        for item in json.loads(raw)["resources"]:
            name = str(item["name"])
            if name in resources:
                raise BadInput("two resources share a name")
            if not isinstance(item.get("ports"), (list, type(None))):
                raise BadInput("ports is not a list")
            resources[name] = {
                "env": str(item.get("env", "")),
                "ports": None if item.get("ports") is None else [parse_port(p) for p in item["ports"]],
                "settings": None if item.get("settings") is None
                else parse_settings(item["settings"], declared),
            }
            if not declared and resources[name]["ports"] is None and resources[name]["settings"] is None:
                raise BadInput("a resource has neither ports nor settings")
    except BadInput as error:
        raise BadInput("%s input: %s" % (label, error)) from None
    except Exception as error:  # the message could quote the input: type only
        raise BadInput("cannot read %s input (%s)" % (label, type(error).__name__)) from None
    if not resources:
        raise BadInput("no %s resources; an empty collection is not a clean result" % label)
    return resources


def normalised(name):
    return re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name).upper().replace("-", "_").replace(":", "_").replace(".", "_")


def secretish(name):
    upper = normalised(name)
    return bool(SECRET_NAME.search(upper)) and not NOT_SECRET_NAME.search(upper)


def looks_secret(name, value):
    if SECRET_VALUE.search(value):
        return True
    trivial = value == "" or value.lower() in ("true", "false", "null") or (value.isdigit() and len(value) < 8)
    return secretish(name) and not trivial


def covers(rule, port):
    low, high, source = port
    return rule[0] <= low and high <= rule[1] and rule[2] in (source, "public")


def port_text(port):
    low, high, source = port
    number = str(low) if low == high else "%d-%d" % (low, high)
    return "%s from %s" % (number, shown(source))


def compare(declared, live):
    findings = []
    key = os.urandom(32)   # per run: digests are useless outside this process
    seen = {}              # digest -> {purpose: {where}}

    def add(severity, rule, resource, detail):
        findings.append((severity, rule, shown(resource), detail))

    for name, resource in sorted(live.items()):
        want = declared.get(name)
        if want is None:
            add("MEDIUM", "UNDECLARED-RESOURCE", name, "runs live but the code does not declare it")
        for port in resource["ports"] or []:
            low, high, source = port
            if source == "public" and any(low <= p <= high for p in SENSITIVE_PORTS):
                add("HIGH", "PUBLIC-SENSITIVE-PORT", name, port_text(port))
            if not any(covers(rule, port) for rule in (want or {}).get("ports") or []):
                add("HIGH" if source == "public" else "MEDIUM", "UNDECLARED-PORT", name, port_text(port))
        if resource["settings"] is None:
            continue
        declared_names = {s[0] for s in (want or {}).get("settings") or []}
        live_names = set()
        for setting, value, ref in resource["settings"]:
            live_names.add(setting)
            if want is not None and setting not in declared_names:
                add("MEDIUM", "UNDECLARED-SETTING", name, shown(setting))
            material = None
            if value is not None and looks_secret(setting, value):
                add("HIGH", "LITERAL-SECRET", name, "%s holds a literal value; use a secret reference" % shown(setting))
                if len(value) >= 8:
                    material = b"value:" + value.encode("utf-8", "replace")
            elif ref is not None and secretish(setting):
                material = b"ref:" + ref.encode("utf-8", "replace")
            if material:
                digest = hmac.new(key, material, hashlib.sha256).digest()
                purpose = (resource["env"], normalised(setting))
                where = "%s/%s" % (shown(name), shown(setting))
                seen.setdefault(digest, {}).setdefault(purpose, set()).add(where)
        for setting in sorted(declared_names - live_names):
            add("LOW", "MISSING-SETTING", name, "%s is declared but not set live" % shown(setting))
    for name in sorted(set(declared) - set(live)):
        add("LOW", "MISSING-RESOURCE", name, "declared but not in the live data")
    for purposes in seen.values():
        if len(purposes) > 1:
            places = sorted(w for group in purposes.values() for w in group)
            add("HIGH", "REUSED-SECRET", places[0].split("/")[0], "one secret serves: %s" % ", ".join(places))
    return findings


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--declared", required=True)
    parser.add_argument("--live", required=True, help="file, or - for stdin")
    args = parser.parse_args()
    try:
        findings = compare(load(args.declared, "declared", True), load(args.live, "live", False))
    except BadInput as error:
        print("drift: %s" % error, file=sys.stderr)
        return 2
    except Exception as error:  # no traceback: it can show values
        print("drift: internal error (%s)" % type(error).__name__, file=sys.stderr)
        return 2
    order = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}
    for severity, rule, resource, detail in sorted(findings, key=lambda f: order[f[0]]):
        print("%s\t%s\t%s\t%s" % (severity, rule, resource, detail))
    print("drift: %d finding(s)" % len(findings), file=sys.stderr)
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
