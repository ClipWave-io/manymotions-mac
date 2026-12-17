"""ManyMotions Lottie motion templates (GPLv3). Run build.py to write Sources/ManyMotions/Resources/LottieTemplates.

Motion rules every template follows (sources in docs/parity/animation/RESEARCH.md):
- Entrances decelerate: expo-out / quint-out position and scale, 500-750 ms; opacity cubic-out, 250-350 ms.
- Exits accelerate (cubic-in) and run ~60 % of the entrance (the whole graphic, 0.4 s, via the root precomp).
- Stagger related elements 60-120 ms (words, bars, steps); list items 200-280 ms so each can be read.
- Overshoot only from a damped spring (one bounce <= 8 %) and only on small "pop" elements (pills, dots).
- Never a dead freeze: the root drifts 2.5 % in scale across the whole clip (linear, constant motion).
- Content sits inside the safe area of each aspect; 9:16 keeps clear of the bottom 20 % and the right rail.
"""

from lot import (Comp, keys, spring_keys, static, ks, hexrgb, rect, ellipse, path, fill, stroke, trim, tr, group,
                 shape_layer, null_layer, text_layer, matte_pair, sec, FPS)

ASPECTS = {"16:9": (1920, 1080), "9:16": (1080, 1920), "1:1": (1080, 1080)}

PALETTE = {"accent": "#E02E24", "ink": "#111111", "background": "#F4F2EE", "plate": "#FFFFFF", "plateInk": "#111111"}

HEAD, BODY, DISPLAY = "Poppins-Bold", "Poppins-Regular", "Anton-Regular"


class L:
    def __init__(self, w, h):
        self.W, self.H = w, h
        self.u = min(w, h) / 1080
        self.v = h > w * 1.1
        self.sq = abs(w - h) < 10
        if self.v:
            self.x0, self.x1, self.y0, self.y1 = 0.10 * w, 0.90 * w, 0.12 * h, 0.68 * h
        else:
            self.x0, self.x1, self.y0, self.y1 = 0.07 * w, 0.93 * w, 0.09 * h, 0.91 * h
        self.cx, self.cy = w / 2, (self.y0 + self.y1) / 2 if self.v else h / 2


def col(P, slot, alpha=1.0):
    return hexrgb(P[slot], alpha)


def root(c, lay, exit_len=0.4, drift=102.5, exit_dy=-24):
    e0 = c.op - sec(exit_len)
    last = c.op - 1
    cx, cy = lay.W / 2, lay.H / 2
    return ks(
        o=keys((0, 100, "linear"), (e0, 100, "cubicIn"), (last, 0)),
        p=keys((0, [cx, cy, 0], "linear"), (e0, [cx, cy, 0], "cubicIn"), (last, [cx, cy + exit_dy * lay.u, 0])),
        s=keys((0, [100, 100, 100], "linear"), (last, [drift, drift, 100])),
        a=(cx, cy),
    )


def background(lay, P):
    return [shape_layer("background", [group([rect(lay.W, lay.H), fill(col(P, "background"), "background")],
                                             transform=tr(p=(lay.W / 2, lay.H / 2)))], 0, 100000)]


def rise_text(c, nm, text, font, size, color, x, y, t0, op, j=2, rise=0.5, dur=0.7, curve="expoOut", tracking=0,
              box=None, parent=None, fade=0.32):
    """Text that fades up into place: position expo-out, opacity cubic-out."""
    dy = size * rise
    t = sec(dur)
    return text_layer(c, nm, text, font, size, color, t0, op, justify=j, tracking=tracking, box=box, parent=parent,
                      transform=ks(o=keys((t0, 0, "cubicOut"), (t0 + sec(fade), 100)),
                                   p=keys((t0, [x, y + dy, 0], curve), (t0 + t, [x, y, 0]))))


def masked_line(c, nm, text, font, size, color, x, y, t0, op, j=2, width=None, dur=0.75, tracking=0, extra_bind=""):
    """A line revealed from behind a matte, rising one line-height into place (the editorial title move)."""
    lay_w = width or size * max(4, len(text)) * 0.75
    left = {0: x, 1: x - lay_w, 2: x - lay_w / 2}[j]
    text = text_layer(c, nm, text, font, size, color, t0, op, justify=j, tracking=tracking,
                      transform=ks(p=keys((t0, [x, y + size * 1.15, 0], "expoOut"), (t0 + sec(dur), [x, y, 0]))))
    matte = [group([rect(lay_w + size, size * 1.32), fill([1, 1, 1, 1])], nm="matte" + extra_bind,
                   transform=tr(p=(left + lay_w / 2, y - size * 0.36)))]
    return matte_pair(c, matte, text, t0, op)


def pop_scale(t0, small=82):
    return spring_keys(t0, [small, small, 100], [100, 100, 100])


# ============================================================== templates

def counter_rise(lay, P, c):
    u = lay.u
    big = (300 if not (lay.v or lay.sq) else 210) * u
    cy = lay.cy
    c.add(rise_text(c, "label|txt=label|case=upper|fc=ink", "MONTHLY ACTIVE USERS", HEAD, 40 * u, col(P, "ink", 0.6),
                    lay.cx, cy - big * 0.62, sec(0.0), c.op, tracking=180))
    num = text_layer(c, "number|num=value|pre=prefix|suf=suffix|fc=ink", "0", DISPLAY, big, col(P, "ink"), sec(0.1), c.op,
                     transform=ks(p=keys((sec(0.1), [lay.cx, cy + big * 0.36 + big * 0.25, 0], "expoOut"),
                                         (sec(0.85), [lay.cx, cy + big * 0.36, 0])),
                                  o=keys((sec(0.1), 0, "cubicOut"), (sec(0.4), 100))))
    # Count from 0.1 s to 1.6 s (the binder writes one text keyframe per frame on an expo-out curve).
    num["t"]["d"]["k"].append({"s": dict(num["t"]["d"]["k"][0]["s"], t="0"), "t": sec(1.6)})
    c.add(num)
    bar_w = 360 * u
    c.add(shape_layer("rule", [group([path([(-bar_w / 2, 0), (bar_w / 2, 0)]), stroke(col(P, "accent"), 10 * u, "accent"),
                                       trim(0, keys((sec(0.55), 0, "expoOut"), (sec(1.35), 100)))],
                                      transform=tr(p=(lay.cx, cy + big * 0.36 + 70 * u)))], sec(0.55), c.op))
    c.add(rise_text(c, "subtitle|txt=subtitle|fc=ink", "and growing every week", BODY, 52 * u, col(P, "ink", 0.75),
                    lay.cx, cy + big * 0.36 + 160 * u, sec(0.75), c.op))
    c.hold(sec(1.7))


