---
name: youtube-recap
title: Episode Recap
description: "Previously on" recap: key moments with a voiceover line each. Use at the start of series episodes.
tags: recap, summary, youtube
category: YouTube
aspect: 16:9
duration: 30-60 s
symbol: arrow.counterclockwise
tint: #5E5CE6, #FF0000
---

# Episode Recap

"Previously on" recap: key moments with a voiceover line each. Use at the start of series episodes.

## Starter
- Canvas: 16:9 (1080p); target length 30-60 s.
- Structure: previously on; 3-5 moments.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (previous episode). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 3-5 moments strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. Recap card: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "PREVIOUSLY…", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over the first 1.5 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
6. Grade (dark, desaturated, blue shadows): `apply_color` on all footage clips with `{"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
