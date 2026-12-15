---
name: timeless-love
title: Love Story
description: Romantic edit: slow motion, soft dreamy grade, vows or letters as voiceover, gentle dissolves, names at the end. Use for weddings, proposals, and anniversaries.
tags: wedding, love story, romantic, couple
category: Cinematic
aspect: 16:9
duration: 60-180 s
symbol: heart
tint: #FF375F, #FFD1DC
---

# Love Story

Romantic edit: slow motion, soft dreamy grade, vows or letters as voiceover, gentle dissolves, names at the end. Use for weddings, proposals, and anniversaries.

## Starter
- Canvas: 16:9 (1080p); target length 60-180 s.
- Structure: prep; the moment; celebration; names + date.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 16:9, call `set_project_settings` with `{"aspectRatio": "16:9", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (ceremony, portraits, speeches, music). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: hook shot first, then the body, then the closing shot.
4. Trim each clip to 3-5 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. `edit_speed` with `action: "curve"`, `preset: "slow_down"`, and `smoothSlowMotion: true` on the kiss and first-look shots.
6. `add_transitions` with type `blur` (durationFrames ≈ 0.3 s, `direction` following the movement) between scenes.
7. Grade (soft pastel glow): `apply_color` on all footage clips with `{"exposure": 0.1, "contrast": 0.9, "saturation": 0.92, "highsHue": 330, "highsAmount": 0.1, "masterCurve": [[0, 0.05], [1, 0.97]]}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
8. Music (romantic piano or strings): use the user's track or Assets music; otherwise offer a generation quoted with `dryRun: true` first. Under speech, set the music clip's `volumeDb` to about -20 with `set_clip_properties`; fade it out over the last second.
9. Names: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Emma & Noah\n06.21.2026", "transform": {"y": 0.5}, "style": {"fontName": "Didot", "fontSize": 120, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "fadeIn"}` over the last 4 s.
10. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
11. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.5, captions ≈ y 0.86); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
