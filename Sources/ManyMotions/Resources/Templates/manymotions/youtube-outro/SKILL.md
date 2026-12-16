---
name: youtube-outro
title: YouTube End Screen
description: End-screen layout: your last shot shrinks to a corner while subscribe and next-video areas stay clear for YouTube elements. Use as the last 20 s of a video.
tags: youtube, outro, end screen
category: YouTube
aspect: 16:9
duration: 15-20 s
symbol: rectangle.grid.2x2
tint: #FF0000, #FF9F0A
---

# YouTube End Screen

End-screen layout: your last shot shrinks to a corner while subscribe and next-video areas stay clear for YouTube elements. Use as the last 20 s of a video.

## Starter
- Canvas: 16:9 (1080p); target length 15-20 s.
- Structure: last shot shrinks; subscribe text; space for two end-screen videos.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (last shot). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "pip_top_left"` and one slot per source (last shot in inset). Use `anchorY` around 0.35 on faces so foreheads are not cropped. Animate it in with `motion: "push"` and `durationFrames: 15`.
4. Prompt: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Watch this next →", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideIn"}` over the whole end screen. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
5. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
6. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Leave the right half empty; YouTube places end-screen cards there.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
