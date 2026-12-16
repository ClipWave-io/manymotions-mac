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
1. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
2. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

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