def bar_chart(lay, P, c):
    u = lay.u
    n = 4
    x0, x1 = lay.x0 + 40 * u, lay.x1 - 40 * u
    top = lay.y0 + 40 * u
    c.add(rise_text(c, "title|txt=title|fc=ink", "Revenue by quarter", HEAD, 84 * u, col(P, "ink"), x0, top + 84 * u,
                    0, c.op, j=0))
    base = lay.y1 - 90 * u
    chart_h = base - (top + 200 * u)
    slot = (x1 - x0) / n
    bw = slot * 0.56
    for i in range(n):
        t0 = sec(0.35 + 0.09 * i)
        cx = x0 + slot * (i + 0.5)
        shape = group([rect(bw, chart_h, 14 * u, p=(0, -chart_h / 2)), fill(col(P, "accent" if i == n - 1 else "ink"),
                                                                        "accent" if i == n - 1 else "ink")],
                      transform=tr(p=(0, 0)))
        frac = [0.45, 0.62, 0.78, 1.0][i]
        layer = shape_layer(f"bar{i}|bar=items.{i}|drop=items.{i}|max=items", [shape], t0, c.op,
                            ks(p=(cx, base), s=keys((t0, [100, 0, 100], "expoOut"), (t0 + sec(0.8), [100, frac * 100, 100]))))
        c.add(layer)
        val = text_layer(c, f"value{i}|num=items.{i}.value|fc=ink|drop=items.{i}", "0", HEAD, 56 * u, col(P, "ink"),
                         t0 + sec(0.1), c.op,
                         transform=ks(o=keys((t0 + sec(0.1), 0, "cubicOut"), (t0 + sec(0.4), 100)),
                                      p=keys((t0, [cx, base - 20 * u, 0], "expoOut"),
                                             (t0 + sec(0.8), [cx, base - chart_h * frac - 22 * u, 0]))))
        val["nm"] += f"|follow=bar{i}"
        val["t"]["d"]["k"].append({"s": dict(val["t"]["d"]["k"][0]["s"], t="0"), "t": t0 + sec(0.8)})
        c.add(val)
        c.add(rise_text(c, f"label{i}|txt=items.{i}.label|fc=ink|drop=items.{i}", ["Q1", "Q2", "Q3", "Q4"][i], HEAD,
                        44 * u, col(P, "ink", 0.7), cx, base + 52 * u, t0 + sec(0.15), c.op, rise=0.3))
    c.add(shape_layer("axis", [group([path([(x0, base), (x1, base)]), stroke(col(P, "ink", 0.25), 3 * u, None),
                                       trim(0, keys((sec(0.15), 0, "expoOut"), (sec(0.9), 100)))])], sec(0.15), c.op))
    c.hold(sec(1.6))


def donut_stat(lay, P, c):
    u = lay.u
    d = 560 * u
    cy = lay.cy - (40 * u if not lay.v else 120 * u)
    ring = lambda color, slot, end, nm: shape_layer(nm, [group([ellipse(d, d), stroke(color, 46 * u, slot, cap=2), end],
                                                               transform=tr(p=(lay.cx, cy), r=-90))], 0, c.op)
    c.add(ring(col(P, "ink", 0.1), None, trim(0, 100), "track"))
    c.add(ring(col(P, "accent"), "accent", trim(0, keys((sec(0.15), 0, "expoOut"), (sec(1.45), 72)), nm="arc|trim=value"),
               "arc"))
    num = text_layer(c, "percent|num=value|suf=suffix|fc=ink", "0", DISPLAY, 190 * u, col(P, "ink"), sec(0.15), c.op,
                     transform=ks(p=(lay.cx, cy + 190 * u * 0.36), o=keys((sec(0.15), 0, "cubicOut"), (sec(0.45), 100))))
    num["t"]["d"]["k"].append({"s": dict(num["t"]["d"]["k"][0]["s"], t="0"), "t": sec(1.45)})
    c.add(num)
    c.add(rise_text(c, "label|txt=label|fc=ink", "of customers renew", HEAD, 60 * u, col(P, "ink"), lay.cx,
                    cy + d / 2 + 110 * u, sec(0.5), c.op))
    c.hold(sec(1.5))


def progress_steps(lay, P, c):
    u = lay.u
    n = 4
    c.add(rise_text(c, "title|txt=title|fc=ink", "How it works", HEAD, 84 * u, col(P, "ink"), lay.cx, lay.y0 + 110 * u, 0, c.op))
    if lay.v:
        xs = [lay.x0 + 60 * u] * n
        ys = [lay.y0 + 280 * u + i * 230 * u for i in range(n)]
    else:
        xs = [lay.x0 + 120 * u + i * (lay.x1 - lay.x0 - 240 * u) / (n - 1) for i in range(n)]
        ys = [lay.cy] * n
    pts = list(zip(xs, ys))
    c.add(shape_layer("line", [group([path(pts), stroke(col(P, "ink", 0.2), 6 * u, None),
                                       trim(0, keys((sec(0.3), 0, "inOut"), (sec(0.3 + 0.28 * n), 100)))])], 0, c.op))
    for i, (x, y) in enumerate(pts):
        t0 = sec(0.3 + 0.28 * i)
        dot = group([ellipse(110 * u, 110 * u), fill(col(P, "accent"), "accent")], transform=tr())
        c.add(shape_layer(f"dot{i}|drop=items.{i}", [dot], t0, c.op, ks(p=(x, y), s=pop_scale(t0, 40),
                                                                       o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100)))))
        c.add(text_layer(c, f"n{i}|drop=items.{i}", str(i + 1), HEAD, 48 * u, hexrgb("#FFFFFF"), t0, c.op,
                         transform=ks(p=(x, y + 17 * u), o=keys((t0 + sec(0.05), 0, "cubicOut"), (t0 + sec(0.25), 100)))))
        if lay.v:
            c.add(rise_text(c, f"step{i}|txt=items.{i}|fc=ink|drop=items.{i}", ["Upload", "Pick a look", "Review", "Export"][i],
                            HEAD, 60 * u, col(P, "ink"), x + 100 * u, y + 22 * u, t0 + sec(0.08), c.op, j=0, rise=0.4))
        else:
            c.add(rise_text(c, f"step{i}|txt=items.{i}|fc=ink|drop=items.{i}", ["Upload", "Pick a look", "Review", "Export"][i],
                            HEAD, 52 * u, col(P, "ink"), x, y + 140 * u, t0 + sec(0.08), c.op, rise=0.4))
    c.hold(sec(0.3 + 0.28 * n + 0.6))


