# Screenshot markup for Radian

Capture part of a page in [Radian](https://radian.to), draw on it, then copy, save or share it. Inspired by Arc's Capture.

It's a tweak called **Capture and Mark Up**, built on [RadianTweaks](https://github.com/super-original/RadianTweaks). Unofficial, and not affiliated with Lustral Studio. Needs Apple silicon and macOS 27.

## Install

Install Radian and open it once. You also need Apple's developer tools (`xcode-select --install`). Then run this in Terminal:

```sh
git clone https://github.com/OshDubh/RadianTweaks.git
cd RadianTweaks
./install.sh
```

Quit and reopen Radian, then turn on **Capture and Mark Up** in **Radian > Settings > Tweaks**.

If macOS asks whether Terminal can modify apps, allow it, since that's how the tweak gets into Radian. To update, run `git pull && ./install.sh` in that folder. The installer in the original RadianTweaks doesn't have this tweak, and replaces this version.

This also installs the other tweaks from RadianTweaks, which stay off unless you turn them on. [Its readme](https://github.com/super-original/RadianTweaks#readme) covers those, what it changes in Radian, and what to do if something goes wrong. To remove everything, choose **Remove** at the bottom of the Tweaks page.

## Capture

Press ⇧⌘2, or choose **File > Capture…**. Click a part of the page that lights up, or drag over any area.

Drag the edges or corners to resize it afterwards. Hold ⇧ to keep its proportions, ⌥ to resize from the center, or both.

## Draw

| Key | Tool |
|---|---|
| V | Select, move and resize what you drew |
| R, ⇧R | Rectangle, filled rectangle |
| O, ⇧O | Oval, filled oval |
| A | Arrow |
| P | Pen. Press it again to choose one of five widths |
| T | Text |

Clicking the button of the shape you're using switches between filled and outline. With a shape selected, its button changes that shape.

While you draw a shape, ⇧ makes it a square or circle, or keeps an arrow at a whole angle. ⌥ draws from the center.

## Colors

There are six colors, and a custom one at the end. Click that for a picker with a hex code. While it's open, click anywhere on the page to pick the color that's there. Changing the color also changes what's selected.

## Change and finish

| Key | What it does |
|---|---|
| `[`, `]` | Moves what's selected behind or in front of the next thing it overlaps |
| ⇧`[`, ⇧`]` | Moves it all the way to the back or front |
| ⌫ | Deletes what's selected |
| ⌘Z, ⇧⌘Z | Undo, redo |
| ⌘C | Copies the picture and closes the capture |
| ⌘S | Saves it to Downloads and closes the capture |
| Esc | Closes a popup, then deselects, then closes the capture |

The buttons also have **Share**, and **Retake** to choose another part of the page. Closing a capture throws away what you drew, without asking.

## The code

It's in [`src/dylib/Patches/ScreenshotMarkup`](src/dylib/Patches/ScreenshotMarkup). [Compare it with the original](https://github.com/OshDubh/RadianTweaks/compare/super-original:main...screenshot-markup) to see everything that changed.

## License

[MIT](LICENSE), like RadianTweaks. The `radian` command that comes with it is under the [Apache License 2.0](radian-cli/LICENSE).
