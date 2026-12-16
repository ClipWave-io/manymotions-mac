#!/usr/bin/env python3
"""Builds the bundled template library in Sources/ManyMotions/Resources/Templates.

- manymotions/<id>/SKILL.md : our own templates, generated from the table below.
- palmier/<id>/SKILL.md     : unmodified copies of the Apache-2.0 skills from
                              github.com/palmier-io/palmier-skills, with LICENSE, NOTICE and meta.json.

Usage: python3 scripts/templates/build.py [path/to/palmier-skills-clone]
Without a clone path only our own templates are regenerated.
Every template is written for the tools ManyMotions exposes today (see ToolDefinitions.swift).
"""
import json
import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Sources/ManyMotions/Resources/Templates"
PALMIER_COMMIT = "040e82ffab6f616aec5d1ed4541a1d0260a95613"

# ---------------------------------------------------------------------------------------------
# Canvas geometry. Normalized text y (vertical centre, 0 = top) per aspect, chosen so a title and
# captions never share a band and both stay clear of the platform UI on vertical video.
# Font sizes are in the app's 1080-line reference points: they render scaled by canvas height / 1080,
# so a 1080x1920 canvas draws them 1.78x larger; sizes here are picked per aspect so lines fit 90% width.
ZONES = {
    "9:16": {"behind": 0.36, "title": 0.1, "middle": 0.45, "captions": 0.7, "cta": 0.42, "lower": 0.78, "size": 72, "caption_size": 72},
    "1:1": {"behind": 0.45, "title": 0.16, "middle": 0.5, "captions": 0.8, "cta": 0.5, "lower": 0.82, "size": 92, "caption_size": 60},
    "4:5": {"behind": 0.42, "title": 0.16, "middle": 0.48, "captions": 0.78, "cta": 0.46, "lower": 0.82, "size": 80, "caption_size": 64},
    "16:9": {"behind": 0.45, "title": 0.5, "middle": 0.5, "captions": 0.86, "cta": 0.5, "lower": 0.8, "size": 120, "caption_size": 54},
}

COLOR_LOOKS = {
    "warm": ({"temperature": 7200, "saturation": 1.08, "contrast": 1.06, "shadowsHue": 30, "shadowsAmount": 0.08},
             "golden and friendly"),
    "teal_orange": ({"contrast": 1.12, "saturation": 1.1, "shadowsHue": 190, "shadowsAmount": 0.18, "highsHue": 35, "highsAmount": 0.14},
                    "cinematic teal shadows, warm skin"),
    "clean": ({"exposure": 0.15, "contrast": 1.05, "vibrance": 0.15, "temperature": 6700},
              "bright, neutral, commercial"),
    "punchy": ({"contrast": 1.18, "saturation": 1.2, "vibrance": 0.2, "blacks": -0.08},
               "bold, saturated social look"),
    "vintage": ({"contrast": 0.92, "saturation": 0.82, "temperature": 7400, "masterCurve": [[0, 0.07], [0.5, 0.52], [1, 0.94]], "shadowsHue": 40, "shadowsAmount": 0.12},
                "faded film with lifted blacks"),
    "moody": ({"exposure": -0.2, "contrast": 1.15, "saturation": 0.78, "shadowsHue": 215, "shadowsAmount": 0.15, "blacks": -0.1},
              "dark, desaturated, blue shadows"),
    "mono": ({"saturation": 0, "contrast": 1.2, "blacks": -0.06},
             "high-contrast black and white"),
    "dreamy": ({"exposure": 0.1, "contrast": 0.9, "saturation": 0.92, "highsHue": 330, "highsAmount": 0.1, "masterCurve": [[0, 0.05], [1, 0.97]]},
               "soft pastel glow"),
    "food": ({"temperature": 6900, "saturation": 1.15, "vibrance": 0.25, "contrast": 1.08, "highlights": -0.15},
             "appetising warm reds and greens"),
    "property": ({"exposure": 0.2, "shadows": 0.25, "highlights": -0.3, "vibrance": 0.12, "temperature": 6600},
                 "bright interiors with windows held"),
}


def j(obj):
    return json.dumps(obj, ensure_ascii=False)


def text_entry(t, content, zone, *, size=None, font="Poppins-Bold", anim="popIn", start="{start}", end="{end}", color="#FFFFFF", extra=None, pill=True):
    z = ZONES[t["aspect"]]
    style = {"fontName": font, "fontSize": size or z["size"], "color": color, "bold": True,
             "shadow": {"enabled": True, "opacity": 0.55, "offset": {"x": 0, "y": 4}, "blur": 12}}
    if pill:
        # A soft pill keeps short lines readable over busy footage.
        style["background"] = {"enabled": True, "color": "#000000", "opacity": 0.45, "cornerRadius": 22, "padding": {"x": 30, "y": 16}}
    entry = {"startFrame": start, "endFrame": end, "content": content,
             "transform": {"y": z[zone]}, "style": style, "animation": anim}
    if extra:
        entry.update(extra)
    return j(entry).replace('"{start}"', "{start}").replace('"{end}"', "{end}")


# ---------------------------------------------------------------------------------------------
# Building blocks. Each returns Markdown steps for one stage of the recipe.

def b_setup(t, p):
    roles = p.get("roles", "A-roll (speech), B-roll, stills, music")
    return [
        f"`get_timeline`: read fps, canvas, and `canGenerate`. If the canvas is not {t['aspect']}, call "
        f"`set_project_settings` with `{j({'aspectRatio': t['aspect'], 'quality': '1080p'})}` before placing anything.",
        f"`get_media`: sort the footage into roles ({roles}). Note durations and `hasAudio`. "
        "If the project is empty, check `get_assets` for the user's brand and music files, then ask for footage rather than inventing it.",
    ]


def b_talking(t, p):
    return [
        "Place the A-roll with `add_clips` (omit trackIndex so it gets its own track), in story order.",
        "`get_transcript` (granularity `segments` first) to find the best take of each line. Drop false starts and repeated takes with "
        "`remove_words` by index ranges, then remove fillers with `remove_words` `matches: [\"um\", \"uh\"]` and `cutAggressiveness: \"tight\"`.",
        "`remove_silence` with `scope: \"internal\"` and `minimumPauseSeconds: 0.35` to keep the pace up; "
        "then `scope: \"leading\"` so the first word lands on frame 0.",
    ]


def b_scenes(t, p):
    return [
        "For each long source video, `detect_scenes` with its `mediaRef` to list the shots inside it.",
        f"Pick the {p.get('count', '6-10')} strongest shots (inspect a frame of each candidate with `inspect_media` before choosing; judge by content, not order) "
        "and place them with `add_clips`, one entry per shot, using `source: [start, end]` from the scene list.",
    ]


def b_beats(t, p):
    cut = p.get("cut", "downbeats")
    return [
        "Place the music on its own audio track with `add_clips` (or use the user's track; ask if there is none). "
        "For generated music: `list_models` type audio, quote with `dryRun: true`, generate only after the user approves the credits.",
        f"`detect_beats` on the music's mediaRef. Cut on {cut}: convert each time to frames (seconds × fps).",
        "Lay the visuals end to end with `add_clips`, each entry's `startFrame`/`endFrame` spanning one beat interval "
        f"({p.get('pattern', 'one downbeat per shot, two for the opening and closing shots')}). Use `source` to pick each shot's best moment.",
    ]


def b_sequence(t, p):
    return [
        f"Place the footage in story order with `add_clips`: {p.get('order', 'hook shot first, then the body, then the closing shot')}.",
        f"Trim each clip to {p.get('length', '1.5-3 s')} with `source: [start, end]`, keeping the moment of action, not the run-up.",
    ]


def b_stills(t, p):
    secs = p.get("seconds", 3)
    length = f"{secs} s long (`endFrame` = startFrame + {secs} × fps)" if not isinstance(secs, str) else f"{secs} long (from the beat list)"
    return [
        f"Place the photos in order with `add_clips`, each {length}.",
        "`apply_motion` preset `ken_burns` on every photo, alternating `direction` (left, right, up, down) so neighbours never drift the same way; "
        "`intensity` 0.8 for portraits, 1.2 for landscapes.",
    ]


def b_layout(t, p):
    layout = p.get("layout", "side_by_side")
    return [
        f"`apply_layout` with `layout: \"{layout}\"` and one slot per source ({p.get('slots', 'see get_timeline for clip ids')}). "
        "Use `anchorY` around 0.35 on faces so foreheads are not cropped. "
        + (f"Animate it in with `motion: \"push\"` and `durationFrames: {p['push']}`." if p.get("push") else ""),
    ]


def b_hook(t, p):
    text = p.get("text", "Your hook here")
    anim = p.get("anim", "punchIn")
    font = p.get("font", "Poppins-Bold")
    frames = p.get("frames", "0 to 2.5 s")
    return [
        f"Hook ({frames}): `add_texts` with one entry `{text_entry(t, text, 'title', anim=anim, font=font, size=int(ZONES[t['aspect']]['size'] * 0.8))}` "
        "(start 0, end ≈ 2.5 s in frames). Rewrite the words from the footage: a question, a number, or a bold claim in at most 7 words, "
        "broken into two short lines with \\n so it never wraps over the speaker's face. When the speaker says the hook, time it to the words: "
        "`get_transcript` words, start on the first word's frame and end on the last word's end, never mid-word.",
    ]


def b_title(t, p):
    zone = p.get("zone", "title")
    return [
        f"{p.get('label', 'Title')}: `add_texts` entry `{text_entry(t, p.get('text', 'Title'), zone, anim=p.get('anim', 'blurIn'), font=p.get('font', 'Poppins-Bold'), size=p.get('size'), pill=p.get('pill', False))}` "
        f"over {p.get('span', 'the first 3 s')}. Time every entry to its moment: the frame its words are spoken (`get_transcript` words) "
        "or, over music, a beat from `detect_beats`; never start inside a spoken word, never hold it over unrelated lines.",
    ]


def b_behind(t, p):
    z = ZONES[t["aspect"]]
    entry = text_entry(t, p.get("text", "TITLE"), "behind", size=p.get("size", int(z["size"] * 3)), font=p.get("font", "Anton-Regular"), anim=p.get("anim", "maskWipe"), pill=False, color=p.get("color", "#FFD23F"))
    return [
        "Choose the shot where the subject's head sits in the upper half of the frame and stays fairly still for 2-4 s.",
        f"`add_texts` with `behindSubjectClipId` set to that clip and entry `{entry}`: one big word or two short ones, "
        "wider than the subject (about 85% of the frame width) and at head-and-shoulder height, so the subject covers only part of "
        "the letters and the word still reads (the overlap sells the effect). Hold it at least 2 s "
        "and pick a colour that contrasts with what is behind the subject (yellow on bright streets and skies, white on dark rooms).",
        "Keep the fill solid and bright (opacity 1, no box) so the letters that clear the subject still read. "
        "`review_edit` over the span: the title must show at least 60% of its letters at contrast ≥ 3:1. If the mask misses an arm or hair, "
        "use `manage_masks` `update` on the cutout clip's magic mask with extra `points` on the missed area, or `expansion: 4`; "
        "if the subject hides most of the word, move it up, enlarge it, or put the title in front.",
    ]


