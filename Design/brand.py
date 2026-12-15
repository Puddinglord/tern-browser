"""Logo, empty-screen art and app icon, all from the drawing in mark.py."""
import geometry
import mark
from geometry import bounds, d, stroke

SLATE, SKY = "#4A6583", "#8FB0D0"     # the accent, light and dark
INK, SNOW = "#14202C", "#F4F8FB"      # the cap, and the bird on dark


def svg(w, h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n{body}\n</svg>\n'


def path(paths, fill, extra=""):
    return f'  <path fill="{fill}"{extra} d="{d(paths, 2)}"/>'


def fitted(w, h, size, parts, dx=0, dy=0):
    """Pieces of the bird placed so the whole bird is `size` wide and centered on a w by h canvas."""
    box = bounds([mark.banked(q) for q in (mark.bird(), mark.cap())])
    s = size / (box[2] - box[0])
    x, y = w / 2 - s * (box[0] + box[2]) / 2 + dx, h / 2 - s * (box[1] + box[3]) / 2 + dy
    return [mark.banked(q, s, x, y) for q in parts]


def logo(bird, cap):
    b, c = fitted(240, 240, 208, (mark.bird(), mark.cap()))
    return svg(240, 240, path([b], bird) + "\n" + path([c], cap))


def empty_flight(bird, cap, line, water):
    """A tern dips to touch the water and climbs away, the way terns fish."""
    w, h, sea = 320, 208, 168
    b, c = fitted(w, h, 108, (mark.bird(), mark.cap()), 84, -38)
    dive = [((34, 44), (58, 74), (78, sea - 8), (126, sea - 8)), ((126, sea - 8), (170, sea - 8), (192, 136), (207, 114))]
    blades = [(26, 104, sea + 1, 3), (150, 292, sea + 1, 3), (84, 170, sea + 14, 2.6), (112, 146, sea + 26, 2.2)]
    ripples = [stroke([*_flat(x0, x1, y)], t, start=0.3, end=0.3, run=(x1 - x0) * 0.5) for x0, x1, y, t in blades]
    return svg(w, h, "\n".join([path([stroke(dive, 3, start=0.25, end=0.6, run=150, pieces=6)], *line),
                                path(ripples, *water), path([b], bird), path([c], cap)]))


def _flat(x0, x1, y):
    return geometry.line((x0, y), (x1, y))


def images():
    """name: (light, dark)"""
    faint = lambda color, alpha: (color, f' fill-opacity="{alpha}"')
    return {
        "TernLogo": (logo(SLATE, INK), logo(SNOW, SKY)),
        "EmptyFlight": (empty_flight(SLATE, INK, faint(SLATE, 0.4), faint(SLATE, 0.28)),
                        empty_flight(SNOW, SKY, faint(SKY, 0.55), faint(SKY, 0.35))),
    }


def p3(hex_, alpha=1):
    r, g, b = (int(hex_[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{alpha:.5f}"


def sky(top, bottom):
    return {"linear-gradient": [p3(top), p3(bottom)],
            "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 1}}}


def layer(name, light, dark, tinted, shadow, translucency=None):
    """One Icon Composer group holding one glass layer."""
    return {
        "name": name,
        "layers": [{"name": name, "image-name": f"{name.lower()}.svg", "glass": True, "fill-specializations": [
            {"value": light}, {"appearance": "dark", "value": dark},
            {"appearance": "tinted", "value": {"solid": f"extended-gray:{tinted:.5f},1.00000"}}]}],
        "shadow": {"kind": "neutral", "opacity": shadow},
        "translucency": {"enabled": translucency is not None, "value": translucency or 0.5},
    }


def app_icon():
    """Three sheets of glass over a sky: the wings at the back, the body across it, the cap on top."""
    cap, body, wing = fitted(1024, 1024, 730, (mark.cap(), mark.body(), mark.wing()), -10, 10)
    document = {
        "fill-specializations": [
            {"value": sky("#A9C6E0", "#4A6A8B")},
            {"appearance": "dark", "value": sky("#2B3D50", "#0F171F")},
        ],
        "groups": [
            layer("Cap", {"solid": p3(INK)}, {"solid": p3("#6E97BF")}, 0.5, 0.25),
            layer("Body", {"solid": p3("#FFFFFF")}, {"solid": p3("#EEF4FA")}, 1, 0.45),
            layer("Wing", sky("#FFFFFF", "#D3E2F0"), sky("#E6EFF8", "#B4C8DC"), 0.92, 0.45, 0.25),
        ],
        "supported-platforms": {"squares": ["iOS"]},
    }
    return document, {f"{n}.svg": svg(1024, 1024, path([p], "#FFFFFF")) for n, p in (("cap", cap), ("body", body), ("wing", wing))}
