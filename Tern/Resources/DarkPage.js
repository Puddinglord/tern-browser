// Darkens the light parts of a page, one element at a time, so photos and parts that are already dark
// stay as they were designed. Returns true when the page itself was light.
const root = document.documentElement;
const sheet = text => { const made = new CSSStyleSheet(); made.replaceSync(text); return made; };
const state = globalThis.ternDark ??= {
  edits: new WeakMap(), surfaces: new WeakSet(), drawings: new Map(), observer: null,
  // Shapes a page draws before or after an element can only be reached from a style sheet.
  shapes: sheet(["before", "after"].map(side => `[style*="--tern-${side}"]::${side} { background-color: var(--tern-${side}) !important }`).join("\n")),
  still: sheet("*, *::before, *::after { transition: none !important }"),
};
const adopt = (made, isOn) => {
  document.adoptedStyleSheets = [...document.adoptedStyleSheets.filter(other => other !== made), ...(isOn ? [made] : [])];
};

// MARK: Colors

const canvas = new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true });
const known = new Map();
/// Any CSS color as hue, saturation, lightness and alpha, or null when it can hardly be seen.
const color = text => {
  if (!text || text === "none" || text.startsWith("url")) return null;
  if (known.has(text)) return known.get(text);
  canvas.clearRect(0, 0, 1, 1);
  canvas.fillStyle = "transparent";
  canvas.fillStyle = text;
  canvas.fillRect(0, 0, 1, 1);
  const [r, g, b, a] = [...canvas.getImageData(0, 0, 1, 1).data].map(value => value / 255);
  const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min, l = (max + min) / 2;
  const s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1));
  const h = d === 0 ? 0 : max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  const result = a > 0.04 ? { h: h * 60, s, l, a } : null;
  known.set(text, result);
  return result;
};
/// The same color at another lightness, only as colorful as it looked before.
const at = (c, l, strength = 1) => {
  const chroma = c.s * (1 - Math.abs(2 * c.l - 1)) * strength;
  const s = Math.min(chroma / Math.max(1 - Math.abs(2 * l - 1), 0.01), c.s, 0.9);
  return `hsl(${c.h.toFixed(0)} ${(s * 100).toFixed(0)}% ${(l * 100).toFixed(0)}% / ${c.a.toFixed(2)})`;
};
// Bright buttons and badges keep their color. Only pale surfaces turn.
const isPale = c => c && (c.l > 0.88 || (c.l > 0.55 && c.s < 0.35));
const darker = c => at(c, 0.09 + (1 - c.l) * 0.5, 0.6);
const lighter = c => at(c, Math.max(0.93 - c.l * 0.6, 0.66), 1.2);

// MARK: Edits

const edit = (element, name, value) => {
  if (!element.style) return;
  const edits = state.edits.get(element) ?? new Map();
  const before = edits.get(name) ?? { value: element.style.getPropertyValue(name), priority: element.style.getPropertyPriority(name) };
  element.style.setProperty(name, value, "important");
  edits.set(name, { ...before, written: element.style.getPropertyValue(name) });
  state.edits.set(element, edits);
};
/// Puts an element back, except where the page has since changed it itself.
const restore = element => {
  for (const [name, { value, priority, written }] of state.edits.get(element) ?? []) {
    if (element.style.getPropertyValue(name) === written) element.style.setProperty(name, value, priority);
  }
  state.edits.delete(element);
  state.surfaces.delete(element);
};
const lostEdits = element => [...state.edits.get(element) ?? []].some(([name, { written }]) => element.style.getPropertyValue(name) !== written);

const skipped = new Set(["SCRIPT", "STYLE", "LINK", "META", "TITLE", "HEAD", "BR", "VIDEO", "CANVAS", "IFRAME", "SOURCE"]);
const collect = (top, found) => {
  if (top.nodeType === 1 && !skipped.has(top.tagName)) found.push(top);
  const walker = document.createTreeWalker(top, NodeFilter.SHOW_ELEMENT,
    node => skipped.has(node.tagName) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT);
  while (walker.nextNode() && found.length < 9000) {
    found.push(walker.currentNode);
    if (walker.currentNode.shadowRoot) collect(walker.currentNode.shadowRoot, found);
  }
  return found;
};

