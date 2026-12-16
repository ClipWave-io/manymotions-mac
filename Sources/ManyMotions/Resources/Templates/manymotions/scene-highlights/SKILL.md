---
name: scene-highlights
title: Auto Highlights from Long Footage
description: Finds shot changes in long footage, picks the best moments, and assembles a highlight cut to music. Use for raw drone, GoPro, or event footage.
tags: highlights, scenes, long footage
category: Editing
aspect: 16:9
duration: 30-90 s
symbol: rectangle.3.group
tint: #30B0C7, #5E5CE6
---

# Auto Highlights from Long Footage

Finds shot changes in long footage, picks the best moments, and assembles a highlight cut to music. Use for raw drone, GoPro, or event footage.

## Starter
- Canvas: 16:9 (1080p); target length 30-90 s.
- Structure: best shots to music.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (long raw clips, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 10-15 strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
6. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
7. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one shot per 2 beats). Use `source` to pick each shot's best moment.
8. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
9. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
