"""The drawings. One function per case in Tern/Shared/Icon.swift.

Units are the SF Symbols template at 100 pt: (0, 0) is the middle of the cap height and a
square icon is about 71 units wide. Each function gets a Pen and returns layers, bottom first:
[("secondary", [outline, ...]), ("primary", [outline, ...])].

House rules:
  * One chunky line with round ends and round joins, the same width from end to end.
  * Arrowheads and chevrons are two straight lines meeting at a right angle.
"""
from math import cos, radians, sin, sqrt

import mark as tern
from geometry import (arc, bounds, dot, hole, line, place, point, poly, polar, quad, rect, rev, solid, soften, sparkle,
                      stroke, sub, sweep, xf)


class Pen:
    """Line weights and growth for one font weight."""

    def __init__(self, name):
        i = {"Ultralight": 0, "Regular": 1, "Black": 2}[name]
        self.i = i
        self.w = (3.0, 11.0, 15.5)[i]     # shapes
        self.f = (3.2, 13.0, 18.5)[i]     # free lines: plus, close, chevrons
        self.thin = (3.0, 9.8, 12.5)[i]   # crowded interiors
        self.tip = self.end = 1.0         # lines keep their width to the end
        self.g = (-1.8, 0.0, 2.2)[i]      # how much outlines grow on each side

    def pick(self, *values):
        return values[self.i]

    def line(self, path, w=None, start=1.0, end=1.0, run=None, pieces=3):
        return stroke(path, w or self.w, start, end, run, pieces)

    def wings(self, tip, ahead, reach, spread=45, w=None, bow=0):
        """Arrowhead at `tip` pointing along `ahead` (degrees)."""
        out = []
        for side in (1, -1):
            end = polar(tip, reach, ahead + 180 + side * spread)
            out.append(self.line(sweep(tip, end, -side * reach * bow), w or self.w, end=self.end))
        return out


# ---- the mark


def mark(p):
    body, wing, far = tern.body(), tern.wing(), tern.far_wing()
    x0, y0, x1, y1 = bounds([body, wing, far])
    s = p.pick(0.30, 0.32, 0.34)
    at = place(-s * (x0 + x1) / 2, -s * (y0 + y1) / 2, sx=s)
    return [("secondary", [xf(wing, at), xf(far, at)]), ("primary", [xf(body, at)])]


# ---- toolbar


def newTab(p):
    r = p.pick(32, 37, 39) - p.f * p.end / 2
    return [("primary", [p.line(line((0, 0), polar((0, 0), r, a)), p.f, end=p.end, run=r) for a in (0, 90, 180, 270)])]


def close(p):
    r = p.pick(28.5, 32, 34) * sqrt(2) - p.f * p.end * 0.7
    return [("primary", [p.line(line((0, 0), polar((0, 0), r, a)), p.f, end=p.end, run=r) for a in (45, 135, 225, 315)])]


def chevron(p, deg):
    x, y = p.pick(29, 31.5, 32), p.pick(15.5, 15.5, 16)
    turn = place(rot=deg)
    arms = [line((0, -y), (s * x, y)) for s in (1, -1)]
    return [("primary", [p.line(xf(a, turn), p.f, end=p.end) for a in arms])]


def menu(p):
    return chevron(p, 0)


def back(p):
    return chevron(p, -90)


def forward(p):
    return chevron(p, 90)


def search(p):
    c, r = (-6, -6), p.pick(27, 27.5, 27)
    h = p.pick(35, 36, 37)
    return [("primary", [p.line(arc(c, r, 45, 405)),
                         p.line(line(polar(c, r + p.w * 0.4, 45), (h, h)), p.f * 1.1, end=p.tip)])]


