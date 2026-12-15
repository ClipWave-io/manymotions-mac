---
name: recipe-overhead
title: Recipe (Overhead)
description: Top-down cooking: ingredients card, quick steps with quantities on screen, sped-up stirring, and a hero bite. Use for recipes and cooking shorts.
tags: recipe, food, cooking, how to
category: Food
aspect: 9:16
duration: 30-60 s
symbol: fork.knife
tint: #FF9F0A, #34C759
---

# Recipe (Overhead)

Top-down cooking: ingredients card, quick steps with quantities on screen, sped-up stirring, and a hero bite. Use for recipes and cooking shorts.

## Starter
- Canvas: 9:16 (1080p); target length 30-60 s.
- Structure: finished dish flash; ingredients; steps; hero bite.

## Steps
1. `get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not 9:16, call `set_project_settings` with `{"aspectRatio": "9:16", "quality": "1080p"}` before placing anything.
2. `get_media`: sort the footage into roles (overhead cooking clips, finished dish). Note durations and `hasAudio`. If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.
3. Place the footage in story order with `add_clips`: dish flash (1 s), ingredients, steps in order, hero.
4. Trim each clip to 1.5-3 s with `source: [start, end]`, keeping the moment of action, not the run-up.
5. Ingredients: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "2 eggs · 200 g flour · 1 cup milk", "transform": {"y": 0.14}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "lineRise"}` over the ingredients shot.
6. Step labels: `add_texts` entry `{"startFrame": {start}, "endFrame": {end}, "content": "Whisk 2 min", "transform": {"y": 0.14}, "style": {"fontName": "Poppins-Bold", "fontSize": 72, "color": "#FFFFFF", "bold": true, "shadow": {"enabled": true, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}, "animation": "popIn"}` over each step.
7. `edit_speed` with `action: "curve"`, `preset: "speed_up"`, and `smoothSlowMotion: true` on stirring and baking.
8. Grade (appetising warm reds and greens): `apply_color` on all footage clips with `{"temperature": 6900, "saturation": 1.15, "vibrance": 0.25, "contrast": 1.08, "highlights": -0.15}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.
9. Self-review before reporting: `inspect_timeline` with `startFrame` 0, `endFrame` = the timeline end, `maxFrames` 8.
10. Fix anything that fails: titles and captions never overlap (title band ≈ y 0.14, captions ≈ y 0.7); all text inside x 0.08-0.92 and clear of the bottom 15% on vertical video; text readable at phone size (caption height ≥ ~3% of the frame); no black frames or gaps (`get_timeline` gaps); the hook is on screen in the first second; audio has no jumps in level.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
