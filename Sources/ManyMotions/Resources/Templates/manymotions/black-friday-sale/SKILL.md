---
name: black-friday-sale
title: Black Friday Sale
description: High-contrast sale spot: black frames, yellow type, products flashing on the beat. Use for Black Friday, Cyber Monday, and seasonal sales.
tags: sale, black friday, seasonal
category: Ads
aspect: 4:5
duration: 10-15 s
symbol: tag
tint: #000000, #FFD60A
---

# Black Friday Sale

High-contrast sale spot: black frames, yellow type, products flashing on the beat. Use for Black Friday, Cyber Monday, and seasonal sales.

## Starter
- Canvas: 4:5 (1080p); target length 10-15 s.
- Structure: SALE slam; products on beats; code + deadline.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 4:5, call `set_project_settings` with `{"aspectRatio": "4:5", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (product shots, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on every beat: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one downbeat per shot, two for the opening and closing shots). Use `source` to pick each shot's best moment.
6. Slam: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "BLACK FRIDAY", "transform": {"y": 0.16}, "style": {"fontName": "Anton-Regular", "fontSize": 80, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over the first 1.5 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. Grade (bold, saturated social look): `apply_color` on all footage clips with `{"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. Stat: `add_texts` with the number as content and animation `countUp` (e.g. `50% OFF`) at `transform.y` 0.48, 2 s, then a small label line under it.
9. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Code: FRIDAY", "transform": {"y": 0.46}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
10. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
11. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.16, captions ≈ y 0.78, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
