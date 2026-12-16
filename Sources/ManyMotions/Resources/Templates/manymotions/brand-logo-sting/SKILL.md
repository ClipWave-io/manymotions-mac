---
name: brand-logo-sting
title: Logo Sting
description: A 3-5 second logo reveal: glide in, short hold, and a tagline that wipes on. Use as an intro or outro for any brand video.
tags: logo, brand, intro, sting
category: Ads
aspect: 16:9
duration: 3-5 s
symbol: seal
tint: #1C1C1E, #0A84FF
---

# Logo Sting

A 3-5 second logo reveal: glide in, short hold, and a tagline that wipes on. Use as an intro or outro for any brand video.

## Starter
- Canvas: 16:9 (1080p); target length 3-5 s.
- Structure: logo glides in; tagline wipes in; hold.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (logo image (transparent PNG), optional whoosh). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: logo still on a dark matte (import_media matte #0B0B0F).
4. Trim each clip to 4 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `apply_motion` preset `glide_in`, `durationFrames: 15` on the logo (direction up).
6. Tagline: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Make it move", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "maskWipe"}` over 1.2 s to the end. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
