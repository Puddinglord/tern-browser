# Tern's look

A banking tern with a forked tail. The body overlaps two swept wings, keeping the silhouette readable at small sizes. Edit the curves in `mark.py` and the palette in `brand.py`. All renditions share that drawing. The `Flight…` images are the empty-screen scene in separate parts on one canvas, so the app can spin the bird and beat its wings.

## Colors

| | Light | Dark |
|---|---|---|
| Default accent (ocean) | `#175DCD` | `#82C5FF` |
| Body in the logo | `#122D65` | `#FCFEFF` |
| Near and far wings | `#137CC7`, `#24AABE` | `#6DDDEC`, `#70A1FF` |
| App icon sky | `#147DE3` to `#14268C` | `#153768` to `#070D2B` |

The app icon uses separate Icon Composer layers. Check the [preview sheet](app-icon-preview.png) at 29, 60 and 120 pixels, including clear and tinted versions. The [website mark](../docs/tern.svg) exposes `body`, `wing` and `far-wing` paths. Its opening wing movement respects Reduce Motion.

## Icon rules

- **One chunky line.** 11 units wide at 100 pt, about the weight of a bold SF Symbol, with round ends and round joins. It keeps its width from end to end.
- Arrowheads and chevrons are two straight lines meeting at a right angle.
- Crowded interiors, such as the hands of a clock, use a slightly thinner line (`thin`). Lines that stand alone, such as plus and chevrons, use a slightly thicker one (`f`).
- Familiar shapes first, simple enough to read at 22 pt. Leave out a detail before making it thinner.
- Sizes are close to SF Symbols at 100 pt: about 75 wide for squares, 80 for circles, up to 90 tall.
- Layers: the part that carries the meaning is `primary`, its container is `secondary`.

## Add an icon

1. Add the case to `Tern/Shared/Icon.swift`.
2. Add a function with the same name to `icons.py` and list it in `ALL`. `Pen` gives you the line weights; `p.pick(a, b, c)` sets a value for Ultralight, Regular and Black. Every weight needs the same lines in the same order, and the build stops if they differ.
3. Run `python3 Design/build.py --preview`. It rewrites the symbols, brand art and app icon in `Tern/Resources` and the website mark in `docs/tern.svg`, then updates `contact-sheet.png` and `app-icon-preview.png`. Larger sheets go to `/tmp/tern-design`.
4. Look at it at 22 pt next to its SF Symbol (add the match to `peers` in `preview.swift`).

Don't edit the files in `Assets.xcassets/Icons`, `Assets.xcassets/Brand` or `AppIcon.icon` by hand; the next build replaces them. Needs only Xcode and Python 3.
