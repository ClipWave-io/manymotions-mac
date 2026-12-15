---
name: slow-motion-hero
title: Slow-Motion Hero Shot
description: One action shot ramped fast → slow → fast with smooth interpolated frames. Use for jumps, tricks, splashes, and reveals.
tags: slow motion, speed ramp, action
category: Cinematic
aspect: 9:16
duration: 5-12 s
symbol: tortoise
tint: #64D2FF, #0A84FF
---

# Slow-Motion Hero Shot

One action shot ramped fast → slow → fast with smooth interpolated frames. Use for jumps, tricks, splashes, and reveals.

## Starter
- Canvas: 9:16 (1080p); target length 5-12 s.
- Structure: fast in; slow hero moment; fast out.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (one high-frame-rate action clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to the whole action with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `edit_speed` with `action: "curve"`, `preset: "hero"`, and `smoothSlowMotion: true` on the hero action shot.
6. Grade (bold, saturated social look): `apply_color` on all footage clips with `{"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
