---
name: before-after-wipe
title: Before / After Reveal
description: Before holds, then a fast transition reveals the after on a beat, with a freeze on the result. Use when the after should land as a surprise.
tags: before after, reveal, transformation
category: Ads
aspect: 9:16
duration: 6-12 s
symbol: wand.and.stars
tint: #FFD60A, #FF9F0A
---

# Before / After Reveal

Before holds, then a fast transition reveals the after on a beat, with a freeze on the result. Use when the after should land as a surprise.

## Starter
- Canvas: 9:16 (1080p); target length 6-12 s.
- Structure: before 2-3 s; transition on the beat; after + freeze.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (before, after, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: before, after.
4. Trim each clip to 3 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `add_transitions` with type `whip_pan` (durationFrames ≈ 0.3 s, `direction` following the movement) between before and after.
6. Hook (0 to 2.5 s): `add_texts` with one entry `{"startFrame": {start}, "endFrame": {end}, "content": "Wait for it…", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 57, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "fadeIn"}` (start 0, end ≈ 2.5 s in frames). Rewrite the words from the footage: a question, a number, or a bold claim in at most 7 words, broken into two short lines with \n so it never wraps over the speaker's face. When the speaker says the hook, time it to the words: `get_transcript` words, start on the first word's frame and end on the last word's end, never mid-word.
7. Freeze the result: `split_clips` at the moment, then `capture_frame` with `timelineFrame` and place the still for 1 s with `insert_clips` so the action pauses.
8. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
9. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
