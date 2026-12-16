---
name: text-through-subject
title: Text Moving Through Subject
description: A big word slides across the frame and passes behind the person or product, then comes out the other side. Use for "make the title move behind me", reveals, and depth titles.
tags: text behind subject, title, motion, magic mask, through
category: Typography
aspect: 9:16
duration: 3-6 s
symbol: arrow.left.and.right.text.vertical
tint: #FF375F, #0A84FF
---

# Text Moving Through Subject

A big word slides across the frame and passes behind the person or product, then comes out the other side. Use for "make the title move behind me", reveals, and depth titles.

## Starter
- Canvas: 9:16 (1080p); target length 3-6 s.
- Structure: subject shot; word travels across and behind the subject; cut into the video.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (a shot with a clear person or product). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Pick a shot where the person or product is large and fairly still for 2-3 s, with background on both sides of them.
4. `add_texts` with `behindSubjectClipId` set to that clip and entry `{"startFrame": {start}, "endFrame": {end}, "content": "NEW", "transform": {"y": 0.36}, "style": {"fontName": "Anton-Regular", "fontSize": 187, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "none"}` lasting about 2 s, so the cut-out sits on the track above the text.
5. `set_keyframes` on the text clip, property `position` (rows are the text box's top-left corner): keep the box's top-left y from the `add_texts` receipt and move x from minus the box width (just off the left edge) to 1.0 (just off the right), e.g. `[0, -<width>, <y>, "smooth"]` and `[<duration>, 1.0, <y>, "smooth"]`, so the word slides through and passes behind the subject; for a fly-through use `scale` from 0.4 to 2.5 instead. Start the move on a beat or on the spoken word it belongs to.
6. `review_edit`: the word must read clearly before and after the pass (visible ≥ 60%, contrast ≥ 3) and the cut-out edge must be clean where it crosses the letters; fix a ragged edge with `manage_masks` `update` (`expansion`, extra `points`).
7. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
8. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Notes
- Keep the background busy enough to read the motion but not so busy the white word disappears; add an outline over bright skies.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
