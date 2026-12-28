// What people draw on a capture. The view and the picture that's copied or saved are drawn by the same code.
import AppKit

enum MarkTool: String, CaseIterable {
    case select = "Select", rectangle = "Rectangle", oval = "Oval", arrow = "Arrow", pen = "Pen", text = "Text"

    var symbol: String {
        switch self {
        case .select: "cursorarrow"
        case .rectangle: "rectangle"
        case .oval: "circle"
        case .arrow: "arrow.up.right"
        case .pen: "scribble"
        case .text: "textformat"
        }
    }

    var canBeFilled: Bool { self == .rectangle || self == .oval }

    /// The first letter, or the one design tools use.
    var key: String { self == .select ? "v" : rawValue.prefix(1).lowercased() }
}

struct Mark {
    static let font = NSFont.systemFont(ofSize: 20, weight: .semibold)
    static let colors: [(name: String, color: NSColor)] = [
        ("Red", .init(srgbRed: 0.96, green: 0.22, blue: 0.2, alpha: 1)), ("Yellow", .init(srgbRed: 1, green: 0.8, blue: 0, alpha: 1)),
        ("Green", .init(srgbRed: 0.16, green: 0.7, blue: 0.32, alpha: 1)), ("Blue", .init(srgbRed: 0.13, green: 0.47, blue: 0.98, alpha: 1)),
        ("Black", .init(srgbRed: 0, green: 0, blue: 0, alpha: 1)), ("White", .init(srgbRed: 1, green: 1, blue: 1, alpha: 1)),
    ]

    static let widths: [(name: String, width: CGFloat)] = [("Thinnest", 2), ("Thin", 4), ("Medium", 7), ("Thick", 11), ("Thickest", 16)]

    let tool: MarkTool
    var color: NSColor
    var width: CGFloat = 4  // of the line
    var points: [NSPoint]
    var text = ""
    var isFilled = false
    private(set) var scale: CGFloat = 1  // of the text

    init(tool: MarkTool, color: NSColor, points: [NSPoint], text: String = "") { (self.tool, self.color, self.points, self.text) = (tool, color, points, text) }

    /// Too small to be on purpose. A click with the pen draws a dot.
    var isEmpty: Bool {
        switch tool {
        case .pen: false
        case .text: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        default: hypot(end.x - start.x, end.y - start.y) < 4
        }
    }

    private var start: NSPoint { points[0] }
    private var end: NSPoint { points[points.count - 1] }
    private var attributes: [NSAttributedString.Key: Any] { [.font: Self.font, .foregroundColor: color] }

    /// Everything it covers, without the width of its line.
    var box: NSRect {
        if tool == .text {
            let size = (text as NSString).size(withAttributes: attributes)
            return NSRect(x: start.x, y: start.y, width: size.width * scale, height: size.height * scale)
        }
        return points.dropFirst().reduce(NSRect(origin: start, size: .zero)) { Self.box(NSPoint(x: min($0.minX, $1.x), y: min($0.minY, $1.y)), NSPoint(x: max($0.maxX, $1.x), y: max($0.maxY, $1.y))) }
    }

