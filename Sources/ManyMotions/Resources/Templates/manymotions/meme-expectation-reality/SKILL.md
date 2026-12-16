---
name: meme-expectation-reality
title: Expectation vs Reality
description: Two halves labelled Expectation and Reality, the second arriving with a whip. Use for comedic comparisons.
tags: meme, comparison, funny
category: Memes
aspect: 9:16
duration: 6-12 s
symbol: arrow.triangle.branch
tint: #64D2FF, #FF9F0A
---

# Expectation vs Reality

Two halves labelled Expectation and Reality, the second arriving with a whip. Use for comedic comparisons.

## Starter
- Canvas: 9:16 (1080p); target length 6-12 s.
- Structure: Expectation 3 s; Reality 3-5 s.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (expectation clip, reality clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: expectation, reality.
4. Trim each clip to 3-5 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `add_transitions` with type `whip_pan` (durationFrames ≈ 0.3 s, `direction` following the movement) between the two.
6. Labels: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "EXPECTATION", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "popIn"}` over the first clip (second entry REALITY over the second clip). Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
