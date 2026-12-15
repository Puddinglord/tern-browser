// Finds the main article on a page and returns it as JSON for Article.swift.
// Runs as the body of an async function in an isolated world.

const UNLIKELY = /comment|sidebar|footer|\bnav|menu|promo|related|share|social|subscribe|newsletter|advert|cookie|consent|breadcrumb|toolbar|infobox|reference|noprint|editsection/i;
const SKIPPED = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'NAV', 'ASIDE', 'FOOTER', 'FORM', 'BUTTON',
  'SELECT', 'INPUT', 'TEXTAREA', 'IFRAME', 'SVG', 'CANVAS', 'VIDEO', 'AUDIO', 'TABLE', 'DIALOG']);

const isHidden = element => element.hidden || element.getAttribute('aria-hidden') === 'true'
  || getComputedStyle(element).display === 'none' || getComputedStyle(element).visibility === 'hidden';
const isUnlikely = element => UNLIKELY.test(`${element.id} ${element.getAttribute('class') ?? ''}`)
  || element.getAttribute('role') === 'navigation';
const textLength = element => element.textContent.trim().length;

function findRoot() {
  const scores = new Map();
  const lengths = new Map();
  for (const paragraph of document.querySelectorAll('p, pre')) {
    const length = textLength(paragraph);
    if (length < 50 || isHidden(paragraph)) continue;
    const linkLength = [...paragraph.querySelectorAll('a')].reduce((sum, link) => sum + textLength(link), 0);
    const score = (1 + Math.min(length / 100, 4)) * (1 - linkLength / Math.max(length, 1));
    let element = paragraph.parentElement;
    for (let depth = 0; element && element !== document.documentElement; depth += 1) {
      const weight = isUnlikely(element) && element !== document.body ? 0.2 : 1;
      if (depth < 3) scores.set(element, (scores.get(element) ?? 0) + score * weight / (depth + 1));
      lengths.set(element, (lengths.get(element) ?? 0) + length);
      element = element.parentElement;
    }
  }
  let root = [...scores].sort((a, b) => b[1] - a[1])[0]?.[0];
  // Articles are often split into sections. Widen while the parent adds real text.
  while (root && root !== document.body && root.parentElement && root.parentElement !== document.body
    && lengths.get(root.parentElement) > lengths.get(root) * 1.25) {
    root = root.parentElement;
  }
  return root;
}

function readRuns(element) {
  const runs = [];
  const visit = (node, style) => {
    if (node.nodeType === Node.TEXT_NODE) {
      const text = node.textContent.replace(/\s+/g, ' ');
      if (text) runs.push({ text, ...style });
      return;
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    const tag = node.tagName.toUpperCase();
    if (tag === 'BR') { runs.push({ text: '\n', ...style }); return; }
    if (SKIPPED.has(tag) || tag === 'SUP' || tag === 'UL' || tag === 'OL' || isHidden(node)) return;
    const next = { ...style };
    if (tag === 'A' && /^https?:/.test(node.href)) next.link = node.href;
    if (tag === 'B' || tag === 'STRONG') next.bold = true;
    if (tag === 'I' || tag === 'EM' || tag === 'CITE') next.italic = true;
    node.childNodes.forEach(child => visit(child, next));
  };
  element.childNodes.forEach(child => visit(child, { bold: false, italic: false }));
  if (runs.length) {
    runs[0].text = runs[0].text.trimStart();
    runs[runs.length - 1].text = runs[runs.length - 1].text.trimEnd();
  }
  return runs.filter(run => run.text);
}

function readBlocks(root) {
  const blocks = [];
  const add = (kind, element, extra = {}) => {
    const runs = readRuns(element);
    if (runs.some(run => run.text.trim())) blocks.push({ kind, runs, ...extra });
  };
  const visit = element => {
    const tag = element.tagName.toUpperCase();
    if (SKIPPED.has(tag) || isHidden(element)) return;
    if (element !== root && isUnlikely(element) && textLength(element) < textLength(root) * 0.4) return;
    if (tag === 'H1' || tag === 'H2') return add('heading', element);
    if (/^H[3-6]$/.test(tag)) return add('subheading', element);
    if (tag === 'PRE') {
      blocks.push({ kind: 'code', runs: [{ text: element.innerText.trim(), bold: false, italic: false }] });
      return;
    }
    if (tag === 'BLOCKQUOTE') return add('quote', element);
    if (tag === 'UL' || tag === 'OL') {
      let number = 0;
      for (const item of element.children) {
        if (item.tagName !== 'LI' || isHidden(item)) continue;
        number += 1;
        add('item', item, tag === 'OL' ? { number } : {});
        item.querySelectorAll(':scope > ul, :scope > ol').forEach(visit);
      }
      return;
    }
    if (tag === 'IMG') {
      const source = element.currentSrc || element.src;
      const isLarge = (element.naturalWidth || element.width) >= 200 && (element.naturalHeight || element.height) >= 100;
      if (isLarge && /^https?:/.test(source)) blocks.push({ kind: 'image', runs: [], source });
      return;
    }
    if (tag === 'P' || tag === 'FIGCAPTION') {
      element.querySelectorAll('img').forEach(visit);
      return add('paragraph', element);
    }
    const hasOwnText = [...element.childNodes].some(node => node.nodeType === Node.TEXT_NODE && node.textContent.trim().length > 20);
    if (hasOwnText && !element.querySelector('p, ul, ol, pre, blockquote, h2, h3')) return add('paragraph', element);
    for (const child of element.children) visit(child);
  };
  if (root) visit(root);
  return blocks;
}

const meta = name => document.querySelector(`meta[property="${name}"], meta[name="${name}"]`)?.content?.trim();
const title = meta('og:title') || document.querySelector('h1')?.innerText?.trim() || document.title;
const root = findRoot();
const blocks = readBlocks(root).filter((block, index) =>
  !(index < 3 && block.kind === 'heading' && block.runs.map(run => run.text).join('').trim() === title));
const author = meta('author') || meta('article:author');

return JSON.stringify({
  title,
  byline: author && !/^https?:/.test(author) ? author : undefined,
  site: meta('og:site_name') || location.hostname.replace(/^www\./, ''),
  blocks,
  pageText: (document.body?.innerText ?? '').replace(/\n{3,}/g, '\n\n').slice(0, 200000),
});
