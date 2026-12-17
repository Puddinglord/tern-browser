"""A banking tern, drawn as three overlapping sails. Units are on a 300 pt artboard."""
from geometry import soften, solid


def sail(start, *curves):
    path = []
    for a, b, end in curves:
        path.append((start, a, b, end))
        start = end
    return solid(soften(path, 6))


def wing():
    """The high wing sweeps out to the left."""
    return sail((0, 42),
                ((75, 21), (167, 43), (208, 115)),
                ((178, 127), (155, 144), (128, 158)),
                ((114, 104), (72, 64), (0, 42)))


def body():
    """A long forked tail, with a small curve at the crown and a fine bill."""
    return sail((4, 201),
                ((132, 196), (167, 66), (246, 86)),
                ((263, 90), (279, 79), (303, 75)),
                ((287, 91), (264, 102), (253, 115)),
                ((208, 176), (149, 177), (55, 257)),
                ((71, 229), (90, 209), (110, 192)),
                ((82, 205), (40, 210), (4, 201)))


def far_wing():
    return sail((147, 162),
                ((179, 128), (195, 119), (226, 107)),
                ((245, 138), (246, 208), (208, 272)),
                ((215, 201), (188, 172), (147, 162)))
