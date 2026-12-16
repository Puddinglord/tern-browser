// Finds the text on a page for translation, and swaps it in place. Runs apart from the page's own scripts.
if (action === "collect") {
  const skipped = "script, style, noscript, textarea, code, pre, svg, [translate=no], .notranslate";
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  const found = [];
  while (walker.nextNode() && found.length < 4000) {
    const node = walker.currentNode;
    if (/\p{L}{2}/u.test(node.nodeValue) && !node.parentElement?.closest(skipped)) found.push({ node, original: node.nodeValue });
  }
  globalThis.ternText = found;
  return { language: document.documentElement.lang || "", texts: found.map(({ original }) => original.trim()) };
}
if (action === "replace") {
  for (const [index, text] of replacements) {
    const item = globalThis.ternText?.[index];
    // Keep the spaces around the text, which separate it from links and bold words.
    if (item) item.node.nodeValue = item.original.match(/^\s*/)[0] + text + item.original.match(/\s*$/)[0];
  }
}
if (action === "restore") {
  for (const { node, original } of globalThis.ternText ?? []) node.nodeValue = original;
}
