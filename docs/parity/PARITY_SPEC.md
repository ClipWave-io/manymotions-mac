# Parity with Palmier Pro 1.0.6: the checklist

"Done" for ManyMotions for Mac = every row below is ✅ AND it passes the checks in §4.
Sources: Palmier's public changelog (0.8.1 → 1.0.6) and the MCP interface of the installed Palmier Pro 1.0.6
(port 19789; dumped to `docs/parity/reference/`, gitignored — use as a spec only, never copy its text).
Our source base is Palmier's last GPL source (Aug 2026, ~0.7.6/0.8.0).

Status: ✅ done · 🟡 in progress · ⬜ todo

## 1. Agent/MCP interface (schema-compatible with Palmier 1.0.6, so their public skills/templates run on ours)
| Item | Status |
|---|---|
| Multi-project params: `projectId` + `timelineId` on every editing tool (not only the active project) | ✅ batch 3 |
| `manage_masks` (magic/ellipse/rectangle/linear, feather, expansion, invert) + `maskTargets` on apply_color/apply_effect + `inspect_timeline maskId` | 🟡 batch 2a |
| `edit_speed` (speed + ramps; we have set_speed_ramp — align name/params) | ✅ batch 3 |
| `manage_snapshots` (we have manage_history — align) | ✅ batch 3 |
| `manage_comments` (threads on markers, agent reply/resolve, Send to Agent) | ✅ batch 3 |
| `detect_scenes` (+ Split into Scenes) | ✅ batch 3 |
| `get_skills` / `save_skill` (Templates) | ✅ batch 3b |
| `get_assets` / `manage_assets` (shared Assets library, any file type) | ✅ batch 3b |
| `search_voices` (ElevenLabs voice library search/preview) | ✅ batch 3b (GET /voices; previewUrl, no in-app player yet) |
| `get_account` / `manage_account` / `get_usage` (credits, usage dashboard) | ✅ batch 3 |
| add_captions: `preset` (27 styles), `lines`, start/end range, trackId | ✅ batch 3 |
| update_text: `delivery` (clip/line/word), `effect`, `highlight`, `words`, `preset`, `opacity`, `animationEnabled` | ✅ batch 3 |
| text animations: fadeIn, punchIn, blurIn, slideIn, lineFade, lineRise, lineBlur, wordPop, karaoke | ✅ batch 9 retimed to professional curves (expo-out entrances, springs ≤ 12 % overshoot, 30–100 ms staggers) and checked by `TextAnimationMotionTests` |
| set_keyframes interpolation hold/linear/smooth | 🟡 batch 2a |
| apply_layout transitions overlay/push/slide with motion/direction/duration | 🟡 batch 2a |
| export: `target` premiere/resolve, `bitDepth`, AAC/WAV audio | ✅ batch 3 |
| remove_silence `scope` all/internal/leading/trailing | ✅ batch 3 |
| generate_*: `dryRun` (cost quote), `label`, `mode` (edit/extend), `transparentBackground`, `targetLanguage`, generate_audio from `sourceClipId` (stem separation) | ✅ batch 3 |
| inspect_media: audio understanding, `region` zoom, exact frames | ✅ batch 3 |
| set_project_settings `outputColorSpace` rec709 / rec2100 HLG / PQ (HDR) | ✅ batch 3 |
| manage_project rename/show | ✅ batch 3 |
| undo by `actionId` | ✅ batch 3 |

