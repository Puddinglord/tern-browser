// Draw once at display resolution. The same coastline at different hours illustrates the demo articles.
function paintCoast(canvas, hour = "morning") {
  const hero = hour === "morning";
  const w = hero ? canvas.clientWidth : 360,
    h = hero ? canvas.clientHeight : 346;
  const density = hero ? Math.min(devicePixelRatio, 2) : 2;
  canvas.width = w * density;
  canvas.height = h * density;
  const pen = canvas.getContext("2d");
  pen.scale(density, density);
  let seed = 761;
  const random = () => (seed = Math.imul(seed, 16807) >>> 0) / 4294967296;
  const horizon = Math.round(h * (hero ? 0.764 : 0.69));
  const sun = w * (hero ? 0.523 : hour === "evening" ? 0.31 : 0.68);
  const scale = hero ? Math.min(h / 900, w / 1000) : 0.6;

  function wash(start, end, colors) {
    const grad = pen.createLinearGradient(0, start, 0, end);
    colors.forEach((color, index) => grad.addColorStop(index / (colors.length - 1), color));
    pen.fillStyle = grad;
    pen.fillRect(0, start, w, end - start);
  }
  function shape(fill, points) {
    pen.fillStyle = fill;
    pen.beginPath();
    points.forEach(([x, y]) => pen.lineTo(x, y));
    pen.closePath();
    pen.fill();
  }
  function oval(color, x, y, a, b = a) {
    pen.beginPath();
    pen.ellipse(x, y, a, b, 0, 0, 7);
    pen.fillStyle = color;
    pen.fill();
  }

  const colors = {
    morning: ["#acdafa", "#d2edff", "#e8f7ff", "#fff3d9"],
    afternoon: ["#78bede", "#b3e3e2", "#ffe5ba", "#ffa87f"],
    evening: ["#adbeed", "#ffc4a8", "#ff9362"],
    winter: ["#b5c8e5", "#e4d9f9", "#ffeedb"],
  };
  wash(0, horizon + 1, colors[hour]);
  const radius = (hero ? 56 : 68) * scale;
  const y = horizon - radius * (hero ? 1.48 : 1.54);
  const glow = pen.createRadialGradient(sun, y, radius, sun, y, radius * 4);
  glow.addColorStop(0, "#ffdd9fc4");
  glow.addColorStop(1, "#ffdfaf00");
  oval(glow, sun, y, radius * 4);
  oval(hero ? "#ffffec" : "#fff3d7", sun, y, radius);

  // Low ribbons of morning cloud.
  for (let i = 0; i < 36; i++) {
    const x = random() * w,
      base = horizon * (0.46 + random() * 0.51);
    const width = (25 + random() * 116) * scale;
    for (let j = 0; j < 6; j++) {
      oval(
        "#fffffa32",
        x + (random() - 0.5) * width * 2,
        base - random() * width * 0.06,
        width * (0.22 + random() * 0.52),
        width * (0.015 + random() * 0.04),
      );
    }
  }

  wash(horizon, h, hero ? ["#f8e8c8", "#87c6d9", "#408fb7", "#1c598e"] : ["#ffd7a3", "#4ea5ba", "#115477"]);
  for (let i = 0; i < w * 1.7; i++) {
    const p = random(),
      x = random() * w;
    oval(
      random() > 0.4 ? "#fff4d73d" : "#06335722",
      x,
      horizon + p * (h - horizon),
      2 + random() * 42 * scale,
      0.25 + p * 0.58,
    );
  }
  for (let i = 0; i < 410; i++) {
    const p = random();
    oval(
      "#fffbd888",
      sun + (random() + random() - 1) * (28 + 80 * p) * scale,
      horizon + p * (h - horizon),
      random() * 18 * scale,
      0.3 + p * 0.7,
    );
  }

  // Successive headlands with fractal edges and a broken reflection.
  function ridge(side, reach, height, depth, fill, trees = 0) {
    const length = w * reach,
      base = horizon + depth * (h - horizon);
    const phase = random() * 10;
    const edge = [];
    const direction = side > 0 ? 0 : w;
    for (let x = 0; x <= length; x++) {
      const u = x / length;
      let profile = 0.84;
      for (let n = 1; n < 180; n *= 2) {
        profile += (Math.sin(phase * n + 8 * u * n) * 0.235) / n ** 0.82;
      }
      const top = base - height * (1 - u) ** 0.72 * profile;
      const px = direction + side * x;
      edge.push([px, top]);
      if (trees && random() < 0.35) {
        const size = (1 - u) * trees * (0.16 + random());
        for (let branch = 0; branch < 4; branch++) {
          const radius = size * (0.065 + 0.034 * branch);
          const by = top - size * (0.61 - 0.23 * branch);
          shape(fill, [
            [px - radius, by],
            [px, by - size * 0.44],
            [px + radius, by],
          ]);
        }
      }
      if (random() < 0.24) {
        pen.globalAlpha = 0.27;
        oval(fill, px, base + random() * (base - top) * 0.32, random() * 23 * scale, 0.9);
        pen.globalAlpha = 1;
      }
    }
    shape(fill, [...edge, [direction + side * length, base], [direction, base]]);
  }
  const hills = hero
    ? ["#b1c8d9", "#7baac5", "#4785a8", "#205a84", "#123e63", "#0b2544"]
    : ["#9f94a4", "#757894", "#385e78", "#1a485c", "#103443", "#0d2a36"];
  const rise = Math.min(h * 0.29, w * 0.22);
  ridge(-1, 0.495, rise * 0.91, 0.025, hills[0]);
  ridge(1, 0.49, rise * 0.31, 0.04, hills[0]);
  ridge(1, 0.39, rise * 0.3, 0.12, hills[1]);
  ridge(-1, 0.39, rise * 1.19, 0.16, hills[1]);
  ridge(1, 0.29, rise * 0.4, 0.24, hills[2], 11 * scale);
  ridge(-1, 0.32, rise * 1.11, 0.3, hills[2], 19 * scale);
  ridge(1, 0.224, rise * 0.66, 0.45, hills[3], 27 * scale);
  ridge(-1, 0.234, rise * 0.85, 0.59, hills[3], 41 * scale);
  ridge(1, 0.145, rise * 0.78, 0.78, hills[4], 53 * scale);
  ridge(-1, 0.168, rise * 1.04, 0.9, hills[4], 58 * scale);
  ridge(1, 0.28, rise * 0.49, 1.08, hills[5], 63 * scale);
  ridge(-1, 0.31, rise * 0.51, 1.09, hills[5], 78 * scale);

  function boat(x, y, s) {
    pen.save();
    pen.translate(x, y);
    pen.scale(s, s);
    oval("#1e567472", -4, 3, 30, 1.4);
    shape("#19344c", [
      [-21, -4],
      [21, -4],
      [12, 1],
      [-15, 1],
    ]);
    shape("#fffcf0", [
      [-3, -7],
      [-3, -57],
      [-21, -7],
    ]);
    shape("#fff1c9", [
      [0, -7],
      [0, -46],
      [15, -7],
    ]);
    pen.restore();
  }
  boat(w * (hero ? 0.415 : 0.48), horizon + (h - horizon) * 0.46, scale * 0.76);
  if (hero) boat(w * 0.49, horizon + (h - horizon) * 0.24, scale * 0.33);

  // Fine paper texture keeps the broad bands of color from looking flat.
  const tile = document.createElement("canvas");
  tile.width = tile.height = 128;
  const grain = tile.getContext("2d");
  const pixels = grain.createImageData(128, 128);
  for (let i = 0; i < pixels.data.length; i += 4) {
    pixels.data.fill(random() > 0.5 ? 255 : 0, i, i + 3);
    pixels.data[i + 3] = random() * 13;
  }
  grain.putImageData(pixels, 0, 0);
  pen.fillStyle = pen.createPattern(tile, "repeat");
  pen.fillRect(0, 0, w, h);
}

const coast = document.querySelector("#coast");
new ResizeObserver(() => paintCoast(coast)).observe(coast);
