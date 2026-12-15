---
name: hotel-showcase
title: Hotel Showcase
description: Calm luxury pacing: arrival, room, amenities, view, with slow parallax and serif labels. Use for hotels and rentals.
tags: hotel, travel, hospitality
category: Lifestyle
aspect: 16:9
duration: 30-60 s
symbol: bed.double
tint: #30B0C7, #D4B483
---

# Hotel Showcase

Calm luxury pacing: arrival, room, amenities, view, with slow parallax and serif labels. Use for hotels and rentals.

## Starter
- Canvas: 16:9 (1080p); target length 30-60 s.
- Structure: arrival; room; amenities; view.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (property clips, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 3-5 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `apply_motion` preset `parallax_float` on interiors.
6. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) at 2-3 cuts that change location or idea (never every cut).
7. Grade (golden and friendly): `apply_color` on all footage clips with `{"temperature": 7200, "saturation": 1.08, "contrast": 1.06, "shadowsHue": 30, "shadowsAmount": 0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Book direct", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 108, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "fadeIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