def checklist(lay, P, c):
    u = lay.u
    left = lay.x0 + (160 * u if not (lay.v or lay.sq) else 10 * u)
    gap = 150 * u if not lay.v else 170 * u
    block = 120 * u + 4 * gap
    top = lay.cy - block / 2 - (0 if not lay.v else 60 * u)
    c.add(rise_text(c, "title|txt=title|fc=ink", "Before you post", HEAD, 88 * u, col(P, "ink"), left, top + 40 * u, 0,
                    c.op, j=0))
    for i in range(4):
        t0 = sec(0.35 + 0.26 * i)
        y = top + 220 * u + i * gap
        box = 76 * u
        c.add(shape_layer(f"box{i}|drop=items.{i}", [group([rect(box, box, 14 * u), stroke(col(P, "ink", 0.35), 5 * u, None)])],
                          t0, c.op, ks(p=(left + box / 2, y - 22 * u), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.2), 100)))))
        tick = [(-box * 0.24, 0), (-box * 0.05, box * 0.2), (box * 0.28, -box * 0.22)]
        c.add(shape_layer(f"tick{i}|drop=items.{i}", [group([path(tick), stroke(col(P, "accent"), 9 * u, "accent"),
                                                             trim(0, keys((t0 + sec(0.15), 0, "cubicOut"), (t0 + sec(0.45), 100)))])],
                          t0 + sec(0.15), c.op, ks(p=(left + box / 2, y - 22 * u))))
        item = text_layer(c, f"item{i}|txt=items.{i}|fc=ink|drop=items.{i}", ["Hook in the first second", "Captions on",
                                                                                  "Sound checked", "Clear call to action"][i],
                          HEAD, 60 * u if not lay.v else 54 * u, col(P, "ink"), t0, c.op, justify=0,
                          transform=ks(o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100)),
                                       p=keys((t0, [left + box + 34 * u - 28 * u, y, 0], "expoOut"),
                                              (t0 + sec(0.65), [left + box + 34 * u, y, 0]))))
        c.add(item)
    c.hold(sec(0.35 + 0.26 * 4 + 0.6))


def word_build(lay, P, c):
    u = lay.u
    size = (150 if not lay.v else 128) * u
    maxw = (lay.x1 - lay.x0) - 60 * u
    words = ["Make", "every", "second", "count"]
    box = null_layer(f"words|wordsbox=title|cx={lay.cx:.0f}|cy={lay.cy:.0f}|maxw={maxw:.0f}|lh=1.08|size={size:.1f}|font={DISPLAY}|hl=highlight",
                     0, c.op)
    c.add(box)
    c.font(DISPLAY)
    for i in range(6):
        t0 = sec(0.05 + 0.09 * i)
        # Each word rises from behind its own matte; the binder moves both to the word's place on the line.
        text = text_layer(c, f"word{i}|txt=title.{i}|fc=ink|drop=title.{i}|wordslot=title.{i}", words[i] if i < len(words) else "",
                          DISPLAY, size, col(P, "ink"), t0, c.op, justify=0,
                          transform=ks(p=keys((t0, [0, size * 1.1, 0], "expoOut"), (t0 + sec(0.75), [0, 0, 0]))))
        matte = [group([rect(size * 3, size * 1.2), fill([1, 1, 1, 1])],
                       nm=f"matte|fitw=title.{i}|al=l|pad={size * 0.1:.1f}|font={DISPLAY}|size={size:.1f}",
                       transform=tr(p=(-size * 0.1, -size * 0.36)))]
        m = shape_layer(f"matte{i}|drop=title.{i}|wordslot=title.{i}", matte, t0, c.op, ks())
        m["td"] = 1
        text["tt"] = 1
        c.add(text)
        c.add(m)
    c.add(rise_text(c, "subtitle|txt=subtitle|fc=ink", "", BODY, 40 * u, col(P, "ink", 0.7), lay.cx,
                    lay.cy + size * 1.5, sec(0.7), c.op))
    c.hold(sec(1.4))


def typewriter(lay, P, c):
    u = lay.u
    size = (96 if not (lay.v or lay.sq) else 60) * u
    y = lay.cy + size * 0.36
    sel = {"nm": "type", "s": {"t": 0, "xe": static(0), "ne": static(0), "a": static(100), "b": 1, "rn": 0, "sh": 1,
                               "s": keys((sec(0.3), 0, "hold"), (sec(1.9), 100), hold=True), "e": static(1000),
                               "o": static(0), "r": 2},
           "a": {"o": static(0)}}
    c.add(text_layer(c, f"line|type=title|cps=20|fc=ink", "Your idea, typed out live.", HEAD, size, col(P, "ink"), 0, c.op,
                     transform=ks(p=(lay.cx, y)), animators=[sel]))
    caret = shape_layer("caret|caret=title|blink", [group([rect(6 * u, size * 1.0), fill(col(P, "accent"), "accent")])], 0, c.op,
                        ks(p=keys((0, [lay.cx, y - size * 0.34, 0]), (sec(1.9), [lay.cx, y - size * 0.34, 0]), hold=True),
                           o=keys((0, 100), (sec(2.4), 0), (sec(2.9), 100), (sec(3.4), 0), (sec(3.9), 100), hold=True)))
    caret["nm"] = f"caret|caret=title|font={HEAD}|size={size:.1f}|cx={lay.cx:.0f}|blink"
    c.add(caret)
    c.hold(sec(2.2))


