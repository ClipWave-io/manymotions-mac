# Agent eval (PARITY_SPEC §4.3) — batch 4, 16 Dec 2026

How it ran: `run_agent_prompt` (debug build, MCP 19790) against a local ManyMotions server (`/api/mac/v1/agent/stream`, fal OpenRouter, prompt caching on). Each prompt gets a fresh 30 fps project with only on-disk footage imported (ManyMotions site sample media + two music beds); the prompt ends with "Use only the footage already in the project; don't generate or buy anything." The runner exports H.264 1080p when the agent stops, and saves every `review_edit` sheet the agent saw (`<run>-reviewN.jpg`). Sheets and transcripts: the batch4 scratchpad folder (not in git).

Scoring: 6 evenly spaced frames of the exported mp4, scored by eye, plus `review_edit` run again on the final timeline (remaining measured issues). Rubric columns are ✓ / ~ (minor) / ✗; overall 1–10.

Versions: **v1** = new instructions + `review_edit` (contrast, faces, saliency, safe area). **v2** = + timing checks (speech words, beats), moving-title handling, turn-batching rule. **v3** = + hand/held-object zones and objectness (text over the product), text-only timelines.

## Sonnet 5 (final run per prompt)

| # | Prompt | Run | Hook ≤1 s | No overlaps | Legible captions | Text off faces/product | Motion | Beat pacing | Safe areas | Timing | Overall |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | UGC ad with captions (grinder) | v3 | ✓ | ✓ | ✓ | ✓ captions moved to the top band, grinder clear | ~ cuts only | n/a | ~ CTA text small | ✓ captions from transcript | 7 |
| 2 | Product promo, text behind subject (URBAN) | v2 | ~ title at 2.5 s | ✓ | ✓ | ✓ URBAN reads around the head, clean edge | ✓ | ✓ 4/4 cuts, 3/3 titles on beat | ✓ | ✓ | 8.5 |
| 3 | Podcast clip | v2 | ✓ opens on strongest line | ✓ | ✓ | ✓ below the face | ~ | n/a | ✓ | ✓ | 8 |
| 4 | Travel montage to the beat | v2 | ✓ title 0.23 s | ✓ | n/a | ✓ | ✓ | ✓ 6/6 | ✓ | ✓ | 7.5 (repeats two shots) |
| 5 | Trailer (THE LAST TRAIN) | v3 | ✓ | ✓ | ~ thin small cards | ✓ | ✓ | ~ 14/19 cuts, 2/4 cards on beat | ✓ | ~ | 6.5 |
| 6 | Recipe reel with step titles | v3 | ✓ | ✓ | ✓ | ✓ (v2 covered the pan and bowl) | ~ | n/a | ✓ | ✓ | 7.5 |
| 7 | Real-estate / retreat tour | v2 | ✓ | ✓ | ✓ | ✓ | ~ | ~ | ✓ | ✓ | 7 (repeats kitchen, no contact placeholder) |
| 8 | Before / after reveal | v3 | ✓ | ✓ | ✓ | ✓ | ✓ wipe | n/a | ✓ | ✓ | 8 |
| 9 | Kinetic lyric video | v3 | ✓ | ✓ | ✗ small plain words on black | ✓ | ✗ | n/a | ✓ | ~ | 4 |
| 10 | YouTube intro | v3 | ✓ | ✓ | ~ small name line | ✓ | ✓ | ✓ 3/4 | ✓ | ✓ | 7 (logo footage reads "Clipwave": eval footage choice) |

**Average 7.1 / 10.** Target (≥ 8, no overlap or illegibility fault) **not reached**: the lyric video (4) and the small-type outputs (trailer cards, CTA lines, intro name) are the gap. A `small_text` check and a kinetic-type rule were added after these runs and are in the shipped build, but were not re-evaluated (budget).

Final-timeline `review_edit` (remaining measured issues): UGC 1 (hook slightly above the safe area), promo 1 (`hidden_behind_subject` on the second URBAN shot), podcast 4 (`text_over_subject`: captions on the torso; visually fine), trailer 1 (`text_off_beat`), real-estate 1, travel / recipe / before-after / lyric / intro / showcase 0.

### Before → after self-review (same run)

| Run | Before (first `review_edit`) | After (final) |
|---|---|---|
| UGC ad v1 | `ugc-ad-sonnet-v1-review1.jpg`: 3-line hook over the face, captions over the grinder, grey CTA | `-review4.jpg`: hook shrunk into the top band, captions outlined, CTA solid (still over the product: v1 had no product check) |
| Recipe v2 → v3 (tool change) | v2 final: step titles over the pan and the bowl/mouth, review passed (saliency missed it) | v3: hand/object zones flag it; titles in the top band, food and hands clear |
| Text through subject v1 → v2 | v1: small title, subject fills the width, letters hidden; review thrashed on safe-area flags for an off-frame move | v2: FRESH at head height, larger than the subject, passes behind the head and reads before/after |

## Opus 5 (3 prompts)

| Prompt | Overall | Note |
|---|---|---|---|
| UGC ad | 6 | 6.47 | 63 turns, still fixing when stopped (no turn cap then); hook over the face, captions over the grinder |
| Podcast | 8 | 2.21 | hook title + punch-ins; caption over the phone screen |
| Before / after | 7.5 | 3.64 | stacked before/after, but the end-card handle overlaps the title |

**Default model: Sonnet 5** (kept). Same or better scores on the overlapping prompts (UGC 7 vs 6, podcast 8 vs 8, before/after 8 vs 7.5) at 3–6× lower cost per video; Opus spent more turns re-fixing and once ran away (now capped at 60 turns per message).

## Spend

Agent provider cost, total only (lanes ran in parallel, so per-run Sonnet cost isn't split; from `[mac-agent-usage]` server logs): Sonnet $14.98 (385 turns), Opus $10.55 (111 turns), plus ≈ $1.75 for the first UGC run before logging was on: **≈ $27**, over the ~$15 budget. No media generation; cloud transcription for captions (12 credits).

## Showcase: text moving through the subject

Plain prompt "Add the title FRESH and make it move behind me." on the creator clip → `through-subject.mp4` + `through-subject-sheet.jpg` (8 frames, 0.1–2.0 s): the word enters right, passes behind the head (cut-out on top, clean hairline edge), exits left.
