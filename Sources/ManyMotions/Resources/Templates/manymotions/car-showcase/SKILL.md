---
name: car-showcase
title: Car Showcase
description: Moody rolling shots and details on the beat with specs typed on. Use for car reveals and dealership ads.
tags: car, automotive, showcase
category: Lifestyle
aspect: 16:9
duration: 20-40 s
symbol: car
tint: #1C1C1E, #FF3B30
---

# Car Showcase

Moody rolling shots and details on the beat with specs typed on. Use for car reveals and dealership ads.

## Starter
- Canvas: 16:9 (1080p); target length 20-40 s.
- Structure: silhouette; details; rolling shots; specs.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (car clips, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (details one beat, rolling shots two). Use `source` to pick each shot's best moment.
6. Grade (dark, desaturated, blue shadows): `apply_color` on all footage clips with `{"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. Specs: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "0–60 in 3.2 s", "transform": {"y": 0.8}, "style": {"fontName": "Helvetica-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "typewriter"}` over the rolling shots. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
8. `edit_speed` with `action: "curve"`, `preset: "ramp_in"`, and `smoothSlowMotion: true` on the first rolling shot.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