def chapter_card(lay, P, c):
    u = lay.u
    big = (260 if not lay.v else 230) * u
    x = lay.x0 + 40 * u if not lay.v else lay.cx
    j = 0 if not lay.v else 2
    y = lay.cy - 40 * u
    masked_line(c, "number|txt=label|fc=accent", "01", DISPLAY, big, col(P, "accent"), x, y, 0, c.op, j=j, width=big * 1.2)
    rule_w = 520 * u
    rx = x + rule_w / 2 if j == 0 else lay.cx
    c.add(shape_layer("rule", [group([path([(-rule_w / 2, 0), (rule_w / 2, 0)]), stroke(col(P, "ink"), 5 * u, None),
                                       trim(0, keys((sec(0.3), 0, "expoOut"), (sec(1.1), 100)))],
                                      transform=tr(p=(rx, y + 60 * u)))], sec(0.3), c.op))
    masked_line(c, "title|txt=title|fc=ink", "The first cut", HEAD, 92 * u, col(P, "ink"), x, y + 200 * u, sec(0.4), c.op,
                j=j, width=lay.x1 - lay.x0 - 80 * u)
    c.add(rise_text(c, "kicker|txt=subtitle|fc=ink", "Where every edit starts", BODY, 42 * u, col(P, "ink", 0.65), x,
                    y + 290 * u, sec(0.65), c.op, j=j))
    c.hold(sec(1.4))


def quote_card(lay, P, c):
    u = lay.u
    bw = min((lay.x1 - lay.x0) - 120 * u, 1300 * u)
    bh = 3 * 1.15 * 84 * u
    c.add(text_layer(c, "mark", "“", DISPLAY, 340 * u, col(P, "accent"), 0, c.op,
                     transform=ks(p=(lay.cx, lay.cy - bh / 2 - 40 * u), s=pop_scale(0, 70),
                                  o=keys((0, 0, "cubicOut"), (sec(0.2), 100)))))
    c.add(rise_text(c, "quote|txt=title|fc=ink|box", "Simplicity is the ultimate sophistication.", HEAD, 84 * u, col(P, "ink"),
                    lay.cx - bw / 2, lay.cy - bh / 2, sec(0.2), c.op, j=2, rise=0.35,
                    box=(bw, bh, 0, 0)))
    c.add(rise_text(c, "author|txt=name|fc=ink", "— Leonardo da Vinci", BODY, 48 * u, col(P, "ink", 0.7), lay.cx,
                    lay.cy + bh / 2 + 80 * u, sec(0.6), c.op))
    c.hold(sec(1.3))


def end_card(lay, P, c):
    u = lay.u
    masked_line(c, "title|txt=title|fc=ink", "Start creating today", HEAD, (100 if not (lay.v or lay.sq) else 80) * u, col(P, "ink"),
                lay.cx, lay.cy - 60 * u, 0, c.op, width=lay.x1 - lay.x0 - 60 * u)
    t0 = sec(0.45)
    by = lay.cy + 110 * u
    pill = shape_layer("button", [group([rect(420 * u, 128 * u, 64 * u), fill(col(P, "accent"), "accent")],
                                        nm=f"pill|fitw=label|pad={64 * u:.1f}|al=c|font={HEAD}|size={54 * u:.1f}")],
                       t0, c.op, ks(p=(lay.cx, by), s=pop_scale(t0, 80), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100))))
    c.add(pill)
    c.add(text_layer(c, "cta|txt=label|fc=plate", "Try it free", HEAD, 54 * u, col(P, "plate"), t0, c.op,
                     transform=ks(p=(lay.cx, by + 54 * u * 0.36), s=pop_scale(t0, 80),
                                  o=keys((t0 + sec(0.05), 0, "cubicOut"), (t0 + sec(0.25), 100)))))
    c.add(rise_text(c, "url|txt=url|fc=ink", "manymotions.com", BODY, 46 * u, col(P, "ink", 0.6), lay.cx, by + 160 * u,
                    sec(0.7), c.op))
    c.hold(sec(1.3))


def marker_highlight(lay, P, c):
    u = lay.u
    size = (110 if not lay.v else 92) * u
    y1 = lay.cy - size * 0.55
    y2 = lay.cy + size * 0.75
    c.add(rise_text(c, "line1|txt=title|fc=ink", "Edit faster with", HEAD, size, col(P, "ink"), lay.cx, y1, 0, c.op))
    t0 = sec(0.45)
    hl = shape_layer("marker", [group([rect(800 * u, size * 0.42, 6 * u, p=(400 * u, 0)), fill(col(P, "accent", 0.5), "accent")],
                                      nm=f"marker|fitw=highlight|pad={size * 0.18:.1f}|al=l|font={HEAD}|size={size:.1f}|cx={lay.cx:.0f}")],
                     t0, c.op, ks(p=(lay.cx - 400 * u, y2 - size * 0.14), s=keys((t0, [0, 100, 100], "expoInOut"), (t0 + sec(0.6), [100, 100, 100]))))
    hl["nm"] = f"marker|anchorleft=highlight|font={HEAD}|size={size:.1f}|cx={lay.cx:.0f}|pad={size * 0.18:.1f}"
    c.add(hl)
    c.add(rise_text(c, "line2|txt=highlight|fc=ink", "one prompt", HEAD, size, col(P, "ink"), lay.cx, y2, sec(0.12), c.op))
    c.hold(sec(1.2))


# ---------------------------------------------------------------- overlays

