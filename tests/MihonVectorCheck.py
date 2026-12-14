#!/usr/bin/env python3
"""Check the Mihon tab image sets against the real animated-vector endpoints.

Reads the read-only Mihon v0.21.2 drawables and the bundled SVGs. Run:
    python3 tests/MihonVectorCheck.py
Environment: MIHON_DRAWABLES overrides the source folder (default /tmp/mihon-0.21.2).
This check does not touch the app or the simulator.
"""
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(os.environ.get("MIHON_DRAWABLES", "/tmp/mihon-0.21.2/app/src/main/res/drawable"))
ASSETS = ROOT / "Youshiki/Assets.xcassets"
A = "{http://schemas.android.com/apk/res/android}"
AAPT = "{http://schemas.android.com/aapt}"
SVG = "{http://www.w3.org/2000/svg}"

# imageset suffix, unselected drawable + use its animator end, selected drawable + end
SPEC = [
    ("MihonLibrary", "animated_library", False, "animated_library", True),
    ("MihonUpdates", "animated_updates", False, "animated_updates", True),
    ("MihonHistory", "animated_history", False, "animated_history", True),
    ("MihonBrowse", "animated_browse_exit", True, "animated_browse_enter", True),
    ("MihonMore", "animated_more", False, "animated_more", True),
]


DANGLING = re.compile(r"[cCsSqQtTaAlLmMhHvV][\s,]*$")


def clean(data):
    """The APK export leaves a bare trailing curve command; it carries no coordinates."""
    return DANGLING.sub("", data.strip()).strip()


def parse(drawable):
    root = ET.parse(SRC / f"{drawable}.xml").getroot()
    vector = root.find(f".//{AAPT}attr/vector")
    paths = []

    def walk(el, translate_y):
        for child in el:
            if child.tag == "group":
                walk(child, translate_y + float(child.get(A + "translateY") or 0))
            elif child.tag == "path":
                paths.append({
                    "name": child.get(A + "name") or "",
                    "d": clean(child.get(A + "pathData") or ""),
                    "rule": "evenodd" if child.get(A + "fillType") == "evenOdd" else "nonzero",
                    "translate_y": translate_y,
                })

    walk(vector, 0.0)
    ends = {}
    for target in root.iter("target"):
        best = None
        for animator in target.iter("objectAnimator"):
            prop = animator.get(A + "propertyName")
            if prop not in ("pathData", "rotation"):
                continue
            at = int(animator.get(A + "startOffset") or 0) + int(animator.get(A + "duration") or 0)
            if best is None or at >= best[0]:
                best = (at, prop, animator.get(A + "valueTo"))
        if best:
            ends[target.get(A + "name") or ""] = (best[1], best[2])
    view = (float(vector.get(A + "viewportWidth")), float(vector.get(A + "viewportHeight")))
    return view, paths, ends


def expected(drawable, use_end):
    view, paths, ends = parse(drawable)
    out = []
    for path in paths:
        d = path["d"]
        end = ends.get(path["name"])
        if use_end and end and end[0] == "pathData":
            d = clean(end[1])
        out.append((d, path["rule"]))
    return view, out


def svg_data(imageset):
    svg = ASSETS / f"{imageset}.imageset" / f"{imageset}.svg"
    tree = ET.parse(svg).getroot()
    box = [float(v) for v in tree.get("viewBox").split()]
    view = (box[2], box[3])

    paths = []
    rules = []
    for element in tree.iter(f"{SVG}path"):
        paths.append(clean(element.get("d") or ""))
        rules.append(element.get("fill-rule") or "nonzero")
    transform = " ".join(
        element.get("transform") or "" for element in tree.iter(f"{SVG}g")
    )
    return box, view, paths, rules, transform, (tree.get("width"), tree.get("height"))


def check():
    errors = []
    geometry = {}

    for imageset, unselected, unselected_end, selected, selected_end in SPEC:
        contents = ASSETS / f"{imageset}.imageset" / "Contents.json"
        if not contents.exists():
            errors.append(f"{imageset}: missing Contents.json")
            continue
        meta = json.loads(contents.read_text())
        props = meta.get("properties", {})
        if props.get("template-rendering-intent") != "template":
            errors.append(f"{imageset}: not a template image")
        if not props.get("preserves-vector-representation"):
            errors.append(f"{imageset}: does not preserve vector representation")
        if [i.get("filename") for i in meta.get("images", [])] != [f"{imageset}.svg"]:
            errors.append(f"{imageset}: unexpected image entry")

        for suffix, drawable, use_end in (("", unselected, unselected_end), ("Selected", selected, selected_end)):
            name = f"{imageset}{suffix}"
            src_view, src_paths = expected(drawable, use_end)
            box, view, paths, rules, transform, (w, h) = svg_data(name)
            if (w, h) != ("24", "24"):
                errors.append(f"{name}: size {w}x{h}, want 24x24")
            if view != src_view or box[:2] != [0.0, 0.0]:
                errors.append(f"{name}: viewBox {view} origin {box[:2]}, want {src_view} at 0,0")
            if paths != [p for p, _ in src_paths]:
                errors.append(f"{name}: path geometry differs from {drawable}")
            if rules != [r for _, r in src_paths]:
                errors.append(f"{name}: fill rule differs from {drawable}")
            if src_view == (960.0, 960.0) and "translate(0 960)" not in transform:
                errors.append(f"{name}: lost the source translateY group")
            if any(p and p[-1] not in "0123456789Zz" for p in paths):
                errors.append(f"{name}: dangling draw command in path data")
            geometry[(imageset, suffix)] = paths

    for base in ("MihonLibrary", "MihonUpdates", "MihonBrowse"):
        if geometry.get((base, "")) == geometry.get((base, "Selected")):
            errors.append(f"{base}: unselected and selected endpoints are equal")
    for base in ("MihonHistory", "MihonMore"):
        if geometry.get((base, "")) != geometry.get((base, "Selected")):
            errors.append(f"{base}: spin-only/bounce-only glyph must match at both endpoints")

    icon = json.loads((ASSETS / "AppIcon.appiconset/Contents.json").read_text())
    if icon["images"][0]["filename"] != "aaEDk.png":
        errors.append("AppIcon changed")

    if errors:
        print("FAIL")
        for error in errors:
            print(" -", error)
        return 1
    print(f"OK {len(SPEC) * 2} Mihon tab image sets match the v0.21.2 vector endpoints")
    return 0


if __name__ == "__main__":
    sys.exit(check())
