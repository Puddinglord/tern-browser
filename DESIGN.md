# Design

How Tern Browser should look, move and feel. SPEC.md covers what it does; this covers how. Tern recreates Arc Search's layout, motion and feel as closely as it can, because that app is going away. When in doubt, do what Arc Search did. The name, bird, icons, artwork and color palette are Tern's own.

Timing and size values here are starting points. Tune them on a real device, side by side with Arc Search (the iOS app still runs as a basic browser and can be screen recorded for comparison).

## Principles

1. Speed is the feature. Every transition is short, interruptible and never blocks input. If Tern feels slower than Safari anywhere, that's a bug.
2. One hand. Every control lives in the bottom third of the screen. Nothing important requires reaching the top.
3. Get out of the way. While reading, the only chrome is a low toolbar that slides down to the site's name on scroll.
4. Native, not themed. The toolbar and panels are solid and tinted like the page, as in Arc Search. Liquid Glass is for small things that float: tips, messages and the strip under the cards. Custom symbols that behave like SF Symbols, SF Pro, Dynamic Type, light/dark from the system.
5. Every gesture has a visible way in. Gestures are shortcuts, not the only path, and each one gets a button or menu equivalent.

## Screens

### Browsing
- The page sits between the status bar and the toolbar. Anything a site pins to the bottom stays above the toolbar. The status bar area is one solid color, matched to whatever the page shows right below it: its header, its background, or the average of a photo at the top. It follows the page while scrolling, and the clock turns light or dark to stay readable. Cards in the stack keep the same color. Pages always start below it, even ones that ask for the whole screen. With a rail there is no bar.
- The toolbar is a solid bar along the bottom edge. It's light or dark with the page, not the phone, and a hint of the site's own color (the strongest one in its icon) rises from the bottom. Three controls, the outer ones toward the corners, with room between them and the rounded edges of the screen:
  - Left: the two tabs used before this one, as tiny tilted pages, with a quiet count beside them (Arc had no count, which reviewers flagged).
  - Center: a wide "+" for a new search.
  - Right: a round arrow that opens the page menu.
- No address bar. A thin line of light runs along the top edge of the toolbar while a page loads.
- Scrolling down slides the buttons away and leaves a low strip with the site's name, clear of the home indicator. They return on scroll up, at either end of the page, or with a tap.
- In dark mode, light pages are darkened one element at a time. Photos, bright colors and parts that are already dark keep their design. It can be turned off everywhere or for one site.

### Search
- A panel that rises with the keyboard over the dimmed page, tinted like the toolbar. Opens on launch when there are no tabs, and from "+". The keyboard opens automatically (setting to turn this off).
- The field is at the top of the panel, with voice search and private tab on its right. A private search turns the panel dark and indigo at once.
- Below the empty field: Paste and Go or Paste and Search when the clipboard holds text (Arc lacked this), favorites as a row of site icons, then the last few pages visited.
- As you type: open tabs with "Switch to Tab", favorites and history, then search suggestions with the typed part in gray so the new words stand out. "Browse for Me" sits at the end of each search where it's available.
- The panel keeps one height, so it holds still while typing.
- Panels open out of "+". The button widens into the panel's top row on the way up, and turns back into "+" on the way down. A drag anywhere on the panel moves it, following the finger all the way to the button. Letting go early springs it back open. With Reduce Motion it fades.
- Results always open in a new tab. Dismiss by swiping down or tapping outside.

### Page menu (chevron)
- The same kind of panel as search, light or dark with the page. Top to bottom: an address capsule (back, forward, site, copy, reload), four square buttons (Find on Page, Summarize, Favorite, Share), Display Options, extensions, ad blocking for this site, then Read Later and Settings side by side.
- Display Options slides in within the panel: Reader, Translate, Page Zoom, Desktop Site, darkening for this site, and Open in Another App.
- Ad blocking isn't at the very bottom, because a double tap on the arrow would land there and turn it off.
- Translate replaces the text in place, on the device.
- Long-press the chevron to go straight to the share sheet.

### Summary
- Pinching bends the page across its middle. Letting go folds it flat, then the folded page stands up as a small card with the summary below. A small pinch springs back.
- The card sways over a moving sky while the page is read. Words arrive soft and sharpen from left to right, and the sky calms down behind them.
- Tap the card, close, or pull down to open the page again. With Reduce Motion it fades instead.

### Tabs: the stack
- Every tab lives in **one stack**, in order of use. There are no tab groups. The stack always runs sideways, on every device and screen. Each newer card covers the edge of the one before, and older ones tuck behind with an edge and icon showing. It opens with the previous tab in the middle and the current one at its side, so one tap goes back. Behind the cards is Tern's sky.
- Pulling the toolbar up lifts the page into the stack under the finger. Swiping sideways slides between tabs without opening it.
- Under the cards: a strip of site icons. Run a thumb along the strip to fly through the stack. With many tabs it shows every few icons, so they stay big enough to recognize.
- Long-press a card to share it, copy its link, or close it, the others, or all tabs.
- Flick a card up to close it, with a short undo message at the bottom.
- Bottom row: Library, "+" and Settings.
- Empty state: drop straight into Search.