def b_through(t, p):
    z = ZONES[t["aspect"]]
    entry = text_entry(t, p.get("text", "TITLE"), "behind", size=p.get("size", int(z["size"] * 2.6)), font=p.get("font", "Anton-Regular"), anim="none", pill=False, color=p.get("color", "#FFFFFF"))
    return [
        "Pick a shot where the person or product is large and fairly still for 2-3 s, with background on both sides of them.",
        f"`add_texts` with `behindSubjectClipId` set to that clip and entry `{entry}` lasting about 2 s, so the cut-out sits on the track above the text.",
        "`set_keyframes` on the text clip, property `position` (rows are the text box's top-left corner): keep the box's top-left y from the "
        "`add_texts` receipt and move x from minus the box width (just off the left edge) to 1.0 (just off the right), e.g. `[0, -<width>, <y>, \"smooth\"]` "
        "and `[<duration>, 1.0, <y>, \"smooth\"]`, so the word slides through and passes behind the subject; "
        "for a fly-through use `scale` from 0.4 to 2.5 instead. Start the move on a beat or on the spoken word it belongs to.",
        "`review_edit`: the word must read clearly before and after the pass (visible ≥ 60%, contrast ≥ 3) and the cut-out edge must be clean "
        "where it crosses the letters; fix a ragged edge with `manage_masks` `update` (`expansion`, extra `points`).",
    ]


def b_captions(t, p):
    preset = p.get("preset", "hormozi")
    z = ZONES[t["aspect"]]
    lines = p.get("lines")
    args = {"preset": preset, "transform": {"y": z["captions"]}}
    if lines:
        args["lines"] = lines
    if p.get("after_hook", True):
        note = " Start them after the hook title ends (`startFrame`) so the two never stack."
    else:
        note = ""
    return [f"`add_captions` with `{j(args)}`.{note} Keep the preset's typography. If the speaker's face or the product sits in that band "
            "(check `inspect_media` or `review_edit`), move the whole group's `transform.y` to a clear band with `update_text`."]


def b_motion(t, p):
    preset = p.get("preset", "punch_zoom")
    where = p.get("where", "on the key lines")
    extra = f", `durationFrames: {p['frames']}`" if p.get("frames") else ""
    return [f"`apply_motion` preset `{preset}`{extra} {where}."]


def b_transitions(t, p):
    kind = p.get("type", "whip_pan")
    where = p.get("where", "at 2-3 cuts that change location or idea (never every cut)")
    return [f"`add_transitions` with type `{kind}` (durationFrames ≈ 0.3 s, `direction` following the movement) {where}."]


def b_speed(t, p):
    preset = p.get("preset", "hero")
    return [f"`edit_speed` with `action: \"curve\"`, `preset: \"{preset}\"`, and `smoothSlowMotion: true` {p.get('where', 'on the hero action shot')}."]


def b_color(t, p):
    look = p.get("look", "clean")
    knobs, desc = COLOR_LOOKS[look]
    return [f"Grade ({desc}): `apply_color` on all footage clips with `{j(knobs)}`. Check skin with `inspect_color` on the main face shot and pull back saturation if it looks orange."]


def b_music(t, p):
    return [
        f"Music ({p.get('mood', 'upbeat')}): use the user's track or Assets music; otherwise offer a generation quoted with `dryRun: true` first. "
        "Under speech, set the music clip's `volumeDb` to about -20 with `set_clip_properties`; fade it out over the last second.",
    ]


def b_endcard(t, p):
    text = p.get("text", "Follow for more")
    entry = text_entry(t, text, "cta", anim=p.get("anim", "popIn"), font=p.get("font", "Poppins-Bold"), size=int(ZONES[t["aspect"]]["size"] * 0.9))
    return [f"End card (last {p.get('seconds', 2)} s): `add_texts` entry `{entry}`. Use the user's real call to action, offer, or handle; never invent prices or claims."]


def b_lower(t, p):
    z = ZONES[t["aspect"]]
    entry = text_entry(t, p.get("text", "Name Surname\nRole"), "lower", size=int(z["size"] * 0.55), font="Poppins-Bold", anim="slideIn",
                       extra={"style": {"fontName": "Poppins-Bold", "fontSize": int(z["size"] * 0.55), "color": "#FFFFFF", "alignment": "left",
                                        "background": {"enabled": True, "color": "#000000", "opacity": 0.55, "cornerRadius": 12}}})
    return [f"Lower third when each speaker first appears (4 s): `add_texts` entry `{entry}` with `transform.x` 0.08 (left-aligned)."]


def b_list(t, p):
    n = p.get("n", 3)
    return [
        f"Numbered beats: for each of the {n} points, `add_texts` a short label (\"1. …\") at `transform.y` {ZONES[t['aspect']]['title']} "
        "that starts on the frame the point begins (its first spoken word, or its first shot) and ends when the point ends, animation `slideIn`. Cut each point to 3-6 s.",
    ]


def b_countup(t, p):
    return [f"Stat: `add_texts` with the number as content and animation `countUp` (e.g. `{p.get('text', '10,000+')}`) at `transform.y` {ZONES[t['aspect']]['middle']}, 2 s, then a small label line under it."]


def b_freeze(t, p):
    return [f"{p.get('label', 'Freeze')}: `split_clips` at the moment, then `capture_frame` with `timelineFrame` and place the still for {p.get('seconds', 1)} s with `insert_clips` so the action pauses."]


def b_review(t, p):
    z = ZONES[t["aspect"]]
    return [
        "Self-review before reporting: `review_edit` on the whole timeline. It renders the hook, every title once landed and "
        "mid-entrance, and even samples, and lists measured faults.",
        f"Fix every issue it lists, then run it again (at most two rounds): titles and captions never overlap (title band ≈ y {z['title']}, "
        f"captions ≈ y {z['captions']}, or the `clearBands` it returns when the footage puts a face or the product there); no text over a face "
        "or the product; contrast ≥ 3:1 (add outline, shadow or a box); behind-subject titles at least 60% visible; text inside the safe area; "
        "no animation cut off mid-motion; no black gaps; the hook on screen by 0.5 s; cuts on the beat when there is music.",
    ]


BLOCKS = {
    "setup": b_setup, "talking": b_talking, "scenes": b_scenes, "beats": b_beats, "sequence": b_sequence, "stills": b_stills,
    "layout": b_layout, "hook": b_hook, "title": b_title, "behind": b_behind, "captions": b_captions, "motion": b_motion,
    "transitions": b_transitions, "speed": b_speed, "color": b_color, "music": b_music, "endcard": b_endcard, "lower": b_lower,
    "list": b_list, "countup": b_countup, "freeze": b_freeze, "review": b_review, "through": b_through,
}


# ---------------------------------------------------------------------------------------------
# The templates. id, title, category, tags, aspect, duration, symbol, tints, description, structure, steps, notes.

def T(id, title, category, tags, aspect, duration, symbol, tints, description, structure, steps, notes=()):
    return dict(id=id, title=title, category=category, tags=tags, aspect=aspect, duration=duration, symbol=symbol,
                tints=tints, description=description, structure=structure, steps=steps, notes=list(notes))


S = lambda **p: ("setup", p)  # noqa: E731


def B(name, **p):
    return (name, p)


