---
name: look-vintage-film
title: Look: Vintage Film
description: Faded film: lifted blacks, warm cast, softer saturation, optional grain. Use for nostalgic, retro, and analog looks.
tags: color, film, vintage, grade
category: Color
aspect: any
duration: any
symbol: film.circle
tint: #D4B483, #AC8E68
---

# Look: Vintage Film

Faded film: lifted blacks, warm cast, softer saturation, optional grain. Use for nostalgic, retro, and analog looks.

## Starter
- Canvas: any (keep the project's); target length any.
- Structure: base; fade; grain.

## Steps
1. Grade (faded film with lifted blacks): `apply_color` on all footage clips with `{"contrast": 0.92, "saturation": 0.82, "temperature": 7400, "masterCurve": [[0, 0.07], [0.5, 0.52], [1, 0.94]], "shadowsHue": 40, "shadowsAmount": 0.12}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange.

## Notes
- Add grain with `apply_effect` if the effect list (`list` in its description) has a grain/noise effect; keep it subtle.

## Adapting to new footage
- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.
- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).
- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.
- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.
- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.
