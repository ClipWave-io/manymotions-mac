# Parity batch 2: masks, cutouts, object removal, templates, animation presets

Goal (Ilai, 15 Dec 2026): make videos like Palmier's showcase: text and graphics that float *behind* people and objects, background removal, object detection and removal, 100+ working templates, and rich animations. Implement ourselves from Palmier's public changelog; never copy their binaries.

## A. Magic Mask (on-device)
- Object/person masks for video and image clips, created from the inspector (click a subject in the viewer, hover preview) or by the Agent (`magic_mask` tool: clip id + point(s) or "person"/"main subject").
- Engine: Apple Vision on device: `VNGenerateForegroundInstanceMaskRequest` (subject lifting, instance pick by point), `VNGeneratePersonSegmentationRequest` (accurate), tracked frame by frame (forward, backward or both) with temporal smoothing; cached per clip as a mask sequence in the project package via `ProjectPackageCoordinator`; background work off the main actor, bounded concurrency, cancellable, progress in background tasks.
- Brush / Erase refinement on a frame, propagated.
- Basic shape masks: ellipse, rectangle, linear (feathered, keyframeable), invert, per-mask effects (blur, colour, exposure inside/outside the mask).

## B. Cutouts and "text behind subject"
- One action "Bring subject to front" on a clip: duplicates the clip on a higher video track with the Magic Mask applied (alpha), so any text/graphic placed on the tracks in between sits behind the subject. Agent tool `subject_front` and a text preset "Behind subject" that does it in one step.
- Background removal for video/image clips (transparent background via the same mask; export keeps alpha for ProRes 4444/HEVC with alpha).

## C. Object removal (cloud, credits)
- Remove an object from a video/image: user paints or clicks it (Magic Mask), app uploads clip + mask and calls the ManyMotions server (new generation kind `edit` with action `remove_object`; server side uses our existing Reshoot object-removal model). Result replaces the clip as a new media version, undoable.
- Also wire the existing server-side AI edit actions Palmier gates as paid (`upscale`, `edit`, `lipSync`, `reframe`) to ManyMotions models where we have them; hide the ones we do not have.

## D. Templates (100+)
- Rename Skills to Templates in the UI. Ship a bundled library (no network needed) of 100+ templates: the 13 Apache-2.0 skills from github.com/palmier-io/palmier-skills (keep their LICENSE/NOTICE) plus our own, covering: UGC ads, product launches, podcasts clips, kinetic typography, text-behind-subject intros, trailer, travel montage, recipe, real estate, fitness, explainer, testimonials, before/after, countdown, lyric video, meme formats, YouTube intro/outro, TikTok hooks, unboxing, app demo, event recap, love story, birthday, etc.
- Each template = agent instructions + optional starter timeline (tracks, text styles, animations, layout, music cue points) + preview poster. Template gallery on the Home page and in chat (`/` menu); applying one runs the agent with the template.

## E. Animation presets
- Text: add kinetic presets beyond popIn/slideUp/typewriter/wordReveal/wordSlide/highlightPop/highlightBlock: bounce, elastic scale, blur-in, glitch, split letters, wave, 3D flip, mask-wipe reveal, karaoke fill, counting numbers, stroke draw.
- Clip motion presets: Ken Burns, punch zoom, shake, whip pan transition, zoom/blur/spin transitions, parallax float, glide in/out; all built on the keyframe system and editable afterwards.
- Caption presets with per-word styles (Hormozi-style, minimal, karaoke, boxed).

## Acceptance (must be demonstrated, not just built)
Make a 15 s 9:16 demo through the app's MCP (port 19790): our clip with a person, title text placed BEHIND the person (Magic Mask + subject front), a kinetic caption preset, a Ken Burns + whip transition, built from one template; export, extract 6 frames into a contact sheet and include its path in the report.
