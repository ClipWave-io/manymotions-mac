---
name: birthday-celebration
title: Birthday Video
description: Upbeat birthday montage: name title with bounce, photos through the years, friends' wishes, and a big final message. Use for birthdays and celebrations.
tags: birthday, celebration, party
category: Cinematic
aspect: 9:16
duration: 20-45 s
symbol: gift
tint: #FF9F0A, #FF2D55
---

# Birthday Video

Upbeat birthday montage: name title with bounce, photos through the years, friends' wishes, and a big final message. Use for birthdays and celebrations.

## Starter
- Canvas: 9:16 (1080p); target length 20-45 s.
- Structure: name title; throwbacks; wishes; Happy Birthday card.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (photos, wish clips, upbeat music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Name title: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "HAPPY 30TH, MIA!", "transform": {"y": 0.45}, "style": {"fontName": "Shrikhand-Regular", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "bounce"}` over the first 2.5 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
4. Place the photos in order with `add_clips`, each 1.5 s long (`endFrame` = startFrame + 1.5 × fps).
5. `apply_motion` preset `ken_burns` on every photo, alternating `direction` (left, right, up, down) so neighbours never drift the same way; `intensity` 0.8 for portraits, 1.2 for landscapes.
6. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
7. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
8. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
9. `add_captions` with `{"preset": "lightPillKaraoke", "transform": {"y": 0.7}}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
10. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Happy birthday 🎉", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "elastic"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
11. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
12. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
