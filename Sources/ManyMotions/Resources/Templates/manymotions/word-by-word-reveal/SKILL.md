---
name: word-by-word-reveal
title: Word-by-Word Statement
description: A single statement revealed one word at a time, centred, over a calm background. Use for announcements and manifestos.
tags: text, statement, reveal
category: Typography
aspect: 9:16
duration: 6-12 s
symbol: text.word.spacing
tint: #FFFFFF, #0A84FF
---

# Word-by-Word Statement

A single statement revealed one word at a time, centred, over a calm background. Use for announcements and manifestos.

## Starter
- Canvas: 9:16 (1080p); target length 6-12 s.
- Structure: statement builds; hold.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (background clip or matte). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to the whole statement with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Statement: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "We build tools\nfor people who make things", "transform": {"y": 0.45}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "wordPop"}` over the whole clip. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
