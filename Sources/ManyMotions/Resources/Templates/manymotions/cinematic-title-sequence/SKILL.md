---
name: cinematic-title-sequence
title: Cinematic Title Sequence
description: Slow atmospheric shots with spaced serif titles fading in and out, film grade. Use for film openings, documentaries, and premium brand pieces.
tags: title, cinematic, film, credits
category: Typography
aspect: 16:9
duration: 20-40 s
symbol: film
tint: #1C1C1E, #D4B483
---

# Cinematic Title Sequence

Slow atmospheric shots with spaced serif titles fading in and out, film grade. Use for film openings, documentaries, and premium brand pieces.

## Starter
- Canvas: 16:9 (1080p); target length 20-40 s.
- Structure: 3-5 atmospheric shots; credit titles; main title.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (slow wide shots, score). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 4-6 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Grade (cinematic teal shadows, warm skin): `apply_color` on all footage clips with `{"contrast": 1.12, "saturation": 1.1, "shadowsHue": 190, "shadowsAmount": 0.18, "highsHue": 35, "highsAmount": 0.14}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
6. Credits: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "A FILM BY\nJANE DOE", "transform": {"y": 0.5}, "style": {"fontName": "Didot", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over each shot (one credit per shot). Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. Main title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "THE LONG WAY HOME", "transform": {"y": 0.5}, "style": {"fontName": "Didot-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "blurIn"}` over the last shot. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
8. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) between every shot.
9. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
10. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Use `style.tracking` 20-40 for the airy look.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
