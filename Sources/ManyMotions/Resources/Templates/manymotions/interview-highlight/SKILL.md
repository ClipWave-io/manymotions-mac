---
name: interview-highlight
title: Interview Highlights
description: Best answers strung together with lower thirds, B-roll over cuts, and a clean caption style. Use for interview cutdowns and documentary snippets.
tags: interview, highlights, documentary
category: Podcast
aspect: 16:9
duration: 60-120 s
symbol: person.wave.2.fill
tint: #30B0C7, #0A84FF
---

# Interview Highlights

Best answers strung together with lower thirds, B-roll over cuts, and a clean caption style. Use for interview cutdowns and documentary snippets.

## Starter
- Canvas: 16:9 (1080p); target length 60-120 s.
- Structure: best soundbite; three answers; closing line.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (interview A-roll, B-roll). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
4. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
5. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
6. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Dr. Maya Ortiz\nClimate scientist", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 66, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
7. `add_captions` with `{"preset": "minimal", "transform": {"y": 0.86}}`. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
8. Grade (cinematic teal shadows, warm skin): `apply_color` on all footage clips with `{"contrast": 1.12, "saturation": 1.1, "shadowsHue": 190, "shadowsAmount": 0.18, "highsHue": 35, "highsAmount": 0.14}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
10. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