    static func box(_ a: NSPoint, _ b: NSPoint) -> NSRect { NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)) }

    // MARK: Changing

    /// Shift makes squares, circles, and arrows at whole angles. Option draws from the center.
    mutating func drag(from start: NSPoint, to point: NSPoint, straight: Bool, fromCenter: Bool) {
        if tool == .pen { return points.append(point) }
        let x = point.x - start.x, y = point.y - start.y
        var end = point
        if straight, tool == .arrow {
            let angle = (atan2(y, x) / (.pi / 4)).rounded() * .pi / 4, length = hypot(x, y)
            end = NSPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
        } else if straight {
            let side = max(abs(x), abs(y))
            end = NSPoint(x: start.x + (x < 0 ? -side : side), y: start.y + (y < 0 ? -side : side))
        }
        points = [fromCenter ? NSPoint(x: 2 * start.x - end.x, y: 2 * start.y - end.y) : start, end]
    }

    mutating func move(x: CGFloat, y: CGFloat) { points = points.map { NSPoint(x: $0.x + x, y: $0.y + y) } }

    /// The frame around it when it's selected.
    var frame: NSRect { box.insetBy(dx: -4 - width / 2, dy: -4 - width / 2) }

    /// A dot has nothing to resize.
    func edges(at point: NSPoint) -> Edges { box.size == .zero ? [] : Edges.at(point, of: frame) }

    /// Letters keep their shape.
    mutating func resize(_ edges: Edges, x: CGFloat, y: CGFloat, keepsRatio: Bool, fromCenter: Bool) {
        let old = box, (a, b) = edges.resize(old, x: x, y: y, keepsRatio: keepsRatio || tool == .text, fromCenter: fromCenter)
        if tool == .text {
            let new = Self.box(a, b)
            scale *= new.height / old.height
            points = [new.origin]
            return
        }
        // A level or upright line has no height or width to stretch, so one of its ends goes along.
        let isFalling = edges.contains(.left) == edges.contains(.top)
        points = points.map { point in
            var x = (point.x - old.minX) / old.width, y = (point.y - old.minY) / old.height
            if old.width == 0 { x = isFalling ? y : 1 - y }
            if old.height == 0 { y = isFalling ? x : 1 - x }
            return NSPoint(x: a.x + (b.x - a.x) * x, y: a.y + (b.y - a.y) * y)
        }
    }

    // MARK: Drawing

    private var path: NSBezierPath {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        switch tool {
        case .select: break
        case .rectangle, .oval:
            // One without any width or height wouldn't be drawn at all.
            let box = NSRect(origin: box.origin, size: NSSize(width: max(0.1, box.width), height: max(0.1, box.height)))
            if tool == .oval { path.appendOval(in: box) } else { path.appendRoundedRect(box, xRadius: min(6, box.width / 2), yRadius: min(6, box.height / 2)) }
        case .arrow:
            let angle = atan2(end.y - start.y, end.x - start.x), head = min(18, max(10, hypot(end.x - start.x, end.y - start.y) * 0.4))
            path.move(to: start)
            path.line(to: end)
            path.move(to: NSPoint(x: end.x - cos(angle - .pi / 5) * head, y: end.y - sin(angle - .pi / 5) * head))
            path.line(to: end)
            path.line(to: NSPoint(x: end.x - cos(angle + .pi / 5) * head, y: end.y - sin(angle + .pi / 5) * head))
        case .pen:
            // Rounds the corners between the places the pointer was seen.
            path.move(to: start)
            for (point, next) in zip(points, points.dropFirst()) { path.curve(to: NSPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), controlPoint: point) }
            path.line(to: end)
        case .text: path.appendRect(box)
        }
        return path
    }

    /// Into a flipped context.
    func draw() {
        if tool == .text {
            NSGraphicsContext.saveGraphicsState()
            let place = NSAffineTransform()
            place.translateX(by: start.x, yBy: start.y)
            place.scale(by: scale)
            place.concat()
            (text as NSString).draw(at: .zero, withAttributes: attributes)
            return NSGraphicsContext.restoreGraphicsState()
        }
        color.set()
        path.stroke()
        if isFilled { path.fill() }
    }

    /// Also anywhere on a filled one.
    func isOnLine(_ point: NSPoint) -> Bool {
        if isFilled, isInside(point) { return true }
        return tool == .text ? box.contains(point) : path.cgPath.copy(strokingWithWidth: width + 10, lineCap: .round, lineJoin: .round, miterLimit: 10).contains(point)
    }
    func isInside(_ point: NSPoint) -> Bool { tool.canBeFilled && path.contains(point) }

    /// Whether they cover the same place, so it matters which one is in front. The inside of an outline doesn't count.
    func overlaps(_ other: Mark) -> Bool { covered.contains { part in other.covered.contains { $0.intersects(part) } } }

    private var covered: [CGPath] {
        let shape = path.cgPath
        if tool == .text { return [shape] }
        let line = shape.copy(strokingWithWidth: path.lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)
        return isFilled ? [line, shape] : [line]
    }
}

