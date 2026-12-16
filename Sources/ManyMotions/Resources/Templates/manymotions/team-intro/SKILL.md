---
name: team-intro
title: Meet the Team
description: Each teammate gets a quick clip with name and fun fact. Use for team intros and culture posts.
tags: team, culture, about
category: Business
aspect: 9:16
duration: 20-45 s
symbol: person.3
tint: #FF9F0A, #5E5CE6
---

# Meet the Team

Each teammate gets a quick clip with name and fun fact. Use for team intros and culture posts.

## Starter
- Canvas: 9:16 (1080p); target length 20-45 s.
- Structure: intro; person by person; group shot.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (team member clips). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: one person per clip, group shot last.
4. Trim each clip to 2-4 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Priya\nEngineering · plays drums", "transform": {"y": 0.78}, "style": {"fontName": "Poppins-Bold", "fontSize": 39, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
6. `add_transitions` with type `whip_pan` (durationFrames ≈ 0.3 s, `direction` following the movement) between people.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
