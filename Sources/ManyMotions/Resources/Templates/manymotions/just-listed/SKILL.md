---
name: just-listed
title: Just Listed
description: Vertical listing teaser: price and key facts over the best five shots. Use for new-listing social posts.
tags: real estate, listing, social
category: Real Estate
aspect: 9:16
duration: 15-25 s
symbol: house.lodge
tint: #FFD60A, #1C1C1E
---

# Just Listed

Vertical listing teaser: price and key facts over the best five shots. Use for new-listing social posts.

## Starter
- Canvas: 9:16 (1080p); target length 15-25 s.
- Structure: JUST LISTED; 5 best shots; price + beds/baths; contact.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (property shots). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one shot per beat). Use `source` to pick each shot's best moment.
6. Hook (0 to 2.5 s): `add_texts` with one entry `{"startFrame": {start}, "endFrame": {end}, "content": "JUST LISTED", "transform": {"y": 0.14}, "style": {"fontName": "Poppins-Bold", "fontSize": 57, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "punchIn"}` (start 0, end ≈ 2.5 s in frames). Rewrite the words from the footage: a question, a number, or a bold claim in at most 7 words, broken into two short lines with \n so it never wraps over the speaker's face.
7. Facts: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "4 bd · 3 ba · 2,400 sq ft", "transform": {"y": 0.78}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideUp"}` over the middle 6 s.
8. Grade (bright interiors with windows held): `apply_color` on all footage clips with `{"exposure": 0.2, "shadows": 0.25, "highlights": -0.3, "vibrance": 0.12, "temperature": 6600}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "DM for a tour", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
10. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
11. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.14, captions ≈ y 0.7); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
