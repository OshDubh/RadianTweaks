// Lies over a page while part of it is captured. It shows a picture of the page, so nothing moves meanwhile, and is
// inside the view of the tab, so it stays with that tab.
import AppKit
import SwiftUI

@objc(RTCapture) final class Capture: NSView {
    private let picture: CGImage
    private let page = CALayer(), dim = CAShapeLayer(), outline = CAShapeLayer()
    private let markup = Markup()
    private var parts: [NSRect] = []
    private var start: NSPoint?
    private var chosen: NSRect?  // what's lit up
    private var resizing: (edges: Edges, original: NSRect, start: NSPoint, last: NSPoint, hasMoved: Bool)?
    private var canvas: MarkupCanvas?
    private var bar: NSView?
    private var popup: (kind: MarkPopup, view: NSView)?
    private var popupX: [MarkPopup: CGFloat] = [:]  // of their buttons, in the bar
    private var loupe: Loupe?
    private weak var field: NSTextField?  // the hex code, while it has the keyboard
    private var isPicking = false  // a color from the page
    private var hint: NSView?
    private let shareAnchor = NSView()
    private var focus: NSKeyValueObservation?
    private var mouse: Any?
    private var isPressed = false

    // MARK: Opening

    private static var isTaking = false
    private static let all = NSHashTable<Capture>.weakObjects()

    /// The page that's showing in the window in front, and how much of its view is behind the toolbar.
    private static var shown: (container: NSView, inset: CGFloat)? {
        guard let window = NSApp.keyWindow, let browser = BrowserWindow.all().first(where: { $0.window === window }),
              let tab = browser.tabs.first(where: \.active), let container = tab.container,
              container.window === window, !container.isHiddenOrHasHiddenAncestor, !container.visibleRect.isEmpty, !RTScreenTimeCovers(container) else { return nil }
        return (container, tab.topInset)
    }

    @objc static var isPossible: Bool { shown != nil }

    private static func open(in window: NSWindow?) -> Capture? {
        guard let window else { return nil }
        return all.allObjects.first { $0.window === window && !$0.isHiddenOrHasHiddenAncestor }
    }

    @objc static func toggle() {
        if let open = open(in: NSApp.keyWindow) { return open.close() }
        guard !isTaking, let (container, inset) = shown else { return NSSound.beep() }
        isTaking = true
        weak var capture: Capture?
        var early: [NSNumber] = []
        RTTakePicture(container, { [weak container] png in
            isTaking = false
            guard let container, container.window != nil, let png, let image = NSBitmapImageRep(data: png)?.cgImage else { return NSSound.beep() }
            // The picture also has what's behind the toolbar, which the page leaves empty.
            let hidden = CGFloat(image.height) - (container.bounds.height - inset) * (container.window?.backingScaleFactor ?? 2)
            let seen = hidden < 1 ? image : image.cropping(to: CGRect(x: 0, y: hidden.rounded(), width: CGFloat(image.width), height: CGFloat(image.height) - hidden.rounded())) ?? image
            let new = Capture(seen, in: container, below: inset)
            new.setParts(early)
            capture = new
        }, { places in
            early = places
            capture?.setParts(places)
        })
    }

    @objc static func closeAll() { for capture in all.allObjects { capture.close() } }

