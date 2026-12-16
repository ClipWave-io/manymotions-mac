---
name: travel-day-recap
title: Travel Day Recap
description: Chronological day with place names as small labels and ambient sound kept. Use for single-day travel stories.
tags: travel, vlog, recap
category: Cinematic
aspect: 9:16
duration: 30-60 s
symbol: map
tint: #34C759, #30B0C7
---

# Travel Day Recap

Chronological day with place names as small labels and ambient sound kept. Use for single-day travel stories.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: morning; midday; sunset.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (clips through the day). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 2-3 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Place labels: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "📍 Ubud", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideIn"}` over the first clip at each new place. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
6. Grade (golden and friendly): `apply_color` on all footage clips with `{"temperature": 7200, "saturation": 1.08, "contrast": 1.06, "shadowsHue": 30, "shadowsAmount": 0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
