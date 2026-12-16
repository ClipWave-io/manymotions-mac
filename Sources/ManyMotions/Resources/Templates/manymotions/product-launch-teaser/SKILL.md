---
name: product-launch-teaser
title: Product Launch Teaser
description: Dark, suspenseful teaser: macro glimpses cut to the beat, kinetic words, and a date reveal. Use before a launch to build anticipation.
tags: launch, product, teaser, social
category: Ads
aspect: 9:16
duration: 10-20 s
symbol: sparkles
tint: #111111, #5B5BFF
---

# Product Launch Teaser

Dark, suspenseful teaser: macro glimpses cut to the beat, kinetic words, and a date reveal. Use before a launch to build anticipation.

## Starter
- Canvas: 9:16 (1080p); target length 10-20 s.
- Structure: glimpses on the beat with one-word cards; name reveal on the drop; date card.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (macro product shots, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one beat per glimpse, the reveal held for two bars). Use `source` to pick each shot's best moment.
6. Grade (dark, desaturated, blue shadows): `apply_color` on all footage clips with `{"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. Word cards: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "SOON", "transform": {"y": 0.1}, "style": {"fontName": "Anton-Regular", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "glitch"}` over every other glimpse (one word each: SMALLER, FASTER, SOON). Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
8. `apply_motion` preset `punch_zoom`, `durationFrames: 5` on each downbeat cut.
9. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Coming 12.12", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "maskWipe"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
10. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
11. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
