# Tern Browser

iOS browser in Swift 6 and SwiftUI over WKWebView. `SPEC.md` says what it does, `DESIGN.md` how it looks and moves. Keep both current when behavior changes.

## Ground rules

- No accounts, servers, API keys, paid APIs, analytics or crash reporting. Sync only through the person's own iCloud. Private tabs, history and the archive never leave the device.
- AI only through Apple's Foundation Models. Always optional, hidden when unavailable, never in the way of browsing.
- No third-party runtime dependencies.
- Recreate Arc Search's layout, motion and feel closely. No Arc name, icons, artwork or branding, beyond "inspired by Arc Search".
- The tab stack runs sideways on every device and screen. Never vertical.
- iOS 26 is the minimum. Use iOS 27 features behind `#available`, with a fallback.
- The repo is public. Signing details go in `Config/Local.xcconfig`, which git ignores.

## Build and test

```sh
xcodegen generate      # after adding, moving or removing files, or editing project.yml
xcodebuild test -project Tern.xcodeproj -scheme Tern -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/dd
```

Never edit `Tern.xcodeproj` or `Tern/App/Info.plist` by hand: both are generated from `project.yml`.

- Icons: edit `Design/icons.py`, then `python3 Design/build.py --preview`.
- Blocking lists: `python3 Scripts/build_blocklists.py`, then raise `ContentBlocker.version`.

## Conventions

- Code is main-actor isolated by default. Mark work that should leave it `@concurrent`, and plain data `nonisolated`.
- Dynamic colors need `UIColor { @Sendable traits in`. SwiftUI resolves them off the main thread, and without it the app crashes now and then.
- `@Observable` models, no view models. `TabStore` owns a window's tabs, `TabDeck` the tab motion, `PageController` one live web view.
- Read per-frame values (`deck.position`, `deck.lift`, `panelGrowth`) only in small animatable modifiers, never in a view that builds content. See "Keeping it smooth" in `DESIGN.md`.
- Layout comes from `WindowLayout` (window size, safe areas, rail, fold). No device checks.
- The toolbar, search and page menu share `Chrome.swift`: `ChromeFill`, `chromeShape` and `BottomPanel`. Glass is only for small floating things, through `readableGlass`. Icons go through the `Icon` enum.
- Only four web views stay alive. Anything that needs a page must handle `tab.page == nil`.
- Scripts run in pages in `.defaultClient`, never the page's own world.
- Models that sync need a default for every property and can't be unique. `CloudTabs.removeDuplicates` cleans up after syncing.
- Swift Testing for logic. Check anything visual in a simulator, on iPhone, folded iPhone Duo and iPad, in light and dark.
- Comments say why. Text people read is plain and short, and works with VoiceOver and Dynamic Type.