def lower_third(lay, P, c):
    u = lay.u
    x = lay.x0 + 10 * u
    y = lay.y1 - (170 * u if not lay.v else 60 * u)
    if lay.v:
        y = lay.H * 0.645
    name_size, role_size = 64 * u, 42 * u
    t0 = 0
    plate_h = 176 * u
    c.add(shape_layer("plate", [group([rect(640 * u, plate_h, 12 * u, p=(320 * u, 0)), fill(col(P, "plate", 0.96), "plate")],
                                      nm=f"plate|fitw=name,role|pad={46 * u:.1f}|al=l|font={HEAD}|size={name_size:.1f}|font2={BODY}|size2={role_size:.1f}")],
                      t0, c.op, ks(p=(x + 14 * u, y), s=keys((t0, [0, 100, 100], "expoOut"), (t0 + sec(0.7), [100, 100, 100])))))
    c.add(shape_layer("bar", [group([rect(14 * u, plate_h, 0), fill(col(P, "accent"), "accent")])], 0, c.op,
                      ks(p=(x + 7 * u, y), s=keys((0, [100, 0, 100], "expoOut"), (sec(0.45), [100, 100, 100])))))
    masked_line(c, "name|txt=name|fc=plateInk", "Maya Fernandez", HEAD, name_size, col(P, "plateInk"), x + 50 * u,
                y + name_size * 0.02 - 8 * u, sec(0.15), c.op, j=0, width=900 * u)
    c.add(rise_text(c, "role|txt=role|fc=plateInk", "Founder, Studio North", BODY, role_size, col(P, "plateInk", 0.7),
                    x + 50 * u, y + 62 * u, sec(0.35), c.op, j=0, rise=0.4))
    c.hold(sec(1.0))


def news_bar(lay, P, c):
    u = lay.u
    x = lay.x0
    w = lay.x1 - lay.x0
    tag_w, tag_h = 260 * u, 112 * u
    stacked = lay.v or lay.sq
    h = 112 * u if not stacked else 180 * u
    y = lay.y1 - 80 * u if not lay.v else lay.H * 0.62
    if lay.sq:
        y = lay.y1 - 110 * u
    c.add(shape_layer("bar", [group([rect(w, h, 8 * u, p=(w / 2, 0)), fill(col(P, "plate", 0.97), "plate")])], 0, c.op,
                      ks(p=(x, y), s=keys((0, [0, 100, 100], "expoOut"), (sec(0.75), [100, 100, 100])))))
    ty = y if not stacked else y - h / 2 - tag_h / 2 + 2 * u
    c.add(shape_layer("tag", [group([rect(tag_w, tag_h, 8 * u, p=(tag_w / 2, 0)), fill(col(P, "accent"), "accent")],
                                    nm=f"tag|fitw=label|pad={34 * u:.1f}|al=l|font={HEAD}|size={42 * u:.1f}")],
                      sec(0.1), c.op, ks(p=(x, ty), s=keys((sec(0.1), [0, 100, 100], "expoOut"), (sec(0.6), [100, 100, 100])))))
    c.add(text_layer(c, "label|txt=label|case=upper|fc=plate", "BREAKING", HEAD, 42 * u, col(P, "plate"), sec(0.25), c.op,
                     justify=0, tracking=80, transform=ks(p=(x + 34 * u, ty + 15 * u), o=keys((sec(0.25), 0, "cubicOut"), (sec(0.5), 100)))))
    if not stacked:
        title = text_layer(c, "title|txt=title|fc=plateInk|after=label", "New update rolls out to every creator today",
                           HEAD, 50 * u, col(P, "plateInk"), sec(0.35), c.op, justify=0,
                           transform=ks(p=keys((sec(0.35), [x + tag_w + 70 * u, y + 18 * u, 0], "expoOut"),
                                               (sec(1.0), [x + tag_w + 30 * u, y + 18 * u, 0])),
                                        o=keys((sec(0.35), 0, "cubicOut"), (sec(0.65), 100))))
    else:
        bx, by = x + 30 * u, y - h / 2 + 22 * u
        title = text_layer(c, "title|txt=title|fc=plateInk|box", "New update rolls out to every creator today",
                           HEAD, 48 * u, col(P, "plateInk"), sec(0.35), c.op, justify=0, box=(w - 60 * u, h - 30 * u, 0, 0),
                           transform=ks(p=keys((sec(0.35), [bx + 40 * u, by, 0], "expoOut"), (sec(1.0), [bx, by, 0])),
                                        o=keys((sec(0.35), 0, "cubicOut"), (sec(0.65), 100))))
    c.add(title)
    c.hold(sec(1.1))


def call_out(lay, P, c):
    u = lay.u
    tx, ty = (lay.W * 0.62, lay.H * 0.42) if not (lay.v or lay.sq) else ((lay.W * 0.42, lay.H * 0.48) if lay.sq else (lay.W * 0.4, lay.H * 0.6))
    d = 170 * u
    c.add(shape_layer("ring", [group([ellipse(d, d), stroke(col(P, "accent"), 9 * u, "accent"),
                                      trim(0, keys((0, 0, "expoOut"), (sec(0.7), 100)))], transform=tr(r=-110))],
                      0, c.op, ks(p=(tx, ty))))
    end = (tx + 260 * u, ty - 200 * u) if not (lay.v or lay.sq) else (tx + 200 * u, ty - 260 * u)
    start = (tx + d * 0.36, ty - d * 0.36)
    c.add(shape_layer("leader", [group([path([start, end]), stroke(col(P, "accent"), 6 * u, "accent"),
                                        trim(0, keys((sec(0.35), 0, "expoOut"), (sec(0.85), 100)))])], sec(0.35), c.op))
    t0 = sec(0.65)
    lx = end[0] + (0 if lay.v else 0)
    c.add(shape_layer("label", [group([rect(360 * u, 110 * u, 55 * u), fill(col(P, "plate", 0.97), "plate")],
                                      nm=f"pill|fitw=label|pad={46 * u:.1f}|al=c|font={HEAD}|size={50 * u:.1f}")],
                      t0, c.op, ks(p=end, s=pop_scale(t0, 80), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100)))))
    c.add(text_layer(c, "text|txt=label|fc=plateInk", "New feature", HEAD, 50 * u, col(P, "plateInk"), t0, c.op,
                     transform=ks(p=(end[0], end[1] + 50 * u * 0.36), s=pop_scale(t0, 80),
                                  o=keys((t0 + sec(0.05), 0, "cubicOut"), (t0 + sec(0.25), 100)))))
    c.hold(sec(1.2))


