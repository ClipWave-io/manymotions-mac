---
name: travel-montage-beat
title: Travel Montage to the Beat
description: Travel clips cut exactly on the music's beats, whip pans between places, a location title behind you, warm grade. Use for trip recaps and travel reels.
tags: travel, montage, beat sync, music
category: Cinematic
aspect: 9:16
duration: 15-30 s
symbol: airplane
tint: #30B0C7, #FFD60A
---

# Travel Montage to the Beat

Travel clips cut exactly on the music's beats, whip pans between places, a location title behind you, warm grade. Use for trip recaps and travel reels.

## Starter
- Canvas: 9:16 (1080p); target length 15-30 s.
- Structure: location title; montage on beats; best shot held at the end.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (travel clips, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (one beat per shot, two on the drop, hold the last shot for a bar). Use `source` to pick each shot's best moment.
6. Choose the shot where the subject's head sits in the upper half of the frame and stays fairly still for 2-4 s.
7. `add_texts` with `behindSubjectClipId` set to that clip and entry `{"startFrame": {start}, "endFrame": {end}, "content": "BALI", "transform": {"y": 0.36}, "style": {"fontName": "Anton-Regular", "fontSize": 216, "color": "#FFD23F", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "maskWipe"}`: one big word or two short ones, wider than the subject (about 85% of the frame width) and at head-and-shoulder height, so the subject covers only part of the letters and the word still reads (the overlap sells the effect). Hold it at least 2 s and pick a colour that contrasts with what is behind the subject (yellow on bright streets and skies, white on dark rooms).
8. Keep the fill solid and bright (opacity 1, no box) so the letters that clear the subject still read. `review_edit` over the span: the title must show at least 60% of its letters at contrast ≥ 3:1. If the mask misses an arm or hair, use `manage_masks` `update` on the cutout clip's magic mask with extra `points` on the missed area, or `expansion: 4`; if the subject hides most of the word, move it up, enlarge it, or put the title in front.
9. `add_transitions` with type `whip_pan` (durationFrames ≈ 0.3 s, `direction` following the movement) when the location changes.
10. `edit_speed` with `action: "curve"`, `preset: "montage"`, and `smoothSlowMotion: true` on 1-2 moving shots.
11. Grade (golden and friendly): `apply_color` on all footage clips with `{"temperature": 7200, "saturation": 1.08, "contrast": 1.06, "shadowsHue": 30, "shadowsAmount": 0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
12. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
13. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