/// What a button shows when it's pressed again.
enum MarkPopup { case width, color }

@Observable final class Markup {
    private(set) var tool = MarkTool.rectangle
    private(set) var color = 0  // after the last one, it's the custom one
    private(set) var custom: NSColor?
    private(set) var filled: Set<MarkTool> = []  // the shapes that are drawn filled
    private(set) var width = 1  // of the pen
    var popup: MarkPopup?
    private(set) var marks: [Mark] = []
    private(set) var selected: Int?
    private(set) var area = NSRect.zero  // the captured part of the page
    private var past: [State] = []
    private var future: [State] = []
    private typealias State = (marks: [Mark], area: NSRect)

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// Whether it's in use, or what's selected was drawn with it.
    private func isActive(_ tool: MarkTool) -> Bool { tool == self.tool || selected.map { marks[$0].tool } == tool }
    var shownPopup: MarkPopup? { popup == .width && !isActive(.pen) ? nil : popup }
    var current: NSColor { color < Mark.colors.count ? Mark.colors[color].color : custom ?? Mark.colors[0].color }

    func use(_ tool: MarkTool) { (self.tool, selected, popup) = (tool, nil, nil) }

    func use(_ shape: MarkTool, isFilled: Bool) {
        if isFilled { filled.insert(shape) } else { filled.remove(shape) }
        use(shape)
    }

    /// Its button. Once it's active, a shape switches between filled and outline, and the pen shows its widths.
    func press(_ tool: MarkTool) {
        guard isActive(tool), tool == .pen || tool.canBeFilled else { return use(tool) }
        if tool == .pen { return popup = popup == .width ? nil : .width }
        filled.formSymmetricDifference([tool])
        if let selected { change { $0[selected].isFilled = filled.contains(tool) } }
    }

    func use(width: Int) {
        self.width = width
        if let selected, marks[selected].width != Mark.widths[width].width { change { $0[selected].width = Mark.widths[width].width } }
    }

    func use(color: Int) {
        self.color = color
        if popup == .color { popup = nil }
        if let selected { change { $0[selected].color = current } }
    }

    /// The last color's button. It uses that color, and shows more of them once it's in use, or if there's none yet.
    func pressCustom() {
        if custom != nil, color != Mark.colors.count { use(color: Mark.colors.count) } else { popup = popup == .color ? nil : .color }
    }

    /// There's one custom color, so a new one takes its place. While it's dragged, `isFirst` is set once.
    func use(custom hex: Int, isFirst: Bool = true) {
        guard hex != current.hex else { return }
        match(NSColor(hex: hex))
        guard let selected else { return }
        if isFirst { change { _ in } }
        marks[selected].color = current
    }

    /// Makes this the color in use, without changing what's selected.
    func match(_ color: NSColor) {
        self.color = Mark.colors.firstIndex { $0.color == color } ?? Mark.colors.count
        if self.color == Mark.colors.count { custom = color }
    }

    func add(_ mark: Mark) { if !mark.isEmpty { change { $0.append(mark) } } }

    /// A text that was typed, instead of the one it was before. Returns where it is, unless it's empty.
    func put(_ mark: Mark, at index: Int?) -> Int? {
        guard let index else {
            add(mark)
            return mark.isEmpty ? nil : marks.count - 1
        }
        if mark.isEmpty {
            change { $0.remove(at: index) }
            return nil
        }
        if mark.text != marks[index].text || mark.color != marks[index].color { change { $0[index] = mark } }
        return index
    }