def voice(p):
    hw, r = p.pick(12.5, 12.5, 14), p.pick(24, 26, 31)
    top, low, base = -40 - p.g, p.pick(0, -1, -5), 41 + p.g
    y = low + 2
    pill = rect(-hw, top + p.w / 2, hw, low + hw, hw - 0.01)
    cradle = line((-r, y - 7), (-r, y)) + arc((0, y), r, 180, 0) + line((r, y), (r, y - 7))
    stem = line((0, y + r), (0, base - p.w * 0.3))
    return [("secondary", [p.line(cradle, p.thin, start=p.tip, end=p.tip, run=34, pieces=2), p.line(stem, p.thin, end=p.end)]),
            ("primary", [p.line(pill)])]


def undo(p):
    tip, r = (-33 - p.g, -13), p.pick(22, 22.5, 22.5)
    x = 35 + p.g - r
    path = line(tip, (x, tip[1])) + arc((x, tip[1] + r), r, -90, 90) + line((x, tip[1] + 2 * r), (-8, tip[1] + 2 * r))
    return [("primary", [p.line(path, end=p.tip, run=45), *p.wings(tip, 180, p.pick(26, 27, 29))])]


# ---- page actions


def _turn(p, r, flip=1):
    """Most of a circle that ends in an arrowhead at the top. `flip` is -1 to turn the other way."""
    k = p.pick(0.42, 0.45, 0.47) * r
    corner, up, side = (r, -k), (r, -r - p.pick(1, 2, 3)), (p.pick(0.46, 0.4, 0.34) * r, -k)
    ring = arc((0, 0), r, 0, 270) + [((0, -r), (r * 0.3, -r), (r * 0.56, -r * 0.88), (r * 0.76, -r * 0.69))] + line((r * 0.76, -r * 0.69), corner)
    turn = lambda path: xf(path, lambda q: (flip * q[0], q[1]))
    return [p.line(turn(ring), pieces=2), p.line(turn(line(corner, up))), p.line(turn(line(corner, side)))]


def reload(p):
    return [("primary", _turn(p, p.pick(33, 33, 34)))]


def history(p):
    r = p.pick(33, 34, 35)
    hands = [p.line(line((0, 0), (0, -r * p.pick(0.56, 0.5, 0.44))), p.thin),
             p.line(line((0, 0), polar((0, 0), r * p.pick(0.5, 0.44, 0.4), 28)), p.thin)]
    return [("secondary", _turn(p, r, -1)), ("primary", hands)]


def share(p):
    x, top, low, r = 31 + p.g, -11, 40 + p.g, 10
    lip = p.pick(13, 14.5, 18.5)
    box = poly([(-lip, top), (-x, top), (-x, low), (x, low), (x, top), (lip, top)], r)
    tip = (0, -40 - p.g)
    return [("secondary", [p.line(box, start=p.tip, end=p.tip, run=23)]),
            ("primary", [p.line(line(tip, (0, 16)), end=p.tip), *p.wings(tip, -90, p.pick(24, 24, 25))])]


def trash(p):
    x, rim, low = 25 + p.g, -25, 41 + p.g
    can = poly([(-x, rim), (-x + 4, low), (x - 4, low), (x, rim)], 9)
    handle = poly([(-12.5, rim), (-12.5, -40 - p.g), (12.5, -40 - p.g), (12.5, rim)], 8)
    ribs = [p.line(line((sx, -6), (sx * 0.9, 22)), p.thin * 0.86) for sx in (-8.5, 8.5)]
    return [("secondary", [p.line(can), *ribs]),
            ("primary", [p.line(line((-35 - p.g, rim), (35 + p.g, rim))), p.line(handle)])]


def openElsewhere(p):
    x0, x1, y0, y1 = -33 - p.g, 26, -26, 33 + p.g
    cut = p.pick(1, -2, -7)
    box = poly([(cut, y0), (x0, y0), (x0, y1), (x1, y1), (x1, -cut)], 10)
    tip = (34 + p.g, -34 - p.g)
    return [("secondary", [p.line(box, start=p.tip, end=p.tip, run=21)]),
            ("primary", [p.line(line(tip, (-5, 5)), end=p.tip), *p.wings(tip, -45, p.pick(24, 24, 25))])]


