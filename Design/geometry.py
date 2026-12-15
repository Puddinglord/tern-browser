"""Small vector kit for Tern's artwork. Standard library only.

Coordinates are y-down. A cubic is a tuple of four points, a path is a list of cubics.
Outlines built here have the same number of segments at every weight, which is what lets
Xcode interpolate between the Ultralight, Regular and Black drawings of a symbol.
"""
from math import atan2, ceil, cos, degrees, hypot, pi, radians, sin, tan

# ---- points and cubics


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def point(c, t):
    u = 1 - t
    k = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
    return (sum(k[i] * c[i][0] for i in range(4)), sum(k[i] * c[i][1] for i in range(4)))


def deriv(c, t):
    u = 1 - t
    k = (3 * u * u, 6 * u * t, 3 * t * t)
    return tuple(sum(k[i] * (c[i + 1][a] - c[i][a]) for i in range(3)) for a in (0, 1))


def split(c, t):
    a, b, d = lerp(c[0], c[1], t), lerp(c[1], c[2], t), lerp(c[2], c[3], t)
    e, f = lerp(a, b, t), lerp(b, d, t)
    m = lerp(e, f, t)
    return (c[0], a, e, m), (m, f, d, c[3])


def sub(c, t0, t1):
    """The part of a cubic between two parameters."""
    _, right = split(c, t0)
    return split(right, (t1 - t0) / (1 - t0))[0] if t0 < 1 else right


def rev(path):
    return [(c[3], c[2], c[1], c[0]) for c in reversed(path)]


def line(p, q):
    return [(p, lerp(p, q, 1 / 3), lerp(p, q, 2 / 3), q)]


def quad(p, c, q):
    return [(p, lerp(p, c, 2 / 3), lerp(q, c, 2 / 3), q)]


def sweep(p, q, bulge):
    """A wing: a line from p to q bowed sideways by `bulge` (left of travel is positive)."""
    dx, dy = q[0] - p[0], q[1] - p[1]
    n = hypot(dx, dy)
    m = lerp(p, q, 0.5)
    return quad(p, (m[0] + dy / n * bulge * 2, m[1] - dx / n * bulge * 2), q)


def arc(center, r, a0, a1, step=45):
    """Circular arc, angles in degrees, clockwise on screen when a1 > a0."""
    n = max(1, ceil(abs(a1 - a0) / step - 1e-6))
    out = []
    for i in range(n):
        s, e = radians(a0 + (a1 - a0) * i / n), radians(a0 + (a1 - a0) * (i + 1) / n)
        k = 4 / 3 * tan((e - s) / 4) * r
        p = (center[0] + r * cos(s), center[1] + r * sin(s))
        q = (center[0] + r * cos(e), center[1] + r * sin(e))
        out.append((p, (p[0] - k * sin(s), p[1] + k * cos(s)), (q[0] + k * sin(e), q[1] - k * cos(e)), q))
    return out


def corner(a, v, b, r):
    """Tangent arc that rounds the corner at v between edges a-v and v-b."""
    ua, ub = atan2(a[1] - v[1], a[0] - v[0]), atan2(b[1] - v[1], b[0] - v[0])
    ang = abs((ub - ua + pi) % (2 * pi) - pi)
    turn = pi - ang
    d = r / tan(ang / 2)
    p = (v[0] + d * cos(ua), v[1] + d * sin(ua))
    q = (v[0] + d * cos(ub), v[1] + d * sin(ub))
    k = 4 / 3 * tan(turn / 4) * r
    return (p, (p[0] - k * cos(ua), p[1] - k * sin(ua)), (q[0] - k * cos(ub), q[1] - k * sin(ub)), q)


def poly(points, r=0, closed=False):
    """Straight edges with rounded corners. `r` is one radius or one per point."""
    n = len(points)
    rs = r if isinstance(r, (list, tuple)) else [r] * n
    if closed:
        arcs = [corner(points[i - 1], points[i], points[(i + 1) % n], rs[i]) for i in range(n)]
        out = []
        for i, c in enumerate(arcs):
            out += [c] + line(c[3], arcs[(i + 1) % n][0])
        return out
    out, at = [], points[0]
    for i in range(1, n - 1):
        c = corner(points[i - 1], points[i], points[i + 1], rs[i])
        out += line(at, c[0]) + [c]
        at = c[3]
    return out + line(at, points[-1])


