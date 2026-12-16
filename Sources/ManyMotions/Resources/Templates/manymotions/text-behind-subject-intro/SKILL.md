---
name: text-behind-subject-intro
title: Text Behind Subject Intro
description: A huge title sits behind the person (they overlap the letters), then the video continues. Use for vlog intros, reels openers, and titles with depth.
tags: text behind subject, title, intro, magic mask
category: Typography
aspect: 9:16
duration: 4-8 s
symbol: person.and.background.dotted
tint: #0A84FF, #FF375F
---

# Text Behind Subject Intro

A huge title sits behind the person (they overlap the letters), then the video continues. Use for vlog intros, reels openers, and titles with depth.

## Starter
- Canvas: 9:16 (1080p); target length 4-8 s.
- Structure: subject shot with title behind; cut into the video.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (a shot with a clear person or object). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Choose the shot where the subject's head sits in the upper half of the frame and stays fairly still for 2-4 s.
4. `add_texts` with `behindSubjectClipId` set to that clip and entry `{"startFrame": {start}, "endFrame": {end}, "content": "PARIS", "transform": {"y": 0.36}, "style": {"fontName": "Anton-Regular", "fontSize": 216, "color": "#FFD23F", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "maskWipe"}`: one big word or two short ones, wider than the subject (about 85% of the frame width) and at head-and-shoulder height, so the subject covers only part of the letters and the word still reads (the overlap sells the effect). Hold it at least 2 s and pick a colour that contrasts with what is behind the subject (yellow on bright streets and skies, white on dark rooms).
5. Keep the fill solid and bright (opacity 1, no box) so the letters that clear the subject still read. `review_edit` over the span: the title must show at least 60% of its letters at contrast ≥ 3:1. If the mask misses an arm or hair, use `manage_masks` `update` on the cutout clip's magic mask with extra `points` on the missed area, or `expansion: 4`; if the subject hides most of the word, move it up, enlarge it, or put the title in front.
6. Grade (bold, saturated social look): `apply_color` on all footage clips with `{"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Works best with a lit subject against a less busy background; avoid shots where the subject leaves frame.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