def find(p):
    x0, x1, y0, y1 = -32 - p.g, 23, -38 - p.g, 38 + p.g
    c, r = (14, 15), p.pick(14, 14, 14.5)
    page = poly([(x1, p.pick(-10, -11, -15)), (x1, y0), (x0, y0), (x0, y1), (p.pick(3, 1, -4), y1)], 10)
    words = [p.line(line((x0 + 17 + p.g, -18), (x1 - 17, -18)), p.thin)]
    lens = [p.line(arc(c, r, 45, 405), p.thin), p.line(line(polar(c, r + p.thin * 0.4, 45), (36, 37)), p.thin * 1.1, end=p.end)]
    return [("secondary", [p.line(page, start=p.tip, end=p.tip, run=20)] + words), ("primary", lens)]


def _cards(p):
    w, h, r = 46, 53, 10
    o = p.pick(13, 13.5, 16)
    return w / 2, h / 2, r, o


def copy(p):
    hw, hh, r, o = _cards(p)
    gap = p.w * 0.5 + p.w * p.tip / 2 + p.pick(6, 5, 4)
    fx0, fy0 = o - hw, o - hh
    front = rect(fx0, fy0, o + hw, o + hh, r)
    rear = poly([(hw - o, fy0 - gap + 3), (hw - o, -hh - o), (-hw - o, -hh - o), (-hw - o, hh - o), (fx0 - gap + 3, hh - o)], r)
    return [("secondary", [p.line(rear, start=p.tip, end=p.tip, run=22)]), ("primary", [p.line(front)])]


def paste(p):
    x, y0, y1 = 29 + p.g, -33, 40 + p.g
    board = rect(-x, y0, x, y1, 10)
    cw, ch = p.pick(14, 16, 19), p.pick(6, 8, 9.5)
    clip = rect(-cw, y0 - ch - 1, cw, y0 + ch - 1, ch * 0.8)
    lx = p.pick(14, 13.5, 11.5)
    words = [p.line(line((-lx, y), (e, y)), p.thin, end=p.end) for y, e in ((-3, lx + 1), (p.pick(14, 15, 17), 4))]
    return [("secondary", [p.line(board)]), ("primary", [solid(clip)] + words)]


def edit(p):
    hw, n = p.pick(8.5, 9, 11), p.pick(86, 84, 83)
    to = place(-34 - p.g * 0.7, 34 + p.g * 0.7, -45)
    tip, neck = (0, 0), 21
    barrel = poly([tip, (neck, -hw), (n, -hw), (n, hw), (neck, hw), tip], [0, 4, 7, 7, 4, 0])
    band = line((n - p.pick(19, 20, 23), -hw), (n - p.pick(19, 20, 23), hw))
    under = sweep((2, 36 + p.g), (36, 36 + p.g), 0)
    return [("secondary", [p.line(under, end=p.end)]),
            ("primary", [p.line(xf(barrel, to)), p.line(xf(band, to), p.thin)])]


# ---- reading


def _star(p):
    big, small = p.pick(38, 42, 44), p.pick(18.2, 21.5, 23)
    pts = []
    for i in range(5):
        pts += [polar((0, 3), big, -90 + 72 * i), polar((0, 3), small, -54 + 72 * i)]
    return pts


def favorite(p):
    pts = _star(p)
    # Each arm is a pair of blades meeting at the point, bowed slightly inward.
    return [("primary", [p.line(sweep(pts[i - 1], pts[i], 0.9) + sweep(pts[i], pts[(i + 1) % 10], 0.9), pieces=2)
                         for i in range(0, 10, 2)])]


def favoriteFilled(p):
    pts = _star(p)
    edge = [p.line(sweep(pts[i - 1], pts[i], 0.9) + sweep(pts[i], pts[(i + 1) % 10], 0.9), pieces=2) for i in range(0, 10, 2)]
    middle = []
    for i in range(10):
        middle += line(pts[i], pts[(i + 1) % 10])
    return [("primary", edge + [solid(middle)])]


