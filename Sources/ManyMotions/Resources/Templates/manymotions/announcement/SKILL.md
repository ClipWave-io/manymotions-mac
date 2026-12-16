---
name: announcement
title: Big Announcement
description: Suspense build, the news in big type, details, CTA. Use for company news, partnerships, and milestones.
tags: announcement, news, launch
category: Business
aspect: 1:1
duration: 10-20 s
symbol: megaphone
tint: #FF375F, #5E5CE6
---

# Big Announcement

Suspense build, the news in big type, details, CTA. Use for company news, partnerships, and milestones.

## Starter
- Canvas: 1:1 (1080p); target length 10-20 s.
- Structure: tease; news; details.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 1:1, call `set_project_settings` with `{"aspectRatio": "1:1", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (background footage or matte, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Tease: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Big news…", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 92, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over the first 2 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
4. News: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "WE RAISED OUR SERIES A", "transform": {"y": 0.5}, "style": {"fontName": "Anton-Regular", "fontSize": 92, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "elastic"}` over 2-6 s. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.
5. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Read more: link in bio", "transform": {"y": 0.5}, "style": {"fontName": "Poppins-Bold", "fontSize": 82, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
