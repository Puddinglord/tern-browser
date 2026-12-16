#!/usr/bin/env python3
"""Convert Adblock Plus filter lists into WebKit content rule lists.

Usage: python3 Scripts/build_blocklists.py <folder with the .txt lists>

Reads easylist.txt, easyprivacy.txt and easylist-cookie.txt from the folder and
writes the JSON files the app bundles in Tern/Resources/Blocklists. WebKit
supports only part of the filter syntax, so rules it can't express are skipped.
"""
import json
import re
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "Tern/Resources/Blocklists"
MAX_RULES = 140_000  # WebKit rejects lists above 150,000 rules.
SELECTORS_PER_RULE = 50

RESOURCE_TYPES = {
    "script": ["script"], "image": ["image"], "stylesheet": ["style-sheet"],
    "font": ["font"], "media": ["media"], "xmlhttprequest": ["fetch"],
    "ping": ["ping"], "websocket": ["websocket"], "other": ["other"],
    "subdocument": ["document"], "popup": ["popup"],
}
# "document" also matches top-level pages, so it is never part of a default set.
DEFAULT_TYPES = ["script", "image", "style-sheet", "font", "media", "fetch",
                 "ping", "websocket", "other"]
UNSUPPORTED_SELECTOR = re.compile(
    r":-abp-|:has-text|:contains\(|:upward|:xpath|:matches-|:style\(|:remove|:min-text|:watch-attr|\+js\(|\^")


def ascii_domain(domain):
    try:
        return domain.lower().encode("idna").decode("ascii")
    except UnicodeError:
        return None


def split_domains(text, separator):
    include, exclude = [], []
    for part in filter(None, text.split(separator)):
        negated = part.startswith("~")
        name = part.lstrip("~")
        if "*" in name or "/" in name:
            return None
        name = ascii_domain(name)
        if name is None:
            return None
        (exclude if negated else include).append("*" + name)
    return include, exclude


def add_domains(trigger, include, exclude):
    # WebKit allows only one of the two; the include list is the narrower one.
    if include:
        trigger["if-domain"] = include
    elif exclude:
        trigger["unless-domain"] = exclude


def pattern_to_regex(pattern):
    if pattern.startswith("/") and pattern.endswith("/") and len(pattern) > 1:
        return None  # Raw regular expressions rarely fit WebKit's subset.
    if not pattern.isascii():
        return None
    prefix = suffix = ""
    if pattern.startswith("||"):
        prefix, pattern = r"^[^:]+://([^/]+\.)?", pattern[2:]
    elif pattern.startswith("|"):
        prefix, pattern = "^", pattern[1:]
    if pattern.endswith("|"):
        suffix, pattern = "$", pattern[:-1]
    pattern = pattern.rstrip("*") if not suffix else pattern
    if not prefix:
        pattern = pattern.lstrip("*")
    if "|" in pattern:
        return None
    body = []
    for character in pattern:
        if character == "*":
            body.append(".*")
        elif character == "^":
            body.append("[^a-zA-Z0-9_.%-]")
        elif character in r"\.+?()[]{}$":
            body.append("\\" + character)
        else:
            body.append(character)
    return (prefix + "".join(body) + suffix) or None


