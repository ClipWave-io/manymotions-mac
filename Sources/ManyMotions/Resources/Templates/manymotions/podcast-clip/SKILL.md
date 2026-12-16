---
name: podcast-clip
title: Podcast Clip
description: One strong moment from a long podcast, reframed vertical with big karaoke captions and a topic title. Use to turn podcast episodes into shorts.
tags: podcast, clip, captions, vertical
category: Podcast
aspect: 9:16
duration: 30-60 s
symbol: mic
tint: #AF52DE, #5E5CE6
---

# Podcast Clip

One strong moment from a long podcast, reframed vertical with big karaoke captions and a topic title. Use to turn podcast episodes into shorts.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: title of the moment; the clip; follow CTA.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (podcast video (one or more cameras)). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.
4. Pick the 1 moment of 30-60 s strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.
5. Hook (0 to 2.5 s): `add_texts` with one entry `{"startFrame": {start}, "endFrame": {end}, "content": "The mistake 90% of founders make", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 57, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "punchIn"}` (start 0, end ≈ 2.5 s in frames). Rewrite the words from the footage: a question, a number, or a bold claim in at most 7 words, broken into two short lines with \n so it never wraps over the speaker's face. When the speaker says the hook, time it to the words: `get_transcript` words, start on the first word's frame and end on the last word's end, never mid-word.
6. `add_captions` with `{"preset": "purplePillKaraoke", "transform": {"y": 0.7}, "lines": 2}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
7. `apply_motion` preset `punch_zoom`, `durationFrames: 6` on the strongest sentence.
8. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Full episode on YouTube", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
9. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
10. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Find the moment with `search_media` scope spoken (a claim, a story, a number), not by scrubbing.
- For two cameras use `manage_multicam` and `change_cam` on speaker turns.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
