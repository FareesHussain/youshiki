#!/usr/bin/env python3
"""Every settings row must use the default its key is registered with.

The catalog shows a row's initial value; the registered table decides what a fresh install, a backup
restore and a merge actually use. A mismatch shows the switch off while the app behaves as if it is on.
The Swift check cannot catch it: the catalog needs YKAppContext, which the host build has no MMKV for.

Exit status 1 on a mismatch or on an unregistered key.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def constants(text: str, prefix: str) -> dict[str, str]:
    return {f"{prefix}.{name}": value for name, value in re.findall(r'static let (\w+) = "([^"]+)"', text)}


def main() -> int:
    model = (ROOT / "Youshiki/Product/Settings/YKSettingsModel.swift").read_text()
    reader = (ROOT / "Youshiki/Product/Reader/YKReaderSettings.swift").read_text()
    catalog = (ROOT / "Youshiki/Product/Settings/YKSettingsCatalog.swift").read_text()

    names = constants(model, "YKPref") | constants(reader, "YKReaderKey")

    registered: dict[str, tuple[str, str]] = {}
    for ref, kind, literal in re.findall(r"\((YKPref\.\w+),\s*\.(bool|int|string|strings)\(([^)\n]*)", model):
        registered.setdefault(names.get(ref, ref), (kind, literal.strip().strip('"')))

    def catalog_value(text: str) -> tuple[str, str]:
        text = text.strip()
        match = re.match(r"\.(bool|int|string)\((.*)\)$", text)
        if match:
            return match.group(1), match.group(2).strip().strip('"')
        if text in {"true", "false"}:
            return "bool", text
        if text.startswith('"'):
            return "string", text.strip('"')
        if re.fullmatch(r"-?\d+", text):
            return "int", text
        return "other", text

    rows = re.findall(
        r"key:\s*(YKPref\.\w+|YKReaderKey\.\w+),\s*default:\s*"
        r"(\.(?:bool|int|string)\(\"[^\"]*\"\)|\.(?:bool|int)\([^)]*\)|true|false|\"[^\"]*\")",
        catalog,
    )

    problems: list[str] = []
    for ref, literal in rows:
        key = names.get(ref, ref)
        want = registered.get(key)
        have = catalog_value(literal)
        if want is None:
            problems.append(f"{ref} -> {key}: not registered in the defaults table")
        elif want != have:
            problems.append(f"{ref} -> {key}: catalog {have[0]}({have[1]}) but table {want[0]}({want[1]})")

    # A key read with two different defaults behaves differently per screen: the same class of bug.
    # A default may name a constant list, so resolve those first and compare values, not spellings.
    lists: dict[str, str] = {}
    for path in sorted((ROOT / "Youshiki").rglob("*.swift")):
        for name, body in re.findall(r"static let (\w+) = \[([^\]]*)\]", path.read_text(), re.S):
            items = re.findall(r'"([^"]*)"', body)
            if items:
                lists[name] = str(sorted(items))

    def resolved(expression: str) -> str:
        expression = expression.strip()
        if expression in lists:
            return lists[expression]
        if "." in expression:
            return lists.get(expression.rsplit(".", 1)[-1], expression)
        return expression

    call_sites: dict[str, set[tuple[str, str]]] = {}
    for path in sorted((ROOT / "Youshiki").rglob("*.swift")):
        text = path.read_text()
        for match in re.finditer(
            r"\.(?:bool|int|string|strings)\(\s*(?:for:\s*)?\"([a-z][a-z0-9_.]*)\"\s*,\s*default:\s*([^)]+)\)",
            text,
        ):
            call_sites.setdefault(match.group(1), set()).add((resolved(match.group(2)), path.name))
    for key, sites in sorted(call_sites.items()):
        values = {value for value, _ in sites}
        if len(values) > 1:
            detail = "; ".join(f"{value} in {name}" for value, name in sorted(sites))
            problems.append(f"{key}: call sites disagree on the default ({detail})")

    if problems:
        print(f"FAIL settings defaults: {len(problems)} problem(s)")
        for problem in problems:
            print(f"  {problem}")
        return 1
    print(f"PASS settings defaults: {len(rows)} typed rows match the registered table, "
          f"{len(call_sites)} keys agree across call sites")
    return 0


if __name__ == "__main__":
    sys.exit(main())
