Screenshot + markup tool for Radian, blending iOS's screenshot markup and Arc's. 

Also runs menu commands from the command bar, like Arc.

## Features
### Capture part of a page
`⇧⌘2` or `File > Capture...`. Element based select / click + drag.

![Pressing Shift-Command-2 on the Wikipedia article about radians, pointing at parts of it, and clicking the diagram to capture it](media/capture.webp)

### Resize it
Drag to resize the edges of the screenshot box or any drawn shape. `⇧` to preserve aspect ratio, `⌥` to resize from the centre. 

![Dragging the left edge of the capture, then a corner with Option and Shift held, until only the diagram is left](media/resize.webp)

### Shapes and arrows
`R` for rectangle, `O` for oval and A for an arrow. `⇧R` / `⇧O` for filled shapes. like resizing, `⇧` makes a square or circle and keeps an arrow at a whole angle, and `⌥` draws from the centre.

Click the shape button again to switch between filled / outline. Modifies the active shape if one is selected.

![Drawing a rectangle around a word, a circle around the diagram, an arrow between them and a filled rectangle over a line, then making that one an outline](media/shapes.webp)

### Pen
`P` for a standard pen tool. Click the button to select stroke thickness.

![Underlining a sentence, then choosing the thickest pen and yellow and circling the diagram](media/pen.webp)

### Text
`T` to create a text box. `Enter` when you're finished typing, `Esc` after typing selects it instead of continuing to have the text tool active. Double click to edit the text.

![Typing “Nice angle! :3”, moving it, and dragging its corner to make it larger](media/text.webp)

### Colour
Six standard colours + a colour picker. While the picker is active, click anywhere else to select from the page. Modifies the active shape.

![Choosing a color in the picker, then taking the blue of the circle from the page and drawing with it](media/colour.webp)

### Layer order
`[` and`]` to move the selected shape behind / in front of what's overlapping with it. Use `⇧` to send to back / bring to front.

![Moving a red rectangle in front of a blue and a green one, then all the way back and to the front](media/layers.webp)

### Undo, copy, save and share
`⌘Z` and `⇧⌘Z` undo and redo. `⌘C` to copy the picture and `⌘S` to save it to Downloads, and both close the capture. The buttons also have **Share**, and **Retake** to choose another part of the page.
![Undoing a rectangle, a circle and an arrow, redoing them, and copying the picture](media/finish.webp)

## Command bar
### Menu commands
`⌘T` or `⌘L`, type part of a command's name and press `Enter`. Works for what's in the menus, the tab's right click menu, your Spaces and folders. The ones you use most come first.

`Tab` in an empty bar (or `/` then space) only lists commands. Turn them off or move them in `Settings > Search`.

![Typing “capt” in the command bar to start a capture, then pressing Tab to list only commands and zooming in](media/commands.webp)

### Website searches
Searching one website looks like it does in Arc, in the website's colour.

![Typing “youtu” and pressing Tab to search YouTube for funny cats](media/search.webp)

Part of a shortcut is enough, so `@y` then `Space` or `Tab` searches YouTube if its shortcut is `@youtube`. If more than one matches, the first in `Settings > Search` is used. Only for shortcuts that start with a symbol, like `@`.

![Typing “@y” and pressing Space to search YouTube for funny cats](media/shortcut.webp)

## Shortcuts

| Key | Action |
|---|---|
| `⇧⌘2` | Starts a capture, or closes it |
| `V` | Select, move and resize |
| `R` / `⇧R` | Rectangle, filled rectangle |
| `O` / `⇧O` | Oval, filled oval |
| `A` | Arrow |
| `P` | Pen, then its widths |
| `T` | Text |
| `[`, `]` | One layer back or forward |
| `⇧[` / `⇧]` | Send to back / Bring to front |
| `⌫` | Delete |
| `⌘Z` / `⇧⌘Z` | Undo / redo |
| `⌘C` / `⌘S` | Copy / save to Downloads |
| `Esc` | Close a popup → deselect → close the capture |
