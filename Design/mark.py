"""The Tern mark: matched wings, a forked body, and the black cap.

Drawn heading straight up around (0, 0), then banked. Only the right half is drawn; the left is
its mirror, so the two sides always match. Every other piece of brand art (app icon, logo,
symbol, empty screen) is made from this one drawing.
"""
from geometry import meet, place, soften, solid, sub, xf

BANK = 45  # degrees clockwise from straight up
TIP, NAPE, HEAD = -136, -48, 17

# The right half, from the top down.
BILL = [((0, TIP), (2, TIP + 9), (4.5, TIP + 21), (9, TIP + 33)),
        ((9, TIP + 33), (13, TIP + 42), (HEAD, TIP + 50), (HEAD, TIP + 66))]
CAP_BACK = ((HEAD, TIP + 66), (HEAD, NAPE - 9), (9, NAPE), (0, NAPE))
LEAD = ((0, -64), (64, -80), (131, -38), (146, 58))
TRAIL = ((146, 58), (117, 14), (66, -14), (0, 10))
CHEST = ((HEAD, TIP + 66), (HEAD + 1, -52), (20, -40), (20, -20))
BELLY = ((20, -20), (20, 16), (13, 34), (15, 62))
TAIL = [((15, 62), (17, 90), (28, 118), (40, 142)), ((40, 142), (20, 122), (7, 94), (0, 62))]


def _tips(v):
    """How far to round each corner: fine on the bill, wing tips and tail, softer elsewhere."""
    return 3 if abs(v[0]) > 60 or v[1] > 90 or v[1] < -120 else 6


def _both(right, tips=_tips):
    """Closes a right half with its mirror."""
    return solid(soften(right + [tuple((-p[0], p[1]) for p in reversed(c)) for c in reversed(right)], tips))


def cap():
    return _both([*BILL, CAP_BACK])


def bird(gap=None):
    """Wings and body as one outline, with the cap drawn on top in a second color.

    With a gap, the outline gets a notch around the cap instead, for one-color use.
    """
    t, b = meet(TRAIL, BELLY)
    low = [sub(TRAIL, 0, t), sub(BELLY, b, 1), *TAIL]
    if gap is None:
        # The head starts under the cap, so no edge shows around it.
        c, e = meet(CHEST, LEAD)
        top = [((0, -95), (8, -95), (HEAD - 1, -86), CHEST[0]), sub(CHEST, 0, c)]
    else:
        edge = ((0, NAPE + gap), (9 + gap * 0.8, NAPE + gap), (HEAD + gap, NAPE - 9 + gap * 0.3), (HEAD + gap, -86))
        c, e = meet(edge, LEAD)
        top = [sub(edge, 0, c)]
    return _both([*top, sub(LEAD, e, 1), *low], lambda v: 12 if v[1] > -30 and abs(v[0]) < 60 and v[1] < 30 else _tips(v))


def wing():
    """Both wings on their own, for artwork with depth. The body covers their middle."""
    return _both([LEAD, TRAIL])


def body():
    """Head, body and forked tail on their own, to lie over the wings."""
    return _both([*BILL, CHEST, BELLY, *TAIL])


def banked(path, scale=1.0, dx=0, dy=0, rot=BANK):
    return xf(path, place(dx, dy, rot, scale))
