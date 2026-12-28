// Resizing by the edges and corners, for the captured part and for what's drawn on it. Only the pointer shows it's possible.
import AppKit

struct Edges: OptionSet {
    let rawValue: Int
    static let left = Edges(rawValue: 1), right = Edges(rawValue: 2), top = Edges(rawValue: 4), bottom = Edges(rawValue: 8)

    // How far from an edge it can be grabbed, and how much of its length belongs to a corner.
    static let outside: CGFloat = 6, inside: CGFloat = 3, corner: CGFloat = 12

    /// What's grabbed there. Everything here is flipped, so the top is where y is smallest.
    static func at(_ point: NSPoint, of rect: NSRect) -> Edges {
        guard rect.insetBy(dx: -outside, dy: -outside).contains(point), !rect.insetBy(dx: inside, dy: inside).contains(point) else { return [] }
        let x = min(corner, rect.width / 3), y = min(corner, rect.height / 3)
        var edges: Edges = []
        if point.x < rect.minX + x { edges.insert(.left) } else if point.x > rect.maxX - x { edges.insert(.right) }
        if point.y < rect.minY + y { edges.insert(.top) } else if point.y > rect.maxY - y { edges.insert(.bottom) }
        return edges
    }

    var cursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch self {
        case [.left, .top]: .topLeft
        case [.right, .top]: .topRight
        case [.left, .bottom]: .bottomLeft
        case [.right, .bottom]: .bottomRight
        case .left: .left
        case .right: .right
        case .top: .top
        default: .bottom
        }
        return .frameResize(position: position, directions: .all)
    }

    /// Where the top left and bottom right corners go when these edges are dragged this far. They can pass each other,
    /// unless it has to stay within an area. Then it also keeps a usable size.
    func resize(_ rect: NSRect, x: CGFloat, y: CGFloat, keepsRatio: Bool, fromCenter: Bool, within area: NSRect? = nil) -> (NSPoint, NSPoint) {
        let across = Side(from: rect.minX, to: rect.maxX, movesStart: contains(.left), movesEnd: contains(.right), fromCenter: fromCenter, area: area.map { ($0.minX, $0.maxX) })
        let down = Side(from: rect.minY, to: rect.maxY, movesStart: contains(.top), movesEnd: contains(.bottom), fromCenter: fromCenter, area: area.map { ($0.minY, $0.maxY) })
        var width = across.length(movedBy: x), height = down.length(movedBy: y)
        let scales = [(across.scale(width), rect.width), (down.scale(height), rect.height)].compactMap { scale, length in scale.map { (scale: $0, weight: length * length) } }
        if keepsRatio, let furthest = scales.map(\.scale).max() {
            // On its own, the edge that went furthest decides, and the other side follows. Within an area that side can
            // be stuck, so there both count: it's the place on the diagonal that's closest to the pointer.
            let wanted = area == nil ? furthest : scales.reduce(0) { $0 + $1.scale * $1.weight } / scales.reduce(0) { $0 + $1.weight }
            let least = area == nil ? 12 / max(rect.width, rect.height) : 20 / min(rect.width, rect.height)
            let scale = min(max(wanted, min(1, least)), across.room / rect.width, down.room / rect.height)
            width = rect.width * (width < 0 ? -scale : scale)
            height = rect.height * (height < 0 ? -scale : scale)
        }
        let (left, right) = across.place(width, keepsLength: keepsRatio), (top, bottom) = down.place(height, keepsLength: keepsRatio)
        return (NSPoint(x: left, y: top), NSPoint(x: right, y: bottom))
    }
}

/// One direction of what's being resized.
private struct Side {
    let from, to: CGFloat
    let movesStart, movesEnd, fromCenter: Bool
    let area: (from: CGFloat, to: CGFloat)?

    private var moves: Bool { movesStart || movesEnd }
    private var middle: CGFloat { (from + to) / 2 }

    /// The longest it can get.
    var room: CGFloat {
        guard let area else { return .infinity }
        if fromCenter || !moves { return area.to - area.from }
        return movesStart ? to - area.from : area.to - from
    }

    func length(movedBy distance: CGFloat) -> CGFloat {
        let length = to - from + (movesStart ? -distance : movesEnd ? distance : 0) * (fromCenter ? 2 : 1)
        return area == nil ? length : max(length, min(20, to - from))
    }

    func scale(_ length: CGFloat) -> CGFloat? { moves && to > from ? abs(length) / (to - from) : nil }

    /// At the end of the area, one side stops and the other goes on. To keep its length, it moves over instead.
    func place(_ length: CGFloat, keepsLength: Bool) -> (CGFloat, CGFloat) {
        var start = !moves || fromCenter ? middle - length / 2 : movesStart ? to - length : from
        guard let area else { return (start, start + length) }
        if keepsLength { start = max(area.from, min(start, area.to - length)) }
        return (max(area.from, start), min(area.to, start + length))
    }
}

extension NSView {
    /// Cursors can't overlap, so this divides an area where they change around a frame.
    func addCursorRects(in area: NSRect, around frame: NSRect, cursor: (NSPoint) -> NSCursor?) {
        func cuts(_ from: CGFloat, _ to: CGFloat, in area: (CGFloat, CGFloat)) -> [CGFloat] {
            let corner = min(Edges.corner, (to - from) / 3)
            return ([area.0, area.1] + [from - Edges.outside, from + Edges.inside, from + corner, to - corner, to - Edges.inside, to + Edges.outside].filter { $0 > area.0 && $0 < area.1 }).sorted()
        }
        let xs = cuts(frame.minX, frame.maxX, in: (area.minX, area.maxX)), ys = cuts(frame.minY, frame.maxY, in: (area.minY, area.maxY))
        for (left, right) in zip(xs, xs.dropFirst()) {
            for (top, bottom) in zip(ys, ys.dropFirst()) where right > left && bottom > top {
                if let cursor = cursor(NSPoint(x: (left + right) / 2, y: (top + bottom) / 2)) { addCursorRect(NSRect(x: left, y: top, width: right - left, height: bottom - top), cursor: cursor) }
            }
        }
    }
}
