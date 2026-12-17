# Tern Browser

![Tern mark](docs/tern.svg)

A small, fast, open source browser for iPhone and iPad, inspired by Arc Search. Everything is in reach of your thumb, and it has no accounts, no servers and no tracking.

- **One tab stack:** swipe the bar to move between tabs, or pull it up for a sideways stack of cards. Run a thumb along the site icons to fly through it.
- **Quiet pages:** ads, trackers and cookie banners are blocked, and light pages turn dark in dark mode.
- **Page tools:** reader, translate, find, zoom, summaries and voice search, all using what's built into iOS.
- **Web extensions** from .zip, .xpi and .crx files.
- **iCloud sync** for open tabs, reading list and favorites, through your own iCloud.
- Made for every iPhone, iPhone Duo folded and open, and iPad with several windows.

It needs iOS 26 or later, and uses iOS 27 features where they're available.

## Getting started

Tap **+** to search or hold it for voice search. Swipe along the toolbar to switch tabs, or pull it up and scrub the icon strip. Pinch an article at minimum zoom to summarize it on supported devices. Tap the folded card to return.

As you type a search, **Browse for Me** beside it reads the top results and sums them up: the ways to go, where to start and what to know, with links. Apple Intelligence does this on your device, so it needs one that supports it.

To bring your tabs over, copy a list of links from your old browser and choose **Settings → Import Tabs**. Review the links before adding them. Tern skips repeats and keeps your current page open. **Export Open Tabs** shares a plain list of regular web links from this window. The Library includes searchable history and an archive of inactive tabs.

## Build

You need Xcode 27.1 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig   # then add your Apple developer team ID
xcodegen generate
open Tern.xcodeproj
```

Change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to your own to run it on a device. The simulator needs no team.

### iCloud

Sync is off until you set an iCloud container in `Config/Local.xcconfig`. It needs a paid Apple developer account that's signed in to Xcode. Set `TERN_CLOUD_CONTAINER` and `TERN_ENTITLEMENTS` as the example file shows, and Xcode registers the rest on the next build. Before a release, deploy the schema to production in the CloudKit Console.

### Apple entitlements

Two features need Apple's approval first:

- Being the default browser: [request the entitlement](https://developer.apple.com/contact/request/default-browser-entitlement/).
- Longer summaries, with Apple's models on [Private Cloud Compute](https://developer.apple.com/private-cloud-compute/).

Once granted, point `TERN_ENTITLEMENTS` at `Tern/App/Tern.entitlements` and set `TERN_PRIVATE_CLOUD_COMPUTE = YES`. Until then, summaries use the on-device model. Browse for Me always does.

## Testing

After generating the project, choose an installed iOS simulator in Xcode and run Product → Test. The UI test uses an in-memory tab store and reserved `.invalid` domains. To run the whole suite from a terminal, adjust the simulator name as needed.

```sh
xcodebuild test -project Tern.xcodeproj -scheme Tern -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/dd
```

## Website

Open [docs/index.html](docs/index.html) locally or serve the `docs` folder with any static host. The illustrated phone uses three sample stories and prewritten summaries. Swipe or use arrow keys to switch, pinch or click the story, and try the search field. Everything runs locally without a build step, analytics or external fonts.

For optional regression checks, run `node Scripts/test_site.cjs` with Playwright and its Chromium browser installed. It checks five viewport sizes, mouse and keyboard controls, and a two-finger pinch, and saves a preview to `build/landing-page.png`.

Before publishing, replace the App Store search URL on `#store-link` with the product listing. Both download buttons use that link. See [Design](Design/README.md) to regenerate the logo and icon.

## Blocking lists

Blocking uses [EasyList, EasyPrivacy and EasyList Cookie List](https://easylist.to) by The EasyList authors, converted to Apple's format. EasyList and EasyPrivacy are used under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/), and EasyList Cookie List under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). To update them, run `python3 Scripts/build_blocklists.py` and raise `version` in `ContentBlocker.swift`.

## License

[Mozilla Public License 2.0](LICENSE). Tern isn't connected to Arc Search or The Browser Company.
