---
name: top-10-countdown
title: Top 10 Countdown
description: Ranked list counting down from 10 with big number cards and a #1 reveal. Use for rankings and best-of lists.
tags: countdown, top 10, ranking, listicle
category: YouTube
aspect: 16:9
duration: 2-8 min
symbol: list.number
tint: #FFD60A, #FF3B30
---

# Top 10 Countdown

Ranked list counting down from 10 with big number cards and a #1 reveal. Use for rankings and best-of lists.

## Starter
- Canvas: 16:9 (1080p); target length 2-8 min.
- Structure: 10 → 1 entries; #1 reveal.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (one clip per entry, voiceover). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: entry 10 first, entry 1 last.
4. Trim each clip to 10-30 s each with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Rank cards: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "#10", "transform": {"y": 0.5}, "style": {"fontName": "Anton-Regular", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over the first 2 s of each entry. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
6. `add_transitions` with type `zoom` (durationFrames ≈ 0.3 s, `direction` following the movement) into #1.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
