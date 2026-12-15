---
name: birthday-celebration
title: Birthday Video
description: Upbeat birthday montage: name title with bounce, photos through the years, friends' wishes, and a big final message. Use for birthdays and celebrations.
tags: birthday, celebration, party
category: Cinematic
aspect: 9:16
duration: 20-45 s
symbol: gift
tint: #FF9F0A, #FF2D55
---

# Birthday Video

Upbeat birthday montage: name title with bounce, photos through the years, friends' wishes, and a big final message. Use for birthdays and celebrations.

## Starter
- Canvas: 9:16 (1080p); target length 20-45 s.
- Structure: name title; throwbacks; wishes; Happy Birthday card.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (photos, wish clips, upbeat music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Name title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "HAPPY 30TH, MIA!", "transform": {"y": 0.45}, "style": {"fontName": "Shrikhand-Regular", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "bounce"}` over the first 2.5 s.
4. Place the photos in order with `add_clips`, each 1.5 s long (`endFrame` = startFrame + 1.5 × fps).
5. `apply_motion` preset `ken_burns` on every photo, alternating `direction` (left, right, up, down) so neighbours never drift the same way; `intensity` 0.8 for portraits, 1.2 for landscapes.
6. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
7. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
8. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
9. `add_captions` with `{"preset": "lightPillKaraoke", "transform": {"y": 0.7}}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography; only move `transform.y` if something else owns that band.
10. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Happy birthday 🎉", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "elastic"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
11. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
12. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.14, captions ≈ y 0.7); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
