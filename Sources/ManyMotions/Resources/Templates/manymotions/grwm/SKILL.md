---
name: grwm
title: Get Ready With Me
description: GRWM with a chatty voiceover over getting-ready shots, speed-ups on routine steps, and a final look reveal. Use for beauty and outfit content.
tags: grwm, beauty, fashion, voiceover
category: Social
aspect: 9:16
duration: 30-60 s
symbol: sparkle
tint: #FF6482, #FFB3C7
---

# Get Ready With Me

GRWM with a chatty voiceover over getting-ready shots, speed-ups on routine steps, and a final look reveal. Use for beauty and outfit content.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: chatty open; steps (sped up); final look.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (getting-ready footage, voiceover). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: in routine order.
4. Trim each clip to 2-4 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `edit_speed` with `action: "curve"`, `preset: "speed_up"`, and `smoothSlowMotion: true` on long routine steps.
6. `add_captions` with `{"preset": "lightPillKaraoke", "transform": {"y": 0.7}}`. Start them after the hook title ends (`startFrame`) so the two never stack. Keep the preset's typography. If the speaker's face or the product sits in that band (check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`.
7. `add_transitions` with type `zoom` (durationFrames ≈ 0.3 s, `direction` following the movement) into the final look.
8. Grade (soft pastel glow): `apply_color` on all footage clips with `{"exposure": 0.1, "contrast": 0.9, "saturation": 0.92, "highsHue": 330, "highsAmount": 0.1, "masterCurve": [[0, 0.05], [1, 0.97]]}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and mid-entrance, and even samples, and lists measured faults.
10. Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y 0.1, captions ≈ y 0.7, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
