// Returns up to five organic results from a search results page, as JSON.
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

const site = host => host.split('.').slice(-2).join('.');
const isAd = link => link.closest('[data-text-ad], [data-testid="ad"], .result--ad, .b_ad, #tads, #bottomads') !== null
  || /\/aclk\?|\/y\.js\?|ad_domain=/.test(link.href);

const results = [];
const hosts = new Set();
for (const link of document.querySelectorAll('a[href]')) {
  const heading = link.querySelector('h2, h3, [role="heading"]') ?? link.closest('h2, h3, [role="heading"]');
  if (!heading || isAd(link)) continue;
  let url;
  try { url = unwrap(link.href); } catch { continue; }
  if (!/^https?:$/.test(url.protocol) || site(url.hostname) === site(location.hostname) || hosts.has(url.hostname)) continue;
  hosts.add(url.hostname);
  results.push({ url: url.href, title: heading.innerText.trim().split('\n')[0] });
  if (results.length === 5) break;
}
return JSON.stringify(results);
