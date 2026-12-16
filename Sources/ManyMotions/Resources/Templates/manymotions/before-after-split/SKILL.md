---
name: before-after-split
title: Before / After Split
description: Side-by-side or stacked before/after with labels; the split slides in so the change reads instantly. Use for makeovers, cleaning, editing, renovation, results.
tags: before after, transformation, comparison
category: Ads
aspect: 9:16
duration: 8-15 s
symbol: rectangle.split.2x1
tint: #FF375F, #FF9F0A
---

# Before / After Split

Side-by-side or stacked before/after with labels; the split slides in so the change reads instantly. Use for makeovers, cleaning, editing, renovation, results.

## Starter
- Canvas: 9:16 (1080p); target length 8-15 s.
- Structure: before full frame; split pushes in; after takes over.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (before clip/photo, after clip/photo). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "top_bottom"` and one slot per source (before in top, after in bottom). Use `anchorY` around 0.35 on faces so foreheads are not cropped. Animate it in with `motion: "push"` and `durationFrames: 12`.
4. Labels: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "BEFORE", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideIn"}` over the split (second entry AFTER at the lower half). Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
5. Grade (bright, neutral, commercial): `apply_color` on all footage clips with `{"exposure": 0.15, "contrast": 1.05, "vibrance": 0.15, "temperature": 6700}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
6. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
7. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Match framing: crop both sides to the same subject size with anchorX/anchorY.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
