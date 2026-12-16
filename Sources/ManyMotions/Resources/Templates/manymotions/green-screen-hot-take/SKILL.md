---
name: green-screen-hot-take
title: Green-Screen Hot Take
description: Creator cut out over a screenshot or article, pointing at the subject. Use for commentary, news reactions, and explainers about a webpage or post.
tags: green screen, commentary, news
category: Social
aspect: 9:16
duration: 20-60 s
symbol: rectangle.on.rectangle
tint: #34C759, #30B0C7
---

# Green-Screen Hot Take

Creator cut out over a screenshot or article, pointing at the subject. Use for commentary, news reactions, and explainers about a webpage or post.

## Starter
- Canvas: 9:16 (1080p); target length 20-60 s.
- Structure: source image full frame; creator cut out at the bottom; captions above.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (creator A-roll, screenshot/article image). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: screenshot on the lower video track for the whole span.
4. Trim each clip to 1.5-3 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
6. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
7. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
8. `apply_motion` preset `ken_burns` on the screenshot (slow, direction up).
9. `add_captions` with `{"preset": "boxed", "transform": {"y": 0.7}}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.

## Notes
- Cut the creator out with `manage_masks` `create` type `magic` prompt `person` and `removesBackground: true`, then scale them to 0.55 at the bottom with `set_clip_properties` transform.
- Captions go in the middle band so they do not cover the creator's face.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