TEMPLATES = [
    # ---------------- Ads & commerce
    T("ugc-ad-problem-solution", "UGC Ad: Problem → Solution", "Ads", ["ads", "ugc", "social", "vertical"], "9:16", "20-35 s",
      "person.wave.2", ["#FF6A3D", "#FFB13D"],
      "Creator-style vertical ad: state a pain in the first second, show the product fixing it, close with proof and a call to action. Use for UGC ads from a talking-head take plus product B-roll.",
      ["0-2 s hook: the pain as a question or bold claim", "2-12 s: the moment it bites, then the product", "12-25 s: two benefits shown, not told", "last 3 s: proof + CTA"],
      [S(roles="creator A-roll, product B-roll, screen or packshot"), B("talking"), B("hook", text="Tired of [problem]?"), B("motion", preset="punch_zoom", frames=6, where="on the first word of each benefit"),
       B("captions", preset="hormozi"), B("color", look="punchy"), B("endcard", text="Try it today"), B("review")],
      ["Cover jump cuts in the A-roll with 1-2 s of B-roll on the track above, not with transitions.", "Keep the creator's face on screen during the hook; B-roll starts after."]),
    T("ugc-ad-testimonial", "UGC Testimonial Ad", "Ads", ["ads", "ugc", "testimonial", "vertical"], "9:16", "20-40 s",
      "quote.bubble", ["#7B61FF", "#C86BFA"],
      "A customer tells their before-and-after story to camera; captions carry the key phrases and a star-rating card closes it. Use for reviews, testimonials, and social proof ads.",
      ["0-2 s: result first (\"I finally…\")", "story: before, discovery, after", "close: rating card + CTA"],
      [S(roles="testimonial A-roll, product B-roll"), B("talking"), B("hook", text="\"I wish I found this sooner\"", anim="fadeIn"),
       B("captions", preset="darkPillKaraoke"), B("lower", text="Sam, verified customer"), B("color", look="warm"), B("endcard", text="★★★★★\nJoin 10k+ customers"), B("review")],
      ["Use the customer's own words for the hook; quote marks signal authenticity.", "Replace the rating numbers with the user's real figures or drop the line."]),
    T("ugc-unboxing", "Unboxing", "Ads", ["ugc", "unboxing", "product", "vertical"], "9:16", "15-30 s",
      "shippingbox", ["#F5A623", "#F76B1C"],
      "Hands-on unboxing with snappy cuts: package, reveal, first touch, and a hero product shot with a speed ramp. Use for unboxing and first-impressions videos.",
      ["0-2 s: the box with a teaser line", "reveal with a hero ramp", "3 details, one per cut", "hero shot + name"],
      [S(roles="unboxing footage, close-ups, voice or music"), B("sequence", order="box, opening, reveal, details, hero shot", length="1-2.5 s"),
       B("hook", text="Unboxing the viral [product]"), B("speed", preset="hero", where="on the reveal shot"), B("transitions", type="zoom", where="into the reveal"),
       B("captions", preset="beirutPop"), B("color", look="clean"), B("review")]),
    T("product-launch-teaser", "Product Launch Teaser", "Ads", ["launch", "product", "teaser", "social"], "9:16", "10-20 s",
      "sparkles", ["#111111", "#5B5BFF"],
      "Dark, suspenseful teaser: macro glimpses cut to the beat, kinetic words, and a date reveal. Use before a launch to build anticipation.",
      ["glimpses on the beat with one-word cards", "name reveal on the drop", "date card"],
      [S(roles="macro product shots, music"), B("beats", pattern="one beat per glimpse, the reveal held for two bars"), B("color", look="moody"),
       B("title", label="Word cards", text="SOON", anim="glitch", font="Anton-Regular", span="every other glimpse (one word each: SMALLER, FASTER, SOON)"),
       B("motion", preset="punch_zoom", frames=5, where="on each downbeat cut"), B("endcard", text="Coming 12.12", anim="maskWipe"), B("review")]),
    T("product-launch-hero", "Product Launch Film", "Ads", ["launch", "product", "commercial", "landscape"], "16:9", "30-60 s",
      "star.circle", ["#0A84FF", "#64D2FF"],
      "Polished launch film: problem framing, product hero shots with slow camera moves, three feature callouts, and a closing logo. Use for launch announcements on web and YouTube.",
      ["cold open", "product reveal", "three features with callouts", "logo + URL"],
      [S(roles="product hero shots, UI captures, logo, music"), B("sequence", order="cold open, reveal, features, logo", length="2-4 s"),
       B("motion", preset="parallax_float", where="on packshots"), B("list", n=3), B("transitions", type="blur", where="between feature sections"),
       B("color", look="clean"), B("music", mood="building, modern"), B("endcard", text="Available now", anim="blurIn"), B("review")]),
    T("feature-callouts", "Product Feature Callouts", "Ads", ["product", "features", "explainer"], "9:16", "15-30 s",
      "list.bullet.rectangle", ["#34C759", "#30D158"],
      "Show one feature per shot with a label that pops next to the detail it describes. Use for product demos and feature highlights.",
      ["hook", "3-5 feature shots with labels", "CTA"],
      [S(roles="product close-ups"), B("sequence", order="hook, one shot per feature, closing packshot", length="2-3 s"),
       B("hook", text="5 things it does better"), B("list", n=5), B("motion", preset="glide_in", where="on each label (direction toward the detail)"),
       B("color", look="clean"), B("endcard", text="Shop now"), B("review")]),
    T("app-demo", "App Demo", "Ads", ["app", "demo", "saas", "screen recording"], "9:16", "15-30 s",
      "iphone", ["#5E5CE6", "#BF5AF2"],
      "Screen recording framed inside a clean background with punch-ins on taps and a voiceover or captions. Use for app store previews and SaaS demos.",
      ["hook with the outcome", "3 flows, punch-in on each tap", "CTA with app name"],
      [S(roles="screen recording, presenter (optional), music"), B("layout", layout="pip_bottom_right", slots="screen in main, presenter in inset if present"),
       B("hook", text="Do [task] in 10 seconds"), B("motion", preset="punch_zoom", frames=8, where="on each tap or result (intensity 0.7)"),
       B("captions", preset="minimal", after_hook=True), B("endcard", text="Download free"), B("review")],
      ["Speed up dull stretches of the screen recording with `edit_speed` uniform 2-4×."]),
    T("before-after-split", "Before / After Split", "Ads", ["before after", "transformation", "comparison"], "9:16", "8-15 s",
      "rectangle.split.2x1", ["#FF375F", "#FF9F0A"],
      "Side-by-side or stacked before/after with labels; the split slides in so the change reads instantly. Use for makeovers, cleaning, editing, renovation, results.",
      ["before full frame", "split pushes in", "after takes over"],
      [S(roles="before clip/photo, after clip/photo"), B("layout", layout="top_bottom", slots="before in top, after in bottom", push=12),
       B("title", label="Labels", text="BEFORE", anim="slideIn", span="the split (second entry AFTER at the lower half)", zone="title"),
       B("color", look="clean"), B("review")],
      ["Match framing: crop both sides to the same subject size with anchorX/anchorY."]),
    T("before-after-wipe", "Before / After Reveal", "Ads", ["before after", "reveal", "transformation"], "9:16", "6-12 s",
      "wand.and.stars", ["#FFD60A", "#FF9F0A"],
      "Before holds, then a fast transition reveals the after on a beat, with a freeze on the result. Use when the after should land as a surprise.",
      ["before 2-3 s", "transition on the beat", "after + freeze"],
      [S(roles="before, after, music"), B("sequence", order="before, after", length="3 s"), B("transitions", type="whip_pan", where="between before and after"),
       B("hook", text="Wait for it…", anim="fadeIn"), B("freeze", label="Freeze the result", seconds=1), B("review")]),
    T("limited-offer-countdown", "Limited Offer Countdown", "Ads", ["sale", "offer", "countdown", "urgency"], "9:16", "10-15 s",
      "timer", ["#FF3B30", "#FF9500"],
      "Urgent offer ad: product shots on the beat, big discount number counting up, a ticking countdown, and a hard CTA. Use for flash sales and launch discounts.",
      ["offer number", "3 product shots", "deadline", "CTA"],
      [S(roles="product shots, music"), B("beats", cut="every beat"), B("countup", text="40% OFF"),
       B("title", label="Deadline", text="ENDS SUNDAY", anim="glitch", font="Anton-Regular", span="the last 4 s"),
       B("color", look="punchy"), B("endcard", text="Shop the sale"), B("review")],
      ["Only use the user's real discount and deadline."]),
    T("listicle-3-reasons", "3 Reasons Why", "Ads", ["listicle", "reasons", "social"], "9:16", "15-30 s",
      "3.circle", ["#0A84FF", "#5E5CE6"],
      "Numbered list format: hook, three reasons each with a number card and a visual, then a CTA. Works for products, tips, and opinions.",
      ["hook", "reason 1-3 (4-7 s each)", "CTA"],
      [S(), B("talking"), B("hook", text="3 reasons you need this"), B("list", n=3), B("captions", preset="beirutWordFade"),
       B("motion", preset="punch_zoom", frames=6, where="as each number appears"), B("endcard"), B("review")]),
    T("us-vs-them", "Us vs Them", "Ads", ["comparison", "competitor", "ads"], "9:16", "10-20 s",
      "arrow.left.arrow.right", ["#30D158", "#FF453A"],
      "Split-screen comparison with ✗ and ✓ rows that land one by one. Use for comparison ads and old-way vs new-way posts.",
      ["split appears", "3 rows of comparisons", "winner full frame"],
      [S(roles="old way clip, new way clip"), B("layout", layout="side_by_side", slots="old way left, new way right", push=10),
       B("title", label="Rows", text="✗ Slow   ✓ Instant", anim="slideUp", span="each 2 s (three rows, stacked down the frame)", zone="middle"),
       B("endcard", text="Switch today"), B("review")]),
    T("reaction-review", "Reaction Review", "Ads", ["reaction", "review", "pip"], "9:16", "15-45 s",
      "face.smiling", ["#FF9F0A", "#FFD60A"],
      "Creator reacts in a corner bubble while the product or clip plays full frame. Use for reviews, reactions, and duets.",
      ["clip full frame, creator in PiP", "punch to creator on the big reaction", "verdict card"],
      [S(roles="source clip, reaction A-roll"), B("layout", layout="pip_top_right", slots="source in main, creator in inset"),
       B("captions", preset="yellowHighlight"), B("motion", preset="punch_zoom", where="on the biggest reaction"), B("endcard", text="Verdict: 9/10"), B("review")]),
    T("black-friday-sale", "Black Friday Sale", "Ads", ["sale", "black friday", "seasonal"], "4:5", "10-15 s",
      "tag", ["#000000", "#FFD60A"],
      "High-contrast sale spot: black frames, yellow type, products flashing on the beat. Use for Black Friday, Cyber Monday, and seasonal sales.",
      ["SALE slam", "products on beats", "code + deadline"],
      [S(roles="product shots, music"), B("beats", cut="every beat"), B("title", label="Slam", text="BLACK FRIDAY", anim="punchIn", font="Anton-Regular", span="the first 1.5 s"),
       B("color", look="punchy"), B("countup", text="50% OFF"), B("endcard", text="Code: FRIDAY"), B("review")]),
    T("founder-story", "Founder Story", "Ads", ["founder", "brand", "story", "talking head"], "9:16", "30-60 s",
      "person.crop.square", ["#AC8E68", "#D4B483"],
      "Founder talks to camera about why the product exists; warm grade, B-roll of the making, and lower-third credentials. Use for brand trust ads and About videos.",
      ["personal hook", "the problem they lived", "what they built", "invitation"],
      [S(roles="founder A-roll, workshop/office B-roll"), B("talking"), B("lower", text="Alex Kim\nFounder"), B("captions", preset="serifWordFade"),
       B("color", look="warm"), B("music", mood="gentle, hopeful"), B("review")]),
    T("brand-logo-sting", "Logo Sting", "Ads", ["logo", "brand", "intro", "sting"], "16:9", "3-5 s",
      "seal", ["#1C1C1E", "#0A84FF"],
      "A 3-5 second logo reveal: glide in, short hold, and a tagline that wipes on. Use as an intro or outro for any brand video.",
      ["logo glides in", "tagline wipes in", "hold"],
      [S(roles="logo image (transparent PNG), optional whoosh"), B("sequence", order="logo still on a dark matte (import_media matte #0B0B0F)", length="4 s"),
       B("motion", preset="glide_in", frames=15, where="on the logo (direction up)"), B("title", label="Tagline", text="Make it move", anim="maskWipe", zone="lower", span="1.2 s to the end"), B("review")]),

    # ---------------- Social hooks & formats
    T("tiktok-hook-question", "Question Hook", "Social", ["tiktok", "hook", "reels", "shorts"], "9:16", "15-45 s",
      "questionmark.bubble", ["#FE2C55", "#25F4EE"],
      "Opens with a big on-screen question that the video answers; captions in a bold single-word style. Use for any talking short that needs retention.",
      ["question on frame 0", "answer in 3 beats", "payoff line"],
      [S(), B("talking"), B("hook", text="Why does nobody talk about this?"), B("captions", preset="beirutSingleWord"),
       B("motion", preset="punch_zoom", frames=6, where="on every second sentence"), B("review")]),
    T("stop-scrolling-hook", "Pattern-Interrupt Hook", "Social", ["hook", "pattern interrupt", "tiktok"], "9:16", "10-30 s",
      "hand.raised", ["#FF2D55", "#FF9500"],
      "First second is a visual jolt: shake on the first word, glitch title, fast zoom; then normal pacing. Use when the opening shot is calm and needs energy.",
      ["0-1 s jolt", "body", "loop back to the opening line"],
      [S(), B("talking"), B("motion", preset="shake", frames=10, where="on the first clip's first word"), B("hook", text="STOP. Watch this.", anim="glitch"),
       B("captions", preset="condensedRedImpact"), B("review")],
      ["End on a line that leads back into the first so the loop replays."]),
    T("pov-format", "POV", "Social", ["pov", "meme", "tiktok"], "9:16", "7-15 s",
      "eye", ["#5856D6", "#AF52DE"],
      "POV text at the top over a single situational shot or two, with the punchline as a second card. Use for relatable POV posts.",
      ["POV line", "situation", "punchline card"],
      [S(roles="1-3 situational shots"), B("sequence", length="2-5 s"), B("title", label="POV line", text="POV: you finally fixed the bug at 3am", anim="typewriter", font="Helvetica-Bold", span="the whole video", zone="title"),
       B("review")]),
    T("storytime", "Storytime", "Social", ["storytime", "talking head", "captions"], "9:16", "45-90 s",
      "book", ["#FF9F0A", "#FF375F"],
      "Long talking-head story kept tight: jump cuts, punch-ins every few sentences, karaoke captions, B-roll on key nouns. Use for personal stories and anecdotes.",
      ["hook with the end of the story", "setup", "turn", "payoff"],
      [S(), B("talking"), B("hook", text="This is how I got banned from Ikea"), B("captions", preset="darkPillKaraoke", lines=2),
       B("motion", preset="punch_zoom", frames=6, where="every 3-4 sentences, alternating intensity 0.6 and 1.0"), B("review")]),
    T("day-in-the-life", "Day in the Life", "Social", ["vlog", "day in the life", "montage"], "9:16", "20-45 s",
      "sun.max", ["#FFCC00", "#FF9500"],
      "Time-stamped clips through a day, cut to music with small labels (7:00 coffee). Use for vlogs, routines, and work-life content.",
      ["morning", "work", "evening", "night"],
      [S(roles="clips through the day, music"), B("beats", pattern="one or two beats per moment"), B("title", label="Time stamps", text="7:00  coffee", anim="slideIn", span="each moment", zone="title", font="Helvetica-Bold"),
       B("color", look="warm"), B("review")]),
    T("grwm", "Get Ready With Me", "Social", ["grwm", "beauty", "fashion", "voiceover"], "9:16", "30-60 s",
      "sparkle", ["#FF6482", "#FFB3C7"],
      "GRWM with a chatty voiceover over getting-ready shots, speed-ups on routine steps, and a final look reveal. Use for beauty and outfit content.",
      ["chatty open", "steps (sped up)", "final look"],
      [S(roles="getting-ready footage, voiceover"), B("sequence", order="in routine order", length="2-4 s"), B("speed", preset="speed_up", where="on long routine steps"),
       B("captions", preset="lightPillKaraoke"), B("transitions", type="zoom", where="into the final look"), B("color", look="dreamy"), B("review")]),
    T("things-i-wish-i-knew", "Things I Wish I Knew", "Social", ["tips", "listicle", "advice"], "9:16", "20-45 s",
      "lightbulb", ["#FFD60A", "#34C759"],
      "Numbered tips list with a confessional hook. Use for advice and lessons-learned posts.",
      ["hook", "tips 1-5", "takeaway"],
      [S(), B("talking"), B("hook", text="5 things I wish I knew at 20"), B("list", n=5), B("captions", preset="serifPop"), B("review")]),
    T("green-screen-hot-take", "Green-Screen Hot Take", "Social", ["green screen", "commentary", "news"], "9:16", "20-60 s",
      "rectangle.on.rectangle", ["#34C759", "#30B0C7"],
      "Creator cut out over a screenshot or article, pointing at the subject. Use for commentary, news reactions, and explainers about a webpage or post.",
      ["source image full frame", "creator cut out at the bottom", "captions above"],
      [S(roles="creator A-roll, screenshot/article image"), B("sequence", order="screenshot on the lower video track for the whole span"),
       B("talking"), B("motion", preset="ken_burns", where="on the screenshot (slow, direction up)"),
       B("captions", preset="boxed", after_hook=False)],
      ["Cut the creator out with `manage_masks` `create` type `magic` prompt `person` and `removesBackground: true`, then scale them to 0.55 at the bottom with `set_clip_properties` transform.",
       "Captions go in the middle band so they do not cover the creator's face."]),
    T("duet-reaction-split", "Duet Split", "Social", ["duet", "reaction", "split screen"], "9:16", "15-60 s",
      "square.split.1x2", ["#25F4EE", "#FE2C55"],
      "Original on top, reaction underneath, both full width. Use for duets and side-by-side reactions.",
      ["top: source", "bottom: reaction"],
      [S(roles="source clip, reaction clip"), B("layout", layout="top_bottom", slots="source in top, reaction in bottom"), B("captions", preset="minimal", after_hook=False), B("review")],
      ["Sync the reaction to the source with `sync_clips` mode audio when both have the same sound."]),
    T("meme-top-bottom", "Classic Meme (Top/Bottom Text)", "Memes", ["meme", "impact", "funny"], "1:1", "3-10 s",
      "face.dashed", ["#FFFFFF", "#8E8E93"],
      "Image-macro meme on video: white Impact-style text with a black outline at top and bottom. Use for classic memes.",
      ["setup text top", "punchline bottom"],
      [S(roles="one clip or image"), B("sequence", length="the whole clip"),
       B("title", label="Top text", text="WHEN THE CODE WORKS", anim="off", font="Anton-Regular", zone="title", span="the whole clip"),
       B("title", label="Bottom text", text="AND YOU DON'T KNOW WHY", anim="off", font="Anton-Regular", zone="lower", span="from 1 s to the end")],
      ["Give both texts `style.outline` `{\"enabled\": true, \"color\": \"#000000\", \"width\": 8}` and `fontCase: uppercase`."]),
    T("meme-caption-bar", "Caption-Bar Meme", "Memes", ["meme", "caption", "twitter"], "9:16", "5-15 s",
      "text.below.photo", ["#FFFFFF", "#D1D1D6"],
      "White bar above the video with black caption text, like the classic reposted meme. Use for relatable captioned clips.",
      ["white bar with caption on top", "clip below"],
      [S(roles="one clip"), B("layout", layout="top_bottom", slots="a white matte (import_media matte #FFFFFF) in top, clip in bottom"),
       B("title", label="Caption", text="me pretending to understand the meeting", anim="off", font="Helvetica", zone="title", span="the whole clip")],
      ["Text color #000000, no shadow, size about 64% of the template title size, left aligned at x 0.06."]),
    T("meme-zoom-reaction", "Dramatic Zoom Meme", "Memes", ["meme", "zoom", "reaction"], "9:16", "3-8 s",
      "plus.magnifyingglass", ["#FF453A", "#FFD60A"],
      "Normal clip, then a sudden punch-zoom with shake on the reaction and a dramatic sting. Use for reaction memes.",
      ["setup", "zoom + shake on the reaction"],
      [S(roles="one clip, sting sound"), B("sequence", length="the whole clip"), B("motion", preset="punch_zoom", frames=4, where="on the reaction moment (intensity 2)"),
       B("motion", preset="shake", frames=12, where="right after the zoom"), B("color", look="punchy")]),
    T("meme-expectation-reality", "Expectation vs Reality", "Memes", ["meme", "comparison", "funny"], "9:16", "6-12 s",
      "arrow.triangle.branch", ["#64D2FF", "#FF9F0A"],
      "Two halves labelled Expectation and Reality, the second arriving with a whip. Use for comedic comparisons.",
      ["Expectation 3 s", "Reality 3-5 s"],
      [S(roles="expectation clip, reality clip"), B("sequence", order="expectation, reality", length="3-5 s"), B("transitions", type="whip_pan", where="between the two"),
       B("title", label="Labels", text="EXPECTATION", anim="popIn", zone="title", span="the first clip (second entry REALITY over the second clip)")]),
    T("outfit-transition", "Outfit Change Transition", "Social", ["fashion", "transition", "trend"], "9:16", "8-15 s",
      "tshirt", ["#BF5AF2", "#FF375F"],
      "Same pose, new outfit on every beat with a spin or zoom hit. Use for outfit, before/after, and transformation trends.",
      ["outfit 1", "hit", "outfits 2-5 on beats"],
      [S(roles="outfit clips (same framing), music"), B("beats", cut="every second beat"), B("transitions", type="spin", where="at every cut (alternate direction left/right)"),
       B("color", look="punchy"), B("review")]),
    T("quote-card", "Motivational Quote", "Social", ["quote", "motivation", "text"], "9:16", "8-15 s",
      "quote.opening", ["#1C1C1E", "#FFD60A"],
      "Moody B-roll with a quote revealed word by word and the author in small type. Use for quotes, affirmations, and text posts.",
      ["B-roll", "quote word by word", "author"],
      [S(roles="1-3 atmospheric clips, music"), B("sequence", length="4-6 s"), B("color", look="moody"),
       B("title", label="Quote", text="Discipline is choosing what you want most\nover what you want now", anim="wordReveal", font="Didot-Bold", zone="middle", span="from 0.5 s to the end"),
       B("motion", preset="ken_burns", where="on every clip (slow)")]),
    T("behind-the-scenes", "Behind the Scenes", "Social", ["bts", "making of", "process"], "9:16", "20-40 s",
      "camera.aperture", ["#8E8E93", "#FF9F0A"],
      "Raw making-of shots with hand-written labels and quick speed-ups, ending on the finished result. Use for process and making-of posts.",
      ["finished result flash", "process (fast)", "result held"],
      [S(roles="process clips, result shot"), B("sequence", order="result flash (1 s), process in order, result", length="1-2 s"),
       B("speed", preset="speed_up", where="on long process clips"), B("title", label="Notes", text="day 3: everything broke", anim="typewriter", font="PermanentMarker-Regular", span="key steps", zone="title"),
       B("color", look="vintage"), B("review")]),

    # ---------------- Podcasts & talking
    T("podcast-clip", "Podcast Clip", "Podcast", ["podcast", "clip", "captions", "vertical"], "9:16", "30-60 s",
      "mic", ["#AF52DE", "#5E5CE6"],
      "One strong moment from a long podcast, reframed vertical with big karaoke captions and a topic title. Use to turn podcast episodes into shorts.",
      ["title of the moment", "the clip", "follow CTA"],
      [S(roles="podcast video (one or more cameras)"), B("scenes", count="1 moment of 30-60 s"),
       B("hook", text="The mistake 90% of founders make"), B("captions", preset="purplePillKaraoke", lines=2), B("motion", preset="punch_zoom", frames=6, where="on the strongest sentence"),
       B("endcard", text="Full episode on YouTube"), B("review")],
      ["Find the moment with `search_media` scope spoken (a claim, a story, a number), not by scrubbing.", "For two cameras use `manage_multicam` and `change_cam` on speaker turns."]),
    T("podcast-two-speaker", "Podcast Two-Speaker Stack", "Podcast", ["podcast", "interview", "split screen"], "9:16", "30-60 s",
      "person.2", ["#5E5CE6", "#64D2FF"],
      "Host and guest stacked top and bottom, captions in the seam between them. Use for interviews with two cameras.",
      ["both speakers stacked", "captions between"],
      [S(roles="host camera, guest camera, program audio"), B("layout", layout="top_bottom", slots="host in top, guest in bottom"), B("talking"),
       B("captions", preset="darkPillHighlight", after_hook=False)],
      ["Captions at y 0.5 (the seam) instead of the default band.", "Sync cameras first with `sync_clips` mode audio."]),
    T("podcast-audiogram", "Audiogram", "Podcast", ["podcast", "audio", "audiogram"], "1:1", "30-60 s",
      "waveform", ["#FF9F0A", "#FF375F"],
      "Audio-only clip turned into video: cover art with slow motion, show title, and karaoke captions. Use for audio podcasts without video.",
      ["cover art + title", "captions follow the audio"],
      [S(roles="audio clip, cover art image"), B("sequence", order="cover art for the full audio length"), B("motion", preset="ken_burns", where="on the cover (very slow)"),
       B("title", label="Show title", text="The Show Name · Ep. 42", anim="fadeIn", zone="title", span="the whole clip"), B("captions", preset="karaoke", after_hook=False), B("review")]),
    T("interview-highlight", "Interview Highlights", "Podcast", ["interview", "highlights", "documentary"], "16:9", "60-120 s",
      "person.wave.2.fill", ["#30B0C7", "#0A84FF"],
      "Best answers strung together with lower thirds, B-roll over cuts, and a clean caption style. Use for interview cutdowns and documentary snippets.",
      ["best soundbite", "three answers", "closing line"],
      [S(roles="interview A-roll, B-roll"), B("talking"), B("lower", text="Dr. Maya Ortiz\nClimate scientist"), B("captions", preset="minimal", after_hook=False),
       B("color", look="teal_orange"), B("review")]),
    T("talking-head-explainer", "Talking-Head Explainer", "Education", ["explainer", "education", "talking head"], "9:16", "30-60 s",
      "graduationcap", ["#0A84FF", "#34C759"],
      "Teacher-style explainer: jump cuts, keyword cards that pop beside the speaker, and a summary card. Use for tutorials and tips.",
      ["question", "3 steps", "summary"],
      [S(), B("talking"), B("hook", text="How does [thing] actually work?"), B("list", n=3), B("captions", preset="beirutWordFade"), B("endcard", text="Save this for later"), B("review")]),
    T("webinar-cutdown", "Webinar Cutdown", "Podcast", ["webinar", "cutdown", "slides"], "16:9", "60-180 s",
      "display", ["#636366", "#0A84FF"],
      "Long webinar trimmed to its best points: speaker in PiP over slides, chapter cards between topics. Use to repurpose webinars and talks.",
      ["intro card", "3-5 chapters", "CTA"],
      [S(roles="slides recording, speaker camera"), B("layout", layout="pip_bottom_right", slots="slides in main, speaker in inset"), B("talking"),
       B("title", label="Chapter cards", text="01 · The problem", anim="maskWipe", span="2 s at the start of each chapter", zone="middle"), B("review")]),
    T("quote-pull", "Pull Quote", "Podcast", ["quote", "podcast", "soundbite"], "1:1", "10-20 s",
      "text.quote", ["#FFFFFF", "#1C1C1E"],
      "One soundbite with the speaker on one side and the quote typed on the other. Use for shareable soundbites.",
      ["speaker + quote"],
      [S(), B("layout", layout="side_by_side", slots="speaker in left, a dark matte in right"),
       B("title", label="Quote", text="\"Ship it, then fix it.\"", anim="typewriter", font="Didot-Bold", zone="middle", span="the whole clip"), B("review")],
      ["Set the quote's `transform.x` to 0.75 so it sits over the matte."]),
    T("news-update", "News-Style Update", "Education", ["news", "update", "announcement"], "16:9", "30-60 s",
      "newspaper", ["#FF3B30", "#1C1C1E"],
      "Anchor-style update with a headline bar, ticker-style lower third, and B-roll. Use for company updates and topical news.",
      ["headline", "anchor + B-roll", "sign-off"],
      [S(roles="presenter A-roll, B-roll"), B("talking"), B("title", label="Headline", text="BREAKING: v2 is live", anim="slideIn", zone="lower", span="the first 5 s"),
       B("lower", text="Jordan Lee\nProduct update"), B("review")]),

    # ---------------- Typography & titles
    T("kinetic-typography", "Kinetic Typography Promo", "Typography", ["kinetic", "typography", "motion graphics", "text"], "9:16", "8-20 s",
      "textformat", ["#000000", "#FF375F"],
      "Words slam in on the beat over a solid or footage background: one to three words per beat, mixed sizes. Use for promos, announcements, and lyric-free hype edits.",
      ["word phrases on beats", "brand/logo"],
      [S(roles="music, optional background footage"), B("beats", cut="every beat", pattern="text-only beats: no clip needed if the background is a matte"),
       B("title", label="Words", text="MAKE", anim="punchIn", font="Anton-Regular", zone="middle", span="one beat per entry (MAKE / IT / MOVE …), alternate size 1× and 1.6×"),
       B("motion", preset="shake", frames=6, where="on the loudest hits"), B("review")],
      ["Background: `import_media` with `matte` hex #0B0B0F; swap to footage for a second pass.", "Alternate `bounce`, `elastic`, `splitLetters` per phrase for variety; keep one font.",
       "Over footage, give every word `style.outline` `{\"enabled\": true, \"color\": \"#000000\", \"width\": 6}` and use white or yellow, never a colour close to the product's own."]),
    T("text-through-subject", "Text Moving Through Subject", "Typography", ["text behind subject", "title", "motion", "magic mask", "through"], "9:16", "3-6 s",
      "arrow.left.and.right.text.vertical", ["#FF375F", "#0A84FF"],
      "A big word slides across the frame and passes behind the person or product, then comes out the other side. Use for \"make the title move behind me\", reveals, and depth titles.",
      ["subject shot", "word travels across and behind the subject", "cut into the video"],
      [S(roles="a shot with a clear person or product"), B("through", text="NEW"), B("review")],
      ["Keep the background busy enough to read the motion but not so busy the white word disappears; add an outline over bright skies."]),
    T("text-behind-subject-intro", "Text Behind Subject Intro", "Typography", ["text behind subject", "title", "intro", "magic mask"], "9:16", "4-8 s",
      "person.and.background.dotted", ["#0A84FF", "#FF375F"],
      "A huge title sits behind the person (they overlap the letters), then the video continues. Use for vlog intros, reels openers, and titles with depth.",
      ["subject shot with title behind", "cut into the video"],
      [S(roles="a shot with a clear person or object"), B("behind", text="PARIS"), B("color", look="punchy"), B("review")],
      ["Works best with a lit subject against a less busy background; avoid shots where the subject leaves frame."]),
    T("lyric-video-karaoke", "Lyric Video (Karaoke)", "Typography", ["lyrics", "music video", "karaoke"], "9:16", "30-60 s",
      "music.mic", ["#BF5AF2", "#5E5CE6"],
      "Song with lyrics highlighted word by word over moody visuals. Use for lyric videos and singalong clips.",
      ["visuals cut to bars", "lyrics two lines at a time"],
      [S(roles="song, visuals"), B("beats", pattern="one shot per bar"), B("captions", preset="karaoke", lines=2, after_hook=False), B("color", look="moody"), B("review")],
      ["Transcription on sung vocals is rough: read `get_transcript` and fix words with `update_text` (words overrides) before styling."]),
    T("lyric-video-kinetic", "Lyric Video (Kinetic)", "Typography", ["lyrics", "kinetic", "music video"], "9:16", "30-60 s",
      "music.note.list", ["#FF2D55", "#FFD60A"],
      "Each lyric line animates differently (bounce, wave, split letters) and key words are bigger. Use for energetic lyric edits.",
      ["one line per bar", "hook line huge"],
      [S(roles="song, visuals"), B("beats", pattern="one shot per bar"),
       B("captions", preset="shrikhandSingleWord", after_hook=False), B("motion", preset="punch_zoom", frames=5, where="on the chorus downbeats"), B("review")],
      ["After captioning, restyle the chorus lines with `update_text` animation `wave` or `splitLetters` and fontSize ×1.4."]),
    T("cinematic-title-sequence", "Cinematic Title Sequence", "Typography", ["title", "cinematic", "film", "credits"], "16:9", "20-40 s",
      "film", ["#1C1C1E", "#D4B483"],
      "Slow atmospheric shots with spaced serif titles fading in and out, film grade. Use for film openings, documentaries, and premium brand pieces.",
      ["3-5 atmospheric shots", "credit titles", "main title"],
      [S(roles="slow wide shots, score"), B("sequence", length="4-6 s"), B("color", look="teal_orange"),
       B("title", label="Credits", text="A FILM BY\nJANE DOE", anim="fadeIn", font="Didot", zone="middle", span="each shot (one credit per shot)"),
       B("title", label="Main title", text="THE LONG WAY HOME", anim="blurIn", font="Didot-Bold", zone="middle", span="the last shot"),
       B("transitions", type="blur", where="between every shot"), B("review")],
      ["Use `style.tracking` 20-40 for the airy look."]),
    T("lower-thirds-pack", "Lower Thirds", "Typography", ["lower third", "name", "title"], "16:9", "any",
      "rectangle.bottomthird.inset.filled", ["#0A84FF", "#1C1C1E"],
      "Clean name and role tags for every speaker the first time they appear. Use for interviews, events, and corporate videos.",
      ["name tag on first appearance"],
      [S(roles="speaker clips"), B("lower"), B("review")]),
    T("word-by-word-reveal", "Word-by-Word Statement", "Typography", ["text", "statement", "reveal"], "9:16", "6-12 s",
      "text.word.spacing", ["#FFFFFF", "#0A84FF"],
      "A single statement revealed one word at a time, centred, over a calm background. Use for announcements and manifestos.",
      ["statement builds", "hold"],
      [S(roles="background clip or matte"), B("sequence", length="the whole statement"),
       B("title", label="Statement", text="We build tools\nfor people who make things", anim="wordPop", zone="middle", span="the whole clip")]),
    T("stat-countup", "Big Number Stat", "Typography", ["stat", "number", "data", "countup"], "9:16", "5-10 s",
      "number", ["#34C759", "#0A84FF"],
      "One big number counts up with a label and a source line. Use for milestones, results, and data points.",
      ["number counts up", "label", "source"],
      [S(roles="background clip"), B("sequence", length="6 s"), B("countup", text="1,000,000"),
       B("title", label="Label", text="videos made", anim="fadeIn", zone="lower", span="from 1.5 s")]),
    T("chapter-cards", "Chapter Cards", "Typography", ["chapters", "sections", "youtube"], "16:9", "any",
      "list.number", ["#636366", "#FFD60A"],
      "Numbered chapter titles between sections with a mask-wipe reveal. Use to structure long videos.",
      ["card at each section start"],
      [S(), B("title", label="Chapter cards", text="Chapter 1\nThe Setup", anim="maskWipe", zone="middle", span="2 s at each section start"), B("review")]),
    T("stroke-draw-title", "Hand-Drawn Title", "Typography", ["title", "handwritten", "stroke"], "16:9", "3-6 s",
      "pencil.and.scribble", ["#FFD60A", "#FF9F0A"],
      "A marker-style title that draws itself on. Use for playful intros and craft or kids content.",
      ["title draws on", "hold"],
      [S(roles="background clip"), B("title", label="Title", text="Summer Crafts", anim="strokeDraw", font="PermanentMarker-Regular", zone="middle", span="the first 4 s")]),

    # ---------------- YouTube
    T("youtube-intro", "YouTube Intro", "YouTube", ["youtube", "intro", "channel"], "16:9", "3-6 s",
      "play.rectangle", ["#FF0000", "#1C1C1E"],
      "Short channel intro: three quick shots on the beat, channel name slam, done in under five seconds. Use at the start of every episode.",
      ["3 shots", "name slam"],
      [S(roles="3 channel highlight shots, sting music"), B("beats", cut="every beat"), B("transitions", type="zoom", where="at every cut"),
       B("title", label="Channel name", text="BUILD WITH ME", anim="punchIn", font="Anton-Regular", zone="middle", span="the last 2 s")]),
    T("youtube-outro", "YouTube End Screen", "YouTube", ["youtube", "outro", "end screen"], "16:9", "15-20 s",
      "rectangle.grid.2x2", ["#FF0000", "#FF9F0A"],
      "End-screen layout: your last shot shrinks to a corner while subscribe and next-video areas stay clear for YouTube elements. Use as the last 20 s of a video.",
      ["last shot shrinks", "subscribe text", "space for two end-screen videos"],
      [S(roles="last shot"), B("layout", layout="pip_top_left", slots="last shot in inset", push=15),
       B("title", label="Prompt", text="Watch this next →", anim="slideIn", zone="lower", span="the whole end screen"), B("review")],
      ["Leave the right half empty; YouTube places end-screen cards there."]),
    T("long-to-short", "Long Video → Short", "YouTube", ["shorts", "repurpose", "clip"], "9:16", "30-59 s",
      "arrow.down.right.and.arrow.up.left", ["#FF0000", "#FF375F"],
      "Pull the most quotable minute from a long landscape video and reframe it vertical with captions. Use to make Shorts from long uploads.",
      ["hook moment", "context", "payoff"],
      [S(roles="long landscape video"), B("scenes", count="the best 30-59 s"), B("hook", text="He said WHAT?"), B("captions", preset="hormozi"),
       B("motion", preset="punch_zoom", frames=6, where="on emphasis words"), B("review")],
      ["Reframe the landscape clip with `set_clip_properties` scale so the face fills the vertical frame; keyframe position if the speaker moves."]),
    T("vlog-cold-open", "Vlog Cold Open", "YouTube", ["vlog", "cold open", "teaser"], "16:9", "10-20 s",
      "film.stack", ["#FF9F0A", "#FFD60A"],
      "The best 4-6 moments from later in the vlog, cut fast, ending on a title. Use as the teaser at the start of a vlog.",
      ["highlights", "title"],
      [S(roles="the whole vlog"), B("scenes", count="4-6 highlight moments, 1-2 s each"), B("transitions", type="whip_pan"),
       B("title", label="Title", text="I LIVED IN TOKYO FOR A WEEK", anim="punchIn", font="Anton-Regular", zone="middle", span="the last 2.5 s"), B("review")]),
    T("tutorial-steps", "Step-by-Step Tutorial", "YouTube", ["tutorial", "how to", "steps"], "16:9", "1-5 min",
      "list.number.rtl", ["#34C759", "#30B0C7"],
      "Numbered steps with a step card, zoom-ins on details, and a recap. Use for how-to videos and walkthroughs.",
      ["what you'll make", "steps", "recap"],
      [S(roles="presenter, screen/hands footage"), B("talking"),
       B("title", label="Step cards", text="Step 1 · Prep the canvas", anim="slideIn", zone="title", span="the first 3 s of each step"),
       B("motion", preset="punch_zoom", frames=10, where="on small details (intensity 1.4)"), B("captions", preset="minimal"), B("review")]),
    T("top-10-countdown", "Top 10 Countdown", "YouTube", ["countdown", "top 10", "ranking", "listicle"], "16:9", "2-8 min",
      "list.number", ["#FFD60A", "#FF3B30"],
      "Ranked list counting down from 10 with big number cards and a #1 reveal. Use for rankings and best-of lists.",
      ["10 → 1 entries", "#1 reveal"],
      [S(roles="one clip per entry, voiceover"), B("sequence", order="entry 10 first, entry 1 last", length="10-30 s each"),
       B("title", label="Rank cards", text="#10", anim="punchIn", font="Anton-Regular", zone="title", span="the first 2 s of each entry"),
       B("transitions", type="zoom", where="into #1"), B("review")]),
    T("youtube-recap", "Episode Recap", "YouTube", ["recap", "summary", "youtube"], "16:9", "30-60 s",
      "arrow.counterclockwise", ["#5E5CE6", "#FF0000"],
      "\"Previously on\" recap: key moments with a voiceover line each. Use at the start of series episodes.",
      ["previously on", "3-5 moments"],
      [S(roles="previous episode"), B("scenes", count="3-5 moments"), B("title", label="Recap card", text="PREVIOUSLY…", anim="fadeIn", zone="middle", span="the first 1.5 s"),
       B("color", look="moody"), B("review")]),

    # ---------------- Cinematic & story
    T("movie-trailer", "Movie Trailer", "Cinematic", ["trailer", "cinematic", "film", "dramatic"], "16:9", "45-90 s",
      "film.fill", ["#1C1C1E", "#FF453A"],
      "Three-act trailer: calm setup, rising tension with faster cuts, title cards between acts, a final sting after the title. Use for film trailers, event teasers, and dramatic recaps.",
      ["act 1: world (slow)", "card", "act 2: conflict (faster)", "card", "act 3: montage on beats", "title + sting"],
      [S(roles="footage, trailer music, optional dialogue"), B("scenes", count="20-30 shots"), B("beats", pattern="act 1 two bars per shot, act 2 one bar, act 3 one beat"),
       B("title", label="Act cards", text="THIS SUMMER", anim="fadeIn", font="Didot-Bold", zone="middle", span="1.5 s on black between acts"),
       B("transitions", type="blur", where="in act 1 only"), B("speed", preset="bullet_time", where="on the biggest act 3 shot"), B("color", look="teal_orange"),
       B("title", label="Main title", text="THE LAST SIGNAL", anim="blurIn", font="Didot-Bold", zone="middle", span="3 s after the final hit"), B("review")],
      ["Cut to black (a gap) right before the title; silence makes the title land."]),
    T("travel-montage-beat", "Travel Montage to the Beat", "Cinematic", ["travel", "montage", "beat sync", "music"], "9:16", "15-30 s",
      "airplane", ["#30B0C7", "#FFD60A"],
      "Travel clips cut exactly on the music's beats, whip pans between places, a location title behind you, warm grade. Use for trip recaps and travel reels.",
      ["location title", "montage on beats", "best shot held at the end"],
      [S(roles="travel clips, music"), B("beats", pattern="one beat per shot, two on the drop, hold the last shot for a bar"),
       B("behind", text="BALI"), B("transitions", type="whip_pan", where="when the location changes"), B("speed", preset="montage", where="on 1-2 moving shots"),
       B("color", look="warm"), B("review")]),
    T("travel-day-recap", "Travel Day Recap", "Cinematic", ["travel", "vlog", "recap"], "9:16", "30-60 s",
      "map", ["#34C759", "#30B0C7"],
      "Chronological day with place names as small labels and ambient sound kept. Use for single-day travel stories.",
      ["morning", "midday", "sunset"],
      [S(roles="clips through the day"), B("sequence", length="2-3 s"),
       B("title", label="Place labels", text="📍 Ubud", anim="slideIn", zone="title", span="the first clip at each new place"), B("color", look="warm"), B("review")]),
    T("timeless-love", "Love Story", "Cinematic", ["wedding", "love story", "romantic", "couple"], "16:9", "60-180 s",
      "heart", ["#FF375F", "#FFD1DC"],
      "Romantic edit: slow motion, soft dreamy grade, vows or letters as voiceover, gentle dissolves, names at the end. Use for weddings, proposals, and anniversaries.",
      ["prep", "the moment", "celebration", "names + date"],
      [S(roles="ceremony, portraits, speeches, music"), B("sequence", length="3-5 s"), B("speed", preset="slow_down", where="on the kiss and first-look shots"),
       B("transitions", type="blur", where="between scenes"), B("color", look="dreamy"), B("music", mood="romantic piano or strings"),
       B("title", label="Names", text="Emma & Noah\n06.21.2026", anim="fadeIn", font="Didot", zone="middle", span="the last 4 s"), B("review")]),
    T("anniversary-montage", "Anniversary Montage", "Cinematic", ["anniversary", "photos", "memories"], "9:16", "30-60 s",
      "heart.text.square", ["#FF2D55", "#FF9F0A"],
      "Photos and clips from years together, Ken Burns on stills, year labels, ending on today. Use for anniversaries and relationship recaps.",
      ["years in order", "today"],
      [S(roles="photos and clips by year, song"), B("stills", seconds=2.5), B("beats", pattern="one photo per beat on the chorus"),
       B("title", label="Year labels", text="2019", anim="fadeIn", zone="title", span="the first photo of each year"), B("color", look="vintage"), B("review")]),
    T("birthday-celebration", "Birthday Video", "Cinematic", ["birthday", "celebration", "party"], "9:16", "20-45 s",
      "gift", ["#FF9F0A", "#FF2D55"],
      "Upbeat birthday montage: name title with bounce, photos through the years, friends' wishes, and a big final message. Use for birthdays and celebrations.",
      ["name title", "throwbacks", "wishes", "Happy Birthday card"],
      [S(roles="photos, wish clips, upbeat music"), B("title", label="Name title", text="HAPPY 30TH, MIA!", anim="bounce", font="Shrikhand-Regular", zone="middle", span="the first 2.5 s"),
       B("stills", seconds=1.5), B("talking"), B("captions", preset="lightPillKaraoke"), B("endcard", text="Happy birthday 🎉", anim="elastic"), B("review")]),
    T("memorial-tribute", "Tribute", "Cinematic", ["tribute", "memorial", "photos"], "16:9", "2-5 min",
      "leaf", ["#8E8E93", "#D4B483"],
      "Gentle photo tribute: slow Ken Burns, soft fades, dates, and a closing quote. Use for memorials and retirement tributes.",
      ["name and dates", "life in photos", "closing words"],
      [S(roles="photos, music"), B("stills", seconds=5), B("transitions", type="blur", where="between all photos (long, 1 s)"), B("color", look="vintage"),
       B("title", label="Name", text="Margaret Hale\n1941 – 2026", anim="fadeIn", font="Didot", zone="middle", span="the first 5 s")]),
    T("year-in-review", "Year in Review", "Cinematic", ["recap", "year", "montage"], "9:16", "30-60 s",
      "calendar", ["#5E5CE6", "#FF375F"],
      "Month-by-month highlights on the beat with month labels and a closing stat. Use for personal or company year recaps.",
      ["Jan → Dec", "closing number"],
      [S(roles="clips/photos per month, music"), B("beats", pattern="2 beats per month"), B("title", label="Month labels", text="JANUARY", anim="slideUp", font="BebasNeue-Regular", zone="title", span="each month"),
       B("countup", text="365 days"), B("review")]),
    T("sports-highlights", "Sports Highlight Reel", "Cinematic", ["sports", "highlights", "hype"], "9:16", "20-45 s",
      "figure.basketball", ["#FF9F0A", "#1C1C1E"],
      "Best plays with slow-motion on the key moment, impact shakes, and player name cards. Use for game highlights and athlete reels.",
      ["best play first", "4-6 plays", "player card"],
      [S(roles="game footage, music"), B("scenes", count="5-7 plays"), B("speed", preset="bullet_time", where="on each play's decisive moment"),
       B("motion", preset="shake", frames=8, where="on impacts"), B("color", look="punchy"), B("lower", text="#23  J. Rivers\nGuard"), B("review")]),
    T("slow-motion-hero", "Slow-Motion Hero Shot", "Cinematic", ["slow motion", "speed ramp", "action"], "9:16", "5-12 s",
      "tortoise", ["#64D2FF", "#0A84FF"],
      "One action shot ramped fast → slow → fast with smooth interpolated frames. Use for jumps, tricks, splashes, and reveals.",
      ["fast in", "slow hero moment", "fast out"],
      [S(roles="one high-frame-rate action clip"), B("sequence", length="the whole action"), B("speed", preset="hero"), B("color", look="punchy")]),

    # ---------------- Lifestyle & verticals
    T("recipe-overhead", "Recipe (Overhead)", "Food", ["recipe", "food", "cooking", "how to"], "9:16", "30-60 s",
      "fork.knife", ["#FF9F0A", "#34C759"],
      "Top-down cooking: ingredients card, quick steps with quantities on screen, sped-up stirring, and a hero bite. Use for recipes and cooking shorts.",
      ["finished dish flash", "ingredients", "steps", "hero bite"],
      [S(roles="overhead cooking clips, finished dish"), B("sequence", order="dish flash (1 s), ingredients, steps in order, hero", length="1.5-3 s"),
       B("title", label="Ingredients", text="2 eggs · 200 g flour · 1 cup milk", anim="lineRise", zone="title", span="the ingredients shot"),
       B("title", label="Step labels", text="Whisk 2 min", anim="popIn", zone="title", span="each step"), B("speed", preset="speed_up", where="on stirring and baking"),
       B("color", look="food"), B("review")]),
    T("recipe-quick", "30-Second Recipe", "Food", ["recipe", "food", "fast", "beat sync"], "9:16", "20-30 s",
      "frying.pan", ["#FF453A", "#FFD60A"],
      "Fast recipe cut on the beat with one-word steps. Use for punchy recipe reels.",
      ["dish", "steps on beats", "dish"],
      [S(roles="cooking clips, music"), B("beats", cut="every beat"), B("title", label="One-word steps", text="CHOP", anim="punchIn", font="Anton-Regular", zone="title", span="each step"), B("color", look="food")]),
    T("real-estate-tour", "Real Estate Tour", "Real Estate", ["real estate", "property", "tour", "listing"], "16:9", "60-90 s",
      "house", ["#30B0C7", "#D4B483"],
      "Walkthrough from curb to backyard with smooth glides, room labels, bright interior grade, and agent contact card. Use for property listings.",
      ["exterior", "living", "kitchen", "bedrooms", "outdoor", "contact"],
      [S(roles="exterior, room clips, drone, agent"), B("sequence", order="exterior, entry, living, kitchen, bedrooms, bath, outdoor", length="3-5 s"),
       B("motion", preset="parallax_float", where="on still or static shots"),
       B("title", label="Room labels", text="Kitchen · Chef's island", anim="slideIn", zone="lower", span="each room's first shot"),
       B("transitions", type="blur", where="between rooms"), B("color", look="property"), B("endcard", text="Book a viewing\n+1 555 0100", anim="fadeIn"), B("review")],
      ["Keep verticals straight: no rotation, no shake."]),
    T("just-listed", "Just Listed", "Real Estate", ["real estate", "listing", "social"], "9:16", "15-25 s",
      "house.lodge", ["#FFD60A", "#1C1C1E"],
      "Vertical listing teaser: price and key facts over the best five shots. Use for new-listing social posts.",
      ["JUST LISTED", "5 best shots", "price + beds/baths", "contact"],
      [S(roles="property shots"), B("beats", pattern="one shot per beat"), B("hook", text="JUST LISTED", anim="punchIn"),
       B("title", label="Facts", text="4 bd · 3 ba · 2,400 sq ft", anim="slideUp", zone="lower", span="the middle 6 s"), B("color", look="property"), B("endcard", text="DM for a tour"), B("review")]),
    T("fitness-workout", "Workout Routine", "Fitness", ["fitness", "workout", "gym", "routine"], "9:16", "20-45 s",
      "figure.strengthtraining.traditional", ["#FF3B30", "#FF9F0A"],
      "Exercise list with sets × reps cards, each move shown once, punchy cuts. Use for workout routines.",
      ["workout title", "move cards", "follow CTA"],
      [S(roles="exercise clips, music"), B("beats", pattern="2 bars per exercise"), B("hook", text="10-min leg day"),
       B("title", label="Move cards", text="Squats · 3×12", anim="slideIn", zone="title", span="each exercise"), B("color", look="punchy"), B("review")]),
    T("fitness-transformation", "Transformation", "Fitness", ["fitness", "transformation", "before after"], "9:16", "10-20 s",
      "chart.line.uptrend.xyaxis", ["#34C759", "#FF9F0A"],
      "Progress montage from day 1 to day N with date stamps, ending on the after shot with a shake. Use for fitness and progress journeys.",
      ["day 1", "progress clips", "after"],
      [S(roles="dated progress clips/photos, music"), B("beats", cut="every beat"), B("title", label="Date stamps", text="DAY 1", anim="popIn", font="BebasNeue-Regular", zone="title", span="each clip"),
       B("motion", preset="shake", frames=10, where="on the after reveal")]),
    T("fashion-lookbook", "Fashion Lookbook", "Lifestyle", ["fashion", "lookbook", "outfits"], "4:5", "15-30 s",
      "hanger", ["#1C1C1E", "#F2F2F7"],
      "Editorial lookbook: one look per beat, minimal serif labels, muted grade. Use for clothing drops and style posts.",
      ["look 1-6", "brand"],
      [S(roles="look clips, music"), B("beats", pattern="one look per 2 beats"), B("title", label="Look labels", text="LOOK 01 — Linen set", anim="fadeIn", font="Didot", zone="lower", span="each look"),
       B("color", look="vintage"), B("review")]),
    T("beauty-tutorial", "Beauty Tutorial", "Lifestyle", ["beauty", "makeup", "tutorial"], "9:16", "30-60 s",
      "paintbrush", ["#FF6482", "#BF5AF2"],
      "Close-up steps with product names, speed-ups, and a final look. Use for makeup and skincare tutorials.",
      ["final look flash", "steps with product names", "final look"],
      [S(roles="close-up step clips"), B("sequence", length="2-4 s"), B("title", label="Product tags", text="Concealer — shade 2", anim="slideIn", zone="title", span="each step"),
       B("speed", preset="speed_up", where="on blending"), B("color", look="dreamy"), B("review")]),
    T("pet-highlight", "Pet Highlights", "Lifestyle", ["pets", "dog", "cat", "cute"], "9:16", "10-30 s",
      "pawprint", ["#FF9F0A", "#AC8E68"],
      "Funny or cute pet moments with zooms on reactions and playful captions. Use for pet accounts.",
      ["best moment first", "moments", "name card"],
      [S(roles="pet clips, music"), B("sequence", length="1.5-3 s"), B("motion", preset="punch_zoom", where="on the funniest reactions"),
       B("title", label="Thoughts", text="me: *exists*\nmy dog:", anim="typewriter", zone="title", span="key moments"), B("review")]),
    T("car-showcase", "Car Showcase", "Lifestyle", ["car", "automotive", "showcase"], "16:9", "20-40 s",
      "car", ["#1C1C1E", "#FF3B30"],
      "Moody rolling shots and details on the beat with specs typed on. Use for car reveals and dealership ads.",
      ["silhouette", "details", "rolling shots", "specs"],
      [S(roles="car clips, music"), B("beats", pattern="details one beat, rolling shots two"), B("color", look="moody"),
       B("title", label="Specs", text="0–60 in 3.2 s", anim="typewriter", font="Helvetica-Bold", zone="lower", span="the rolling shots"), B("speed", preset="ramp_in", where="on the first rolling shot")]),
    T("restaurant-promo", "Restaurant Promo", "Food", ["restaurant", "food", "promo", "local business"], "9:16", "15-30 s",
      "takeoutbag.and.cup.and.straw", ["#FF9F0A", "#FF453A"],
      "Kitchen action, plated dishes, happy guests, and the address. Use for restaurants, cafés, and bars.",
      ["sizzle", "dishes", "atmosphere", "address"],
      [S(roles="kitchen, dishes, guests, music"), B("beats", pattern="one beat per shot"), B("color", look="food"), B("endcard", text="12 Rue Oberkampf · Open till late"), B("review")]),
    T("hotel-showcase", "Hotel Showcase", "Lifestyle", ["hotel", "travel", "hospitality"], "16:9", "30-60 s",
      "bed.double", ["#30B0C7", "#D4B483"],
      "Calm luxury pacing: arrival, room, amenities, view, with slow parallax and serif labels. Use for hotels and rentals.",
      ["arrival", "room", "amenities", "view"],
      [S(roles="property clips, music"), B("sequence", length="3-5 s"), B("motion", preset="parallax_float", where="on interiors"),
       B("transitions", type="blur"), B("color", look="warm"), B("endcard", text="Book direct", anim="fadeIn")]),
    T("event-recap", "Event Recap", "Events", ["event", "recap", "conference", "party"], "9:16", "30-60 s",
      "party.popper", ["#5E5CE6", "#FF375F"],
      "High-energy recap: arrivals, crowd, speakers, moments, a stat or two, and next year's date. Use after conferences, launches, and parties.",
      ["hype open", "highlights on beats", "numbers", "see you next year"],
      [S(roles="event clips, music"), B("beats", pattern="one beat per shot, two for speakers"), B("hook", text="WE DID THAT.", anim="punchIn"),
       B("countup", text="1,200 attendees"), B("transitions", type="whip_pan", where="between event sections"), B("color", look="punchy"), B("endcard", text="See you in 2027"), B("review")]),
    T("speaker-promo", "Speaker Promo", "Events", ["event", "speaker", "conference"], "4:5", "10-20 s",
      "person.crop.rectangle.stack", ["#0A84FF", "#5E5CE6"],
      "Speaker announcement: portrait with cutout, name, talk title, date. Use to promote conference speakers.",
      ["speaker cutout", "name + talk", "date"],
      [S(roles="speaker photo or clip"), B("behind", text="SPEAKER", size=180), B("lower", text="Ana Ruiz\n\"Design at scale\""), B("endcard", text="Oct 14 · Berlin")]),

    # ---------------- Education & business
    T("explainer-three-step", "3-Step Explainer", "Education", ["explainer", "how it works", "steps"], "16:9", "45-90 s",
      "123.rectangle", ["#0A84FF", "#30D158"],
      "How-it-works video in three steps with icons or screens, a voiceover, and a summary. Use for product explainers and onboarding.",
      ["problem", "step 1-3", "summary + CTA"],
      [S(roles="voiceover, screens or B-roll"), B("sequence", order="problem, step 1, step 2, step 3, summary", length="voiceover-driven"),
       B("list", n=3), B("captions", preset="minimal", after_hook=False), B("endcard", text="Start free"), B("review")]),
    T("course-promo", "Course Promo", "Education", ["course", "education", "promo"], "9:16", "20-40 s",
      "book.closed", ["#5E5CE6", "#FFD60A"],
      "Instructor hook, what you'll learn as a list, student result, enrol CTA. Use for courses, cohorts, and workshops.",
      ["promise", "curriculum", "result", "enrol"],
      [S(), B("talking"), B("hook", text="Learn [skill] in 30 days"), B("list", n=4), B("captions", preset="serifPillKaraoke"), B("endcard", text="Enrol today"), B("review")]),
    T("customer-case-study", "Case Study", "Business", ["case study", "b2b", "results"], "16:9", "60-120 s",
      "chart.bar.xaxis", ["#30D158", "#0A84FF"],
      "Customer interview with results as counting numbers and product shots. Use for B2B success stories.",
      ["challenge", "solution", "results", "quote"],
      [S(roles="customer interview, product B-roll"), B("talking"), B("lower", text="Lena Park\nCOO, Northwind"), B("countup", text="+312%"),
       B("captions", preset="minimal", after_hook=False), B("color", look="clean"), B("review")]),
    T("team-intro", "Meet the Team", "Business", ["team", "culture", "about"], "9:16", "20-45 s",
      "person.3", ["#FF9F0A", "#5E5CE6"],
      "Each teammate gets a quick clip with name and fun fact. Use for team intros and culture posts.",
      ["intro", "person by person", "group shot"],
      [S(roles="team member clips"), B("sequence", order="one person per clip, group shot last", length="2-4 s"), B("lower", text="Priya\nEngineering · plays drums"),
       B("transitions", type="whip_pan", where="between people"), B("review")]),
    T("hiring-post", "We're Hiring", "Business", ["hiring", "jobs", "recruiting"], "9:16", "15-30 s",
      "briefcase", ["#34C759", "#0A84FF"],
      "Office and team B-roll with the role, perks list, and apply CTA. Use for job announcements.",
      ["WE'RE HIRING", "role", "perks", "apply"],
      [S(roles="office/team clips"), B("beats", pattern="one beat per shot"), B("hook", text="WE'RE HIRING", anim="punchIn"), B("list", n=3), B("endcard", text="Apply: careers page")]),
    T("announcement", "Big Announcement", "Business", ["announcement", "news", "launch"], "1:1", "10-20 s",
      "megaphone", ["#FF375F", "#5E5CE6"],
      "Suspense build, the news in big type, details, CTA. Use for company news, partnerships, and milestones.",
      ["tease", "news", "details"],
      [S(roles="background footage or matte, music"), B("title", label="Tease", text="Big news…", anim="fadeIn", zone="middle", span="the first 2 s"),
       B("title", label="News", text="WE RAISED OUR SERIES A", anim="elastic", font="Anton-Regular", zone="middle", span="2-6 s"), B("endcard", text="Read more: link in bio")]),
    T("faq-answer", "FAQ Answer", "Education", ["faq", "question", "support"], "9:16", "15-45 s",
      "questionmark.circle", ["#64D2FF", "#0A84FF"],
      "A customer question shown as a comment bubble, answered on camera. Use for FAQ and reply-to-comment videos.",
      ["question bubble", "answer"],
      [S(), B("talking"), B("title", label="Question bubble", text="\"Does it work offline?\"", anim="popIn", zone="title", span="the first 3 s"), B("captions", preset="darkPillHighlight"), B("review")],
      ["Give the bubble `style.background` white with cornerRadius 24 and black text."]),

    # ---------------- Edit utilities
    T("clean-interview-cut", "Clean Interview Cut", "Editing", ["interview", "cleanup", "filler words", "jump cut"], "16:9", "any",
      "scissors", ["#8E8E93", "#0A84FF"],
      "Removes fillers, false starts, and long pauses from interviews while keeping natural rhythm; hides jump cuts with B-roll. Use to clean any talking footage.",
      ["clean A-roll", "B-roll over jump cuts"],
      [S(), B("talking"), B("review")],
      ["Prefer `cutAggressiveness: \"balanced\"` for interviews; tight feels rushed in long answers."]),
    T("jumpcut-vlog", "Jump-Cut Vlog Pace", "Editing", ["jump cut", "vlog", "silence"], "16:9", "any",
      "bolt", ["#FF9F0A", "#FFD60A"],
      "YouTube-style fast pacing: every pause removed, alternating punch-ins to hide cuts. Use for vlogs and commentary.",
      ["tight A-roll with alternating framing"],
      [S(), B("talking"), B("motion", preset="punch_zoom", frames=1, where="on every other clip (intensity 0.5) so cuts read as camera changes"), B("review")]),
    T("beat-sync-slideshow", "Photo Slideshow to the Beat", "Editing", ["photos", "slideshow", "beat sync"], "9:16", "15-30 s",
      "photo.on.rectangle.angled", ["#FF375F", "#FFD60A"],
      "Photos snap on every beat with alternating Ken Burns and a zoom transition on the drop. Use for photo dumps and memories.",
      ["photos on beats", "drop"],
      [S(roles="photos, music"), B("beats", cut="every beat"), B("stills", seconds="one beat"), B("transitions", type="zoom", where="on the drop"), B("review")]),
    T("ken-burns-story", "Ken Burns Photo Story", "Editing", ["photos", "documentary", "ken burns"], "16:9", "1-3 min",
      "photo.stack", ["#AC8E68", "#636366"],
      "Documentary-style photo story with slow pans and voiceover. Use for history pieces and family stories.",
      ["photos with narration"],
      [S(roles="photos, voiceover"), B("stills", seconds=5), B("transitions", type="blur", where="between photos"), B("color", look="vintage"), B("captions", preset="minimal", after_hook=False)]),
    T("scene-highlights", "Auto Highlights from Long Footage", "Editing", ["highlights", "scenes", "long footage"], "16:9", "30-90 s",
      "rectangle.3.group", ["#30B0C7", "#5E5CE6"],
      "Finds shot changes in long footage, picks the best moments, and assembles a highlight cut to music. Use for raw drone, GoPro, or event footage.",
      ["best shots to music"],
      [S(roles="long raw clips, music"), B("scenes", count="10-15"), B("beats", pattern="one shot per 2 beats"), B("review")]),
    T("vertical-reframe", "Landscape → Vertical Reframe", "Editing", ["reframe", "vertical", "repurpose"], "9:16", "any",
      "rectangle.portrait.rotate", ["#0A84FF", "#64D2FF"],
      "Converts a landscape edit to 9:16, keeping the subject centred with keyframed position, and moves titles into the vertical safe area. Use to repurpose 16:9 videos.",
      ["copy timeline", "reframe each clip", "fix text"],
      [S(), B("review")],
      ["`create_timeline` with `from` the landscape timeline, then `set_project_settings` aspectRatio 9:16 on the copy.",
       "For each clip, `inspect_timeline` its first and last frame and set `set_keyframes` position so the subject stays centred.",
       "Move titles into y 0.15-0.3 and captions to y 0.7; shrink fonts that overflow."]),
    T("look-teal-orange", "Look: Teal & Orange", "Color", ["color", "look", "cinematic", "grade"], "any", "any",
      "camera.filters", ["#30B0C7", "#FF9F0A"],
      "Blockbuster teal shadows and warm skin with contrast, applied consistently across a cut. Use when asked for a cinematic look.",
      ["balance", "look", "check skin"],
      [B("color", look="teal_orange"), B("review")],
      ["Balance mismatched shots first (exposure and temperature per clip) so the look sits on a common base."]),
    T("look-vintage-film", "Look: Vintage Film", "Color", ["color", "film", "vintage", "grade"], "any", "any",
      "film.circle", ["#D4B483", "#AC8E68"],
      "Faded film: lifted blacks, warm cast, softer saturation, optional grain. Use for nostalgic, retro, and analog looks.",
      ["base", "fade", "grain"],
      [B("color", look="vintage")],
      ["Add grain with `apply_effect` if the effect list (`list` in its description) has a grain/noise effect; keep it subtle."]),
    T("look-moody-mono", "Look: Moody Black & White", "Color", ["color", "black and white", "mono", "grade"], "any", "any",
      "circle.lefthalf.filled", ["#1C1C1E", "#8E8E93"],
      "High-contrast black and white with deep blacks. Use for dramatic, documentary, or fashion edits.",
      ["mono", "contrast"],
      [B("color", look="mono")]),
    T("subject-spotlight", "Subject Spotlight", "Editing", ["mask", "spotlight", "background blur"], "any", "any",
      "light.max", ["#FFD60A", "#1C1C1E"],
      "Darkens or blurs everything except the person so they pop. Use for focus moments, product hero shots, and interviews in busy places.",
      ["mask", "effect outside"],
      [B("review")],
      ["`manage_masks` `create` type `magic` prompt `person` (or the object) on the clip, then `inverted: true`.",
       "`apply_color` with `maskTargets` [{clipId, maskId}] and `exposure: -0.8`, or `apply_effect` blur with the same maskTargets.",
       "`inspect_timeline` with `maskId` to confirm the mask covers the subject on first, middle, and last frames."]),
    T("background-removal-sticker", "Cutout Sticker", "Editing", ["background removal", "cutout", "sticker"], "9:16", "any",
      "scissors.circle", ["#34C759", "#FF375F"],
      "Cuts a person or object out of its background and places it over new footage or a colour. Use for green-screen effects, stickers, and composites.",
      ["cutout", "new background"],
      [S(roles="subject clip, background clip or colour")],
      ["`manage_masks` `create` type `magic` with the subject prompt and `removesBackground: true`.",
       "Put the new background on a lower video track (`add_clips` with its trackIndex below the subject).",
       "Match light: `apply_color` temperature/exposure on the subject toward the background."]),
]