def social_follow(lay, P, c):
    u = lay.u
    cx = lay.cx if not lay.v else lay.W * 0.47
    y = lay.y1 - 120 * u if not lay.v else lay.H * 0.62
    w, h = 700 * u, 136 * u
    t0 = 0
    pill = shape_layer("pill", [group([rect(w, h, h / 2), fill(col(P, "plate", 0.97), "plate")],
                                      nm=f"pill|fitw=name|pad={200 * u:.1f}|al=c|font={HEAD}|size={52 * u:.1f}")], t0, c.op,
                       ks(p=spring_keys(t0, [cx, y + 160 * u, 0], [cx, y, 0]), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.25), 100))))
    pill["nm"] = "pill|card"
    root = c.add(pill)
    fade = keys((t0 + sec(0.05), 0, "cubicOut"), (t0 + sec(0.35), 100))
    c.add(shape_layer("avatar|left=name", [group([ellipse(96 * u, 96 * u), fill(col(P, "accent"), "accent")])], t0, c.op,
                      ks(p=(-w / 2 + 68 * u, 0), o=fade), parent=root))
    c.add(text_layer(c, "handle|txt=name|fc=plateInk|left=name", "@manymotions", HEAD, 52 * u, col(P, "plateInk"), t0, c.op, justify=0,
                     transform=ks(p=(-w / 2 + 132 * u, 18 * u), o=fade), parent=root))
    t1 = sec(0.55)
    btn = shape_layer("follow|right=name", [group([rect(200 * u, 88 * u, 44 * u), fill(col(P, "accent"), "accent")])], t0, c.op,
                      ks(p=(w / 2 - 120 * u, 0), o=fade, s=keys((t1, [100, 100, 100], "cubicOut"), (t1 + sec(0.12), [92, 92, 100], "inOut"),
                                                         (t1 + sec(0.42), [100, 100, 100]))), parent=root)
    c.add(btn)
    c.add(text_layer(c, "followText|txt=label|fc=plate|right=name", "Follow", HEAD, 38 * u, col(P, "plate"), 0, c.op,
                     transform=ks(p=(w / 2 - 120 * u, 13 * u), o=fade), parent=root))
    c.hold(sec(1.1))


def comment_pops(lay, P, c):
    u = lay.u
    x = lay.x0 + 10 * u
    base = lay.y1 - 40 * u if not lay.v else lay.H * 0.67
    h = 112 * u
    gap = 24 * u
    n = 3
    for i in range(n):
        t0 = sec(0.1 + 0.6 * i)
        # Each bubble arrives at the bottom slot, then moves up one slot when the next arrives.
        ys = [base - h / 2]
        moves = []
        for k in range(i + 1, n):
            tk = sec(0.1 + 0.6 * k)
            moves.append((tk, base - h / 2 - (k - i) * (h + gap)))
        pk = [(t0, [x, base - h / 2 + 50 * u, 0], "expoOut"), (t0 + sec(0.55), [x, base - h / 2, 0], "hold")]
        last_y = base - h / 2
        for tk, yk in moves:
            pk.append((tk, [x, last_y, 0], "expoOut"))
            pk.append((tk + sec(0.55), [x, yk, 0], "hold"))
            last_y = yk
        dedup = {}
        for k in pk:
            dedup[k[0]] = k
        pk = [dedup[t] for t in sorted(dedup)]
        holder = c.add(null_layer(f"b{i}|drop=items.{i}", t0, c.op,
                                  ks(p=keys(*pk), o=100)))
        c.add(shape_layer(f"bubble{i}|drop=items.{i}", [group([rect(600 * u, h, h / 2, p=(300 * u, 0)), fill(col(P, "plate", 0.97), "plate")],
                                                             nm=f"bubble|fitw=items.{i}|pad={40 * u:.1f}|al=l|font={HEAD}|size={46 * u:.1f}|extra={100 * u:.1f}")],
                          t0, c.op, ks(s=spring_keys(t0, [70, 70, 100], [100, 100, 100]), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100))),
                          parent=holder))
        c.add(shape_layer(f"face{i}|drop=items.{i}", [group([ellipse(68 * u, 68 * u), fill(col(P, "accent"), "accent")])], t0, c.op,
                          ks(p=(54 * u, 0), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100))), parent=holder))
        c.add(text_layer(c, f"c{i}|txt=items.{i}|fc=plateInk|drop=items.{i}", ["this is so clean", "how did you make this??",
                                                                                 "saving this one"][i], HEAD, 46 * u,
                         col(P, "plateInk"), t0, c.op, justify=0,
                         transform=ks(p=(108 * u, 16 * u), o=keys((t0 + sec(0.05), 0, "cubicOut"), (t0 + sec(0.25), 100))),
                         parent=holder))
    c.hold(sec(0.1 + 0.6 * n + 0.3))


def presenter_panel(lay, P, c):
    u = lay.u
    if lay.v or lay.sq:
        pw, ph = lay.W, lay.H * (0.62 if lay.v else 0.56)
        px, py = lay.W / 2, lay.H - ph / 2
        start = [px, lay.H + ph / 2, 0]
        tx, ty = lay.x0, lay.H - ph + 110 * u
    else:
        pw, ph = lay.W * 0.42, lay.H
        px, py = lay.W - pw / 2, lay.H / 2
        start = [lay.W + pw / 2, py, 0]
        tx, ty = lay.W - pw + 80 * u, lay.y0 + 150 * u
    c.add(shape_layer("panel|bleed", [group([rect(pw, ph), fill(col(P, "background"), "background")])], 0, c.op,
                      ks(p=keys((0, start, "expoOut"), (sec(0.8), [px, py, 0])))))
    c.add(rise_text(c, "kicker|txt=label|case=upper|fc=ink", "THREE REASONS", HEAD, 36 * u, col(P, "ink"), tx, ty,
                    sec(0.3), c.op, j=0, rise=0.4))
    bw = pw - 160 * u if not (lay.v or lay.sq) else lay.x1 - lay.x0
    c.add(rise_text(c, "title|txt=title|fc=ink|box", "Why teams switch to us", HEAD, (80 if not (lay.v or lay.sq) else 64) * u,
                    col(P, "ink"), tx, ty + 30 * u, sec(0.4), c.op, j=0, rise=0.3, box=(bw, 210 * u if not (lay.v or lay.sq) else 150 * u, 0, 0)))
    for i in range(3):
        t0 = sec(0.75 + 0.22 * i)
        yy = ty + 330 * u + i * 104 * u if not (lay.v or lay.sq) else ty + 230 * u + i * 84 * u
        c.add(shape_layer(f"dot{i}|drop=items.{i}", [group([ellipse(18 * u, 18 * u), fill(col(P, "accent"), "accent")])], t0, c.op,
                          ks(p=(tx + 9 * u, yy - 14 * u), s=pop_scale(t0, 30), o=keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100)))))
        c.add(rise_text(c, f"item{i}|txt=items.{i}|fc=ink|drop=items.{i}", ["Ships in minutes", "No editing skills needed",
                                                                            "Your brand, every time"][i], BODY, 50 * u if not (lay.v or lay.sq) else 46 * u,
                        col(P, "ink", 0.85), tx + 40 * u, yy, t0, c.op, j=0, rise=0.35))
    c.hold(sec(1.6))


