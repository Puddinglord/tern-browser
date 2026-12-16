# Tern's look

A tern climbing to the right, drawn in three parts: a pair of swept wings, a forked body and the black cap. Both sides match exactly; the tilt is what gives it movement. `mark.py` holds the only drawing of the bird; the app icon, logo, `tern.mark` symbol and empty screen are all made from it.

## Colors

| | Light | Dark |
|---|---|---|
| Accent (slate) | `#4A6583` | `#8FB0D0` |
| Bird in the logo | `#4A6583` | `#F4F8FB` |
| Cap | `#14202C` | `#8FB0D0` |
| App icon sky | `#A9C6E0` to `#4A6A8B` | `#2B3D50` to `#0F171F` |

The app icon's bird is white, with a paler blue on the wings so they sit behind the body.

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
3. Run `python3 Design/build.py --preview`. It rewrites the symbols, brand art and app icon in `Tern/Resources`, then updates `contact-sheet.png` and `app-icon-preview.png`. Larger sheets go to `/tmp/tern-design`.
4. Look at it at 22 pt next to its SF Symbol (add the match to `peers` in `preview.swift`).

Don't edit the files in `Assets.xcassets/Icons`, `Assets.xcassets/Brand` or `AppIcon.icon` by hand; the next build replaces them. Needs only Xcode and Python 3.
