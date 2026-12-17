"""Logo, empty-screen art and app icon, all from the drawing in mark.py."""
import geometry
import mark
from geometry import bounds, d, dot, place, stroke, xf


def svg(w, h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n{body}\n</svg>\n'


def path(paths, fill, extra=""):
    return f'  <path fill="{fill}"{extra} d="{d(paths, 2)}"/>'


def fitted(w, h, size, dx=0, dy=0):
    parts = [mark.body(), mark.wing(), mark.far_wing()]
    x0, y0, x1, y1 = bounds(parts)
    s = size / (x1 - x0)
    transform = place((w - s * (x0 + x1)) / 2 + dx, (h - s * (y0 + y1)) / 2 + dy, sx=s)
    return [xf(q, transform) for q in parts]


def colors(dark):
    """Body, high wing and far wing."""
    return ("#FCFEFF", "#6DDDEC", "#70A1FF") if dark else ("#122D65", "#137CC7", "#24AABE")


def logo(dark):
    body, wing, far = fitted(240, 240, 214, -4)
    c = colors(dark)
    return svg(240, 240, "\n".join([path([far], c[2]), path([wing], c[1]), path([body], c[0])]))


def flight(dark):
    """The bird over a low sun, in parts that share one canvas so the app can move each by itself."""
    body, wing, far = fitted(320, 208, 162, -4, -20)
    c = colors(dark)
    sea = []
    for x, y, width in [(82, 155, 152), (148, 166, 102), (111, 177, 84), (148, 188, 26)]:
        wave = geometry.line((x, y), (x + width, y))
        sea.append(path([stroke(wave, 4, start=0.15, end=0.15, run=width / 2)], c[1], ' fill-opacity="0.55"'))
    return {"Sun": path([dot((191, 81), 58)], "#FFAA79" if dark else "#FFBB77"), "Sea": "\n".join(sea),
            "FarWing": path([far], c[2]), "Wing": path([wing], c[1]), "Body": path([body], c[0])}


def images():
    light, dark = flight(False), flight(True)
    scene = lambda parts: svg(320, 208, "\n".join(parts.values()))
    return {"TernLogo": (logo(False), logo(True)), "EmptyFlight": (scene(light), scene(dark)),
            **{f"Flight{name}": (svg(320, 208, light[name]), svg(320, 208, dark[name])) for name in light}}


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
    body, wing, far = fitted(1024, 1024, 795, 12, 14)
    document = {
        "fill-specializations": [
            {"value": sky("#147DE3", "#14268C")},
            {"appearance": "dark", "value": sky("#153768", "#070D2B")},
        ],
        "groups": [
            layer("Body", sky("#FFFFFF", "#ECFAFF"), sky("#FFFFFF", "#CFEAFF"), 1, 0.34),
            layer("Wing", sky("#B4FCFF", "#29C7F5"), sky("#88F3FF", "#269FEC"), 0.84, 0.22),
            layer("Far", sky("#319FFF", "#8EEDFF"), sky("#306FEE", "#64DCEC"), 0.68, 0.22),
        ],
        "supported-platforms": {"squares": ["iOS"]},
    }
    return document, {f"{n}.svg": svg(1024, 1024, path([p], "#FFFFFF"))
                      for n, p in (("body", body), ("wing", wing), ("far", far))}


def web_logo():
    """Independently addressable wings for the website and future motion work."""
    body, wing, far = fitted(240, 240, 234)
    layers = [path([p], color, f' id="{name}"') for p, name, color in [
        (far, "far-wing", "#19B3C9"), (wing, "wing", "#116DDD"), (body, "body", "#0B2446")]]
    flight = """  <style>
    @media (prefers-reduced-motion: no-preference) {
      #wing, #far-wing { transform-origin: 60% 46%; animation: soar 1s ease-in-out; }
      #far-wing { animation-delay: 80ms; }
      @keyframes soar { 36% { transform: rotate(-12deg) scaleY(.72); } }
    }
  </style>"""
    return svg(240, 240, "\n".join([flight, *layers]))
