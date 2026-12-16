---
name: kinetic-typography
title: Kinetic Typography Promo
description: Words slam in on the beat over a solid or footage background: one to three words per beat, mixed sizes. Use for promos, announcements, and lyric-free hype edits.
tags: kinetic, typography, motion graphics, text
category: Typography
aspect: 9:16
duration: 8-20 s
symbol: textformat
tint: #000000, #FF375F
---

# Kinetic Typography Promo

Words slam in on the beat over a solid or footage background: one to three words per beat, mixed sizes. Use for promos, announcements, and lyric-free hype edits.

## Starter
- Canvas: 9:16 (1080p); target length 8-20 s.
- Structure: word phrases on beats; brand/logo.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (music, optional background footage). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.
4. `detect_beats` on the music's mediaRef. Cut on every beat: convert each time to frames (seconds × fps).
5. Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval (text-only beats: no clip needed if the background is a matte). Use `source` to pick each shot's best moment.
6. Words: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "MAKE", "transform": {"y": 0.45}, "style": {"fontName": "Anton-Regular", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "punchIn"}` over one beat per entry (MAKE / IT / MOVE …), alternate size 1× and 1.6×. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. `apply_motion` preset `shake`, `durationFrames: 6` on the loudest hits.
8. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
9. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Background: `import_media` with `matte` hex #0B0B0F; swap to footage for a second pass.
- Alternate `bounce`, `elastic`, `splitLetters` per phrase for variety; keep one font.
- Over footage, give every word `style.outline` `{"enabled": true, "color": "#000000", "width": 6}` and use white or yellow, never a colour close to the product's own.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
