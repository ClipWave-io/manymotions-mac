---
name: duet-reaction-split
title: Duet Split
description: Original on top, reaction underneath, both full width. Use for duets and side-by-side reactions.
tags: duet, reaction, split screen
category: Social
aspect: 9:16
duration: 15-60 s
symbol: square.split.1x2
tint: #25F4EE, #FE2C55
---

# Duet Split

Original on top, reaction underneath, both full width. Use for duets and side-by-side reactions.

## Starter
- Canvas: 9:16 (1080p); target length 15-60 s.
- Structure: top: source; bottom: reaction.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (source clip, reaction clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "top_bottom"` and one slot per source (source in top, reaction in bottom). Use `anchorY` around 0.35 on faces so foreheads are not cropped. 
4. `add_captions` with `{"preset": "minimal", "transform": {"y": 0.7}}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
5. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
6. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Sync the reaction to the source with `sync_clips` mode audio when both have the same sound.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