    func removeSelected() {
        guard let selected else { return }
        self.selected = nil
        change { $0.remove(at: selected) }
    }

    /// Past the next one it overlaps, as going past the others wouldn't change anything, or past all of them.
    func moveSelected(forward: Bool, allTheWay: Bool) {
        guard let selected else { return }
        let mark = marks[selected]
        let next = allTheWay ? (forward ? marks.count - 1 : 0) : forward ? marks.indices.first { $0 > selected && marks[$0].overlaps(mark) } : marks.indices.last { $0 < selected && marks[$0].overlaps(mark) }
        guard let next, next != selected else { return }
        change { $0.insert($0.remove(at: selected), at: next) }
        self.selected = next
    }

    /// The one in front, by its line first, so one inside another can be reached.
    func select(at point: NSPoint) { select(marks.lastIndex { $0.isOnLine(point) } ?? marks.lastIndex { $0.isInside(point) }) }

    /// The buttons then show how it looks, and the next one looks the same.
    func select(_ index: Int?) {
        selected = index
        guard let mark = index.map({ marks[$0] }) else { return }
        match(mark.color)
        if mark.isFilled { filled.insert(mark.tool) } else { filled.remove(mark.tool) }
        if mark.tool == .pen { width = Mark.widths.firstIndex { $0.width == mark.width } ?? width }
    }

    /// Not one that's behind a filled shape.
    func text(at point: NSPoint) -> Int? {
        marks.lastIndex { ($0.tool == .text || $0.isFilled) && $0.isOnLine(point) }.flatMap { marks[$0].tool == .text ? $0 : nil }
    }

    /// While it's dragged, `isFirst` is set once, so all of that is undone at once.
    func replaceSelected(with mark: Mark, isFirst: Bool) {
        guard let selected else { return }
        if isFirst { change { _ in } }
        marks[selected] = mark
    }

    func start(with area: NSRect) { self.area = area }
    func resize(to area: NSRect, isFirst: Bool) {
        if isFirst { change { _ in } }
        self.area = area
    }

    func undo() { step(from: &past, to: &future) }
    func redo() { step(from: &future, to: &past) }
    func clear() { (marks, selected, past, future) = ([], nil, [], []) }

    private func change(_ change: (inout [Mark]) -> Void) {
        past.append((marks, area))
        future = []
        change(&marks)
    }

    private func step(from: inout [State], to: inout [State]) {
        guard let state = from.popLast() else { return }
        to.append((marks, area))
        (marks, area, selected) = (state.marks, state.area, nil)
    }
}

/// The captured part of the page, to draw on. Its coordinates are those of the whole page, so what's drawn stays where it
/// is when the part changes.
final class MarkupCanvas: NSView, NSTextViewDelegate {
    private let picture: CGImage  // of the whole page
    private let pageSize: NSSize
    private let markup: Markup
    private var current: Mark?    // being drawn
    private var original: Mark?   // the selected one, before it was dragged
    private var edges: Edges = []  // of that one, if it's being resized
    private var start = NSPoint.zero, last = NSPoint.zero
    private var hasMoved = false
    private var typing: NSTextView?
    private var edited: Int?       // the text that was there before, if it's that one
    private let undoer = UndoManager()

    init(_ picture: CGImage, size: NSSize, part: NSRect, markup: Markup) {
        self.picture = picture
        self.pageSize = size
        self.markup = markup
        super.init(frame: part)
        wantsLayer = true
        layer?.masksToBounds = true
        show(part)
    }