def rect(x0, y0, x1, y1, r):
    """Closed rounded rectangle, starting halfway along the bottom edge."""
    m = (x0 + x1) / 2
    return poly([(m, y1), (x0, y1), (x0, y0), (x1, y0), (x1, y1), (m, y1)], r)


def polar(center, r, deg):
    return (center[0] + r * cos(radians(deg)), center[1] + r * sin(radians(deg)))


# ---- transforms and measuring


def xf(path, f):
    return [tuple(f(p) for p in c) for c in path]


def place(dx=0, dy=0, rot=0, sx=1, sy=None):
    sy = sx if sy is None else sy
    c, s = cos(radians(rot)), sin(radians(rot))
    return lambda p: (dx + p[0] * sx * c - p[1] * sy * s, dy + p[0] * sx * s + p[1] * sy * c)


def mirror(path):
    return rev(xf(path, lambda p: (-p[0], p[1])))


def area(path):
    pts = [point(c, t / 4) for c in path for t in range(4)]
    return sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(pts, pts[1:] + pts[:1])) / 2


def solid(path):
    return path if area(path) > 0 else rev(path)


def hole(path):
    return path if area(path) < 0 else rev(path)


def bounds(paths):
    pts = [point(c, t / 12) for p in paths for c in p for t in range(13)]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def meet(a, b):
    """Parameters where cubic a first crosses cubic b."""
    def box(c):
        return min(p[0] for p in c), min(p[1] for p in c), max(p[0] for p in c), max(p[1] for p in c)

    def go(c, d, s0, s1, t0, t1, depth):
        p, q = box(c), box(d)
        if p[0] > q[2] or q[0] > p[2] or p[1] > q[3] or q[1] > p[3]:
            return None
        if depth == 0:
            return (s0 + s1) / 2, (t0 + t1) / 2
        (c0, c1), (d0, d1) = split(c, 0.5), split(d, 0.5)
        sm, tm = (s0 + s1) / 2, (t0 + t1) / 2
        for cc, sa, sb in ((c0, s0, sm), (c1, sm, s1)):
            for dd, ta, tb in ((d0, t0, tm), (d1, tm, t1)):
                hit = go(cc, dd, sa, sb, ta, tb, depth - 1)
                if hit:
                    return hit
        return None

    hit = go(a, b, 0, 1, 0, 1, 26)
    if not hit:
        raise ValueError("curves do not cross")
    return hit


def soften(path, size):
    """Closed path with its sharp corners rounded. `size` is how far back each corner is cut,
    as a number or a function of the corner's position."""
    n = len(path)

    def sharp(i):
        a, b = deriv(path[i - 1], 0.9999), deriv(path[i], 0.0001)
        return abs((atan2(b[1], b[0]) - atan2(a[1], a[0]) + pi) % (2 * pi) - pi) > 0.2

    def back(c, d, end):
        length = sum(hypot(*[u - v for u, v in zip(point(c, i / 40), point(c, (i + 1) / 40))]) for i in range(40))
        d, run, steps = min(d, length * 0.45), 0, 400
        for i in range(steps):
            t0, t1 = i / steps, (i + 1) / steps
            if end:
                t0, t1 = 1 - t0, 1 - t1
            p, q = point(c, t0), point(c, t1)
            run += hypot(p[0] - q[0], p[1] - q[1])
            if run >= d:
                return t1
        return 0.5

    marks = [sharp(i) for i in range(n)]
    out = []
    for i, c in enumerate(path):
        cut = size if callable(size) else (lambda _: size)
        t0 = back(c, cut(c[0]), False) if marks[i] else 0
        t1 = back(c, cut(c[3]), True) if marks[(i + 1) % n] else 1
        out.append(sub(c, t0, t1))
    done = []
    for i in range(n):
        if marks[i]:
            p, v, q = out[i - 1][3], path[i][0], out[i][0]
            done.append((p, lerp(p, v, 0.62), lerp(q, v, 0.62), q))
        done.append(out[i])
    return done


# ---- strokes