if (!enabled) {
  state.observer?.disconnect();
  document.removeEventListener("load", state.onStyles, true);
  collect(root, []).forEach(restore);
  adopt(state.shapes, false);
  globalThis.ternDark = undefined;
  return false;
}
if (document.readyState === "loading") {
  await new Promise(done => document.addEventListener("DOMContentLoaded", done, { once: true }));
}

/// Whether an SVG has dark strokes or fills that would vanish on a dark page. Logos drawn only in
/// bright colors are left alone. One that can't be read is taken to be dark, which most are.
const isDarkDrawing = source => {
  if (!state.drawings.has(source)) {
    state.drawings.set(source, (async () => {
      try {
        const text = await (await fetch(source)).text();
        const paints = text.match(/#[0-9a-f]{3,8}\b|rgba?\([^)]+\)|\b(black|currentColor)\b/gi) ?? [];
        return !paints.length || paints.some(paint => { const c = color(paint === "currentColor" ? "black" : paint); return c && c.l < 0.4 && c.s < 0.5; });
      } catch { return true; }
    })());
  }
  return state.drawings.get(source);
};

const darken = tops => {
  const elements = [...new Set(tops.flatMap(top => collect(top, [])))];
  const edits = [], surfaces = [], drawings = [], answers = new Map();

  /// Whether an element's text and lines sit on a surface that is, or was, pale.
  const sitsOnPale = element => {
    if (!element) return !/dark/.test(getComputedStyle(root).colorScheme);
    if (state.surfaces.has(element)) return true;
    if (answers.has(element)) return answers.get(element);
    const style = getComputedStyle(element), background = color(style.backgroundColor);
    const isPicture = /url\(/.test(style.backgroundImage) && element.offsetWidth > 64;
    const answer = isPicture ? false
      : background?.a > 0.5 ? isPale(background)
      : sitsOnPale(element.parentElement ?? element.getRootNode().host);
    answers.set(element, answer);
    return answer;
  };
  // Text laid over a photo was chosen to suit the photo.
  const photos = [...document.querySelectorAll("img, video, canvas")]
    .map(element => ({ element, box: element.getBoundingClientRect() })).filter(({ box }) => box.width > 180 && box.height > 120);
  const isOverPhoto = element => {
    if (![...element.childNodes].some(node => node.nodeType === 3 && node.nodeValue.trim())) return false;
    const box = element.getBoundingClientRect(), x = box.left + box.width / 2, y = box.top + box.height / 2;
    const beneath = photos.filter(({ box }) => x > box.left && x < box.right && y > box.top && y < box.bottom);
    if (!beneath.length) return false;
    // A panel floating above the photo has a surface of its own.
    let surface = element;
    while (surface && !(color(getComputedStyle(surface).backgroundColor)?.a > 0.5)) surface = surface.parentElement;
    return beneath.some(photo => !surface || surface.contains(photo.element));
  };

  // Read everything first and write afterwards, which keeps long pages quick.
  for (const element of elements) {
    const style = getComputedStyle(element);
    const background = color(style.backgroundColor), image = style.backgroundImage;
    const isOnPale = sitsOnPale(element), isParentOnPale = sitsOnPale(element.parentElement ?? element.getRootNode().host);

    for (const side of ["before", "after"]) {
      const shape = getComputedStyle(element, `::${side}`);
      const fill = shape.content === "none" ? null : color(shape.backgroundColor);
      if (!fill || !isOnPale) continue;
      const isThin = Math.min(parseFloat(shape.width), parseFloat(shape.height)) <= 5;
      if (isThin ? fill.l < 0.5 : isPale(fill)) edits.push([element, `--tern-${side}`, isThin ? lighter(fill) : darker(fill)]);
    }
    // Very thin shapes are drawings, such as the lines of a menu button.
    if (background && element.offsetWidth > 0 && Math.min(element.offsetWidth, element.offsetHeight) <= 5) {
      if (isParentOnPale) edits.push([element, "background-color", background.l < 0.5 ? lighter(background) : at(background, 0.24)]);
      continue;
    }
    if (isPale(background)) {
      surfaces.push(element);
      edits.push([element, "background-color", darker(background)]);
    }
    if (/gradient/.test(image) && !/url\(/.test(image) && isOnPale) {
      const turned = image.replace(/(?:rgba?|hsla?|oklch|oklab|lab|lch|color)\([^)]+\)/g, part => { const c = color(part); return isPale(c) ? darker(c) : part; });
      if (turned !== image) edits.push([element, "background-image", turned]);
    }
    const picture = element.tagName === "IMG" ? element.currentSrc || element.src
      : element.offsetWidth <= 64 && !element.textContent.trim() ? image.match(/^url\("(.+)"\)$/)?.[1] : null;
    if (isParentOnPale && picture && /svg/i.test(picture)) drawings.push([element, picture]);
    if (element.tagName === "IMG") continue;

    const text = color(style.color);
    if (!isOnPale || isOverPhoto(element)) {
      // Keeps its own color instead of taking on the lighter one given to whatever is around it.
      if (text?.l < 0.55 && (isParentOnPale || isOnPale)) edits.push([element, "color", style.color]);
      continue;
    }
    if (text?.l < 0.55) edits.push([element, "color", lighter(text)]);
    if (element instanceof SVGElement) {
      for (const name of ["fill", "stroke"]) {
        const paint = color(style[name]);
        if (paint?.l < 0.4 && paint.s < 0.35) edits.push([element, name, lighter(paint)]);
      }
      continue;
    }
    for (const side of ["top", "right", "bottom", "left"]) {
      const line = parseFloat(style[`border-${side}-width`]) > 0 ? color(style[`border-${side}-color`]) : null;
      if (isPale(line)) edits.push([element, `border-${side}-color`, at(line, 0.24)]);
    }
  }
  surfaces.forEach(element => state.surfaces.add(element));
  edits.forEach(change => edit(...change));
  state.observer?.takeRecords();
  for (const [element, source] of drawings) {
    isDarkDrawing(source).then(isDark => {
      if (!isDark || globalThis.ternDark !== state) return;
      edit(element, "filter", "invert(0.92) hue-rotate(180deg)");
      state.observer?.takeRecords();
    });
  }
};

/// Reads the page's own colors again and starts over. Transitions are held still so the colors
/// read back are the final ones.
const redo = tops => {
  adopt(state.still, true);
  tops.flatMap(top => collect(top, [])).forEach(restore);
  darken(tops);
  // Laying out now settles the new colors before transitions are let go.
  root.getBoundingClientRect();
  adopt(state.still, false);
  state.observer?.takeRecords();
};

const whole = () => {
  redo([root]);
  // Nothing set means white.
  const isBare = ![root, document.body].some(element => color(getComputedStyle(element).backgroundColor));
  if (isBare && !/dark/.test(getComputedStyle(root).colorScheme)) {
    state.surfaces.add(root);
    edit(root, "background-color", "hsl(0 0% 9%)");
    state.observer?.takeRecords();
  }
};

if (!state.observer) {
  // Keep up with whatever the page adds, and with parts it draws again.
  adopt(state.shapes, true);
  let added = [];
  // Parts to read again, soon after the page restyled them, or once their styles have had time to load.
  const restyled = { parts: new Set(), delay: 200, timer: null }, settling = { parts: new Set(), delay: 1200, timer: null };
  const again = (queue, elements) => {
    elements.forEach(element => queue.parts.add(element));
    queue.timer ??= setTimeout(() => {
      const all = [...queue.parts].filter(element => element.isConnected);
      queue.parts.clear();
      queue.timer = null;
      if (all.some(element => element === root || element === document.body) || all.length > 300) return whole();
      redo(all.filter(element => !all.some(other => other !== element && other.contains(element))));
    }, queue.delay);
  };
  state.observer = new MutationObserver(records => {
    const changed = [], nodes = [];
    for (const { type, target, attributeName, addedNodes } of records) {
      if (type === "childList") nodes.push(...[...addedNodes].filter(node => node.nodeType === 1 && !skipped.has(node.tagName)));
      else if (attributeName === "class" || lostEdits(target)) changed.push(target);
    }
    if (changed.length) again(restyled, changed);
    if (!nodes.length) return;
    if (!added.length) requestAnimationFrame(() => {
      const parts = added.filter(node => node.isConnected);
      added = [];
      darken(parts);
      again(settling, parts);
    });
    added.push(...nodes);
  });
  // A style sheet that arrives late can change everything that was read before it.
  state.onStyles = event => { if (event.target.tagName === "LINK" && event.target.sheet) again(restyled, [root]); };
  document.addEventListener("load", state.onStyles, true);
  whole();
  state.observer.observe(root, { childList: true, subtree: true, attributes: true, attributeFilter: ["class", "style"] });
} else {
  whole();
}
return state.surfaces.has(root) || state.surfaces.has(document.body);
