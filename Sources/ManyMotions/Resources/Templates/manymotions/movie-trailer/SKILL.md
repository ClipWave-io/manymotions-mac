---
name: movie-trailer
title: Movie Trailer
description: Three-act trailer: calm setup, rising tension with faster cuts, title cards between acts, a final sting after the title. Use for film trailers, event teasers, and dramatic recaps.
tags: trailer, cinematic, film, dramatic
category: Cinematic
aspect: 16:9
duration: 45-90 s
symbol: film.fill
tint: #1C1C1E, #FF453A
---

# Movie Trailer

Three-act trailer: calm setup, rising tension with faster cuts, title cards between acts, a final sting after the title. Use for film trailers, event teasers, and dramatic recaps.

## Starter
- Canvas: 16:9 (1080p); target length 45-90 s.
- Structure: act 1: world (slow); card; act 2: conflict (faster); card; act 3: montage on beats; title + sting.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (footage, trailer music, optional dialogue). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 20-30 shots strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
6. `detect_beats` on the music's mediaRef. Cut on downbeats: convert each time to frames (seconds × fps).
7. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (act 1 two bars per shot, act 2 one bar, act 3 one beat). Use `source` to pick each shot's best moment.
8. Act cards: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "THIS SUMMER", "transform": {"y": 0.5}, "style": {"fontName": "Didot-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over 1.5 s on black between acts. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
9. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) in act 1 only.
10. `edit_speed` with `action: "curve"`, `preset: "bullet_time"`, and `smoothSlowMotion: true` on the biggest act 3 shot.
11. Grade (cinematic teal shadows, warm skin): `apply_color` on all footage clips with `{"contrast": 1.12, "saturation": 1.1, "shadowsHue": 190, "shadowsAmount": 0.18, "highsHue": 35, "highsAmount": 0.14}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
12. Main title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "THE LAST SIGNAL", "transform": {"y": 0.5}, "style": {"fontName": "Didot-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "blurIn"}` over 3 s after the final hit. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
13. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
14. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Cut to black (a gap) right before the title; silence makes the title land.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
