# Design

How Tern Browser should look, move and feel. SPEC.md covers what it does; this covers how. Tern recreates Arc Search's layout, motion and feel as closely as it can, because that app is going away. When in doubt, do what Arc Search did. The name, bird, icons, artwork and color palette are Tern's own.

Timing and size values here are starting points. Tune them on a real device, side by side with Arc Search (the iOS app still runs as a basic browser and can be screen recorded for comparison).

## Principles

1. Speed is the feature. Every transition is short, interruptible and never blocks input. If Tern feels slower than Safari anywhere, that's a bug.
2. One hand. Every control lives in the bottom third of the screen. Nothing important requires reaching the top.
3. Get out of the way. While reading, the only chrome is a low toolbar that slides down to the site's name on scroll.
4. Native, not themed. The toolbar and panels are solid and tinted like the page, as in Arc Search. Liquid Glass is for small things that float: tips, messages, the strip under the cards, and Library and Settings above Search. Custom symbols that behave like SF Symbols, SF Pro, Dynamic Type, light/dark from the system.
5. Every gesture has a visible way in. Gestures are shortcuts, not the only path, and each one gets a button or menu equivalent.

## Screens

### Browsing
- The page sits between the status bar and the toolbar. Anything a site pins to the bottom stays above the toolbar. The status bar area is one solid color, matched to whatever the page shows right below it: its header, its background, or the average of a photo at the top. It follows the page while scrolling, and the clock turns light or dark to stay readable. Cards in the stack keep the same color. Pages always start below it, even ones that ask for the whole screen. With a rail there is no bar.
- The toolbar is a solid bar along the bottom edge. It's light or dark with the page, not the phone, and a hint of the site's own color (the strongest one in its icon) rises from the bottom. Three controls, the outer ones toward the corners, with room between them and the rounded edges of the screen:
  - Two overlapping, nearly square pages mirror the menu arrow on the right. Show recent snapshots where available and mask private pages. Only VoiceOver announces the count.
  - The wide "+" opens a new search and stays at the exact midpoint of the window.
  - The up arrow opens the page menu.
- No address bar. A 3 pt line of light runs along the top edge of the toolbar while a page loads, built around the accent color (indigo in a private tab). Vivid colors flow through it and glow over the page and the bar. Its bright tip throws off a few sparks and flares when the page jumps ahead. It only moves forward. After 0.6s without progress it creeps on slowly while comets run the full width, until the page moves again. When the page is done the whole line flashes and fades. It never takes touches or moves the page. With Reduce Motion it pulses in place.
- Scrolling down slides the buttons away and leaves a low strip with the site's name, clear of the home indicator. They return on scroll up, at either end of the page, or with a tap.
- In dark mode, light pages are darkened one element at a time. Photos, bright colors and parts that are already dark keep their design. It can be turned off everywhere or for one site.

### Search
- A panel that rises with the keyboard over the dimmed page, tinted like the toolbar. Opens on launch when there are no tabs, and from "+". The keyboard opens automatically (setting to turn this off).
- The field is at the top of the panel, with voice search and private tab on its right. Turning on a private search spreads the dark look over the panel from its icon, behind a soft indigo edge, and turning it off draws it back in. With Reduce Motion it fades.
- Below the empty field: Paste and Go or Paste and Search when the clipboard holds text (Arc lacked this), favorites as a row of site icons, then the last few pages visited.
- As you type: open tabs with "Switch to Tab", favorites and history, then search suggestions with the typed part in gray so the new words stand out. "Browse for Me" sits at the end of each search where it's available.
- The panel keeps one height, so it holds still while typing.
- Panels open out of "+". The button widens into the panel's top row on the way up, and turns back into "+" on the way down. A drag anywhere on the panel moves it, following the finger all the way to the button. Letting go early springs it back open. With Reduce Motion it fades.
- Results always open in a new tab. Dismiss by swiping down or tapping outside, with or without tabs open.

### No tabs
- Search opens by itself, under a small scene of Tern's bird crossing the sun, with Library and Settings in the top corners.
- Putting Search away leaves the sky, the bird and the toolbar, whose outer buttons are Library and Settings. The bird grows into the middle of the screen along with the panel, and swings a little when it gets there to show that it moves.
- The bird is a toy. Drag around it and let go to spin it, tap it for a loop, or pull it about. A slow push swings it, a flick takes it all the way around, and it always ends upright. The faster it goes, the harder its wings beat and the more the sun glows, with a light tick for every sixth of a turn. With Reduce Motion it turns under a finger and settles without spinning. VoiceOver skips it.

### Page menu (chevron)
- The same kind of panel as search, light or dark with the page. Top to bottom: an address capsule (back, forward, site, copy, reload), four square buttons (Find on Page, Summarize, Favorite, Share), Display Options, extensions, ad blocking for this site, then Read Later and Settings side by side.
- Everything is on this one panel, with no second screen to come back from. Display Options unfolds in place and stays the way it was left, open at first: Translate, Reader, Page Zoom, Desktop Site, darkening for this site, and Open in Another App.
- Ad blocking isn't at the very bottom, because a double tap on the arrow would land there and turn it off.
- Translate replaces the text in place, on the device.
- Long-press the chevron to go straight to the share sheet.

