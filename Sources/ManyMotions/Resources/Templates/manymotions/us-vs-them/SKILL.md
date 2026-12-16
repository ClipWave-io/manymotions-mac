---
name: us-vs-them
title: Us vs Them
description: Split-screen comparison with ✗ and ✓ rows that land one by one. Use for comparison ads and old-way vs new-way posts.
tags: comparison, competitor, ads
category: Ads
aspect: 9:16
duration: 10-20 s
symbol: arrow.left.arrow.right
tint: #30D158, #FF453A
---

# Us vs Them

Split-screen comparison with ✗ and ✓ rows that land one by one. Use for comparison ads and old-way vs new-way posts.

## Starter
- Canvas: 9:16 (1080p); target length 10-20 s.
- Structure: split appears; 3 rows of comparisons; winner full frame.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (old way clip, new way clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "side_by_side"` and one slot per source (old way left, new way right). Use `anchorY` around 0.35 on faces so foreheads are not cropped. Animate it in with `motion: "push"` and `durationFrames: 10`.
4. Rows: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "✗ Slow   ✓ Instant", "transform": {"y": 0.45}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideUp"}` over each 2 s (three rows, stacked down the frame). Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
5. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Switch today", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
6. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
7. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
