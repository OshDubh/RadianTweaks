// Any color, for the last of the colors: its shades, the hues, and its hex code. Meanwhile, clicking the page picks the
// color that's there.
import SwiftUI

extension NSColor {
    convenience init(hex: Int) { self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }

    var hex: Int {
        guard let color = usingColorSpace(.sRGB) else { return 0 }
        return [color.redComponent, color.greenComponent, color.blueComponent].reduce(0) { $0 << 8 | Int((min(max($1, 0), 1) * 255).rounded()) }
    }
}

/// What the picker shows. Grays have no hue and black has no saturation, so those are kept here.
@Observable final class Shade {
    var hue: CGFloat
    var saturation: CGFloat
    var brightness: CGFloat
    var code: String  // as it's typed
    @ObservationIgnored var isChanging = false

    init(_ color: NSColor) {
        let color = NSColor(hex: color.hex)
        hue = color.hueComponent
        saturation = color.saturationComponent
        brightness = color.brightnessComponent
        code = Self.code(color.hex)
    }

    var hex: Int { NSColor(colorSpace: .sRGB, hue: hue, saturation: saturation, brightness: brightness, alpha: 1).hex }

    /// The color was changed, here or elsewhere.
    func show(_ new: Int) {
        if Self.hex(code) != new { code = Self.code(new) }
        guard hex != new else { return }
        let color = NSColor(hex: new)
        if color.saturationComponent > 0 { hue = color.hueComponent }
        (saturation, brightness) = (color.saturationComponent, color.brightnessComponent)
    }

    static func code(_ hex: Int) -> String { String(format: "#%06X", hex) }

    /// Three digits are only a color once that's all of it.
    static func hex(_ code: String, isDone: Bool = false) -> Int? {
        var digits = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.hasPrefix("#") { digits.removeFirst() }
        if isDone, digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        return digits.count == 6 && digits.allSatisfy(\.isHexDigit) ? Int(digits, radix: 16) : nil
    }
}

struct CustomColor: View {
    let markup: Markup
    let shade: Shade
    private static let width: CGFloat = 200

    init(markup: Markup) { (self.markup, shade) = (markup, Shade(markup.current)) }

    var body: some View {
        VStack(spacing: 10) {
            Rectangle()
                .fill(Color(hue: shade.hue, saturation: 1, brightness: 1))
                .overlay(LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .overlay(LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom))
                .frame(width: Self.width, height: 120)
                .clipShape(.rect(cornerRadius: 10))
                .overlay { knob(Color(nsColor: NSColor(hex: shade.hex))).position(x: shade.saturation * Self.width, y: (1 - shade.brightness) * 120) }
                .gesture(drag { (shade.saturation, shade.brightness) = (part($0.x, of: Self.width), 1 - part($0.y, of: 120)) })
                .accessibilityLabel("Shade")
            Capsule()
                .fill(LinearGradient(colors: stride(from: 0, through: 1, by: 1.0 / 6).map { Color(hue: $0, saturation: 1, brightness: 1) }, startPoint: .leading, endPoint: .trailing))
                .frame(width: Self.width, height: 14)
                .overlay { knob(Color(hue: shade.hue, saturation: 1, brightness: 1)).position(x: 7 + shade.hue * (Self.width - 14), y: 7) }
                .gesture(drag { shade.hue = part($0.x - 7, of: Self.width - 14) })
                .accessibilityLabel("Hue")
            HStack(spacing: 8) {
                Circle().fill(Color(nsColor: markup.current)).strokeBorder(.primary.opacity(0.25), lineWidth: 0.5).frame(width: 18, height: 18)
                TextField("Hex Code", text: Binding { shade.code } set: { shade.code = $0 })
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium).monospaced())
                    .onSubmit {
                        guard let new = Shade.hex(shade.code, isDone: true) else { return shade.code = Shade.code(markup.current.hex) }
                        markup.use(custom: new)
                        markup.popup = nil
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(.primary.opacity(0.1), in: .capsule)
            }
        }
        .frame(width: Self.width)
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .fixedSize()
        .onChange(of: shade.code) { if let new = Shade.hex(shade.code) { markup.use(custom: new) } }
        .onChange(of: markup.current.hex) { _, new in shade.show(new) }
    }

    private func knob(_ color: Color) -> some View {
        Circle().fill(color).strokeBorder(.white, lineWidth: 2).frame(width: 18, height: 18).shadow(color: .black.opacity(0.35), radius: 2).allowsHitTesting(false)
    }

    private func part(_ place: CGFloat, of length: CGFloat) -> CGFloat { min(max(place / length, 0), 1) }

    /// All of a drag is undone at once.
    private func drag(_ move: @escaping (CGPoint) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged {
                move($0.location)
                guard shade.hex != markup.current.hex else { return }
                markup.use(custom: shade.hex, isFirst: !shade.isChanging)
                shade.isChanging = true
            }
            .onEnded { _ in shade.isChanging = false }
    }
}

/// The pixels around the pointer, with the one that would be picked in the middle.
final class Loupe: NSView {
    static let count = 11, size: CGFloat = 99
    var pixels: CGImage? { didSet { needsDisplay = true } }
    /// From the bytes, as `NSBitmapImageRep` takes them for another color space.
    var color: Int? {
        guard let pixels, let bytes = pixels.dataProvider?.data as Data? else { return nil }
        let middle = Self.count / 2 * (pixels.bytesPerRow + pixels.bitsPerPixel / 8)
        return bytes[middle..<middle + 3].reduce(0) { $0 << 8 | Int($1) }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let pixels else { return }
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5)), pixel = Self.size / CGFloat(Self.count)
        NSGraphicsContext.saveGraphicsState()
        circle.addClip()
        context.interpolationQuality = .none
        context.draw(pixels, in: bounds)
        NSGraphicsContext.restoreGraphicsState()
        for (color, width) in [(NSColor.black.withAlphaComponent(0.4), 3.0), (.white, 2.0)] {
            let middle = NSBezierPath(rect: NSRect(x: bounds.midX - pixel / 2, y: bounds.midY - pixel / 2, width: pixel, height: pixel).insetBy(dx: -1, dy: -1))
            color.setStroke()
            for path in [circle, middle] {
                path.lineWidth = width
                path.stroke()
            }
        }
    }
}
