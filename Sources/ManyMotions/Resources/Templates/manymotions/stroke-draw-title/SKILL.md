---
name: stroke-draw-title
title: Hand-Drawn Title
description: A marker-style title that draws itself on. Use for playful intros and craft or kids content.
tags: title, handwritten, stroke
category: Typography
aspect: 16:9
duration: 3-6 s
symbol: pencil.and.scribble
tint: #FFD60A, #FF9F0A
---

# Hand-Drawn Title

A marker-style title that draws itself on. Use for playful intros and craft or kids content.

## Starter
- Canvas: 16:9 (1080p); target length 3-6 s.
- Structure: title draws on; hold.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (background clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Summer Crafts", "transform": {"y": 0.5}, "style": {"fontName": "PermanentMarker-Regular", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "strokeDraw"}` over the first 4 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
