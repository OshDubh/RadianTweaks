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

## Features

### Capture part of a page

Press ⇧⌘2, or choose **File > Capture…**. Click a part of the page that lights up, or drag over any area.

![Pressing Shift-Command-2 on the Wikipedia article about radians, pointing at parts of it, and clicking the diagram to capture it](media/capture.webp)

### Resize it

Drag the edges or corners. Hold ⇧ to keep the proportions, ⌥ to resize from the center, or both. Everything you draw resizes the same way.

![Dragging the left edge of the capture, then a corner with Option and Shift held, until only the diagram is left](media/resize.webp)

### Shapes and arrows

Press R for a rectangle, O for an oval and A for an arrow. ⇧R and ⇧O draw filled ones. While you draw, ⇧ makes a square or circle, or keeps an arrow at a whole angle, and ⌥ draws from the center.

Clicking the button of the shape you're using switches between filled and outline. With a shape selected, its button changes that shape.

![Drawing a rectangle around a word, a circle around the diagram, an arrow between them and a filled rectangle over a line, then making that one an outline](media/shapes.webp)

### Pen

Press P to draw freely. Press it again to choose one of five widths.

![Underlining a sentence, then choosing the thickest pen and yellow and circling the diagram](media/pen.webp)

### Text

Press T and click where it goes. Return finishes it, and Esc also selects it. With V, you can move or resize anything you drew, and double-click a text to change it.

![Typing “Nice angle! :3”, moving it, and dragging its corner to make it larger](media/text.webp)

### Any color

After the six colors, there's a custom one with a picker and a hex code. While the picker is open, click anywhere on the page to use the color that's there. Changing the color also changes what's selected.

![Choosing a color in the picker, then taking the blue of the circle from the page and drawing with it](media/colour.webp)

### Layers

`[` and `]` move what's selected behind or in front of the next thing it overlaps. With ⇧, it goes all the way to the back or front.

![Moving a red rectangle in front of a blue and a green one, then all the way back and to the front](media/layers.webp)

### Undo, copy, save and share

⌘Z and ⇧⌘Z undo and redo. ⌘C copies the picture and ⌘S saves it to Downloads, and both close the capture. The buttons also have **Share**, and **Retake** to choose another part of the page.

![Undoing a rectangle, a circle and an arrow, redoing them, and copying the picture](media/finish.webp)

## Shortcuts

| Key | What it does |
|---|---|
| ⇧⌘2 | Starts a capture, or closes it |
| V | Select, move and resize |
| R, ⇧R | Rectangle, filled rectangle |
| O, ⇧O | Oval, filled oval |
| A | Arrow |
| P | Pen, then its widths |
| T | Text |
| `[`, `]` | One layer back or forward |
| ⇧`[`, ⇧`]` | All the way to the back or front |
| ⌫ | Deletes what's selected |
| ⌘Z, ⇧⌘Z | Undo, redo |
| ⌘C, ⌘S | Copy, save to Downloads |
| Esc | Closes a popup, then deselects, then closes the capture |

Closing a capture throws away what you drew, without asking.

## The code

It's in [`src/dylib/Patches/ScreenshotMarkup`](src/dylib/Patches/ScreenshotMarkup). [Compare it with the original](https://github.com/OshDubh/RadianTweaks/compare/super-original:main...screenshot-markup) to see everything that changed.

## License

[MIT](LICENSE), like RadianTweaks. The `radian` command that comes with it is under the [Apache License 2.0](radian-cli/LICENSE).

The recordings show the Wikipedia article [Radian](https://en.wikipedia.org/wiki/Radian), by [its contributors](https://en.wikipedia.org/w/index.php?title=Radian&action=history), and are under the same license, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The diagram in it is by [Lucas Vieira](https://commons.wikimedia.org/wiki/File:Circle_radians.gif), in the public domain.