def carousel(lay, P, c):
    u = lay.u
    visible = 3 if not (lay.v or lay.sq) else 2
    gap = 44 * u
    cw = ((lay.x1 - lay.x0) - (visible - 1) * gap) / visible
    top = lay.y0 + 190 * u
    ch = min(cw * 1.25, lay.y1 - top - 30 * u)
    step = cw + gap
    label_size = min(60 * u, cw * 0.12)
    c.add(rise_text(c, "title|txt=title|fc=ink", "Pick your style", HEAD, 80 * u, col(P, "ink"), lay.cx, lay.y0 + 80 * u, 0, c.op))
    cy = top + ch / 2
    t_shift = sec(2.0)
    move = sec(0.7)
    first_x = -(visible - 1) / 2 * step
    row = c.add(null_layer("row", 0, c.op, ks(p=keys((0, [lay.cx, cy, 0], "linear"), (t_shift, [lay.cx, cy, 0], "expoInOut"),
                                                     (t_shift + move, [lay.cx - step, cy, 0])))))
    for i in range(visible + 1):
        accent = i == 2
        if i < visible:
            t0 = sec(0.2 + 0.1 * i)
            o = keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100, "linear"), (t_shift, 100, "cubicIn"), (t_shift + sec(0.25), 0)) if i == 0 \
                else keys((t0, 0, "cubicOut"), (t0 + sec(0.3), 100))
            enter = lambda dx, dy: keys((t0, [first_x + i * step + dx + 220 * u, dy, 0], "expoOut"), (t0 + sec(0.8), [first_x + i * step + dx, dy, 0]))
            ip = t0
        else:
            ip = t_shift
            o = keys((t_shift + sec(0.5), 0, "cubicOut"), (t_shift + sec(0.8), 100))
            enter = lambda dx, dy: [first_x + i * step + dx, dy, 0]
        c.add(shape_layer(f"card{i}|drop=items.{i}", [group([rect(cw, ch, 32 * u), fill(col(P, "accent" if accent else "plate"),
                                                                                          "accent" if accent else "plate")])],
                          ip, c.op, ks(p=enter(0, 0), o=o), parent=row))
        c.add(text_layer(c, f"num{i}|drop=items.{i}", f"0{i + 1}", DISPLAY, min(120 * u, cw * 0.26), col(P, "plate" if accent else "accent"),
                         ip, c.op, justify=0, transform=ks(p=enter(-cw / 2 + 44 * u, -ch / 2 + min(150 * u, cw * 0.33)), o=o), parent=row))
        c.add(text_layer(c, f"label{i}|txt=items.{i}|fc={'plate' if accent else 'ink'}|drop=items.{i}|box",
                         ["Minimal", "Bold", "Cinematic", "Playful"][i], HEAD, label_size,
                         col(P, "plate" if accent else "ink"), ip, c.op, justify=0, box=(cw - 88 * u, label_size * 2.6, 0, 0),
                         transform=ks(p=enter(-cw / 2 + 44 * u, ch / 2 - label_size * 3), o=o), parent=row))
    c.hold(sec(1.2))


# ---------------------------------------------------------------- transitions (fixed length, cover then reveal)

def shape_wipe(lay, P, c):
    W, H = lay.W, lay.H
    span = W + H  # panels are skewed, so they travel a little further than the width
    for i, slot in enumerate(["accent", "ink", "background"]):
        t0 = sec(0.06 * i)
        t1 = sec(0.5 + 0.06 * (2 - i))
        pts = [(-span / 2 - H * 0.3, -H), (span / 2 - H * 0.3, -H), (span / 2 + H * 0.3, H), (-span / 2 + H * 0.3, H)]
        shape = group([path(pts, closed=True), fill(col(P, slot), slot)])
        c.add(shape_layer(f"panel{i}|bleed|cut", [shape], 0, c.op,
                          ks(p=keys((t0, [-span / 2 - H * 0.4, H / 2, 0], "expoInOut"), (t0 + sec(0.45), [W / 2, H / 2, 0], "hold"),
                                    (t1, [W / 2, H / 2, 0], "expoInOut"), (t1 + sec(0.45), [W + span / 2 + H * 0.4, H / 2, 0])))))


def iris_wipe(lay, P, c):
    W, H = lay.W, lay.H
    R = ((W / 2) ** 2 + (H / 2) ** 2) ** 0.5 + 10
    t_cover, t_mid, t_open = 0, sec(0.42), sec(0.5)
    # One ellipse with a stroke: phase 1 grows a filled disc (stroke covers 0..R), phase 2 opens a hole
    # by moving the stroke's inner edge outward while its outer edge stays at R.
    size = keys((t_cover, [0, 0], "quintIn"), (t_mid, [R, R], "hold"), (t_open, [R, R], "quintOut"), (t_open + sec(0.42), [2 * R, 2 * R]))
    width = keys((t_cover, 0, "quintIn"), (t_mid, R, "hold"), (t_open, R, "quintOut"), (t_open + sec(0.42), 0))
    item = {"ty": "el", "nm": "ellipse", "d": 1, "p": static([0, 0]), "s": size}
    st = stroke(col(P, "accent"), 0, "accent")
    st["w"] = width
    c.add(shape_layer("iris|bleed|cut", [group([item, st], transform=tr(p=(W / 2, H / 2)))], 0, c.op))


