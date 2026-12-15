---
name: subject-spotlight
title: Subject Spotlight
description: Darkens or blurs everything except the person so they pop. Use for focus moments, product hero shots, and interviews in busy places.
tags: mask, spotlight, background blur
category: Editing
aspect: any
duration: any
symbol: light.max
tint: #FFD60A, #1C1C1E
---

# Subject Spotlight

Darkens or blurs everything except the person so they pop. Use for focus moments, product hero shots, and interviews in busy places.

## Starter
- Canvas: any (keep the project's); target length any.
- Structure: mask; effect outside.

## Steps
1. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
2. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Notes
- `manage_masks` `create` type `magic` prompt `person` (or the object) on the clip, then `inverted: true`.
- `apply_color` with `maskTargets` [{clipId, maskId}] and `exposure: -0.8`, or `apply_effect` blur with the same maskTargets.
- `inspect_timeline` with `maskId` to confirm the mask covers the subject on first, middle, and last frames.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