def stroke(center, w, start=1.0, end=1.0, run=None, pieces=3):
    """Outline of an open centre line with round ends.

    `start` and `end` are how wide each tip is compared with the full weight. Below 1 the line
    tapers like a wing tip over the last `run` units (by default, 75% of the line's length).
    """
    segs = [sub(c, i / pieces, (i + 1) / pieces) for c in center for i in range(pieces)]
    lens = [sum(hypot(*deriv(c, (i + 0.5) / 8)) for i in range(8)) / 8 for c in segs]
    total = sum(lens)
    run = min(run or total * 0.75, total)

    def ease(s, tip):
        x = min(1, max(0, s / run))
        return tip + (1 - tip) * (1 - (1 - x) ** 1.35)

    def half(s):
        return w / 2 * ease(s, start) * ease(total - s, end)

    sides = ([], [])
    s0 = 0
    for c, n in zip(segs, lens):
        for k, side in enumerate((1, -1)):
            def off(t):
                d = deriv(c, t)
                m = hypot(*d) or 1e-9
                h = half(s0 + n * t) * side
                p = point(c, t)
                return (p[0] + d[1] / m * h, p[1] - d[0] / m * h)
            e = 1e-3
            a, b = off(0), off(1)
            da = [(q - p) / e for p, q in zip(off(0), off(e))]
            db = [(q - p) / e for p, q in zip(off(1 - e), off(1))]
            sides[k].append((a, (a[0] + da[0] / 3, a[1] + da[1] / 3), (b[0] - db[0] / 3, b[1] - db[1] / 3), b))
        s0 += n

    def joined(side, sign):
        """Join consecutive pieces: a round join outside a corner, a straight one inside."""
        out = []
        for i, c in enumerate(side):
            if i:
                d0, d1 = deriv(segs[i - 1], 1), deriv(segs[i], 0)
                turn = atan2(d0[0] * d1[1] - d0[1] * d1[0], d0[0] * d1[0] + d0[1] * d1[1])
                if abs(turn) > 0.1:
                    p, v, q = side[i - 1][3], segs[i][0], c[0]
                    if turn * sign > 0:
                        a0 = degrees(atan2(p[1] - v[1], p[0] - v[0]))
                        out += arc(v, hypot(p[0] - v[0], p[1] - v[1]), a0, a0 + degrees(turn), 180)
                    else:
                        out += line(p, v) + line(v, q)
                c = (out[-1][3],) + c[1:]
            out.append(c)
        return out

    sides = joined(sides[0], 1), joined(sides[1], -1)

    def cap(p, q, d, u, v):
        """Round end from p to q, bulging along d and leaving the sides along u and v."""
        def unit(a):
            m = hypot(*a) or 1
            return a[0] / m, a[1] / m
        d, u, v = unit(d), unit(u), unit(v)
        c, r = lerp(p, q, 0.5), hypot(p[0] - q[0], p[1] - q[1]) / 2
        tip = (c[0] + d[0] * r * 0.96, c[1] + d[1] * r * 0.96)
        k = 0.5523 * r
        side = ((q[0] - p[0]) / 2 * 0.5523, (q[1] - p[1]) / 2 * 0.5523)
        return [(p, (p[0] + u[0] * k, p[1] + u[1] * k), (tip[0] - side[0], tip[1] - side[1]), tip),
                (tip, (tip[0] + side[0], tip[1] + side[1]), (q[0] + v[0] * k, q[1] + v[1] * k), q)]

    left, right = sides[0], rev(sides[1])
    d1, d0 = deriv(segs[-1], 1), deriv(segs[0], 0)
    back = (-d0[0], -d0[1])
    out = left + cap(left[-1][3], right[0][0], d1, deriv(left[-1], 1), [-x for x in deriv(right[0], 0)])
    out += right + cap(right[-1][3], left[0][0], back, deriv(right[-1], 1), [-x for x in deriv(left[0], 0)])
    return out


def dot(center, r):
    return solid(arc(center, r, 0, 360, 90))


def sparkle(center, rx, ry=None, pinch=0.16):
    """Four-point star made of four swept blades."""
    ry = ry or rx
    pts = [(0, -ry), (rx, 0), (0, ry), (-rx, 0)]
    out = []
    for p, q in zip(pts, pts[1:] + pts[:1]):
        out.append((p, (p[0] * 0.42 + q[0] * pinch * 0.4, p[1] * 0.42 + q[1] * pinch * 0.4),
                    (q[0] * 0.42 + p[0] * pinch * 0.4, q[1] * 0.42 + p[1] * pinch * 0.4), q))
    return solid(xf(soften(out, min(rx, ry) * 0.09), place(*center)))


# ---- SVG


def d(paths, n=3):
    def f(v):
        s = f"{v:.{n}f}".rstrip("0").rstrip(".")
        return "0" if s in ("-0", "") else s
    out = []
    for p in paths:
        out.append(f"M{f(p[0][0][0])} {f(p[0][0][1])}")
        out += ["C" + " ".join(f"{f(q[0])} {f(q[1])}" for q in c[1:]) for c in p]
        out.append("Z")
    return "".join(out)
