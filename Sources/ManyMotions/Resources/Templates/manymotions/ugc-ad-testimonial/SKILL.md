---
name: ugc-ad-testimonial
title: UGC Testimonial Ad
description: A customer tells their before-and-after story to camera; captions carry the key phrases and a star-rating card closes it. Use for reviews, testimonials, and social proof ads.
tags: ads, ugc, testimonial, vertical
category: Ads
aspect: 9:16
duration: 20-40 s
symbol: quote.bubble
tint: #7B61FF, #C86BFA
---

# UGC Testimonial Ad

A customer tells their before-and-after story to camera; captions carry the key phrases and a star-rating card closes it. Use for reviews, testimonials, and social proof ads.

## Starter
- Canvas: 9:16 (1080p); target length 20-40 s.
- Structure: 0-2 s: result first ("I finally…"); story: before, discovery, after; close: rating card + CTA.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (testimonial A-roll, product B-roll). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.
4. `get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with `remove_words` by index ranges, then remove fillers with `remove_words` `matches: ["um", "uh"]` and `cutAggressiveness: "tight"`.
5. `remove_silence` with `scope: "internal"` and `minimumPauseSeconds: 0.35` to keep the pace up; then `scope: "leading"` so the first word lands on frame 0.
6. Hook (0 to 2.5 s): `add_texts` with one entry `{"startFrame": {start}, "endFrame": {end}, "content": "\"I wish I found this sooner\"", "transform": {"y": 0.1}, "style": {"fontName": "Poppins-Bold", "fontSize": 57, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "fadeIn"}` (start 0, end ≈ 2.5 s in frames). Rewrite the words from the footage: a question, a number, or a bold claim in at most 7 words, broken into two short lines with \n so it never wraps over the speaker's face. When the speaker says the hook, time it to the words: `get_transcript` words, start on the first word's frame and end on the last word's end, never mid-word.
7. `add_captions` with `{"preset": "darkPillKaraoke", "transform": {"y": 0.7}}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
8. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Sam, verified customer", "transform": {"y": 0.78}, "style": {"fontName": "Poppins-Bold", "fontSize": 39, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
9. Grade (golden and friendly): `apply_color` on all footage clips with `{"temperature": 7200, "saturation": 1.08, "contrast": 1.06, "shadowsHue": 30, "shadowsAmount": 0.08}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
10. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "★★★★★\nJoin 10k+ customers", "transform": {"y": 0.42}, "style": {"fontName": "Poppins-Bold", "fontSize": 64, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.
11. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
12. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Use the customer's own words for the hook; quote marks signal authenticity.
- Replace the rating numbers with the user's real figures or drop the line.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
