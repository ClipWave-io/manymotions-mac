---
name: look-moody-mono
title: Look: Moody Black & White
description: High-contrast black and white with deep blacks. Use for dramatic, documentary, or fashion edits.
tags: color, black and white, mono, grade
category: Color
aspect: any
duration: any
symbol: circle.lefthalf.filled
tint: #1C1C1E, #8E8E93
---

# Look: Moody Black & White

High-contrast black and white with deep blacks. Use for dramatic, documentary, or fashion edits.

## Starter
- Canvas: any (keep the project's); target length any.
- Structure: mono; contrast.

## Steps
1. Grade (high-contrast black and white): `apply_color` on all footage clips with `{"saturation": 0, "contrast": 1.2, "blacks": -0.06}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