    func show(_ part: NSRect) {
        frame = part
        setBoundsOrigin(part.origin)
        needsDisplay = true
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// The edges are the capture's, which resizes this.
    override func hitTest(_ point: NSPoint) -> NSView? { Edges.at(point, of: frame).isEmpty ? super.hitTest(point) : nil }

    override func resetCursorRects() {
        let inner = bounds.insetBy(dx: Edges.inside, dy: Edges.inside), cursor: NSCursor = markup.tool == .text ? .iBeam : markup.tool == .select ? .arrow : .crosshair
        if !edges.isEmpty { return addCursorRect(inner, cursor: edges.cursor) }
        if markup.shownPopup == .color { return addCursorRect(inner, cursor: .crosshair) }
        guard let selected = markup.selected.map({ markup.marks[$0] }) else { return addCursorRect(inner, cursor: cursor) }
        addCursorRects(in: inner, around: selected.frame) { point in
            let edges = selected.edges(at: point)
            return edges.isEmpty ? cursor : edges.cursor
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        drawResult()
        current?.draw()
        guard let around = typing?.frame.insetBy(dx: -6, dy: -6) ?? markup.selected.map({ markup.marks[$0].frame }) else { return }
        let frame = NSBezierPath(roundedRect: around, xRadius: 4, yRadius: 4)
        frame.lineWidth = 1.5
        NSColor.controlAccentColor.setStroke()
        frame.stroke()
    }

    private func drawResult(withMarks: Bool = true) {
        NSImage(cgImage: picture, size: pageSize).draw(in: NSRect(origin: .zero, size: pageSize), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        if withMarks { for (index, mark) in markup.marks.enumerated() where index != edited { mark.draw() } }
    }

    // MARK: Pointer

    private var color: NSColor { markup.current }
    private func place(_ event: NSEvent) -> NSPoint { convert(event.locationInWindow, from: nil) }

    /// The markup has changed.
    func update() {
        if markup.tool == .text { colorTyping() } else { endTyping() }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = place(event)
        (start, last, hasMoved) = (point, point, false)
        endTyping()
        window?.makeFirstResponder(superview)
        switch markup.tool {
        case .select:
            edges = markup.selected.map { markup.marks[$0].edges(at: point) } ?? []
            if edges.isEmpty {
                markup.select(at: point)
                if event.clickCount == 2, markup.text(at: point) != nil {
                    markup.use(.text)
                    return type(at: point)
                }
            }
            original = markup.selected.map { markup.marks[$0] }
        case .text: type(at: point)
        default:
            current = Mark(tool: markup.tool, color: color, points: [point])
            current?.isFilled = markup.filled.contains(markup.tool)
            if markup.tool == .pen { current?.width = Mark.widths[markup.width].width }
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        last = place(event)
        drag(event.modifierFlags)
    }

    /// A key was pressed or let go meanwhile.
    func keysChanged(_ keys: NSEvent.ModifierFlags) { if hasMoved, current?.tool != .pen { drag(keys) } }

    private func drag(_ keys: NSEvent.ModifierFlags) {
        let shift = keys.contains(.shift), option = keys.contains(.option), x = last.x - start.x, y = last.y - start.y
        current?.drag(from: start, to: last, straight: shift, fromCenter: option)
        if var mark = original {
            if edges.isEmpty { mark.move(x: x, y: y) } else { mark.resize(edges, x: x, y: y, keepsRatio: shift, fromCenter: option) }
            markup.replaceSelected(with: mark, isFirst: !hasMoved)
        }
        if !edges.isEmpty { edges.cursor.set() }
        hasMoved = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let current { markup.add(current) }
        (current, original, edges, hasMoved) = (nil, nil, [], false)
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    // MARK: Text

    var isTyping: Bool { typing != nil }

    /// A new text, or the one that's there already.
    private func type(at point: NSPoint) {
        edited = markup.text(at: point)
        let old = edited.map { markup.marks[$0] }, font = NSFont.systemFont(ofSize: Mark.font.pointSize * (old?.scale ?? 1), weight: .semibold)
        if let old { markup.match(old.color) }
        let view = NSTextView(usingTextLayoutManager: false), endless = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.delegate = self
        view.isRichText = false
        view.allowsUndo = true
        view.enabledTextCheckingTypes = 0  // or it changes what people type
        view.inlinePredictionType = .no
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.size = endless
        view.isHorizontallyResizable = true
        view.maxSize = endless
        view.font = font
        view.string = old?.text ?? ""
        view.setAccessibilityLabel("Text")
        let height = NSLayoutManager().defaultLineHeight(for: font)
        view.minSize = NSSize(width: 2, height: height)
        view.setFrameOrigin(old?.box.origin ?? NSPoint(x: point.x, y: min(max(bounds.minY, point.y - height / 2), max(bounds.minY, bounds.maxY - height))))
        typing = view
        colorTyping()
        view.sizeToFit()
        addSubview(view)
        window?.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
        needsDisplay = true
    }

    private func colorTyping() {
        typing?.textColor = color
        typing?.insertionPointColor = color
        typing?.typingAttributes[.foregroundColor] = color
    }

    /// macOS gives the keyboard to what's clicked, also when that only resizes the capture.
    func keepTyping() { if let typing { window?.makeFirstResponder(typing) } }

    /// Returns where the text is then, if there's any.
    @discardableResult func endTyping() -> Int? {
        guard let view = typing else { return nil }
        let index = edited
        (typing, edited) = (nil, nil)
        undoer.removeAllActions()
        var mark = index.map { markup.marks[$0] } ?? Mark(tool: .text, color: color, points: [])
        (mark.color, mark.points, mark.text) = (color, [view.frame.origin], view.string)
        view.removeFromSuperview()
        window?.makeFirstResponder(superview)
        needsDisplay = true
        return markup.put(mark, at: index)
    }

    /// While typing, undo is about the text.
    func undoTyping() { undoer.undo() }
    func redoTyping() { undoer.redo() }
    func undoManager(for view: NSTextView) -> UndoManager? { undoer }
    var hasSelectedLetters: Bool { (typing?.selectedRange().length ?? 0) > 0 }

    /// Moves over at the right edge, so what's typed stays visible.
    func textDidChange(_ notification: Notification) {
        guard let typing else { return }
        typing.sizeToFit()
        if typing.frame.maxX > bounds.maxX - 8 { typing.setFrameOrigin(NSPoint(x: bounds.maxX - 8 - typing.frame.width, y: typing.frame.minY)) }
        needsDisplay = true
    }

    /// Return finishes it, and the next click starts another. Escape also selects it, to move or resize it.
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): endTyping()
        case #selector(NSResponder.cancelOperation(_:)):
            let index = endTyping()
            markup.use(.select)
            markup.select(index)
        default: return false
        }
        return true
    }

    // MARK: Result

    private var scale: CGFloat { CGFloat(picture.width) / pageSize.width }

    private func image(of part: NSRect, in space: CGColorSpace?, withMarks: Bool = true) -> CGImage? {
        let height = Int((part.height * scale).rounded())
        guard let bitmap = CGContext(data: nil, width: Int((part.width * scale).rounded()), height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        bitmap.translateBy(x: 0, y: CGFloat(height))
        bitmap.scaleBy(x: scale, y: -scale)
        bitmap.translateBy(x: -part.minX, y: -part.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
        drawResult(withMarks: withMarks)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.makeImage()
    }

    /// This many pixels across, in sRGB like hex codes. What's drawn only shows in the captured part.
    func pixels(around point: NSPoint, count: Int) -> CGImage? {
        let side = CGFloat(count) / scale, before = CGFloat(count / 2)
        let part = NSRect(x: ((point.x * scale).rounded(.down) - before) / scale, y: ((point.y * scale).rounded(.down) - before) / scale, width: side, height: side)
        return image(of: part, in: nil, withMarks: bounds.contains(point))
    }

    /// As sharp as the page is on this screen.
    func png() -> Data? {
        endTyping()
        let data = NSMutableData()
        guard let image = image(of: bounds, in: picture.colorSpace), let file = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        // Other apps then show it as large as it was here.
        CGImageDestinationAddImage(file, image, [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
