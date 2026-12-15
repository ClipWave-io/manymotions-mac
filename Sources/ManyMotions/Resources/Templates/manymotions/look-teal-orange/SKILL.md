---
name: look-teal-orange
title: Look: Teal & Orange
description: Blockbuster teal shadows and warm skin with contrast, applied consistently across a cut. Use when asked for a cinematic look.
tags: color, look, cinematic, grade
category: Color
aspect: any
duration: any
symbol: camera.filters
tint: #30B0C7, #FF9F0A
---

# Look: Teal & Orange

Blockbuster teal shadows and warm skin with contrast, applied consistently across a cut. Use when asked for a cinematic look.

## Starter
- Canvas: any (keep the project's); target length any.
- Structure: balance; look; check skin.

## Steps
1. Grade (cinematic teal shadows, warm skin): `apply_color` on all footage clips with `{"contrast": 1.12, "saturation": 1.1, "shadowsHue": 190, "shadowsAmount": 0.18, "highsHue": 35, "highsAmount": 0.14}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
2. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
3. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Notes
- Balance mismatched shots first (exposure and temperature per clip) so the look sits on a common base.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
