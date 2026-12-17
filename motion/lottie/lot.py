"""Tiny Lottie (Bodymovin 5.7) writer for ManyMotions motion templates.

Times are in frames at FPS. Every animated property is built from `keys(...)`: a list of
(frame, value, curve) where `curve` names the easing of the segment that STARTS at that key.
Curves are cubic beziers taken from the research notes (docs/parity/animation/RESEARCH.md):
entrances decelerate (expo/quint out), exits accelerate (cubic in), position changes between two
rest states use an in-out curve, and `linear` is reserved for constant drift and rotation.

Binding tags live in layer / item names: "Display|txt=title|fc=ink" (see LottieTemplateBinder.swift).
"""

import math

FPS = 30

CURVES = {
    # name: ((o.x, o.y), (i.x, i.y)) == CSS cubic-bezier(o.x, o.y, i.x, i.y)
    "expoOut": ((0.16, 1.0), (0.3, 1.0)),
    "quintOut": ((0.22, 1.0), (0.36, 1.0)),
    "cubicOut": ((0.33, 1.0), (0.68, 1.0)),
    "cubicIn": ((0.32, 0.0), (0.67, 0.0)),
    "quintIn": ((0.64, 0.0), (0.78, 0.0)),
    "inOut": ((0.65, 0.0), (0.35, 1.0)),  # cubic in-out
    "expoInOut": ((0.87, 0.0), (0.13, 1.0)),
    "backOut": ((0.34, 1.45), (0.64, 1.0)),  # ~8 % overshoot
    "linear": ((0.0, 0.0), (1.0, 1.0)),
}


def sec(s):
    return int(round(s * FPS))


def _arr(v):
    return list(v) if isinstance(v, (list, tuple)) else [v]


def keys(*ks, hold=False):
    """Animated property from (frame, value, curve) triples; the last curve is ignored."""
    out = []
    ks = sorted(ks, key=lambda k: k[0])
    for n, k in enumerate(ks):
        t, v = k[0], k[1]
        curve = k[2] if len(k) > 2 else "expoOut"
        kf = {"t": int(t), "s": _arr(v)}
        if n < len(ks) - 1:
            if hold or curve == "hold":
                kf["h"] = 1
            else:
                (ox, oy), (ix, iy) = CURVES[curve]
                dims = len(_arr(v))
                kf["o"] = {"x": [ox] * dims, "y": [oy] * dims}
                kf["i"] = {"x": [ix] * dims, "y": [iy] * dims}
        out.append(kf)
    return {"a": 1, "k": out}


def static(v):
    return {"a": 0, "k": v}


def prop(v):
    return v if isinstance(v, dict) else static(v)


def spring_keys(t0, a, b, stiffness=210.0, damping=20.0, mass=1.0, settle=None):
    """Damped spring from a to b starting at frame t0, sampled every frame (linear between samples).

    Defaults (k=210, c=20, m=1) give damping ratio 0.69: one ~5 % overshoot, settled in ~0.55 s."""
    w0 = math.sqrt(stiffness / mass)
    zeta = damping / (2 * math.sqrt(stiffness * mass))
    av, bv = _arr(a), _arr(b)

    def x(t):  # normalised 0 -> 1
        if zeta < 1:
            wd = w0 * math.sqrt(1 - zeta * zeta)
            return 1 - math.exp(-zeta * w0 * t) * (math.cos(wd * t) + zeta * w0 / wd * math.sin(wd * t))
        return 1 - math.exp(-w0 * t) * (1 + w0 * t)

    if settle is None:
        settle = 0.0
        for i in range(1, 400):
            t = i / FPS
            if all(abs(x(t + j / FPS) - 1) < 0.002 for j in range(0, 8)):
                settle = t
                break
    n = max(2, int(round(settle * FPS)))
    out = []
    for i in range(n + 1):
        p = 1.0 if i == n else x(i / FPS)
        v = [av[d] + (bv[d] - av[d]) * p for d in range(len(av))]
        kf = {"t": t0 + i, "s": v}
        if i < n:
            kf["o"] = {"x": [0.0] * len(v), "y": [0.0] * len(v)}
            kf["i"] = {"x": [1.0] * len(v), "y": [1.0] * len(v)}
        out.append(kf)
    return {"a": 1, "k": out}


def ks(o=100, p=(0, 0), s=(100, 100), r=0, a=(0, 0)):
    return {
        "o": prop(o),
        "r": prop(r),
        "p": prop(list(p) + [0] if not isinstance(p, dict) else p),
        "a": prop(list(a) + [0]),
        "s": prop(list(s) + [100] if not isinstance(s, dict) else s),
    }


def hexrgb(h, alpha=1.0):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [alpha]


# ---------------------------------------------------------------- shapes

def rect(w, h, r=0, p=(0, 0)):
    return {"ty": "rc", "nm": "rect", "d": 1, "p": prop(list(p)), "s": prop([w, h] if not isinstance(w, dict) else w), "r": prop(r)}


def ellipse(w, h, p=(0, 0)):
    return {"ty": "el", "nm": "ellipse", "d": 1, "p": prop(list(p)), "s": prop([w, h] if not isinstance(w, dict) else w)}


def path(points, closed=False):
    v = [list(p) for p in points]
    z = [[0, 0] for _ in v]
    return {"ty": "sh", "nm": "path", "ks": static({"i": z, "o": z, "v": v, "c": closed})}


