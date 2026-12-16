---
name: quote-card
title: Motivational Quote
description: Moody B-roll with a quote revealed word by word and the author in small type. Use for quotes, affirmations, and text posts.
tags: quote, motivation, text
category: Social
aspect: 9:16
duration: 8-15 s
symbol: quote.opening
tint: #1C1C1E, #FFD60A
---

# Motivational Quote

Moody B-roll with a quote revealed word by word and the author in small type. Use for quotes, affirmations, and text posts.

## Starter
- Canvas: 9:16 (1080p); target length 8-15 s.
- Structure: B-roll; quote word by word; author.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (1-3 atmospheric clips, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 4-6 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Grade (dark, desaturated, blue shadows): `apply_color` on all footage clips with `{"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
6. Quote: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Discipline is choosing what you want most\nover what you want now", "transform": {"y": 0.45}, "style": {"fontName": "Didot-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "wordReveal"}` over from 0.5 s to the end. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. `apply_motion` preset `ken_burns` on every clip (slow).

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
