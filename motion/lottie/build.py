#!/usr/bin/env python3
"""Writes the Lottie motion templates into Sources/ManyMotions/Resources/LottieTemplates.

  python3 motion/lottie/build.py

Each template folder holds one Lottie per aspect (16x9.json, 9x16.json, 1x1.json) and template.json
(the skill: title, description, fields with defaults and character limits, instructions). The app's
LottieTemplateBinder fills the fields, fits plates to text, writes counters and retimes the hold.
Previews and posters are rendered by the app's own Lottie renderer (scripts/animation-check.sh --previews).
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from lot import Comp  # noqa: E402
from templates import ASPECTS, PALETTE, TEMPLATES, ROOTLESS, L, root, background  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "Sources", "ManyMotions", "Resources", "LottieTemplates"))

INSTRUCTIONS = {
    "full": "Full-frame card on its own background. Place it between shots or over a pause; it exits by itself in the last 0.4 s.",
    "overlay": "Transparent overlay. Place it on a track above footage; keep faces and products clear of it (check with inspect_timeline).",
    "transition": "Transparent transition. Centre it on a cut: it covers the frame at its midpoint and reveals the next shot.",
}


def main():
    os.makedirs(OUT, exist_ok=True)
    catalog = []
    for (tid, fn, title, category, kind, seconds, desc, fields, tags, max_chars) in TEMPLATES:
        folder = os.path.join(OUT, tid)
        os.makedirs(folder, exist_ok=True)
        for aspect, (w, h) in ASPECTS.items():
            lay = L(w, h)
            comp = Comp(w, h, seconds, title)
            fn(lay, PALETTE, comp)
            if tid in ROOTLESS:
                data = comp.json()
            else:
                data = comp.json(root=root(comp, lay), background=background(lay, PALETTE) if kind == "full" else None)
            with open(os.path.join(folder, aspect.replace(":", "x") + ".json"), "w") as f:
                json.dump(data, f, separators=(",", ":"))
        role = "transition" if category == "Transition" else kind
        manifest = {
            "id": tid, "engine": "lottie", "component": tid, "title": title, "category": category, "tags": tags,
            "kind": "overlay" if kind == "overlay" else "full", "seconds": seconds, "description": desc,
            "fields": list(fields.keys()) + ["accent", "ink", "background"] if kind == "full" else list(fields.keys()) + ["accent", "plate", "plateInk"],
            "props": fields, "maxChars": max_chars, "instructions": INSTRUCTIONS[role],
            "retime": category != "Transition",
        }
        with open(os.path.join(folder, "template.json"), "w") as f:
            json.dump(manifest, f, indent=1, ensure_ascii=False)
        catalog.append(manifest)
    with open(os.path.join(OUT, "catalog.json"), "w") as f:
        json.dump({"version": 1, "engine": "lottie", "defaults": PALETTE, "templates": catalog}, f, indent=1, ensure_ascii=False)
    print(f"{len(catalog)} templates -> {OUT}")


if __name__ == "__main__":
    main()