## 2. App features (changelog)
| Item | Status |
|---|---|
| Speed ramps + smooth slow motion; timeline history; Q/W trims; I/O marks; skimming; 1.25×; hand tool; fit zoom; shortcuts presets; audio export; record audio; curved text; X/Y tilt | ✅ batch 1 |
| Magic Mask (+ brush/erase, tracking both ways), shape masks, per-mask effects, text behind subject, background removal | 🟡 batch 2a |
| Caption presets with per-word styles, lines per caption | ✅ batch 3 |
| Templates: 100+, gallery on Home and in chat | ✅ batch 3b (112 bundled: 99 ours + 13 palmier-skills) |
| Motion-graphics templates with live previews (Motion, Layout, Title, Transition, Effects), Templates page with sidebar sections, rendered and placed as clips | ✅ batch 9: 20 native Lottie templates × 3 aspects (`motion/lottie`, `Resources/LottieTemplates`, vector, preview == export), each a skill with instructions, limits, preview and poster; the 54 Remotion ones only behind `motionTemplatesRemotion` |
| Agent writes and verifies Lottie (Palmier 1.0.6: "verify a Lottie you wrote looks and moves right") | ✅ batch 9 `check_lottie` (keyframe + rendered-frame checks, sampled frames) |
| Animation quality harness: every template and text preset checked automatically (motion, safe area, contrast, overlaps, flashing, goldens, preview == export) | ✅ batch 9 (`docs/parity/animation/RESEARCH.md`, `scripts/animation-check.sh`) |
| Object removal (cloud) | 🟡 server catalogue entries via generate_video/image; cloud smart mask (`manage_masks engine cloud`) mock-tested |
| Workspace: single window, sidebar with projects + chats; chat history stored locally | ⬜ |
| Home page: start from prompt / Assets / import Resolve, Premiere, FCP, CapCut project | ⬜ |
| Remix: recreate an edit from an Instagram/TikTok/YouTube link with AI shots or own footage | ⬜ |
| Assets library across projects (Mac folders, Drive, Dropbox, LucidLink) | 🟡 batch 3b (folders incl. synced ones; Settings › Assets; no media-panel browser yet) |
| Scene detection | ✅ batch 3 |
| Proxies (ProRes/HEVC per timeline) | ⬜ |
| Comment threads on markers | ✅ batch 3 |
| In-app harnesses: Claude Code and Codex (user's own subscription), agent runs scripts/CLI (ffmpeg, yt-dlp), web search, writes Remotion code for motion graphics | ⬜ |
| @-mention media in chat and generation panel; drag media into chat; compare up to 9 media | ⬜ |
| Headless mode (background, several projects at once) | ⬜ |
| Colour management + HDR timelines | ✅ batch 3 |
| Stem separation (voice/sfx/music); transparent background generation | 🟡 batch 3b (stems wired to server contract, mock-tested only) |
| Appearance: Glass/Classic, Comfortable/Compact; project list view | ⬜ |
| VP9/AV1; background tasks centre; Full Preview Viewer ⌘F | ⬜ |
| Agent sees exact frames, zooms, tells speech/music/silence apart | ✅ batch 3 |
| Usage dashboard (app + manymotions.com) | ⬜ |

## 3. Agent quality (the part users actually see)
| Item | Status |
|---|---|
| Built-in agent default model choice for quality (Sonnet 5 vs Opus 5) decided by the eval in §4 | ✅ batch 4: Sonnet 5 (`bench/scores.md`; eval average 7.1, target 8 not yet met) |
| Self-review loop: before finishing, the agent renders a contact sheet of its edit, checks overlaps (title vs captions), safe areas, pacing, legibility, and fixes them | ✅ batch 4 (`review_edit`: annotated sheet + Vision faces/saliency, contrast, visibility, safe area, animation landing, timing vs speech/beats, rhythm; max 2 fix rounds) |
| Agent instructions rewritten for current tools (our own text) | ✅ batch 4 ("Making a video from a prompt", "Review before you say done"; templates share the rules) |
| Headless "run a prompt through the built-in agent" entry (MCP tool or CLI) so evals can be automated | ✅ batch 4 (`run_agent_prompt`, debug builds only; `MANYMOTIONS_DEBUG_TOKEN` sign-in) |

## 4. Checks before calling anything done
1. **Interface diff**: `docs/parity/bench/diff-tools.py` against the running Palmier → no missing tools/params/enums (except Palmier-account-only ones we map to ManyMotions).
2. **Same recipe, both apps**: `docs/parity/bench/ab.sh <recipe>` runs one tool-level recipe on Palmier (19789) and ours (19790), exports both, makes side-by-side contact sheets. Ours must be equal or better on every recipe.
3. **Agent eval**: 10 prompts (UGC ad with captions, product promo with text behind subject, podcast clip, travel montage to the beat, trailer, recipe, real-estate tour, before/after, kinetic lyric video, YouTube intro) run through our built-in agent; each output's frames scored by a vision model and by a human-style rubric (hook in 1 s, no overlaps, legible captions, motion, pacing to the beat, safe areas). Track scores in `docs/parity/bench/scores.md`.
