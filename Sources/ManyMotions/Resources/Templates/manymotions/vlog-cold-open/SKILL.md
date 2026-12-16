---
name: vlog-cold-open
title: Vlog Cold Open
description: The best 4-6 moments from later in the vlog, cut fast, ending on a title. Use as the teaser at the start of a vlog.
tags: vlog, cold open, teaser
category: YouTube
aspect: 16:9
duration: 10-20 s
symbol: film.stack
tint: #FF9F0A, #FFD60A
---

# Vlog Cold Open

The best 4-6 moments from later in the vlog, cut fast, ending on a title. Use as the teaser at the start of a vlog.

## Starter
- Canvas: 16:9 (1080p); target length 10-20 s.
- Structure: highlights; title.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (the whole vlog). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 4-6 highlight moments, 1-2 s each strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. `add_transitions` with type `whip_pan` (durationFrames ≈ 0.3 s, `direction` following the movement) at 2-3 cuts that change location or idea (never every cut).
6. Title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "I LIVED IN TOKYO FOR A WEEK", "transform": {"y": 0.5}, "style": {"fontName": "Anton-Regular", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over the last 2.5 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