TEMPLATES = [
    # id, function, title, category, kind, seconds, transparent-capable, description, fields {key: default}, tags, maxChars, uses root
    ("counter-rise", counter_rise, "Counter", "Motion", "full", 4.5,
     "A big number counts up with a label above and an accent rule; for stats and milestones.",
     {"label": "MONTHLY ACTIVE USERS", "value": 120000, "prefix": "", "suffix": "+", "subtitle": "and growing every week"},
     ["stat", "number", "milestone", "data"], {"label": 32, "subtitle": 40, "prefix": 3, "suffix": 4}),
    ("bar-chart", bar_chart, "Bar Chart", "Motion", "full", 5,
     "Up to four bars grow in turn with counted values; the last bar takes the accent.",
     {"title": "Revenue by quarter", "items": ["Q1: 42", "Q2: 58", "Q3: 73", "Q4: 94"]},
     ["chart", "data", "growth"], {"title": 34, "items": 12}),
    ("donut-stat", donut_stat, "Donut Stat", "Motion", "full", 4.5,
     "A ring fills to a percentage while the number counts; for a single share or rate.",
     {"value": 72, "suffix": "%", "label": "of customers renew"}, ["percent", "stat", "data"], {"label": 36, "suffix": 2}),
    ("progress-steps", progress_steps, "Steps", "Motion", "full", 5,
     "Two to four numbered steps join along a drawn line; for how-it-works explainers.",
     {"title": "How it works", "items": ["Upload", "Pick a look", "Review", "Export"]}, ["process", "explainer", "tutorial"],
     {"title": 28, "items": 14}),
    ("checklist", checklist, "Checklist", "Motion", "full", 5,
     "Up to four items tick off one after another; for tips, requirements and recaps.",
     {"title": "Before you post", "items": ["Hook in the first second", "Captions on", "Sound checked", "Clear call to action"]},
     ["tips", "list", "recap"], {"title": 28, "items": 28}),
    ("word-build", word_build, "Word Build", "Title", "full", 4,
     "A headline of up to six words rises word by word from a mask; one word can take the accent.",
     {"title": "Make every second count", "highlight": "count", "subtitle": ""}, ["headline", "hook", "kinetic"],
     {"title": 40, "subtitle": 48}),
    ("typewriter", typewriter, "Typewriter", "Title", "full", 4.5,
     "A single line types out with a caret, then holds; for hooks, prompts and questions.",
     {"title": "Your idea, typed out live."}, ["hook", "question", "prompt"], {"title": 40}),
    ("chapter-card", chapter_card, "Chapter Card", "Title", "full", 4,
     "A large chapter number, a drawn rule and a title; for sections of long videos.",
     {"label": "01", "title": "The first cut", "subtitle": "Where every edit starts"}, ["chapter", "section", "youtube"],
     {"label": 3, "title": 26, "subtitle": 40}),
    ("quote-card", quote_card, "Quote", "Title", "full", 5,
     "A quote on a card with a large quotation mark and the author; for testimonials and quotes.",
     {"title": "Simplicity is the ultimate sophistication.", "name": "— Leonardo da Vinci"}, ["testimonial", "quote", "review"],
     {"title": 90, "name": 36}),
    ("end-card", end_card, "End Card", "Title", "full", 4.5,
     "A closing line with a call-to-action button and a URL; for the last seconds of an ad.",
     {"title": "Start creating today", "label": "Try it free", "url": "manymotions.com"}, ["cta", "outro", "ad"],
     {"title": 28, "label": 18, "url": 32}),
    ("marker-highlight", marker_highlight, "Marker Highlight", "Title", "full", 4,
     "Two lines; a highlighter sweeps behind the second; for a key phrase.",
     {"title": "Edit faster with", "highlight": "one prompt"}, ["headline", "emphasis"], {"title": 24, "highlight": 18}),
    ("lower-third", lower_third, "Lower Third", "Layout", "overlay", 5,
     "Name and role on a plate with an accent bar, bottom left; for interviews and talking heads.",
     {"name": "Maya Fernandez", "role": "Founder, Studio North"}, ["name", "interview", "talking head"], {"name": 26, "role": 34}),
    ("news-bar", news_bar, "News Bar", "Layout", "overlay", 5,
     "A full-width bar with a coloured tag and a headline; for announcements and updates.",
     {"label": "BREAKING", "title": "New update rolls out to every creator today"}, ["news", "announcement", "update"],
     {"label": 12, "title": 52}),
    ("call-out", call_out, "Call-out", "Layout", "overlay", 4,
     "A ring draws around a point with a line to a label; for pointing at a detail.",
     {"label": "New feature"}, ["pointer", "annotation", "product"], {"label": 22}),
    ("social-follow", social_follow, "Follow Tag", "Layout", "overlay", 4,
     "A handle pill springs up and its Follow button taps; for social calls to action.",
     {"name": "@manymotions", "label": "Follow"}, ["social", "cta", "creator"], {"name": 22, "label": 10}),
    ("comment-pops", comment_pops, "Comment Pops", "Layout", "overlay", 5,
     "Up to three comment bubbles pop in and stack; for social proof and reactions.",
     {"items": ["this is so clean", "how did you make this??", "saving this one"]}, ["social", "comments", "proof"], {"items": 30}),
    ("presenter-panel", presenter_panel, "Presenter Panel", "Layout", "overlay", 6,
     "A panel slides over one side of the frame with a title and three points; frame the speaker on the other side.",
     {"label": "THREE REASONS", "title": "Why teams switch to us", "items": ["Ships in minutes", "No editing skills needed",
                                                                              "Your brand, every time"]},
     ["talking head", "explainer", "split"], {"label": 22, "title": 40, "items": 28}),
    ("carousel", carousel, "Carousel", "Motion", "full", 5,
     "Four cards slide in, then the row moves to the highlighted card; for options and features.",
     {"title": "Pick your style", "items": ["Minimal", "Bold", "Cinematic", "Playful"]}, ["options", "features", "list"],
     {"title": 28, "items": 16}),
    ("shape-wipe", shape_wipe, "Shape Wipe", "Transition", "overlay", 1.2,
     "Three slanted panels sweep across and off; place it centred on a cut.", {}, ["transition", "cut"], {}),
    ("iris-wipe", iris_wipe, "Iris Wipe", "Transition", "overlay", 1.0,
     "A disc grows to cover the frame, then opens from the centre; place it centred on a cut.", {}, ["transition", "cut"], {}),
]

ROOTLESS = {"shape-wipe", "iris-wipe"}