def reader(p):
    x = 36 + p.g
    ys = [-30 - p.g, -10 - p.g / 3, 10 + p.g / 3, 30 + p.g]
    return [("primary", [p.line(line((-x, y), (e, y)), p.thin, end=p.tip, run=60)
                         for y, e in zip(ys, (x, x, x, p.pick(6, 6, 8)))])]


def summarize(p):
    x = 36 + p.g
    ys = [-29 - p.g, -8, 13 + p.g]
    lines = [p.line(line((-x, y), (e, y)), p.thin, end=p.tip, run=50)
             for y, e in zip(ys, (x - 4, p.pick(4, 2, 0), p.pick(-10, -12, -14)))]
    r = p.pick(21, 23, 26)
    return [("secondary", lines), ("primary", [sparkle((19, 14), r, r * 1.14)])]


def browseForMe(p):
    c, r = (-5, -5), p.pick(30, 30.5, 31)
    h = p.pick(37, 37.5, 38.5)
    k = p.pick(13.5, 15.5, 16)
    return [("secondary", [p.line(arc(c, r, 45, 405)), p.line(line(polar(c, r + p.w * 0.4, 45), (h, h)), p.f * 1.1, end=p.tip)]),
            ("primary", [sparkle(c, k, k * 1.14)])]


def translate(p):
    """A globe."""
    r = 37.5 + p.g
    k = p.pick(16, 16, 17)
    meridian = xf(arc((0, 0), 1, -90, 270), lambda q: (q[0] * k, q[1] * r))
    return [("secondary", [p.line(meridian, p.thin), p.line(line((-r, 0), (r, 0)), p.thin)]),
            ("primary", [p.line(arc((0, 0), r, 0, 360))])]


def textSize(p):
    """A small letter beside a large one."""
    def letter(x, low, half, high, w):
        bar = low - high * 0.32
        inner = half * (1 - 0.32)
        return [p.line(line((x, low - high), (x - half, low)), w, end=p.end), p.line(line((x, low - high), (x + half, low)), w, end=p.end),
                p.line(line((x - inner, bar), (x + inner, bar)), min(w, p.thin))]

    low = 28 + p.g
    return [("secondary", letter(-31 - p.g, low, p.pick(13, 12.5, 12.5), p.pick(30, 31, 32), p.pick(3, 8.6, 10.5))),
            ("primary", letter(18 + p.g, low, p.pick(24, 23, 23), p.pick(58, 58, 60), p.w))]


def display(p):
    """Two sliders."""
    x, r = 36 + p.g, p.pick(10.5, 10.5, 11)
    rails, knobs = [], []
    for y, at in ((-17, 13), (17, -13)):
        rails += [p.line(line((-x, y), (at - r, y)), start=p.tip), p.line(line((at + r, y), (x, y)), end=p.tip)]
        knobs.append(p.line(arc((at, y), r, 0, 360)))
    return [("secondary", rails), ("primary", knobs)]


def desktop(p):
    x, y0, y1 = 31 + p.g, -28 - p.g, 18
    base = 31 + p.g
    return [("secondary", [p.line(line((0, base), (-42 - p.g, base)), end=p.end), p.line(line((0, base), (42 + p.g, base)), end=p.end)]),
            ("primary", [p.line(rect(-x, y0, x, y1, 8))])]


# ---- privacy