### Library
- Three lists with one search field: Reading List, Devices (tabs open on your other devices) and Archive (grouped by day). Tap to open, swipe to delete.

### Settings
- A standard grouped list. The accent color row shows the color beside its name, and its menu shows each color as it is.

## Screen sizes

One set of rules, driven by the live window size and safe areas, never by device checks.

- **iPhone:** the toolbar runs along the bottom.
- **iPhone Duo, folded:** the camera and status area sit in a column on one side. The toolbar stands upright in that column, near the thumb, so it never covers the page and doesn't need to shrink. The page's corners are rounded on that side, so a dark page beside a light column looks like a card and not a cut. Tabs and gestures still run sideways, with a shorter swipe since the thumb is at the screen's edge.
- **iPhone Duo, open:** the same stack, with room for more cards. Search keeps to the half nearest the toolbar, and sheets open on that side so the page stays visible.
- **iPad:** the toolbar runs along the bottom, with its buttons in the corners. Panels span the window and keep their contents in the middle. Several windows, each with its own tabs. Menu bar commands and keyboard shortcuts match Safari's where an equivalent exists, and controls respond to the pointer.
- Folding, opening, rotating or resizing keeps the page, scroll position and whatever is open.

## Gestures

| Gesture | Where | Result |
|---|---|---|
| Swipe left/right | Toolbar | Slide between tabs |
| Pull up | Toolbar | Lift the page into the stack |
| Pull down | Stack | Open the middle card |
| Flick up | Tab button | Toggle to the previous tab |
| Edge swipe | Page | Back/forward, showing the destination page underneath while dragging |
| Long press | "+" | Voice search (M6) |
| Long press | Chevron | Share sheet |
| Flick up | Card in the stack | Close tab |
| Pinch in | Page | Fold the page in half and summarize it |

Edge swipes should start only near the screen edge. Arc users complained that mid-page swipes triggered back by accident.

## Motion

- Use SwiftUI springs everywhere. Starting values: `.spring(duration: 0.3, bounce: 0.1)` for screen transitions, `.snappy(duration: 0.2)` for the toolbar and small controls.
- Opening and closing the stack is one movement that can be caught and reversed at any point: about 0.3s, carrying on at the finger's speed.
- All gesture-driven motion follows the finger 1:1 and finishes with velocity, never on a fixed timer.
- With Reduce Motion on, replace zooms and slides with short crossfades.

## Haptics

Use SwiftUI `.sensoryFeedback`, kept light:
- Tab cycle on the toolbar: light impact per tab.
- Closing a tab: medium impact.
- Snapping to a detent or a card: selection.
- Adding a favorite: success.
- No haptics while scrolling pages.

## Visual style

- Materials: Liquid Glass for everything that floats over content: the toolbar, search field, sheets, buttons, tips and toasts. A light tint keeps them readable over busy pages. Let the system handle light/dark.
- Type: SF Pro through text styles (`.body`, `.subheadline`, etc.) so Dynamic Type works. Chrome stays usable up to the largest accessibility sizes.
- Icons: Tern's own symbol set (see `Design/README.md`), built as custom symbols so it follows text size and weight. Regular weight, at the same size across the toolbar.
- Color: mostly neutral. One accent color for selection, the progress line and the active tab. Default to ocean blue and keep slate and the other accents available.
- Corners: page cards and sheets follow the device's display corner radius.
- The app icon uses a white forked body over two blue glass wings. The same silhouette crosses a warm sun above the search panel. See `Design/README.md`.
- Icons: one chunky, rounded line for all of them, in a soft slate (`.icon`) rather than black, so they're easy to read without shouting. Titles and text stay at full strength. With Increase Contrast on, icons match the text.

## Discoverability

Use TipKit for one-time tips, shown at most once each and dismissed after first use:
- "Swipe the bar to switch tabs" after a third tab opens.
- "Flick to jump back" for the tab button.
- "Pinch to summarize" on long article pages.

## Accessibility

- 44pt minimum touch targets, even inside the small toolbar.
- VoiceOver labels on every control. Gestures get custom actions (for example "Next tab", "Previous tab", "Close tab").
- Reader mode and summaries respect Dynamic Type and Bold Text.

## Feels-right checks

Before calling a milestone done, try it on a real iPhone:
- Tab switcher opens with no dropped frames with 20+ tabs.
- Every control is reachable one-handed without changing grip.
- Toolbar never covers a page's own bottom bar or cookie button without a way to reveal it.
- Side-by-side recording against Arc Search: Tern is as fast or faster.
