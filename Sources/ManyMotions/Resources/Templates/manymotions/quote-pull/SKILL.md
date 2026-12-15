---
name: quote-pull
title: Pull Quote
description: One soundbite with the speaker on one side and the quote typed on the other. Use for shareable soundbites.
tags: quote, podcast, soundbite
category: Podcast
aspect: 1:1
duration: 10-20 s
symbol: text.quote
tint: #FFFFFF, #1C1C1E
---

# Pull Quote

One soundbite with the speaker on one side and the quote typed on the other. Use for shareable soundbites.

## Starter
- Canvas: 1:1 (1080p); target length 10-20 s.
- Structure: speaker + quote.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 1:1, call `set_project_settings` with `{"aspectRatio": "1:1", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (A-roll (speech), B-roll, stills, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "side_by_side"` and one slot per source (speaker in left, a dark matte in right). Use `anchorY` around 0.35 on faces so foreheads are not cropped. 
4. Quote: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "\"Ship it, then fix it.\"", "transform": {"y": 0.5}, "style": {"fontName": "Didot-Bold", "fontSize": 92, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "typewriter"}` over the whole clip.
5. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
6. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.16, captions ≈ y 0.8); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Notes
- Set the quote's `transform.x` to 0.75 so it sits over the matte.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
