---
name: product-launch-hero
title: Product Launch Film
description: Polished launch film: problem framing, product hero shots with slow camera moves, three feature callouts, and a closing logo. Use for launch announcements on web and YouTube.
tags: launch, product, commercial, landscape
category: Ads
aspect: 16:9
duration: 30-60 s
symbol: star.circle
tint: #0A84FF, #64D2FF
---

# Product Launch Film

Polished launch film: problem framing, product hero shots with slow camera moves, three feature callouts, and a closing logo. Use for launch announcements on web and YouTube.

## Starter
- Canvas: 16:9 (1080p); target length 30-60 s.
- Structure: cold open; product reveal; three features with callouts; logo + URL.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (product hero shots, UI captures, logo, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: cold open, reveal, features, logo.
4. Trim each clip to 2-4 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `apply_motion` preset `parallax_float` on packshots.
6. Numbered beats: for each of the 3 points, `add_texts` a short label ("1. …") at `transform.y` 0.5 that starts on the frame the point begins (its first spoken word, or its first shot) and ends when the point ends, animation `slideIn`. Cut each point to 3-6 s.
7. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) between feature sections.
8. Grade (bright, neutral, commercial): `apply_color` on all footage clips with `{"exposure": 0.15, "contrast": 1.05, "vibrance": 0.15, "temperature": 6700}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. Music (building, modern): use the user's track or Assets music; otherwise offer a generation quoted with `dryRun: true` first. Under speech, set the music clip's `volumeDb` to about -20 with `set_clip_properties`; fade it out over the last second.
10. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Available now", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 108, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "blurIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
11. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
12. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
