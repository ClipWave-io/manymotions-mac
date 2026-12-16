---
name: youtube-intro
title: YouTube Intro
description: Short channel intro: three quick shots on the beat, channel name slam, done in under five seconds. Use at the start of every episode.
tags: youtube, intro, channel
category: YouTube
aspect: 16:9
duration: 3-6 s
symbol: play.rectangle
tint: #FF0000, #1C1C1E
---

# YouTube Intro

Short channel intro: three quick shots on the beat, channel name slam, done in under five seconds. Use at the start of every episode.

## Starter
- Canvas: 16:9 (1080p); target length 3-6 s.
- Structure: 3 shots; name slam.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (3 channel highlight shots, sting music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on every beat: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one downbeat per shot, two for the opening and closing shots). Use `source` to pick each shot's best moment.
6. `add_transitions` with type `zoom` (durationFrames ≈ 0.3 s, `direction` following the movement) at every cut.
7. Channel name: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "BUILD WITH ME", "transform": {"y": 0.5}, "style": {"fontName": "Anton-Regular", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over the last 2 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
