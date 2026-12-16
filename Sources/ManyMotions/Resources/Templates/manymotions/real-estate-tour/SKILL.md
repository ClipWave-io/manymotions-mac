---
name: real-estate-tour
title: Real Estate Tour
description: Walkthrough from curb to backyard with smooth glides, room labels, bright interior grade, and agent contact card. Use for property listings.
tags: real estate, property, tour, listing
category: Real Estate
aspect: 16:9
duration: 60-90 s
symbol: house
tint: #30B0C7, #D4B483
---

# Real Estate Tour

Walkthrough from curb to backyard with smooth glides, room labels, bright interior grade, and agent contact card. Use for property listings.

## Starter
- Canvas: 16:9 (1080p); target length 60-90 s.
- Structure: exterior; living; kitchen; bedrooms; outdoor; contact.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (exterior, room clips, drone, agent). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: exterior, entry, living, kitchen, bedrooms, bath, outdoor.
4. Trim each clip to 3-5 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `apply_motion` preset `parallax_float` on still or static shots.
6. Room labels: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Kitchen · Chef's island", "transform": {"y": 0.8}, "style": {"fontName": "Poppins-Bold", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "slideIn"}` over each room's first shot. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
7. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) between rooms.
8. Grade (bright interiors with windows held): `apply_color` on all footage clips with `{"exposure": 0.2, "shadows": 0.25, "highlights": -0.3, "vibrance": 0.12, "temperature": 6600}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Book a viewing\n+1 555 0100", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 108, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "fadeIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
10. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
11. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Keep verticals straight: no rotation, no shake.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
