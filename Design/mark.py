"""The Tern mark: three blades. One swept wing, a forked body, and the black cap.

Drawn heading straight up around (0, 0), then banked. Every other piece of brand art
(app icon, logo, symbol, empty screen) is made from this one drawing.
"""
from geometry import meet, place, soften, solid, sub, xf

BANK = 34  # degrees clockwise from straight up
TIP, TAIL, NAPE, HEAD = -139, 112, -42, 19

LEAD_L = ((-126, 58), (-116, -20), (-62, -63), (0, -63))
LEAD_R = ((0, -63), (50, -63), (94, -42), (116, 8))
TRAIL_R = ((116, 8), (92, -22), (54, -30), (4, 0))
TRAIL_L = ((-4, 2), (-58, -22), (-102, 8), (-126, 58))
SIDE_R = ((19, -44), (17, -20), (14, -4), (13, 14))
SIDE_L = ((-13, 14), (-14, -4), (-17, -20), (-19, -44))
TAIL_PATH = [((13, 14), (11, 44), (20, 74), (40, 102)), ((40, 102), (21, 91), (7, 76), (0, 54)),
             ((0, 54), (-6, 78), (-17, 98), (-35, TAIL)), ((-35, TAIL), (-20, 78), (-12, 44), (-13, 14))]


def _tips(v):
    """How far to round each corner: fine wing tips, generous joins where wing meets body."""
    if abs(v[0]) > 100 or v[1] > 90:
        return 3.2
    if abs(v[0]) < 1:
        return 5
    return 20 if v[1] > -30 else 15


def _mirror(c):
    return tuple((-p[0], p[1]) for p in reversed(c))


def cap(hw=HEAD, nape=NAPE):
    right = [((0, TIP), (2, -126), (4, -114), (7, -104)), ((7, -104), (14, -101), (hw, -94), (hw, -82)),
             ((hw, -82), (hw, -69), (hw * 0.6, -60), (0, nape))]
    left = [_mirror(c) for c in reversed(right)]
    return solid(soften(right + left, lambda v: 3 if v[1] < -110 or v[1] > -70 else 5))


def bird(gap=None, hw=HEAD):
    """Wing and body as one outline, with the cap drawn on top in a second color.

    With a gap, the outline gets a notch around the cap instead, for one-color use.
    """
    tr, sr = meet(TRAIL_R, SIDE_R)
    sl, tl = meet(SIDE_L, TRAIL_L)
    low = [sub(TRAIL_R, 0, tr), sub(SIDE_R, sr, 1), *TAIL_PATH, sub(SIDE_L, 0, sl), sub(TRAIL_L, tl, 1)]
    if gap is None:
        # Neck and cheeks flare out of the wing to hold the cap.
        edge = ((hw - 0.5, -84), (hw + 1, -70), (19, -63), (44, -50))
        a, b = meet(LEAD_L, _mirror(edge))
        c, e = meet(edge, LEAD_R)
        top = [sub(_mirror(edge), b, 1), ((0.5 - hw, -84), (-hw, -100), (hw, -100), (hw - 0.5, -84)), sub(edge, 0, c)]
    else:
        edge = ((0, NAPE + gap * 1.35), (hw * 0.6 + gap * 0.6, -60 + gap), (hw + gap, -70 + gap * 0.5), (hw + gap, -84))
        a, b = meet(LEAD_L, _mirror(edge))
        c, e = meet(edge, LEAD_R)
        top = [sub(_mirror(edge), b, 1), sub(edge, 0, c)]
    return solid(soften([sub(LEAD_L, 0, a), *top, sub(LEAD_R, e, 1), *low], _tips))


def wing():
    """The single swept wing on its own, for artwork with depth. The body covers its middle."""
    middle = (TRAIL_R[3], (0, 2), (0, 2), TRAIL_L[0])
    return solid(soften([LEAD_L, LEAD_R, TRAIL_R, middle, TRAIL_L], lambda v: 3.2 if abs(v[0]) > 100 else 0.5))


def body(hw=HEAD):
    """Head, body and forked tail on their own, to lie over the wing."""
    side = [((hw - 0.5, -84), (hw + 1, -66), (21, -60), (19, -40)), ((19, -40), (17, -20), (14, -4), (13, 14))]
    crown = ((0.5 - hw, -84), (-hw, -100), (hw, -100), (hw - 0.5, -84))
    return solid(soften([crown, *side, *TAIL_PATH, *(_mirror(c) for c in reversed(side))], 3.2))


def banked(path, scale=1.0, dx=0, dy=0, rot=BANK):
    return xf(path, place(dx, dy, rot, scale))
