---
name: lower-thirds-pack
title: Lower Thirds
description: Clean name and role tags for every speaker the first time they appear. Use for interviews, events, and corporate videos.
tags: lower third, name, title
category: Typography
aspect: 16:9
duration: any
symbol: rectangle.bottomthird.inset.filled
tint: #0A84FF, #1C1C1E
---

# Lower Thirds

Clean name and role tags for every speaker the first time they appear. Use for interviews, events, and corporate videos.

## Starter
- Canvas: 16:9 (1080p); target length any.
- Structure: name tag on first appearance.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (speaker clips). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Name Surname\nRole", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 66, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
4. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
5. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
