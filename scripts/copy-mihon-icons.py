#!/usr/bin/env python3
"""Copy Mihon v0.21.2 animated tab vectors into self-contained SVG image sets.

Source (read-only): /tmp/mihon-0.21.2/app/src/main/res/drawable/animated_{library,
updates,history,browse_enter,browse_exit,more}.xml, Mihon Stable v0.21.2, Apache-2.0.
Only the real vector path data, group transforms and objectAnimator end states are
used. No path data is created here.

Unselected = the vector's start state. Selected = the objectAnimator end state.
Animated-vector endpoints:
  library, updates  pathData morph    selected glyph differs from unselected
  history           group rotation 360 -> 0 (one full turn); glyphs are identical
  browse            enter ends collapsed, exit ends expanded; enter = selected
  more              dots bounce and return; glyphs are identical

Usage: python3 scripts/copy-mihon-icons.py [--source DIR] [--assets DIR]
"""
import argparse
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

A = "{http://schemas.android.com/apk/res/android}"
AAPT = "{http://schemas.android.com/aapt}"

ROOT = Path(__file__).resolve().parent.parent
SOURCE = Path("/tmp/mihon-0.21.2/app/src/main/res/drawable")
ASSETS = ROOT / "Youshiki/Assets.xcassets"

# name, unselected drawable, use its animator end, selected drawable, use its end
ICONS = [
    ("Library", "animated_library", False, "animated_library", True),
    ("Updates", "animated_updates", False, "animated_updates", True),
    ("History", "animated_history", False, "animated_history", True),
    ("Browse", "animated_browse_exit", True, "animated_browse_enter", True),
    ("More", "animated_more", False, "animated_more", True),
]


def load(drawable, source_dir):
    """Return the vector tree plus the objectAnimator end state per target name."""
    root = ET.parse(source_dir / f"{drawable}.xml").getroot()
    vector = root.find(f".//{AAPT}attr/vector")
    if vector is None:
        raise SystemExit(f"{drawable}: no vector")

    def node(el):
        return {
            "name": el.get(A + "name") or "",
            "translate": (float(el.get(A + "translateX") or 0), float(el.get(A + "translateY") or 0)),
            "pivot": (float(el.get(A + "pivotX") or 0), float(el.get(A + "pivotY") or 0)),
            "rotation": float(el.get(A + "rotation") or 0),
            "fill_type": el.get(A + "fillType") or "nonZero",
            "path": el.get(A + "pathData"),
            "children": [node(c) for c in el if c.tag in ("group", "path")],
        }

    tree = node(vector)
    ends = {}
    for target in root.iter("target"):
        name = target.get(A + "name")
        best = None
        for animator in target.iter("objectAnimator"):
            prop = animator.get(A + "propertyName")
            if prop not in ("pathData", "rotation"):
                continue
            start = int(animator.get(A + "startOffset") or 0)
            duration = int(animator.get(A + "duration") or 0)
            end_at = start + duration
            if best is None or end_at >= best[0]:
                best = (end_at, prop, animator.get(A + "valueTo"))
        if best is not None:
            ends[name] = (best[1], best[2])
    return {
        "view": (float(vector.get(A + "viewportWidth")), float(vector.get(A + "viewportHeight"))),
        "size": (float(vector.get(A + "width").rstrip("dp")), float(vector.get(A + "height").rstrip("dp"))),
        "tree": tree,
        "ends": ends,
    }


def end_state(drawable, source_dir):
    """Apply the animator end values to the vector tree (in place, on a copy)."""
    data = load(drawable, source_dir)

    def apply(n):
        e = data["ends"].get(n["name"])
        if e:
            prop, value = e
            if prop == "pathData":
                n["path"] = value
            else:
                n["rotation"] = float(value)
        for c in n["children"]:
            apply(c)

    apply(data["tree"])
    return data


def clean_path(data):
    """Drop a dangling draw command with no coordinates (the APK export leaves a bare
    trailing "c" in animated_more.xml). It carries no geometry; SVG rejects it."""
    return re.sub(r"[cCsSqQtTaAlLmMhHvV][\s,]*$", "", data.strip()).strip()


def xml_attr(text):
    return (text.replace("&", "&amp;").replace('"', "&quot;")
            .replace("<", "&lt;").replace(">", "&gt;"))


def emit_paths(node, out, depth):
    pad = "  " * depth
    for child in node["children"]:
        if child["path"] is not None:
            rule = ' fill-rule="evenodd"' if child["fill_type"] == "evenOdd" else ""
            out.append(f'{pad}<path{rule} fill="#000000" d="{xml_attr(clean_path(child["path"]))}"/>')
        else:
            parts = []
            tx, ty = child["translate"]
            if tx or ty:
                parts.append(f"translate({tx:g} {ty:g})")
            if child["rotation"]:
                px, py = child["pivot"]
                parts.append(f'rotate({child["rotation"]:g} {px:g} {py:g})')
            ident = f' id="{xml_attr(child["name"])}"' if child["name"] else ""
            head = f'{pad}<g{ident}'
            if parts:
                head += f' transform="{" ".join(parts)}"'
            out.append(head + ">")
            emit_paths(child, out, depth + 1)
            out.append(f"{pad}</g>")


def svg(drawable, source_dir, label, use_end):
    data = end_state(drawable, source_dir) if use_end else load(drawable, source_dir)
    w, h = data["size"]
    vw, vh = data["view"]
    out = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        f"<!-- {label}: Mihon Stable v0.21.2 app/src/main/res/drawable/{drawable}.xml (Apache-2.0). "
        "Path data, group transforms and animator end state come from that vector. "
        "Only the empty trailing curve command and surrounding whitespace are dropped. -->",
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:g}" height="{h:g}" '
        f'viewBox="0 0 {vw:g} {vh:g}">',
    ]
    emit_paths(data["tree"], out, 1)
    out.append("</svg>")
    return "\n".join(out) + "\n", data


def write_imageset(name, svg_text, assets):
    imageset = Path(assets) / f"{name}.imageset"
    imageset.mkdir(parents=True, exist_ok=True)
    (imageset / f"{name}.svg").write_text(svg_text, encoding="utf-8")
    contents = {
        "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
    }
    (imageset / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")


def build(source_dir, assets, verbose=True):
    made = []
    for base, unselected, unselected_end, selected, selected_end in ICONS:
        for suffix, drawable, use_end in (("", unselected, unselected_end), ("Selected", selected, selected_end)):
            name = f"Mihon{base}{suffix}"
            text, _ = svg(drawable, source_dir, name, use_end)
            write_imageset(name, text, assets)
            made.append(name)
            if verbose:
                print(f"{name:24} <- {drawable}.xml")
    return made


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--assets", type=Path, default=ASSETS)
    args = parser.parse_args()
    build(args.source, args.assets)


if __name__ == "__main__":
    main()
