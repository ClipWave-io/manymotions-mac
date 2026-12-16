---
name: podcast-two-speaker
title: Podcast Two-Speaker Stack
description: Host and guest stacked top and bottom, captions in the seam between them. Use for interviews with two cameras.
tags: podcast, interview, split screen
category: Podcast
aspect: 9:16
duration: 30-60 s
symbol: person.2
tint: #5E5CE6, #64D2FF
---

# Podcast Two-Speaker Stack

Host and guest stacked top and bottom, captions in the seam between them. Use for interviews with two cameras.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: both speakers stacked; captions between.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (host camera, guest camera, program audio). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. `apply_layout` with `layout: "top_bottom"` and one slot per source (host in top, guest in bottom). Use `anchorY` around 0.35 on faces so foreheads are not cropped. 
4. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
5. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
6. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
7. `add_captions` with `{"preset": "darkPillHighlight", "transform": {"y": 0.7}}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.

## Notes
- Captions at y 0.5 (the seam) instead of the default band.
- Sync cameras first with `sync_clips` mode audio.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