    private init(_ picture: CGImage, in container: NSView, below inset: CGFloat) {
        self.picture = picture
        super.init(frame: NSRect(x: 0, y: container.isFlipped ? inset : 0, width: container.bounds.width, height: container.bounds.height - inset))
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.masksToBounds = true
        page.contents = picture
        dim.fillColor = CGColor(gray: 0, alpha: 0.45)
        dim.fillRule = .evenOdd
        outline.fillColor = nil
        outline.strokeColor = CGColor(gray: 1, alpha: 0.9)
        outline.lineWidth = 1.5
        for each in [page, dim, outline] { layer?.addSublayer(each) }
        container.addSubview(self)
        Self.all.add(self)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Capture")
        window?.makeFirstResponder(self)
        showHint()
        point(at: window?.mouseLocationOutsideOfEventStream)
        fade(self, from: 0, to: 1)
        focus = window?.observe(\.firstResponder) { [weak self] _, _ in DispatchQueue.main.async { self?.keepKeys() } }
        // The last one that's added is asked first, so this is before Radian's.
        mouse = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .pressure]) { [weak self] event in
            self?.takeMouse(event) == true ? nil : event
        }
    }

    deinit { if let mouse { NSEvent.removeMonitor(mouse) } }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func keyDown(with event: NSEvent) {}

    /// Without those of the canvas, which are inside its edges.
    override func resetCursorRects() {
        if let resizing { return addCursorRect(bounds, cursor: resizing.edges.cursor) }
        guard let canvas, markup.shownPopup != .color else { return addCursorRect(bounds, cursor: .crosshair) }
        addCursorRects(in: bounds, around: canvas.frame) { point in
            let edges = Edges.at(point, of: canvas.frame)
            return !edges.isEmpty ? edges.cursor : canvas.frame.contains(point) ? nil : .arrow
        }
    }

    /// The picture stays at the top left when the window changes size.
    private var pictureSize: NSSize {
        let scale = window?.backingScaleFactor ?? 2
        return NSSize(width: CGFloat(picture.width) / scale, height: CGFloat(picture.height) / scale)
    }
    private var area: NSRect { NSRect(origin: .zero, size: pictureSize).intersection(bounds) }

    private func setParts(_ places: [NSNumber]) {
        let size = pictureSize, numbers = places.map(\.doubleValue)
        parts = stride(from: 0, to: numbers.count, by: 4).map {
            let x = (numbers[$0] * size.width).rounded(), y = (numbers[$0 + 1] * size.height).rounded()
            return NSRect(x: x, y: y, width: ((numbers[$0] + numbers[$0 + 2]) * size.width).rounded() - x, height: ((numbers[$0 + 1] + numbers[$0 + 3]) * size.height).rounded() - y)
        }
        if canvas == nil, start == nil { point(at: window?.mouseLocationOutsideOfEventStream) }
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        page.frame = NSRect(origin: .zero, size: pictureSize)
        CATransaction.commit()
        light(chosen, animated: false)
        placeBar()
        if let hint { hint.setFrameOrigin(NSPoint(x: ((bounds.width - hint.frame.width) / 2).rounded(), y: bounds.height - hint.frame.height - 24)) }
    }

    /// Dims everything but this.
    private func light(_ rect: NSRect?, animated: Bool) {
        let lit = rect ?? NSRect(x: bounds.midX, y: bounds.midY, width: 0, height: 0)
        let radius = canvas == nil ? min(6, lit.width / 2, lit.height / 2) : 0
        let hole = CGPath(roundedRect: lit, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let around = CGMutablePath()
        around.addRect(bounds.insetBy(dx: -1, dy: -1))
        around.addPath(hole)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, path) in [(dim, around as CGPath), (outline, hole)] {
            if animated, let from = layer.presentation()?.path ?? layer.path {
                let animation = CABasicAnimation(keyPath: "path")
                animation.fromValue = from
                animation.duration = 0.12
                animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer.add(animation, forKey: "path")
            } else {
                layer.removeAnimation(forKey: "path")
            }
            layer.path = path
        }
        outline.isHidden = rect == nil
        CATransaction.commit()
    }

    /// Radian looks out for presses on links, also when a capture is over them. It would keep the rest of the drag to
    /// open a preview, so what's pressed here goes straight to the window.
    private func takeMouse(_ event: NSEvent) -> Bool {
        guard let window, event.window === window else { return false }
        if isPicking { return pick(event) }
        let hit = hit(event.locationInWindow)
        let isHere = isPressed && event.type != .leftMouseDown || hit?.isDescendant(of: self) == true
        switch event.type {
        case .leftMouseDown:
            isPressed = isHere
            if isButton(hit) { break }
            if isHere, markup.shownPopup == .color {
                (isPressed, isPicking) = (false, true)
                return pick(event)
            }
            markup.popup = nil
        case .pressure: break  // the first ones come before the press
        default: guard isPressed else { return false }
        }
        guard isHere else { return false }
        if event.type == .leftMouseUp { isPressed = false }
        window.sendEvent(event)
        return true
    }

    private func hit(_ place: NSPoint) -> NSView? { window?.contentView?.superview?.hitTest(place) }
    private func isButton(_ view: NSView?) -> Bool { [bar, popup?.view].contains { $0.map { view?.isDescendant(of: $0) == true } == true } }

    // MARK: Picking a color

    /// The color is the one where the pointer lets go. On the buttons, that's none.
    private func pick(_ event: NSEvent) -> Bool {
        if event.type != .pressure { showLoupe(at: event.locationInWindow) }
        guard event.type == .leftMouseUp else { return true }
        isPicking = false
        if loupe?.isHidden == false, let color = loupe?.color {
            markup.use(custom: color)
            markup.popup = nil
        }
        return true
    }

    private func showLoupe(at place: NSPoint?) {
        guard let loupe else { return }
        loupe.isHidden = true
        guard let place, let canvas, !isButton(hit(place)) else { return }
        let point = convert(place, from: nil)
        guard area.contains(point) else { return }
        loupe.pixels = canvas.pixels(around: point, count: Loupe.count)
        let above = point.y - Loupe.size - 16
        loupe.setFrameOrigin(NSPoint(x: max(4, min(point.x - Loupe.size / 2, bounds.width - Loupe.size - 4)), y: above >= 4 ? above : point.y + 16))
        loupe.isHidden = false
    }

    // MARK: Choosing

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        showLoupe(at: event.locationInWindow)
        if start == nil { point(at: event.locationInWindow) }
    }
    override func mouseExited(with event: NSEvent) {
        if !isPicking { showLoupe(at: nil) }
        if start == nil { point(at: nil) }
    }

    /// Lights up the smallest part of the page there.
    private func point(at place: NSPoint?) {
        guard canvas == nil else { return }
        let area = area
        let part = place.map { convert($0, from: nil) }.flatMap { point in
            area.contains(point) ? parts.filter { $0.contains(point) }.min { $0.width * $0.height < $1.width * $1.height } ?? area : nil
        }
        guard part != chosen else { return }
        let isFirst = chosen == nil
        chosen = part
        light(part, animated: !isFirst && !Motion.isReduced)
    }

    override func mouseDown(with event: NSEvent) {
        let place = convert(event.locationInWindow, from: nil)
        if let canvas {
            let edges = Edges.at(place, of: canvas.frame)
            if !edges.isEmpty {
                resizing = (edges, canvas.frame, place, place, false)
                return canvas.keepTyping()
            }
            canvas.endTyping()
        }
        window?.makeFirstResponder(self)
        guard canvas == nil else { return markup.select(nil) }
        point(at: event.locationInWindow)
        start = place
    }

    override func mouseDragged(with event: NSEvent) {
        if resizing != nil {
            resizing?.last = convert(event.locationInWindow, from: nil)
            return resize(event.modifierFlags)
        }
        guard let start else { return }
        let end = convert(event.locationInWindow, from: nil)
        guard hint?.isHidden == true || hypot(end.x - start.x, end.y - start.y) >= 4 else { return }
        hint?.isHidden = true
        chosen = Mark.box(start, end).integral.intersection(area)
        light(chosen, animated: false)
    }

    /// Shift keeps the shape, Option the center. Keys go here during a drag, also one on the canvas.
    override func flagsChanged(with event: NSEvent) { keysChanged(event.modifierFlags) }

    private func keysChanged(_ keys: NSEvent.ModifierFlags) {
        if resizing != nil { resize(keys) } else { canvas?.keysChanged(keys) }
    }

    private func resize(_ keys: NSEvent.ModifierFlags) {
        guard let (edges, original, start, last, hasMoved) = resizing, last != start else { return }
        let (a, b) = edges.resize(original, x: last.x - start.x, y: last.y - start.y, keepsRatio: keys.contains(.shift), fromCenter: keys.contains(.option), within: area)
        let part = Mark.box(NSPoint(x: a.x.rounded(), y: a.y.rounded()), NSPoint(x: b.x.rounded(), y: b.y.rounded()))
        markup.resize(to: part, isFirst: !hasMoved)
        resizing?.hasMoved = true
        show(part)
        edges.cursor.set()  // moving views brings back the arrow
    }

    private func show(_ part: NSRect) {
        chosen = part
        canvas?.show(part)
        light(part, animated: false)
        placeBar()
        window?.invalidateCursorRects(for: self)
    }

    override func mouseUp(with event: NSEvent) {
        if resizing != nil {
            resizing = nil
            window?.invalidateCursorRects(for: self)
        }
        guard start != nil else { return }
        start = nil
        hint?.isHidden = false
        guard let part = chosen?.intersection(area), part.width >= 4, part.height >= 4 else { return point(at: event.locationInWindow) }
        choose(part)
    }

    private func choose(_ part: NSRect) {
        let canvas = MarkupCanvas(picture, size: pictureSize, part: part, markup: markup)
        self.canvas = canvas
        markup.start(with: part)
        chosen = part
        hint?.removeFromSuperview()
        hint = nil
        addSubview(canvas)
        light(part, animated: false)
        window?.invalidateCursorRects(for: self)
        showBar()
        watchMarkup()
    }

    // MARK: Buttons

    private static let margin: CGFloat = 12

    private func showBar() {
        let actions = CaptureActions(
            undo: { [weak self] in self?.change { $0.undo() } }, redo: { [weak self] in self?.change { $0.redo() } },
            retake: { [weak self] in self?.retake() }, share: { [weak self] in self?.share() },
            save: { [weak self] in self?.save() }, copy: { [weak self] in self?.copyPicture() }, close: { [weak self] in self?.close() })
        func make(narrow: Bool) -> NSView {
            let host = CaptureHost(rootView: CaptureBar(markup: markup, isNarrow: narrow, actions: actions) { [weak self] in self?.popupX[$0] = $1 })
            host.setFrameSize(host.fittingSize)
            return host
        }
        var new = make(narrow: false)
        if new.frame.width > bounds.width - 2 * Self.margin { new = make(narrow: true) }
        bar = new
        addSubview(new)
        placeBar()
        fade(new, from: 0, to: 1)
    }

    /// Below what's captured, or above it, or else on it.
    private func placeBar() {
        guard let bar, let chosen else { return }
        let size = bar.frame.size, below = chosen.maxY + Self.margin, above = chosen.minY - Self.margin - size.height
        let y = below + size.height <= bounds.height - Self.margin ? below : above >= Self.margin ? above : bounds.height - Self.margin - size.height
        let x = max(Self.margin, min(chosen.midX - size.width / 2, bounds.width - Self.margin - size.width))
        bar.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
        placePopup()
    }

    private func showPopup() {
        guard markup.shownPopup != popup?.kind else { return }
        if let old = popup?.view {
            if isFocused(old) {
                window?.makeFirstResponder(self)
                canvas?.keepTyping()
            }
            popup = nil
            fade(old, from: 1, to: 0) { $0.removeFromSuperview() }
        }
        loupe?.removeFromSuperview()
        loupe = nil
        window?.invalidateCursorRects(for: self)
        guard let kind = markup.shownPopup else { return }
        let new: NSView = kind == .width ? CaptureHost(rootView: PenWidths(markup: markup)) : CaptureHost(rootView: CustomColor(markup: markup))
        new.setFrameSize(new.fittingSize)
        popup = (kind, new)
        if kind == .color {
            let loupe = Loupe(frame: NSRect(x: 0, y: 0, width: Loupe.size, height: Loupe.size))
            loupe.isHidden = true
            self.loupe = loupe
            addSubview(loupe)
        }
        addSubview(new)
        placePopup()
        fade(new, from: 0, to: 1)
    }

    private func isFocused(_ view: NSView) -> Bool { (window?.firstResponder as? NSView)?.isDescendant(of: view) == true }

    /// At its button, on the side of the bar where it doesn't cover what's captured, if there's room.
    private func placePopup() {
        guard let bar, let (kind, popup) = popup, let chosen else { return }
        let size = popup.frame.size, above = bar.frame.minY - 8 - size.height, below = bar.frame.maxY + 8
        let fitsAbove = above >= Self.margin, fitsBelow = below + size.height <= bounds.height - Self.margin
        let x = max(Self.margin, min(bar.frame.minX + (popupX[kind] ?? 0) - size.width / 2, bounds.width - Self.margin - size.width))
        let y = fitsBelow && (bar.frame.midY > chosen.midY || !fitsAbove) ? below : max(Self.margin, above)
        popup.setFrameOrigin(NSPoint(x: x.rounded(), y: y))
    }

    private func watchMarkup() {
        withObservationTracking { _ = (markup.tool, markup.current, markup.marks, markup.selected, markup.area, markup.shownPopup) } onChange: { [weak self, weak canvas] in
            DispatchQueue.main.async {
                guard let self, let canvas, canvas === self.canvas else { return }
                self.watchMarkup()
                if canvas.frame != self.markup.area { self.show(self.markup.area) }  // undone
                self.showPopup()
                canvas.update()
            }
        }
    }

    private func change(_ change: (Markup) -> Void) {
        canvas?.endTyping()
        change(markup)
    }

    private func retake() {
        canvas?.endTyping()
        canvas?.removeFromSuperview()
        bar?.removeFromSuperview()
        popup?.view.removeFromSuperview()
        loupe?.removeFromSuperview()
        (canvas, bar, popup, loupe, chosen) = (nil, nil, nil, nil, nil)
        markup.popup = nil
        markup.clear()
        light(nil, animated: false)
        window?.makeFirstResponder(self)
        window?.invalidateCursorRects(for: self)
        showHint()
        point(at: window?.mouseLocationOutsideOfEventStream)
    }

    private func copyPicture() {
        guard let png = canvas?.png() else { return NSSound.beep() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        finish("Copied")
    }

    private func save() {
        guard let png = canvas?.png(), let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return NSSound.beep() }
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Capture " + time.string(from: Date())
        var file = folder.appendingPathComponent(name + ".png"), number = 2
        while FileManager.default.fileExists(atPath: file.path) {
            file = folder.appendingPathComponent("\(name) \(number).png")
            number += 1
        }
        do { try png.write(to: file, options: .withoutOverwriting) } catch {
            if let window { NSAlert(error: error).beginSheetModal(for: window) }
            return
        }
        finish("Saved to Downloads") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    }

    private func share() {
        guard let bar, let window, let png = canvas?.png(), let image = NSImage(data: png) else { return NSSound.beep() }
        // Below the button, which was just clicked. macOS only points at whole views.
        let x = convert(window.mouseLocationOutsideOfEventStream, from: nil).x
        shareAnchor.frame = NSRect(x: min(max(bar.frame.minX, x - 14), bar.frame.maxX - 28), y: bar.frame.minY, width: 28, height: bar.frame.height)
        addSubview(shareAnchor, positioned: .below, relativeTo: bar)
        let item = NSPreviewRepresentingActivityItem(item: image, title: "Capture", image: image, icon: nil)
        NSSharingServicePicker(items: [item]).show(relativeTo: shareAnchor.bounds, of: shareAnchor, preferredEdge: .minY)
    }

    // MARK: Keys

    /// Takes the keyboard back from the page below. With the pointer over a link, Shift makes Radian get a preview of it
    /// ready, and the page gets the keyboard when Radian drops that again.
    private func keepKeys() {
        guard focus != nil, let window, let container = superview, !isHiddenOrHasHiddenAncestor else { return }
        let holder = window.firstResponder as? NSView
        if let holder, holder.isDescendant(of: self) {
            field = popup.flatMap { holder.isDescendant(of: $0.view) ? (holder as? NSTextView)?.delegate as? NSTextField : nil }
            return
        }
        guard window.firstResponder === window || holder?.isDescendant(of: container) == true else { return }
        if popup != nil, let field, field.window === window {
            window.makeFirstResponder(field)
            field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)  // or the next key replaces all of it
        } else if let canvas, canvas.isTyping { canvas.keepTyping() } else { window.makeFirstResponder(self) }
        keysChanged(NSEvent.modifierFlags)  // the page got that change
    }

    /// Whether this was for a capture, or starts one.
    @objc static func handleKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        // By its place on the keyboard: with Shift, many layouts have something else than @ on it.
        if event.keyCode == 19, flags == [.command, .shift] {
            guard event.window === NSApp.keyWindow, open(in: event.window) != nil || isPossible else { return false }
            if !event.isARepeat { toggle() }
            return true
        }
        guard let capture = open(in: event.window) else { return false }
        capture.keepKeys()
        guard let focus = event.window?.firstResponder as? NSView, focus.isDescendant(of: capture) else { return false }
        return capture.handle(event, flags)
    }

    private func handle(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> Bool {
        // Shift would make another character of a bracket.
        let key = (flags == .shift ? event.characters(byApplyingModifiers: []) : event.charactersIgnoringModifiers)?.lowercased()
        if event.keyCode == 53, markup.shownPopup != nil {
            markup.popup = nil
            return true
        }
        if let popup, isFocused(popup.view) { return false }
        if let canvas, canvas.isTyping {
            switch (key, flags) {
            case ("z", .command): canvas.undoTyping()
            case ("z", [.command, .shift]): canvas.redoTyping()
            case ("s", .command): save()
            case ("c", .command) where !canvas.hasSelectedLetters: copyPicture()
            default: return false
            }
            return true
        }
        switch (event.keyCode, key, flags) {
        case (53, _, _):
            if event.isARepeat { break }  // held a little long to finish a text, which isn't about the capture
            if markup.selected != nil { markup.select(nil) } else { close() }
        case _ where canvas == nil: return false
        case (51, _, []), (117, _, []): markup.removeSelected()
        case (_, "[", []), (_, "[", .shift): markup.moveSelected(forward: false, allTheWay: flags == .shift)
        case (_, "]", []), (_, "]", .shift): markup.moveSelected(forward: true, allTheWay: flags == .shift)
        case (_, "c", .command): copyPicture()
        case (_, "s", .command): save()
        case (_, "z", .command): change { $0.undo() }
        case (_, "z", [.command, .shift]): change { $0.redo() }
        case (_, _, []), (_, _, .shift):
            guard let tool = MarkTool.allCases.first(where: { $0.key == key }), tool.canBeFilled || flags == [] else { return false }
            if event.isARepeat { break }
            if tool.canBeFilled { markup.use(tool, isFilled: flags == .shift) } else { markup.press(tool) }
        default: return false
        }
        return true
    }

    // MARK: Closing

    private func close() {
        Self.all.remove(self)
        focus = nil
        // Typing goes to the page again.
        if let focus = window?.firstResponder as? NSView, focus.isDescendant(of: self), let page = superview?.subviews.first(where: { $0 !== self }) {
            window?.makeFirstResponder(Self.focusable(page))
        }
        fade(self, from: 1, to: 0) { $0.removeFromSuperview() }
    }

    private static func focusable(_ view: NSView) -> NSView? { view.acceptsFirstResponder ? view : view.subviews.lazy.compactMap(focusable).first }

    /// Closes, and says what happened.
    private func finish(_ text: String, click: (() -> Void)? = nil) {
        let container = superview
        close()
        guard let container else { return }
        let note = CaptureHost(rootView: CaptureNote(text: text, symbol: "checkmark"))
        note.click = click
        note.setFrameSize(note.fittingSize)
        let y = container.isFlipped ? container.bounds.height - note.frame.height - 24 : 24
        note.setFrameOrigin(NSPoint(x: ((container.bounds.width - note.frame.width) / 2).rounded(), y: y))
        note.autoresizingMask = [.minXMargin, .maxXMargin, container.isFlipped ? .minYMargin : .maxYMargin]
        container.addSubview(note)
        fade(note, from: 0, to: 1)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text])
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { fade(note, from: 1, to: 0) { $0.removeFromSuperview() } }
    }

    private func showHint() {
        let hint = CaptureHost(rootView: CaptureNote(text: "Click or drag to capture part of this page"))
        hint.passes = true
        hint.setFrameSize(hint.fittingSize)
        self.hint = hint
        addSubview(hint)
        needsLayout = true
    }
}

private func fade(_ view: NSView, from: CGFloat, to: CGFloat, then: ((NSView) -> Void)? = nil) {
    view.alphaValue = from
    NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.15
        view.animator().alphaValue = to
    } completionHandler: { then?(view) }
}

private final class CaptureHost<Content: View>: NSHostingView<Content> {
    var passes = false  // clicks go to what's below
    var click: (() -> Void)?
    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { passes ? nil : click == nil ? super.hitTest(point) : frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { if let click { click() } else { super.mouseDown(with: event) } }
    override func resetCursorRects() { if !passes { addCursorRect(bounds, cursor: .arrow) } }
}