### Summary
- Pinching bends the page across its middle. Letting go folds it flat, then the folded page stands up as a small card with the summary below. A small pinch springs back.
- The card sways over a moving sky while the page is read. Words arrive soft and sharpen from left to right, and the sky calms down behind them.
- Tap the card or the close button to open the page again. Scrolling never closes it, so a pull at the top only bounces. With Reduce Motion it fades instead.

### Browse for Me
- A gray tag at the end of every search as you type. Tapping the row itself still searches the normal way. Never shown for an address, in a private search, or without Apple Intelligence.
- It opens over the whole window on the same sky as summaries, with the search as its title. Below it, the sources are a row of cards that fill in with each page's photo and title as it's read, and a line says what's happening: "Searching", "Read 2 of 5 pages". No made-up percentages.
- The answer helps someone decide. It never only lists links. It reads from the big picture down, and each part appears as it's written:
  - A short overview of what the pages say and where they differ.
  - The ways to go, under a title that fits the search, like "Choose your brownie texture" with fudgy and cakey. A comparison says where each one wins, a how-to covers the approaches, and a question covers what's behind the answer.
  - "Where to start": a few things worth opening and who each is for. Only when there's something to choose. The whole row opens its page in a new tab.
  - "Good to know": tips, mistakes to avoid, and where the pages disagree.
  - "Go deeper": up to three searches that follow from this one. Tapping one browses for that, and a back button returns to the answer before it.
- The site each point came from is a small line under it. It opens the page, but the words come first.
- Only "All Results" and the close button leave it. Scrolling never does. "All Results" opens the normal search at any time. Copy takes the links along. Text fades out before it reaches these buttons, so they're always readable.
- Closing it keeps the last answer. An empty search offers it as "Back to your last answer", so opening a page from it never loses the rest. Only the last one, with the answers that led to it, is kept, in memory, until Tern quits or browsing data is cleared. Asking the same thing again after an hour searches again.
- With Reduce Motion the sky holds still and things fade in place.

### Tabs: the stack
- Every tab lives in **one stack**, in order of use. There are no tab groups. The stack always runs sideways, on every device and screen. Each newer card covers the edge of the one before, and older ones tuck behind with an edge and icon showing. It opens with the previous tab in the middle and the current one at its side, so one tap goes back. Behind the cards is Tern's sky.
- Pulling the toolbar up lifts the page into the stack under the finger. Swiping sideways slides between tabs without opening it.
- Under the cards: a strip of site icons. Run a thumb along the strip to fly through the stack. With many tabs it shows every few icons, so they stay big enough to recognize.
- Long-press a card to share it, copy its link, or close it, the others, or all tabs.
- Flick a card up to close it, with a short undo message at the bottom.
- Bottom row: Library, "+" and Settings.
- Closing the last tab drops straight into Search. See No tabs.

### Library
- Four shelves share a search field. Saved holds the reading list. History and Archive group pages by day. Devices shows tabs from other devices. Tap to open. Swiping a local row shows a red trash circle to delete it. Switching shelves slides the old list out and the new one in, the way the glass in the control moves.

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

### Interaction details

- `Motion.swift` defines a 160 ms fade, 180 ms press response and 210–260 ms panel springs. Drag velocity carries through release. A star springs into place on favorite and the toolbar responds to a held finger.
- The stack can lift while its snapshot arrives. Landing finishes with the springs, so there is no timer holding the page after the gesture. Undo stays in reach for six seconds even if the last tab closes.
- Pinch distance sets the fold angle. A quick inward flick can commit early. On release the crease darkens and the page settles into a card. The card shrinks when the first words arrive. Reduce Motion keeps the card still and fades the scene.
- On first launch the search panel offers import and Library shortcuts. Private mode substitutes an explanation for history and favorites. A typed query offers the selected engine first, then matching tabs, favorites, saved reads and history.

### Keeping it smooth

At 120 Hz a frame has 8 ms. These rules keep the work inside it:
- Animate by moving what's already built. Values that change on every frame (`TabDeck.position` and `lift`, `BrowserState.panelGrowth`) are read only inside small modifiers such as `DeckFade` and `PanelRise`, never in a view that has rows or cards in it.
- Slow work waits for the motion to end: page pictures, saving, and making a web view for a tab that was put away. The search panel starts moving once the keyboard is set up, so they rise together.
- Only cards in sight, or on the way to where the stack is heading, are built.
- No full-window masks, hidden glass or shadows traced from pictures. Cast shadows from plain shapes.
- Motion that runs while a page loads or the model writes belongs to Core Animation, which keeps going when the app is busy. That includes the moving sky.
- What the model writes is checked away from the main thread, and only when there's a new line to show.

## Haptics

Use SwiftUI `.sensoryFeedback`, kept light:
- Tab cycle on the toolbar: light impact per tab.
- Closing a tab: medium impact.
- Snapping to a detent or a card: selection.
- Adding a favorite: success.
- Spinning the bird: a selection tick for every sixth of a turn.
- No haptics while scrolling pages.

## Visual style

- Materials: Keep the toolbar and panels solid. Use Liquid Glass on floating buttons, the icon strip, tips and toasts. A light tint keeps them readable over busy pages. Let the system handle light/dark.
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