def render(t):
    lines = ["---", f"name: {t['id']}", f"title: {t['title']}", f"description: {t['description']}",
             f"tags: {', '.join(t['tags'])}", f"category: {t['category']}", f"aspect: {t['aspect']}",
             f"duration: {t['duration']}", f"symbol: {t['symbol']}", f"tint: {', '.join(t['tints'])}", "---", "",
             f"# {t['title']}", "", t["description"], ""]
    lines += ["## Starter", f"- Canvas: {t['aspect']}" + (" (1080p)" if t['aspect'] != 'any' else " (keep the project's)") + f"; target length {t['duration']}.",
              "- Structure: " + "; ".join(t["structure"]) + ".", ""]
    lines += ["## Steps"]
    n = 1
    for name, params in t["steps"]:
        for step in BLOCKS[name](t if t["aspect"] in ZONES else dict(t, aspect="16:9"), params):
            lines.append(f"{n}. {step}")
            n += 1
    if t["notes"]:
        lines += ["", "## Notes"] + [f"- {x}" for x in t["notes"]]
    lines += ["", "## Adapting to new footage",
              "- Text in quotes is a placeholder: rewrite it from the user's footage, product, and words. Never invent prices, stats, names, or claims.",
              "- Frame values are written as {start}/{end}: compute them from the fps and the cut you made (seconds × fps).",
              "- fontSize is in 1080-line reference points and scales with canvas height (×1.78 on 1080×1920). Keep every line inside 90% of the width: shorten the words or lower the size rather than letting a title wrap onto a face.",
              "- Keep the measured defaults (positions, sizes, presets, grade) unless the footage needs otherwise; say what you changed.",
              "- Paid generation (video, image, music) is optional in every step: quote it with `dryRun: true` and ask before spending credits.", ""]
    return "\n".join(lines)


