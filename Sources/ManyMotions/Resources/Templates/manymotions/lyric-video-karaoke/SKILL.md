---
name: lyric-video-karaoke
title: Lyric Video (Karaoke)
description: Song with lyrics highlighted word by word over moody visuals. Use for lyric videos and singalong clips.
tags: lyrics, music video, karaoke
category: Typography
aspect: 9:16
duration: 30-60 s
symbol: music.mic
tint: #BF5AF2, #5E5CE6
---

# Lyric Video (Karaoke)

Song with lyrics highlighted word by word over moody visuals. Use for lyric videos and singalong clips.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: visuals cut to bars; lyrics two lines at a time.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (song, visuals). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one shot per bar). Use `source` to pick each shot's best moment.
6. `add_captions` with `{"preset": "karaoke", "transform": {"y": 0.7}, "lines": 2}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
7. Grade (dark, desaturated, blue shadows): `apply_color` on all footage clips with `{"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
9. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Transcription on sung vocals is rough: read `get_transcript` and fix words with `update_text` (words overrides) before styling.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