def _split_alpha(color, opacity):
    # lottie-ios ignores a colour's alpha: carry it in the item's opacity instead.
    if len(color) == 4 and color[3] < 1 and not isinstance(opacity, dict):
        return color[:3] + [1], opacity * color[3]
    return color, opacity


def fill(color, slot=None, opacity=100):
    color, opacity = _split_alpha(color, opacity)
    nm = "fill" + (f"|col={slot}" if slot else "")
    return {"ty": "fl", "nm": nm, "c": static(color), "o": prop(opacity), "r": 1}


def stroke(color, width, slot=None, opacity=100, cap=2):
    color, opacity = _split_alpha(color, opacity)
    nm = "stroke" + (f"|col={slot}" if slot else "")
    return {"ty": "st", "nm": nm, "c": static(color), "o": prop(opacity), "w": prop(width), "lc": cap, "lj": 2, "ml": 4}


def trim(start=0, end=100, nm="trim"):
    return {"ty": "tm", "nm": nm, "s": prop(start), "e": prop(end), "o": static(0), "m": 1}


def tr(p=(0, 0), a=(0, 0), s=(100, 100), r=0, o=100):
    return {"ty": "tr", "nm": "transform", "p": prop(list(p) if not isinstance(p, dict) else p), "a": prop(list(a)),
            "s": prop(list(s) if not isinstance(s, dict) else s), "r": prop(r), "o": prop(o),
            "sk": static(0), "sa": static(0)}


def group(items, nm="group", transform=None):
    return {"ty": "gr", "nm": nm, "it": list(items) + [transform or tr()]}


# ---------------------------------------------------------------- layers

class Comp:
    def __init__(self, w, h, seconds, name):
        self.w, self.h = w, h
        self.op = sec(seconds)
        self.name = name
        self.layers = []
        self.markers = []
        self.fonts = {}

    def add(self, layer):
        layer["ind"] = len(self.layers) + 1
        self.layers.append(layer)
        return layer["ind"]

    def hold(self, frame):
        self.markers.append({"tm": int(frame), "cm": "hold", "dr": 0})

    def font(self, name):
        fam, _, style = name.partition("-")
        self.fonts[name] = {"fName": name, "fFamily": fam, "fStyle": style or "Regular", "ascent": 72}

    def json(self, root=None, background=None):
        """`root` (a ks dict) wraps every layer in one precomp so the whole graphic drifts and exits
        together (Lottie parenting does not pass opacity down). `background` layers sit under it."""
        # Lottie draws layers[0] on top; we add bottom-first, so reverse.
        layers = list(reversed(self.layers))
        assets = []
        if root is not None:
            assets = [{"id": "content", "layers": layers}]
            pre = _base(0, "content", 0, self.op, root)
            pre.update({"refId": "content", "w": self.w, "h": self.h})
            layers = [pre]
            for i, bg in enumerate(background or []):
                bg["ind"] = 1000 + i
            layers = layers + list(reversed(background or []))
            pre["ind"] = 999
        return {
            "v": "5.7.4", "fr": FPS, "ip": 0, "op": self.op, "w": self.w, "h": self.h, "nm": self.name,
            "ddd": 0, "assets": assets, "fonts": {"list": list(self.fonts.values())},
            "layers": layers, "markers": self.markers,
        }


def _base(ty, nm, ip, op, transform, parent=None):
    layer = {"ddd": 0, "ty": ty, "nm": nm, "sr": 1, "ks": transform, "ao": 0, "ip": int(ip), "op": int(op), "st": 0, "bm": 0}
    if parent is not None:
        layer["parent"] = parent
    return layer


def shape_layer(nm, shapes, ip, op, transform=None, parent=None):
    layer = _base(4, nm, ip, op, transform or ks())
    layer["shapes"] = shapes
    if parent is not None:
        layer["parent"] = parent
    return layer


def null_layer(nm, ip, op, transform=None, parent=None):
    return _base(3, nm, ip, op, transform or ks(), parent)


def text_layer(comp, nm, text, font, size, color, ip, op, transform=None, justify=2, tracking=0, line=1.15,
               box=None, parent=None, animators=None):
    comp.font(font)
    doc = {"s": size, "f": font, "t": text, "j": justify, "tr": tracking, "lh": size * line, "ls": 0, "fc": color[:3]}
    if box is not None:
        doc["sz"] = [box[0], box[1]]
        doc["ps"] = [box[2], box[3]]
    layer = _base(5, nm, ip, op, transform or ks(), parent)
    layer["t"] = {"d": {"k": [{"s": doc, "t": 0}]}, "p": {}, "m": {"g": 1, "a": static([0, 0])}, "a": animators or []}
    return layer


def matte_pair(comp, matte_shapes, content_layer, ip, op, matte_transform=None):
    """Adds an alpha track matte (above) for `content_layer`; returns the content index.
    The matte's shapes must be filled: an unfilled rect has no alpha and hides everything."""
    matte = shape_layer("matte", matte_shapes, ip, op, matte_transform)
    matte["td"] = 1
    content_layer["tt"] = 1
    # Matte must sit directly above the content: add content first (bottom), then matte.
    idx = comp.add(content_layer)
    comp.add(matte)
    return idx