PALMIER_META = {
    "caption-templates": ("Caption Styles", "Captions", ["captions", "subtitles", "style"], "captions.bubble", ["#FFD60A", "#FF9F0A"]),
    "character-pipeline": ("Consistent Character Stills", "Generation", ["character", "image generation", "consistency"], "person.crop.rectangle", ["#BF5AF2", "#5E5CE6"]),
    "cinematic-motion": ("Cinematic Motion Prompts", "Generation", ["video generation", "camera", "prompting"], "camera", ["#1C1C1E", "#64D2FF"]),
    "color-grading": ("Color Grading", "Color", ["color", "grade", "look"], "paintpalette", ["#FF9F0A", "#30B0C7"]),
    "create-skill-from-timeline": ("Save an Edit as a Template", "Templates", ["template", "save", "workflow"], "square.and.arrow.down.on.square", ["#8E8E93", "#0A84FF"]),
    "motion-graphics": ("Motion Graphics Prompts", "Generation", ["motion graphics", "kinetic", "video generation"], "cube.transparent", ["#5E5CE6", "#FF375F"]),
    "multi-cam-editing": ("Multicam Editing", "Editing", ["multicam", "podcast", "interview"], "video.badge.waveform", ["#30B0C7", "#5E5CE6"]),
    "podcast-ad": ("Podcast Ad", "Podcast", ["podcast", "ads", "generation"], "mic.badge.plus", ["#AF52DE", "#FF9F0A"]),
    "timeless-love-story": ("Timeless Love Story", "Cinematic", ["love story", "wedding", "generation"], "heart.circle", ["#FF375F", "#D4B483"]),
    "ugc-editing": ("UGC Editing", "Ads", ["ugc", "editing", "captions"], "person.crop.square.filled.and.at.rectangle", ["#FF6A3D", "#FF375F"]),
    "ugc-photo-prompts": ("UGC Photo Prompts", "Generation", ["ugc", "image generation", "prompting"], "camera.viewfinder", ["#FF9F0A", "#FFD60A"]),
    "ugc-video-prompts": ("UGC Video Prompts", "Generation", ["ugc", "video generation", "prompting"], "video", ["#FF6A3D", "#FFB13D"]),
    "video-prompting": ("Video Prompting", "Generation", ["video generation", "prompting"], "text.below.photo", ["#0A84FF", "#BF5AF2"]),
}

