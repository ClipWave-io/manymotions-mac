---
name: faq-answer
title: FAQ Answer
description: A customer question shown as a comment bubble, answered on camera. Use for FAQ and reply-to-comment videos.
tags: faq, question, support
category: Education
aspect: 9:16
duration: 15-45 s
symbol: questionmark.circle
tint: #64D2FF, #0A84FF
---

# FAQ Answer

A customer question shown as a comment bubble, answered on camera. Use for FAQ and reply-to-comment videos.

## Starter
- Canvas: 9:16 (1080p); target length 15-45 s.
- Structure: question bubble; answer.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (A-roll (speech), B-roll, stills, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
4. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
5. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
6. Question bubble: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "\"Does it work offline?\"", "transform": {"y": 0.14}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "popIn"}` over the first 3 s.
7. `add_captions` with `{"preset": "darkPillHighlight", "transform": {"y": 0.7}}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography; only move `transform.y` if something else owns that band.
8. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
9. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.14, captions ≈ y 0.7); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Notes
- Give the bubble `style.background` white with cornerRadius 24 and black text.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
