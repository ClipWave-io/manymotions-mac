---
name: meme-zoom-reaction
title: Dramatic Zoom Meme
description: Normal clip, then a sudden punch-zoom with shake on the reaction and a dramatic sting. Use for reaction memes.
tags: meme, zoom, reaction
category: Memes
aspect: 9:16
duration: 3-8 s
symbol: plus.magnifyingglass
tint: #FF453A, #FFD60A
---

# Dramatic Zoom Meme

Normal clip, then a sudden punch-zoom with shake on the reaction and a dramatic sting. Use for reaction memes.

## Starter
- Canvas: 9:16 (1080p); target length 3-8 s.
- Structure: setup; zoom + shake on the reaction.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (one clip, sting sound). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to the whole clip with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `apply_motion` preset `punch_zoom`, `durationFrames: 4` on the reaction moment (intensity 2).
6. `apply_motion` preset `shake`, `durationFrames: 12` right after the zoom.
7. Grade (bold, saturated social look): `apply_color` on all footage clips with `{"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
