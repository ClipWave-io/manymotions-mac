---
name: news-update
title: News-Style Update
description: Anchor-style update with a headline bar, ticker-style lower third, and B-roll. Use for company updates and topical news.
tags: news, update, announcement
category: Education
aspect: 16:9
duration: 30-60 s
symbol: newspaper
tint: #FF3B30, #1C1C1E
---

# News-Style Update

Anchor-style update with a headline bar, ticker-style lower third, and B-roll. Use for company updates and topical news.

## Starter
- Canvas: 16:9 (1080p); target length 30-60 s.
- Structure: headline; anchor + B-roll; sign-off.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (presenter A-roll, B-roll). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
4. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
5. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
6. Headline: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "BREAKING: v2 is live", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideIn"}` over the first 5 s.
7. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Jordan Lee\nProduct update", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 66, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
8. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
9. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