def privateTab(p):
    """A hat over round glasses."""
    brim, top, x = -5 - p.g * 0.2, -35 - p.g, 20 + p.g * 0.6
    crown = poly([(-x, brim), (-x + 4.5, top), (x - 4.5, top), (x, brim)], p.pick(11, 10.5, 10))
    r, ex, y = p.pick(12, 11.5, 11.5), p.pick(18, 19, 21), p.pick(23, 23.5, 25.5)
    lenses = [p.line(arc((s * ex, y), r, 0, 360), p.thin) for s in (1, -1)]
    bridge = p.line([((r - ex, y - 2), (-3, y - 5), (3, y - 5), (ex - r, y - 2))], p.thin)
    return [("secondary", [*lenses, bridge]), ("primary", [p.line(crown), p.line(line((-38 - p.g, brim), (38 + p.g, brim)))])]


def _shield(p):
    x, top, low = 28.5 + p.g, -36 - p.g, 37 + p.g
    sh = -25
    shoulder = [((0, top), (9, -29 - p.g * 0.5), (18, sh), (x - 4, sh)), ((x - 4, sh), (x - 1.5, sh), (x, sh + 1.5), (x, sh + 4))]
    side = [((x, sh + 4), (x, -8), (x, -4), (x, 1)), ((x, 1), (x, 18), (16, 28), (0, low))]
    return shoulder, side


def shield(p):
    shoulder, side = _shield(p)
    half = shoulder + side
    other = xf(half, lambda q: (-q[0], q[1]))
    return [("primary", [p.line(half, pieces=2), p.line(other, pieces=2)])]


def shieldOff(p):
    shoulder, side = _shield(p)
    far = p.w * 0.5 + p.w * p.tip * 0.5 + p.pick(5, 4.6, 3.6)

    def away(q):  # distance from the slash, which runs from top left to bottom right
        return (q[0] - q[1]) / sqrt(2)

    def trim(path, sign):
        """The run of `path` on one side of the slash, stopping short of it."""
        spots = [(i, k / 200) for i in range(len(path)) for k in range(201)]
        keep = [s for s in spots if sign * away(point(path[s[0]], s[1])) >= far]
        (i0, t0), (i1, t1) = keep[0], keep[-1]
        if i0 == i1:
            return [sub(path[i0], t0, t1)]
        return [sub(path[i0], t0, 1), *path[i0 + 1:i1], sub(path[i1], 0, t1)]

    left = [xf([c], lambda q: (-q[0], q[1]))[0] for c in side]
    upper = trim(rev(xf([shoulder[0]], lambda q: (-q[0], q[1]))), 1), trim(shoulder + [side[0], side[1]], 1)
    lower = trim(left, -1), trim(rev([side[1]]), -1)
    s = 33 + p.g
    ends = [p.line(upper[0], start=p.tip, run=14), p.line(upper[1], end=p.tip, run=22, pieces=2),
            p.line(lower[0], start=p.tip, run=22, pieces=2), p.line(lower[1], end=p.tip, run=14)]
    return [("secondary", ends), ("primary", [p.line(line((-s, -s), (s, s)), end=p.tip)])]


# ---- library and settings


def archive(p):
    x, y0, y1 = 35 + p.g, -31 - p.g, 32 + p.g
    lid = p.pick(17, 19, 21.5)
    top = rect(-x, y0, x, y0 + lid, 6)
    bx = x - 5
    box = poly([(-bx, y0 + lid), (-bx, y1), (bx, y1), (bx, y0 + lid)], 10)
    grip = p.pick(11, 11, 10)
    gy = (y0 + lid + y1) / 2 - 3
    return [("secondary", [p.line(box)]),
            ("primary", [p.line(top), p.line(line((-grip, gy), (grip + 2, gy)), p.thin, end=p.end)])]


def settings(p):
    """Eight short blades around a ring."""
    n, root, crown = 8, p.pick(32.5, 32.8, 35), p.pick(39, 40.8, 44.5)
    wide, narrow = p.pick(13, 13, 14.5), p.pick(8, 8, 9)
    pts = []
    for i in range(n):
        a = 360 / n * i - 90
        pts += [polar((0, 0), root, a - wide), polar((0, 0), crown, a - narrow),
                polar((0, 0), crown, a + narrow), polar((0, 0), root, a + wide)]
    wheel = poly(pts, [2.2, 3, 3, 2.2] * n, closed=True)
    bore = arc((0, 0), root - p.pick(3, 10, 14), 0, 360)
    return [("primary", [solid(wheel), hole(bore)]), ("secondary", [p.line(arc((0, 0), p.pick(12, 11, 8.5), 0, 360), p.pick(3, 8.6, 10))])]


