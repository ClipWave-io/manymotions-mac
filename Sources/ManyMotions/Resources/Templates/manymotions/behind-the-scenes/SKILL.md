---
name: behind-the-scenes
title: Behind the Scenes
description: Raw making-of shots with hand-written labels and quick speed-ups, ending on the finished result. Use for process and making-of posts.
tags: bts, making of, process
category: Social
aspect: 9:16
duration: 20-40 s
symbol: camera.aperture
tint: #8E8E93, #FF9F0A
---

# Behind the Scenes

Raw making-of shots with hand-written labels and quick speed-ups, ending on the finished result. Use for process and making-of posts.

## Starter
- Canvas: 9:16 (1080p); target length 20-40 s.
- Structure: finished result flash; process (fast); result held.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (process clips, result shot). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: result flash (1 s), process in order, result.
4. Trim each clip to 1-2 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `edit_speed` with `action: "curve"`, `preset: "speed_up"`, and `smoothSlowMotion: true` on long process clips.
6. Notes: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "day 3: everything broke", "transform": {"y": 0.1}, "style": {"fontName": "PermanentMarker-Regular", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "typewriter"}` over key steps. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. Grade (faded film with lifted blacks): `apply_color` on all footage clips with `{"contrast": 0.92, "saturation": 0.82, "temperature": 7400, "masterCurve": [[0, 0.07], [0.5, 0.52], [1, 0.94]], "shadowsHue": 40, "shadowsAmount": 0.12}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
9. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
