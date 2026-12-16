---
name: ken-burns-story
title: Ken Burns Photo Story
description: Documentary-style photo story with slow pans and voiceover. Use for history pieces and family stories.
tags: photos, documentary, ken burns
category: Editing
aspect: 16:9
duration: 1-3 min
symbol: photo.stack
tint: #AC8E68, #636366
---

# Ken Burns Photo Story

Documentary-style photo story with slow pans and voiceover. Use for history pieces and family stories.

## Starter
- Canvas: 16:9 (1080p); target length 1-3 min.
- Structure: photos with narration.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (photos, voiceover). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the photos in order with `add_clips`, each 5 s long (`endFrame` = startFrame + 5 × fps).
4. `apply_motion` preset `ken_burns` on every photo, alternating `direction` (left, right, up, down) so neighbours never drift the same way; `intensity` 0.8 for portraits, 1.2 for landscapes.
5. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) between photos.
6. Grade (faded film with lifted blacks): `apply_color` on all footage clips with `{"contrast": 0.92, "saturation": 0.82, "temperature": 7400, "masterCurve": [[0, 0.07], [0.5, 0.52], [1, 0.94]], "shadowsHue": 40, "shadowsAmount": 0.12}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. `add_captions` with `{"preset": "minimal", "transform": {"y": 0.86}}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
