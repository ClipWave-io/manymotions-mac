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
6. Title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "I LIVED IN TOKYO FOR A WEEK", "transform": {"y": 0.5}, "style": {"fontName": "Anton-Regular", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over the last 2.5 s.
7. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
8. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
