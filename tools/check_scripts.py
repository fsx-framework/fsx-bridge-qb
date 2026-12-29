#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Shows what a script uses of the framework it was written for, and what the
bridge answers. It only reads files.

  python3 tools/check_scripts.py <script or folder of scripts>...
  python3 tools/check_scripts.py <folder> --config fsx.toml     also items
  python3 tools/check_scripts.py <folder> --brief               one line each

ready           the bridge answers every call it found
check           the bridge answers some calls only in part, or the script
                reads `source` too late; the list has the details
needs changes   the script uses something that the bridge does not have
"""
import argparse
import json
import re
import tomllib
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
SPEC = json.loads((HERE / "compat.json").read_text(encoding="utf-8"))
MANIFESTS = ("fxmanifest.lua", "__resource.lua")
SUPPORT = {"yes": "answered", "part": "answered in part", "no": "not supported", "unknown": "not known to the bridge"}
MAX_FILE = 2 * 1024 * 1024
WAITS = r"(?:(?:Remove|Add|Set)Money|(?:Add|Remove)Item|Set(?:Job|Gang|Inventory|ItemData)|Clear(?:Inventory|Stash)|(?:Create|Open)Inventory|GetAccountBalance|(?:add|remove)\w*(?:Money|Item))"


def without_comments(text):
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
    return re.sub(r"--[^\n]*", "", text)


def side_of(path):
    name = path.as_posix().lower()
    if re.search(r"(^|/)(client|cl_[^/]*|[^/]*_cl\.lua)(/|\.lua|$)|(^|/)cl_|client[^/]*\.lua$", name):
        return "client"
    if re.search(r"(^|/)(server|sv_[^/]*|[^/]*_sv\.lua)(/|\.lua|$)|(^|/)sv_|server[^/]*\.lua$", name):
        return "server"
    return "shared"


def lua_files(folder):
    for f in sorted(folder.rglob("*.lua")):
        rel = f.relative_to(folder)
        if not f.is_file() or f.stat().st_size > MAX_FILE or ".git" in rel.parts or rel.parts[0].startswith("locale"):
            continue
        yield rel, without_comments(f.read_text(encoding="utf-8", errors="replace"))


def lookup(name, side, sections):
    """(support, note) of a name: from the section of this side first."""
    found = [(s, s["items"][name]) for s in sections if name in s["items"]]
    if not found:
        return "unknown", ""
    same = [e for s, e in found if side == "shared" or s["side"] in (side, "shared")]
    if same:
        return tuple(same[0])
    return "no", f"Only on the {found[0][0]['side']} side."


def own_object(text, side):
    """{call: (support, note)} of functions that a script calls on an object
    of the framework itself: Player.AddMoney(...)."""
    calls = {}
    for section in SPEC["sections"]:
        spec = section.get("object")
        if not spec or section["side"] not in (side, "shared") and side != "shared":
            continue
        makes, surely = spec["from"], set()
        for names in re.findall(rf"((?:\w+\s*,\s*)*\w+)\s*=\s*[\w.]*{makes}", text):
            surely |= set(re.split(r"\s*,\s*", names))
        # a variable that also gets something else may have other functions
        others = set(re.findall(rf"\b(\w+)\s*=(?!=)(?!\s*[\w.]*{makes})", text))
        found = re.findall(r"(?<![\w.:])(\w+)\.(\w+)\s*\(", text)
        chained = re.findall(rf"{makes}[^()]*(?:\([^()]*\)[^()]*)*\)\.(?:Functions\.)?(\w+)\s*\(", text)
        for thing, name in found + [(None, name) for name in chained]:
            sure = thing is None or thing in surely
            if name in section["items"] and (sure or re.search(spec["named"], thing)):
                calls[section["call"].format(name)] = tuple(section["items"][name])
            elif sure and thing not in others:
                calls[section["call"].format(name)] = "unknown", ""
    return calls


def used(text, side):
    """{call: (support, note)} of one file."""
    calls, by = own_object(text, side), defaultdict(list)
    for section in SPEC["sections"]:
        for pattern in section["find"]:
            by[pattern].append(section)
    heard = set(re.findall(r"(?:RegisterNetEvent|RegisterServerEvent|AddEventHandler)\s*\(\s*['\"]([^'\"]+)", text))
    for pattern, sections in by.items():
        for name in set(re.findall(pattern, text)):
            if name not in SPEC.get("ignore", []):
                call = sections[0]["call"]
                support = lookup(name, side, sections)
                for ours, theirs in SPEC.get("alias", []):
                    if support[0] == "unknown" and call == ours:
                        support = lookup(name, side, [s for s in SPEC["sections"] if s["call"] == theirs])
                if support[0] == "unknown" and name in heard:
                    support = "part", "The script waits for this event, but nothing sends it."
                calls[call.format(name)] = support
    return calls


def after_call(line, at):
    """The rest of a line after the call whose bracket opens before `at`."""
    depth = 1
    while at < len(line) and depth:
        depth += {"(": 1, ")": -1}.get(line[at], 0)
        at += 1
    return line[at:]


def waiting_calls(text):
    """The calls that wait, with the functions of this file that make one."""
    names = {WAITS}
    for name, body in re.findall(r"^(?:local )?function (\w+)\s*\((.*?)^end\b", text, re.S | re.M):
        if re.search(rf"\b{WAITS}\s*\(", body):
            names.add(name)
    return re.compile(rf"(?<!function )\b(?:{'|'.join(sorted(names))})\s*\(")


def late_source(text):
    """Whether server code reads the global `source` after a call that waits."""
    waited, waits = False, waiting_calls(text)
    for line in text.split("\n"):
        line = re.sub(r"'[^'\n]*'|\"[^\"\n]*\"", "''", line)
        if re.match(r"(?:Register\w+|AddEventHandler|local function|function|end)\b", line):
            waited = False
        if re.search(r"\blocal\s+source\b|function[^)]*\bsource\b", line):
            waited = None  # a variable of its own
        call = waits.search(line) if waited is False else None
        rest = line if waited else after_call(line, call.end()) if call else ""
        if re.search(r"(?<![\w.:])source\b(?!\s*=(?!=))", rest):
            return True
        waited = waited or call is not None if waited is not None else None
    return False


def tables(text):
    names = {n.lower() for n in re.findall(r"(?:FROM|INTO|UPDATE|JOIN)\s+`?(\w+)`?", text)}
    return names & set(SPEC["tables"])


def items(text):
    calls = "|".join(SPEC["itemCalls"])
    # not a key of a table (t['name']) and not the start of a longer name
    found = re.findall(rf"\b(?:{calls})\s*\(((?:[^()'\"]|\([^()]*\))*)(?<!\[)['\"]([\w-]+)['\"](?!\s*(?:\.\.|\]))", text)
    # the item is the first or second value; a text after that is a reason
    named = [name for before, name in found if re.sub(r"\([^()]*\)|\{[^{}]*\}", "", before).count(",") < 2]
    # an amount as text, and what Search asks for, are not items
    return {n.lower() for n in named if not n.isdigit()} - {"count", "slots"} - set(SPEC["own"])


def known_items(config):
    """The items of fsx.toml, and the other names the bridge gives them."""
    names = {n.lower() for n in tomllib.loads(config.read_text(encoding="utf-8")).get("items", {})}
    names |= {n[2:] for n in names if re.match(r"i_\d", n)}
    own = (HERE.parent / SPEC["package"] / "config.lua").read_text(encoding="utf-8")
    money = re.search(r"Config\.MoneyItems = \{(.*?)\}", own, re.S)
    names |= {n.lower() for n in re.findall(r"\[?['\"]?([\w-]+)['\"]?\]?\s*=", without_comments(money[1]) if money else "")}
    block = re.search(r"Config\.ItemNames = \{(.*?)\n\}", own, re.S)
    for theirs, ours in re.findall(r"\[?['\"]?([\w-]+)['\"]?\]?\s*=\s*'([\w-]+)'", without_comments(block[1]) if block else ""):
        if ours in names:
            names.add(theirs.lower())
    return names


def scan(folder, known):
    """What one script uses."""
    out = {"calls": {}, "tables": set(), "items": set(), "needs": set(), "source": set()}
    order, kept = list(SUPPORT), False
    for rel, text in lua_files(folder):
        if rel.name in MANIFESTS:
            out["needs"] |= set(re.findall(r"['\"]@([\w-]+)/", text))
            kept = kept or any(name in text for name in SPEC.get("keepsSource", []))
            for block in re.findall(r"dependenc(?:y|ies)\s*(\{.*?\}|\(?['\"][^'\"]+['\"])", text, re.S):
                out["needs"] |= set(re.findall(r"['\"]([\w-]+)['\"]", block))
            continue
        for call, found in used(text, side_of(rel)).items():
            old = out["calls"].get(call)
            if not old or order.index(found[0]) > order.index(old[0]):
                out["calls"][call] = found
        if side_of(rel) != "client" and late_source(text):
            out["source"].add(rel.as_posix())
        out["tables"] |= tables(text)
        out["items"] |= items(text)
    out["needs"] -= set(SPEC["own"])
    if kept:
        out["source"] = set()
    out["items"] = {n for n in out["items"] if known is not None and n not in known}
    return out


def verdict(result):
    kinds = {support for support, _ in result["calls"].values()}
    if result["tables"] or kinds & {"no", "unknown"}:
        return "needs changes"
    return "check" if "part" in kinds or result["source"] else "ready"


def scripts(folder):
    """The scripts in a folder: every folder with a manifest."""
    if any((folder / m).is_file() for m in MANIFESTS):
        return [folder]
    return sorted({f.parent for m in MANIFESTS for f in folder.rglob(m) if f.parent.name not in SPEC["own"]})


def plain(note):
    """A note without the links it has in the guide."""
    return re.sub(r"\[([^]]*)\]\([^)]*\)", r"\1", note)


def show(folder, result, brief):
    count = defaultdict(int)
    for support, _ in result["calls"].values():
        count[support] += 1
    summary = ", ".join(f"{count[k]} {SUPPORT[k]}" for k in SUPPORT if count[k])
    print(f"{folder.name}: {verdict(result)}" + (f" ({summary})" if summary else ""))
    if brief:
        return
    for support in ("no", "unknown", "part"):
        rows = sorted((call, note) for call, (kind, note) in result["calls"].items() if kind == support)
        if rows:
            print(f"  {SUPPORT[support]}:")
        for call, note in rows:
            print(f"    {call}" + (f"  {plain(note)}" if note else ""))
    notes = sorted((call, plain(note)) for call, (kind, note) in result["calls"].items() if kind == "yes" and note)
    if notes:
        print("  answered, but read this:")
    for call, note in notes:
        print(f"    {call}  {note}")
    for label, key in (("SQL tables that the bridge does not have", "tables"), ("items not in fsx.toml", "items"), ("other resources it needs", "needs"), ("loses the player after a call that waits, see docs/troubleshooting.md", "source")):
        if result[key]:
            print(f"  {label}: {', '.join(sorted(result[key]))}")
    print()


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("folders", nargs="+", type=Path)
    p.add_argument("--config", type=Path, help="your fsx.toml, to look for missing items")
    p.add_argument("--brief", action="store_true", help="one line for each script")
    args = p.parse_args()
    known = known_items(args.config) if args.config else None
    found = [s for folder in args.folders for s in scripts(folder.resolve())]
    if not found:
        raise SystemExit("There is no script here: no folder has an fxmanifest.lua.")
    total = defaultdict(int)
    with ThreadPoolExecutor(16) as pool:
        results = list(pool.map(lambda folder: scan(folder, known), found))
    for folder, result in zip(found, results):
        total[verdict(result)] += 1
        show(folder, result, args.brief)
    print(", ".join(f"{total[k]} {k}" for k in ("ready", "check", "needs changes") if total[k]))


if __name__ == "__main__":
    main()