def parse_network(line):
    """Returns (kind, rule), where kind is 'block', 'allow', 'nohide' or None."""
    exception = line.startswith("@@")
    if exception:
        line = line[2:]
    pattern, options = line, []
    match = re.search(r"\$([a-zA-Z0-9~_,=|.*\-]+)$", line)
    if match and not line.endswith("/"):
        pattern, options = line[:match.start()], match.group(1).split(",")

    types, excluded_types, trigger = [], [], {}
    hide_exception = whole_page = False
    for option in options:
        name, _, value = option.partition("=")
        negated, name = name.startswith("~"), name.lstrip("~").lower()
        if name in RESOURCE_TYPES:
            (excluded_types if negated else types).extend(RESOURCE_TYPES[name])
        elif name in ("third-party", "3p"):
            trigger["load-type"] = ["first-party" if negated else "third-party"]
        elif name == "match-case":
            trigger["url-filter-is-case-sensitive"] = True
        elif name == "domain":
            domains = split_domains(value, "|")
            if domains is None:
                return None, None
            add_domains(trigger, *domains)
        elif name in ("generichide", "elemhide", "ghide", "ehide") and exception:
            hide_exception = True
        elif name == "document" and exception:
            whole_page = True
        else:
            return None, None  # csp, redirect, removeparam, object and so on.

    if hide_exception or whole_page:
        host = re.fullmatch(r"\|\|([a-zA-Z0-9.-]+)\^?", pattern)
        if not host:
            return None, None
        trigger = {"url-filter": ".*", "if-domain": ["*" + host.group(1).lower()]}
        kind = "nohide" if hide_exception else "allow"
        return kind, {"trigger": trigger, "action": {"type": "ignore-previous-rules"}}

    regex = pattern_to_regex(pattern)
    if regex is None:
        if not options or pattern:
            return None, None
        regex = ".*"
    if regex == ".*" and "if-domain" not in trigger:
        return None, None
    trigger["url-filter"] = regex
    if not types and not excluded_types and re.fullmatch(r"\|\|[a-zA-Z0-9.-]+\^", pattern):
        # A whole ad or tracker domain. Blocking it only on other sites is
        # equivalent in practice and keeps these many rules short.
        trigger.setdefault("load-type", ["third-party"])
    if types:
        trigger["resource-type"] = sorted(set(types))
    elif excluded_types or trigger.get("load-type") != ["third-party"]:
        # Third-party rules can't match the page itself, so they need no type list.
        trigger["resource-type"] = [t for t in DEFAULT_TYPES if t not in excluded_types]
    if "document" in trigger.get("resource-type", []) and "load-type" not in trigger:
        trigger["load-type"] = ["third-party"]  # Never block the page itself.
    action = "ignore-previous-rules" if exception else "block"
    return ("allow" if exception else "block"), {"trigger": trigger, "action": {"type": action}}


def parse_hide(line, separator):
    domains, selector = line.split(separator, 1)
    if UNSUPPORTED_SELECTOR.search(selector) or not selector.isascii():
        return None
    parsed = split_domains(domains, ",")
    return None if parsed is None else (*parsed, selector.strip())


def convert(text):
    block, allow, nohide = [], [], []
    generic, by_domain, unhide = [], {}, {}
    skipped = 0
    for line in map(str.strip, text.splitlines()):
        if not line or line.startswith(("!", "[")):
            continue
        if "#@#" in line:
            parsed = parse_hide(line, "#@#")
            if parsed and parsed[0]:
                unhide.setdefault(parsed[2], []).extend(parsed[0])
            continue
        if re.search(r"#[?$%]#|#@[?$%]#", line):
            skipped += 1
            continue
        if "##" in line:
            parsed = parse_hide(line, "##")
            if parsed is None:
                skipped += 1
            elif not parsed[0] and not parsed[1]:
                generic.append(parsed[2])
            else:
                by_domain.setdefault((tuple(parsed[0]), tuple(parsed[1])), []).append(parsed[2])
            continue
        kind, rule = parse_network(line)
        if kind is None:
            skipped += 1
        else:
            {"block": block, "allow": allow, "nohide": nohide}[kind].append(rule)

    def hide(selectors, include=(), exclude=()):
        trigger = {"url-filter": ".*"}
        add_domains(trigger, list(include), list(exclude))
        return {"trigger": trigger,
                "action": {"type": "css-display-none", "selector": ", ".join(selectors)}}

    hiding = []
    plain = [s for s in generic if s not in unhide]
    for start in range(0, len(plain), SELECTORS_PER_RULE):
        hiding.append(hide(plain[start:start + SELECTORS_PER_RULE]))
    for selector in (s for s in generic if s in unhide):
        hiding.append(hide([selector], exclude=sorted(set(unhide[selector]))))
    hiding += nohide
    for (include, exclude), selectors in by_domain.items():
        selectors = [s for s in selectors
                     if not (set(unhide.get(s, [])) & set(include))]
        for start in range(0, len(selectors), SELECTORS_PER_RULE):
            hiding.append(hide(selectors[start:start + SELECTORS_PER_RULE], include, exclude))
    return block + allow, hiding, skipped


def write(name, rules):
    if not rules:
        return
    if len(rules) > MAX_RULES:
        sys.exit(f"{name} has {len(rules)} rules, above WebKit's limit")
    path = OUT / f"{name}.json"
    path.write_text(json.dumps(rules, separators=(",", ":")))
    print(f"{path.name}: {len(rules)} rules, {path.stat().st_size / 1e6:.1f} MB")


def main():
    source = Path(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for source_name, output in (("easylist", "ads"), ("easyprivacy", "trackers"),
                                ("easylist-cookie", "cookies")):
        network, hiding, skipped = convert((source / f"{source_name}.txt").read_text("utf-8"))
        write(f"{output}-network", network)
        write(f"{output}-hiding", hiding)
        print(f"  {source_name}: skipped {skipped} rules WebKit can't express")


if __name__ == "__main__":
    main()