def tabs(p):
    """The current page in front, the one before it fanned out behind like a second feather."""
    x0, x1, y0, y1 = -13 + p.pick(0, 0, 3), 34 + p.g, -20 + p.pick(0, 0, 2), 39 + p.g
    front = rect(x0, y0, x1, y1, 10)
    tilt = place(-32.5 - p.g, -30.5 - p.g, -10)
    rear = poly([(p.pick(40, 36, 34), 0), (0, 0), (0, p.pick(50, 46, 42))], 10)
    return [("secondary", [p.line(xf(rear, tilt), start=p.tip, end=p.tip, run=22)]), ("primary", [p.line(front)])]


def warning(p):
    r = 9
    x, top, low = 44 + p.g, -45 - p.g, 32 + p.g * 0.8
    tri = poly([(0, low), (-x, low), (0, top), (x, low), (0, low)], r)
    bang = line((0, p.pick(-16, -15, -13)), (0, p.pick(9, 5, 2)))
    return [("secondary", [p.line(tri)]),
            ("primary", [p.line(bang, p.pick(3, 9.8, 13)), dot((0, p.pick(19.5, 19.5, 19)), p.pick(2.3, 5.6, 6.8))])]


def zoomOut(p):
    r = p.pick(32, 37, 39) - p.f / 2
    return [("primary", [p.line(line((-r, 0), (r, 0)), p.f)])]


def readLater(p):
    """Reading glasses."""
    r, x, y = p.pick(16, 16, 17), p.pick(23, 24.5, 27) + p.g, 8
    lenses = [p.line(arc((s * x, y), r, 0, 360)) for s in (1, -1)]
    bridge = [((-(x - r), y - 2), (-5, y - 8), (5, y - 8), (x - r, y - 2))]
    arms = [p.line([((s * (x + r), y - 1), (s * (x + r), y - 17), (s * (x + r - 4), -27), (s * (x + r - 15), -27))]) for s in (1, -1)]
    return [("primary", [*lenses, p.line(bridge), *arms])]


def darkPage(p):
    """A crescent moon."""
    r = p.pick(35, 34, 33)
    small = r / sqrt(2)
    crescent = arc((0, 0), r, 45, 270) + arc((r / 2, -r / 2), small, 225, 45) + arc((0, 0), r, 0, 45)
    return [("primary", [p.line(crescent, pieces=2)])]


def extensions(p):
    """A puzzle piece."""
    x0, x1, y0, y1 = -34 - p.g, 23 + p.g, -23 - p.g, 34 + p.g
    k, c = p.pick(11.5, 11.5, 11), (x0 + x1) / 2
    d = (y0 + y1) / 2
    out = k * 0.5
    reach = k * sqrt(0.75)
    long = poly([(c - reach, y0), (x0, y0), (x0, y1), (x1, y1), (x1, d + reach)], 9)
    short = poly([(c + reach, y0), (x1, y0), (x1, d - reach)], 9)
    return [("primary", [p.line(long), p.line(short), p.line(arc((c, y0 - out), k, 150, 390)),
                         p.line(arc((x1 + out, d), k, 240, 480))])]


ALL = {f.__name__: f for f in (
    mark, newTab, menu, search, voice, close, undo, trash, back, forward, reload, share, find, copy, edit, paste,
    openElsewhere, favorite, favoriteFilled, reader, summarize, browseForMe, privateTab, shield, shieldOff,
    archive, settings, history, tabs, warning, translate, display, textSize, desktop,
    zoomOut, readLater, darkPage, extensions)}
