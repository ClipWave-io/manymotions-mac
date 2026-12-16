---
name: sports-highlights
title: Sports Highlight Reel
description: Best plays with slow-motion on the key moment, impact shakes, and player name cards. Use for game highlights and athlete reels.
tags: sports, highlights, hype
category: Cinematic
aspect: 9:16
duration: 20-45 s
symbol: figure.basketball
tint: #FF9F0A, #1C1C1E
---

# Sports Highlight Reel

Best plays with slow-motion on the key moment, impact shakes, and player name cards. Use for game highlights and athlete reels.

## Starter
- Canvas: 9:16 (1080p); target length 20-45 s.
- Structure: best play first; 4-6 plays; player card.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (game footage, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 5-7 plays strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. `edit_speed` with `action: "curve"`, `preset: "bullet_time"`, and `smoothSlowMotion: true` on each play's decisive moment.
6. `apply_motion` preset `shake`, `durationFrames: 8` on impacts.
7. Grade (bold, saturated social look): `apply_color` on all footage clips with `{"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "#23  J. Rivers\nGuard", "transform": {"y": 0.78}, "style": {"fontName": "Poppins-Bold", "fontSize": 39, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
9. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
10. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
