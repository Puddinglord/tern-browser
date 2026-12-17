# Product spec

An open source, standalone iOS browser inspired by Arc Search (The Browser Company's iPhone app, which loses its AI features and sync in late 2026). The goal is the same fast, uncluttered, bottom-focused browsing experience, without accounts, and without any running costs for the maintainer.

App name: Tern Browser (shown as "Tern" under the app icon)

Layout, motion and visual design are in DESIGN.md.

## Ground rules

- iPhone (every model that runs iOS 26, including iPhone Duo folded and open) and iPad. iOS 26 minimum, using iOS 27 features wherever they help, each with a fallback.
- No accounts and no backend. Data stays on the device, except what syncs through the person's own iCloud: open tabs, reading list and favorites. Private tabs, history and the archive never leave the device.
- No running costs. No API keys, no paid APIs, no servers, no analytics or crash-reporting services.
- AI features may only use Apple's Foundation Models framework: the on-device model, or Apple Foundation Models on Private Cloud Compute (free for developers in the App Store Small Business Program under 2M downloads, with daily usage limits). Every AI feature must be optional, hidden when unavailable, and never block normal browsing.
- Do not use Arc's name, icons, artwork or branding. "Inspired by Arc Search" in the README is fine.
- License: MPL-2.0.

## Stack

- Swift 6, SwiftUI for app UI, UIKit for the web view layer (WKWebView hosted through UIViewRepresentable / a container view controller).
- @Observable models, SwiftData for persistence.
- XcodeGen (`project.yml`) so the project file is generated, not hand-edited.
- Swift Testing for model and logic tests.
- No third-party runtime dependencies unless a milestone below calls for one, and then only with a compatible license.

## What Arc Search did (reference)

- Minimized toolbar docked at the bottom with no visible address bar. Three controls: search/new tab, tab switcher, and a chevron that opens a page menu.
- Search screen shows favorites just above the keyboard. Typing replaces them with suggestions. Keyboard opens automatically (user can turn this off).
- Swiping left and right on the bottom bar cycles through recent tabs.
- Tab switcher looks like the iPhone app switcher: full-height cards scrolling horizontally, oldest on the left. Swipe a card up to close it.
- Tabs archive themselves after a set time (default one day, configurable). The archive is reachable from the tab switcher and is searchable.
- Chevron menu: show address bar, add to favorites, website settings, reader mode, find on page, copy URL, share. Long-press the chevron to open the share sheet directly.
- Built-in blocking for ads, trackers and cookie consent banners.
- Pinch to Summarize: pinch on a page to get a summary of it.
- Browse for Me: builds a single answer page from several search results, with linked sources in a carousel near the top.
- Voice search by holding the new-tab button.
- Can be set as the default browser.

## Milestones

Build these in order. Each one should leave the app in a working, buildable state.

### M1: Single-tab shell
- Bottom toolbar (search, tab switcher button, chevron) that collapses while scrolling down and returns on scroll up.
- Search screen: input field, favorites row above the keyboard (empty state is fine for now), URL vs. search detection, configurable search engine (default DuckDuckGo; also Google, Bing, Kagi, custom template).
- One WKWebView: load progress, back/forward via edge swipe, pull to refresh, share sheet.
- Chevron menu with: show address, copy URL, share, find on page (WKWebView find interaction).

### M2: Tabs
- TabStore owning multiple tabs, each with URL, title, last-active date and snapshot.
- Keep live WKWebViews for only the few most recent tabs. Tear down the rest and restore from URL on return.
- App-switcher-style tab switcher with snapshots. Swipe up to close.
- Swipe left/right on the bottom bar to cycle recent tabs.
- Links that open new windows open new tabs.

### M3: Persistence, archive, favorites, history
- SwiftData models for open tabs, archived tabs, favorites and history. Restore open tabs on launch.
- Auto-archive on foreground based on last-active time. Options: 12 hours, 1 day (default), 1 week, never.
- Archive view from the tab switcher, searchable, tap to reopen.
- Favorites: add from the chevron menu, show above the keyboard on the search screen, reorder and delete.
- History search in suggestions.

### M4: Blocking and reading
- WKContentRuleList blocking for ads, trackers and cookie banners, compiled from bundled filter lists and cached. Check each list's license and add attribution in the app and README.
- Per-site toggle to turn blocking off ("website settings").
- Reader mode.

### M5: Settings and default browser
- Settings: search engine, archive timing, keyboard auto-open, blocking on/off, clear data.
- Private tab mode (non-persistent data store, never archived or added to history).
- Meet Apple's default browser requirements and add the `com.apple.developer.web-browser` entitlement.

### M6: Free AI features
- Pinch to Summarize: pinch gesture on a page, extract readable text, and summarize. The page folds in half under your fingers and the summary is written below it.
  - Use Private Cloud Compute when the app has the entitlement and it's available (32K context).
  - Otherwise fall back to the on-device model (4,096-token context shared by input and output), chunking long pages and summarizing the summaries.
  - If neither is available, hide the feature.
  - Handle usage-limit and availability errors with a short message, not a crash or spinner.
- Voice search using on-device speech recognition.

### M7: Browse for Me
Opens the search engine's results in a web view nobody sees, reads up to five of the pages side by side, and has Apple's on-device model write an answer that helps somebody decide: an overview, the ways to go, where to start, what's good to know and what to search for next. Every point links to where it came from. On by default, with a switch in Settings. Hidden in private searches and when the model isn't available. The normal search is always one tap away.

- Runs only on the device, never on Private Cloud Compute. The search engine and the sites get normal web requests, without cookies from regular browsing and with the same blocking. Nothing is added to history or saved.
- After five seconds, three pages are enough. A page that can't be read is stood in for by the few lines the search engine gave.
- Only the passages that have to do with the search go to the model, as it can take in about 4,000 tokens.
- While the pages load, the model sorts the search into ideas, a comparison, a how-to or a question, as each needs different things said. It gets a few wrong, mostly by treating a question as ideas, and the answer still reads fine.
- Passages that explain something, or touch on what several pages have in common, go first. That's how "fudgy" and "cakey" come up for brownies.
- The model writes plain text in one conversation, a part at a time. If a later part fails, what's there stays. Guided generation was slower and refused ordinary searches like "flu symptoms".
- Small models make things up, so what it writes is checked. A point is linked to the page that backs it up, whatever number the model gave, and is left out when no page does. A sentence with a number that no page has is left out too, and so is a name with nothing said about it. This catches a lot, not everything, and the screen says so.
- `SearchResults.js` depends on how results pages are laid out and can break at any time. Tried with DuckDuckGo, Google and Bing. If nothing is found with another engine, it offers DuckDuckGo.
- Not built: typing a question about an answer, and seeing the exact passage a point came from. [The original proposal](Design/BrowseForMe.md) has both.

### Added since
- **Tab stack:** every tab in one sideways stack, with a strip of site icons to run a thumb along. No tab groups. See DESIGN.md.
- **Fuller page menu:** translate, page zoom, desktop site, reading list.
- **No tabs:** Search can be put away, which leaves Tern's bird to play with above the toolbar.
- **Dark pages:** light pages are darkened in dark mode.
- **Web extensions:** loaded from .zip, .xpi or .crx files, or from a link to one, with what they can do shown first. They run in WebKit's own extension support and never see private tabs. Safari's installed extensions aren't available to other browsers.
- **iCloud sync:** open tabs of other devices (to look at and open, never merged), reading list and favorites.

## Returning to pages

- Import an exported text list from Settings or an empty search panel. Preview and deselect individual links. Accept explicit HTTP and HTTPS links without embedded credentials, skipping repeats and regular tabs already open in this window. Import as regular tabs, loading just the first page if the stack was empty. Export regular web links newest first.
- Search the Library by title or address, including a local History shelf grouped by last visit. Delete individual visits by swiping. Recent results can switch to a matching tab, and typed search includes saved reads.
- Closing the final card or a whole stack leaves Undo available in Search for six seconds. Restore the original selection when the stack is empty.
- Private search matches only open private tabs. Voice search follows the mode chosen when recording starts. Private summaries use only the on-device model. The app switcher hides windows containing private tabs or an active private search.
- First navigations with blocking enabled wait for the same bundled rules as subsequent navigations. Browse for Me always offers the regular search, also when it fails.

## Out of scope
Accounts, file downloads manager, Call Arc-style phone-to-ear voice answers, any paid or keyed AI provider.
