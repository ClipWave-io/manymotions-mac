---
name: meme-caption-bar
title: Caption-Bar Meme
description: White bar above the video with black caption text, like the classic reposted meme. Use for relatable captioned clips.
tags: meme, caption, twitter
category: Memes
aspect: 9:16
duration: 5-15 s
symbol: text.below.photo
tint: #FFFFFF, #D1D1D6
---

# Caption-Bar Meme

White bar above the video with black caption text, like the classic reposted meme. Use for relatable captioned clips.

## Starter
- Canvas: 9:16 (1080p); target length 5-15 s.
- Structure: white bar with caption on top; clip below.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (one clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "top_bottom"` and one slot per source (a white matte (import_media matte #FFFFFF) in top, clip in bottom). Use `anchorY` around 0.35 on faces so foreheads are not cropped. 
4. Caption: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "me pretending to understand the meeting", "transform": {"y": 0.1}, "style": {"fontName": "Helvetica", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "off"}` over the whole clip. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Notes
- Text color #000000, no shadow, size about 64% of the template title size, left aligned at x 0.06.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
