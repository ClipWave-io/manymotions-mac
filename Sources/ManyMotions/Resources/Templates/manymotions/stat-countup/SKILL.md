---
name: stat-countup
title: Big Number Stat
description: One big number counts up with a label and a source line. Use for milestones, results, and data points.
tags: stat, number, data, countup
category: Typography
aspect: 9:16
duration: 5-10 s
symbol: number
tint: #34C759, #0A84FF
---

# Big Number Stat

One big number counts up with a label and a source line. Use for milestones, results, and data points.

## Starter
- Canvas: 9:16 (1080p); target length 5-10 s.
- Structure: number counts up; label; source.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (background clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 6 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Stat: `add_texts` with the number as content and animation `countUp` (e.g. `1,000,000`) at `transform.y` 0.45, 2 s, then a small label line under it.
6. Label: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "videos made", "transform": {"y": 0.78}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over from 1.5 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
