---
name: background-removal-sticker
title: Cutout Sticker
description: Cuts a person or object out of its background and places it over new footage or a colour. Use for green-screen effects, stickers, and composites.
tags: background removal, cutout, sticker
category: Editing
aspect: 9:16
duration: any
symbol: scissors.circle
tint: #34C759, #FF375F
---

# Cutout Sticker

Cuts a person or object out of its background and places it over new footage or a colour. Use for green-screen effects, stickers, and composites.

## Starter
- Canvas: 9:16 (1080p); target length any.
- Structure: cutout; new background.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (subject clip, background clip or colour). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.

## Notes
- `manage_masks` `create` type `magic` with the subject prompt and `removesBackground: true`.
- Put the new background on a lower video track (`add_clips` with its trackIndex below the subject).
- Match light: `apply_color` temperature/exposure on the subject toward the background.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
