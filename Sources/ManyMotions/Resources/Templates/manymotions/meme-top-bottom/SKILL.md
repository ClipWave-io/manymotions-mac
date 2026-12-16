---
name: meme-top-bottom
title: Classic Meme (Top/Bottom Text)
description: Image-macro meme on video: white Impact-style text with a black outline at top and bottom. Use for classic memes.
tags: meme, impact, funny
category: Memes
aspect: 1:1
duration: 3-10 s
symbol: face.dashed
tint: #FFFFFF, #8E8E93
---

# Classic Meme (Top/Bottom Text)

Image-macro meme on video: white Impact-style text with a black outline at top and bottom. Use for classic memes.

## Starter
- Canvas: 1:1 (1080p); target length 3-10 s.
- Structure: setup text top; punchline bottom.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 1:1, call `set_project_settings` with `{"aspectRatio": "1:1", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (one clip or image). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to the whole clip with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Top text: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "WHEN THE CODE WORKS", "transform": {"y": 0.16}, "style": {"fontName": "Anton-Regular", "fontSize": 92, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "off"}` over the whole clip. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
6. Bottom text: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "AND YOU DON'T KNOW WHY", "transform": {"y": 0.82}, "style": {"fontName": "Anton-Regular", "fontSize": 92, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "off"}` over from 1 s to the end. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Notes
- Give both texts `style.outline` `{"enabled": true, "color": "#000000", "width": 8}` and `fontCase: uppercase`.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
