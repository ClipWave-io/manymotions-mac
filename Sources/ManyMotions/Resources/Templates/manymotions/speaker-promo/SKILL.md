---
name: speaker-promo
title: Speaker Promo
description: Speaker announcement: portrait with cutout, name, talk title, date. Use to promote conference speakers.
tags: event, speaker, conference
category: Events
aspect: 4:5
duration: 10-20 s
symbol: person.crop.rectangle.stack
tint: #0A84FF, #5E5CE6
---

# Speaker Promo

Speaker announcement: portrait with cutout, name, talk title, date. Use to promote conference speakers.

## Starter
- Canvas: 4:5 (1080p); target length 10-20 s.
- Structure: speaker cutout; name + talk; date.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 4:5, call `set_project_settings` with `{"aspectRatio": "4:5", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (speaker photo or clip). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Choose the shot where the subject's head sits in the upper half of the frame and stays fairly still for 2-4 s.
4. `add_texts` with `behindSubjectClipId` set to that clip and entry `{"startFrame": {start}, "endFrame": {end}, "content": "SPEAKER", "transform": {"y": 0.42}, "style": {"fontName": "Anton-Regular", "fontSize": 180, "color": "#FFD23F", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "maskWipe"}`: one big word or two short ones, wider than the subject (about 85% of the frame width) and at head-and-shoulder height, so the subject covers only part of the letters and the word still reads (the overlap sells the effect). Hold it at least 2 s and pick a colour that contrasts with what is behind the subject (yellow on bright streets and skies, white on dark rooms).
5. Keep the fill solid and bright (opacity 1, no box) so the letters that clear the subject still read. `review_edit` over the span: the title must show at least 60% of its letters at contrast ≥ 3:1. If the mask misses an arm or hair, use `manage_masks` `update` on the cutout clip's magic mask with extra `points` on the missed area, or `expansion: 4`; if the subject hides most of the word, move it up, enlarge it, or put the title in front.
6. Lower third when each speaker first appears (4 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Ana Ruiz\n\"Design at scale\"", "transform": {"y": 0.82}, "style": {"fontName": "Poppins-Bold", "fontSize": 44, "color": "#FFFFFF", "alignment": "left", "background": {"enabled": true, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}, "animation": "slideIn"}` with `transform.x` 0.08 (left-aligned).
7. End card (last 2 s): `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Oct 14 · Berlin", "transform": {"y": 0.46}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}, "background": {"enabled": true, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}}, "animation": "popIn"}`. Use the user's real call to action, offer, or handle; never invent prices or claims.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
