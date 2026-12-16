// Returns up to six organic results from a search results page, as JSON.
// Runs as the body of an async function in an isolated world.

// Some engines route results through a redirect that carries the real address.
function unwrap(address) {
  const url = new URL(address, location.href);
  for (const name of ['uddg', 'url', 'q']) {
    const target = url.searchParams.get(name);
    if (target && /^https?:/.test(target)) return new URL(target);
  }
  const encoded = url.hostname.endsWith('bing.com') && url.searchParams.get('u');
  if (encoded && encoded.startsWith('a1')) {
    try { return new URL(atob(encoded.slice(2).replace(/-/g, '+').replace(/_/g, '/'))); } catch { return url; }
  }
  return url;
}

// Google's links don't say where they go until they're followed, but the address is written under the title.
const isRedirect = url => /(^|\.)google\.[a-z.]+$/.test(url.hostname) && /^\/(goto|url)$/.test(url.pathname);
const writtenHost = link => link.innerText.match(/https?:\/\/([^\s\/›]+)/)?.[1];

const site = host => host.split('.').slice(-2).join('.');
const isAd = link => link.closest('[data-text-ad], [data-testid="ad"], .result--ad, .b_ad, #tads, #bottomads') !== null
  || /\/aclk\?|\/y\.js\?|ad_domain=/.test(link.href);
// These show videos, pictures or a sign-in page, with little to read.
const unreadable = /(^|\.)(youtube|tiktok|instagram|facebook|pinterest|x|twitter)\.com$/;

// The few lines an engine shows under a result.
function snippet(link, title) {
  const box = link.closest('.result, .b_algo, [data-testid="result"], .search-result, .g, article, li');
  const text = box?.querySelector('.result__snippet, .b_caption p, [data-result="snippet"], .VwiC3b, .__sri-desc')?.innerText
    ?? box?.innerText.replace(title, '') ?? '';
  return text.replace(/\s+/g, ' ').trim().slice(0, 320);
}

const results = [];
const hosts = new Set();
for (const link of document.querySelectorAll('a[href]')) {
  const heading = link.querySelector('h2, h3, [role="heading"]') ?? link.closest('h2, h3, [role="heading"]');
  if (!heading || isAd(link)) continue;
  let url;
  try { url = unwrap(link.href); } catch { continue; }
  const host = isRedirect(url) ? writtenHost(link) : url.hostname;
  if (!host || !/^https?:$/.test(url.protocol) || site(host) === site(location.hostname) || hosts.has(site(host))) continue;
  if (unreadable.test(host)) continue;
  const title = heading.innerText.trim().split('\n')[0];
  if (!title) continue;
  hosts.add(site(host));
  results.push({ url: url.href, host: host.replace(/^www\./, ''), title, snippet: snippet(link, title) });
  if (results.length === 6) break;
}
return JSON.stringify(results);