NOTICE = f"""ManyMotions for Mac bundles the following third-party skills, unmodified.

palmier-skills
Copyright Palmier, Inc. and contributors
Source: https://github.com/palmier-io/palmier-skills (commit {PALMIER_COMMIT})
Licensed under the Apache License, Version 2.0 (see LICENSE in this folder).

Each skills/<id>/SKILL.md from that repository is copied as <id>/SKILL.md with no changes.
meta.json (display titles, tags, and poster hints) is written by ManyMotions and is not part of the original work.
"""


def build_palmier(clone):
    dest = OUT / "palmier"
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    shutil.copy(clone / "LICENSE", dest / "LICENSE")
    (dest / "NOTICE").write_text(NOTICE)
    meta = {}
    for skill in sorted((clone / "skills").iterdir()):
        if not (skill / "SKILL.md").exists():
            continue
        (dest / skill.name).mkdir()
        shutil.copy(skill / "SKILL.md", dest / skill.name / "SKILL.md")
        title, category, tags, symbol, tints = PALMIER_META[skill.name]
        meta[skill.name] = {"title": title, "category": category, "tags": tags, "symbol": symbol, "tint": tints}
    (dest / "meta.json").write_text(json.dumps(meta, indent=2) + "\n")
    return len(meta)


def main():
    dest = OUT / "manymotions"
    if dest.exists():
        shutil.rmtree(dest)
    ids = set()
    for t in TEMPLATES:
        assert t["id"] not in ids, t["id"]
        assert len(t["description"]) <= 1024, t["id"]
        ids.add(t["id"])
        folder = dest / t["id"]
        folder.mkdir(parents=True)
        (folder / "SKILL.md").write_text(render(t))
    count = len(TEMPLATES)
    if len(sys.argv) > 1:
        count += build_palmier(pathlib.Path(sys.argv[1]))
    print(f"{len(TEMPLATES)} ManyMotions templates written; {count} total in {OUT}")


if __name__ == "__main__":
    main()
