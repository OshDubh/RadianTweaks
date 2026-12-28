// Draws a search of one website, or of commands, with Arc's sizes and colors.
//
// Radian still makes the views, places the rest of the bar around them and animates them.
import AppKit

enum BarChip {
    private static var isOn: Bool { BarCommands.isOn }

    private static let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let height: CGFloat = 23, padding: CGFloat = 10.5, gap: CGFloat = 11
    private static let blue = NSColor(srgbRed: 77 / 255, green: 122 / 255, blue: 1, alpha: 1)  // Radian's own, dark enough for white text

    /// The ones Arc has a color for. Others get their icon's, from Radian.
    private static let colors: [(address: String, color: Int)] = [
        ("drive.google.com", 0x0F9D58), ("mail.google.com", 0xD44638), ("google.com/maps", 0xFBBC05), ("calendar.google.com", 0x9C27B0), ("docs.google.com", 0x4285F4),
        ("dropbox.com", 0x007EE5), ("amazon.", 0xFF9900), ("github.com", 0x743FC7), ("figma.com", 0xF24E1E), ("//x.com", 0x000000), ("twitter.com", 0x000000),
        ("youtube.com", 0xFF0000), ("wikipedia.org", 0xFFA500), ("reddit.com", 0xFF4500), ("soundcloud.com", 0xF85216), ("asana.com", 0xF06A6A),
        ("linkedin.com", 0x0B66C2), ("music.apple.com", 0xFA2A44), ("spotify.com", 0x1DB954),
    ]

    private static func layer(_ owner: AnyObject, _ name: String) -> CALayer? { RTObject(owner, name) as? CALayer }

    private static func quietly(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// What the search in `view` is drawn in, or nil if it isn't of one website.
    private static func color(in view: NSView) -> NSColor? {
        guard let chip = RTObject(view, "siteSearchChip") as? NSView, !chip.isHidden, let site = Value(chip, "site")?.unwrapped, let address = site["address"]?.get(String.self) else { return nil }
        if let known = colors.first(where: { address.contains($0.address) })?.color {
            return NSColor(srgbRed: CGFloat(known >> 16) / 255, green: CGFloat(known >> 8 & 255) / 255, blue: CGFloat(known & 255) / 255, alpha: 1)
        }
        guard address.hasPrefix("http"), let own = layer(chip, "fill")?.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB) else { return blue }
        let accent = own.blueComponent == 1 && abs(own.redComponent - 170 / 255) < 0.01  // without an icon
        return accent ? blue : own
    }

    private static func style(_ label: CATextLayer, _ color: NSColor) -> CGFloat {
        (label.font, label.fontSize, label.foregroundColor) = (font, font.pointSize, color.cgColor)
        return ceil(("\(label.string ?? "")" as NSString).size(withAttributes: [.font: font]).width)
    }

    private static let line = ceil(font.ascender - font.descender)

    /// The field and what's around it.
    static func layOut(bar view: NSView, _ layout: () -> Void) {
        layout()
        for row in Value(view, "suggestionRows")?.memory.load(as: [NSView].self) ?? [] { BarCommands.draw(row) }
        let icon = RTObject(view, "leadingIcon") as? NSView
        guard isOn, let color = color(in: view), let chip = RTObject(view, "siteSearchChip") as? NSView, let label = layer(chip, "label") as? CATextLayer, let editor = RTObject(view, "editor") as? NSTextField else {
            SymbolLayer.show(nil, over: icon.flatMap { Value($0, "icon") }, in: icon)
            return isOn ? layOutOffer(in: view) : restore(view)
        }
        quietly {
            let end = editor.frame.maxX, width = style(label, .white) + 2 * padding
            chip.frame = NSRect(x: chip.frame.minX, y: chip.frame.midY - height / 2, width: width, height: height)
            editor.frame.origin.x = chip.frame.maxX + gap - 5  // what the field has before its text
            editor.frame.size.width = end - editor.frame.minX
            drawChip(chip, color)
            tintFlare(of: view, color)
        }
        if let placeholder = editor.placeholderAttributedString, placeholder.string != "Search…", placeholder.length > 0 {
            editor.placeholderAttributedString = NSAttributedString(string: "Search…", attributes: placeholder.attributes(at: 0, effectiveRange: nil))
        }
        let content = Value(view, "content"), typed = content?["editorText"]?.get(String.self)?.isEmpty == false
        SymbolLayer.show((typed ? BarCommands.symbol(of: content) : nil) ?? "magnifyingglass", over: icon.flatMap { Value($0, "icon") }, in: icon, size: 15, opacity: 0.85)
    }

    // Radian colors its layers again whenever it has the website's icon, so these cover them.
    private final class Fill: CALayer { var radian: NSKeyValueObservation? }
    private final class Tint: CAShapeLayer {}

    private static func drawChip(_ chip: NSView, _ color: NSColor) {
        guard let face = layer(chip, "face"), let own = layer(chip, "fill"), let label = layer(chip, "label") else { return }
        let fill = face.sublayers?.lazy.compactMap { $0 as? Fill }.first ?? Fill()
        if fill.superlayer == nil {
            face.insertSublayer(fill, above: own)
            fill.radian = own.observe(\.backgroundColor) { [weak chip] _, _ in chip?.superview?.needsLayout = true }
        }
        own.isHidden = true
        fill.frame = face.bounds
        fill.cornerRadius = height / 2
        fill.backgroundColor = color.cgColor
        (fill.shadowColor, fill.shadowOpacity, fill.shadowRadius, fill.shadowOffset) = (color.cgColor, 0.3, 8, .zero)
        label.frame = NSRect(x: padding, y: (height - line) / 2, width: chip.bounds.width - 2 * padding, height: line)
    }

    /// What spreads over the bar when the search starts. Radian has another color for it until it has the website's icon.
    private static func tintFlare(of view: NSView, _ color: NSColor) {
        guard let flare = Value(view, "flare")?.memory.load(as: AnyObject.self), let glow = Value(flare, "glow")?.memory.load(as: AnyObject.self) as? CALayer,
              let wave = Value(flare, "wave")?.memory.load(as: AnyObject.self) as? CAGradientLayer else { return }
        func tinted(_ old: CGColor) -> CGColor { color.cgColor.copy(alpha: old.alpha) ?? old }
        wave.colors = wave.colors?.map { tinted($0 as! CGColor) }
        glow.backgroundColor = glow.backgroundColor.map(tinted)
        glow.shadowColor = glow.shadowColor.map(tinted)
    }

    /// Radian's own layout of the chip is the original.
    static func layOut(chip: NSView) {
        guard let bar = chip.superview, bar.isKind(of: RTClass(RTRadianSearchField)) else { return }
        quietly {
            if isOn, let color = color(in: bar) { return drawChip(chip, color) }
            layer(chip, "face")?.sublayers?.lazy.compactMap { $0 as? Fill }.first?.removeFromSuperlayer()
            layer(chip, "fill")?.isHidden = false
            if let label = layer(chip, "label") as? CATextLayer, let font = RTObject(chip, "font") as? NSFont { (label.font, label.fontSize) = (font, font.pointSize) }
        }
    }

    /// "Search YouTube" and the key for it.
    private static func layOutOffer(in view: NSView) {
        guard let offer = RTObject(view, "siteSearchOffer") as? NSView, !offer.isHidden, let label = layer(offer, "label") as? CATextLayer, let key = layer(offer, "key") else { return }
        quietly {
            let end = offer.frame.maxX - 4, middle = offer.frame.midY  // 22 from the edge
            let ink = NSColor(white: view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 1 : 0, alpha: 1)
            let width = style(label, ink.withAlphaComponent(0.5))
            key.sublayers?.forEach { if !($0 is Cap) { $0.isHidden = true } }
            let cap = key.sublayers?.lazy.compactMap { $0 as? Cap }.first ?? Cap()
            if cap.superlayer == nil { key.addSublayer(cap) }
            let room = cap.draw(ink, scale: label.contentsScale) { style($0, $1) }
            offer.frame = NSRect(x: end - width - 10 - room, y: middle - height / 2, width: width + 10 + room, height: height)
            label.frame = NSRect(x: 0, y: (height - line) / 2, width: width, height: line)
            key.frame = NSRect(x: width + 10, y: 0, width: room, height: height)
            cap.frame = key.bounds
        }
    }

    /// Back to Radian's, for a bar that's open while the tweak goes off.
    private static func restore(_ view: NSView) {
        if let editor = RTObject(view, "editor") as? NSTextField, let old = editor.placeholderAttributedString, old.string == "Search…", old.length > 0,
           let chip = RTObject(view, "siteSearchChip") as? NSView, let name = Value(chip, "site")?.unwrapped?["name"]?.get(String.self) {
            editor.placeholderAttributedString = NSAttributedString(string: "Search \(name)", attributes: old.attributes(at: 0, effectiveRange: nil))
        }
        guard let offer = RTObject(view, "siteSearchOffer") as? NSView, let key = layer(offer, "key"), let cap = key.sublayers?.lazy.compactMap({ $0 as? Cap }).first else { return }
        cap.removeFromSuperlayer()
        key.sublayers?.forEach { $0.isHidden = false }
        if let label = layer(offer, "label") as? CATextLayer, let font = RTObject(offer, "font") as? NSFont { (label.font, label.fontSize) = (font, font.pointSize) }
    }

    private final class Cap: CALayer {
        private let label = CATextLayer()
        func draw(_ ink: NSColor, scale: CGFloat, style: (CATextLayer, NSColor) -> CGFloat) -> CGFloat {
            if label.superlayer == nil { addSublayer(label) }
            (label.string, label.contentsScale) = ("Tab", scale)
            let width = style(label, ink.withAlphaComponent(0.67))
            (cornerRadius, backgroundColor) = (6, ink.withAlphaComponent(0.04).cgColor)
            label.frame = NSRect(x: 4, y: (BarChip.height - BarChip.line) / 2, width: width, height: BarChip.line)
            return width + 8
        }
    }

    /// The selected result has the color too, and all of them have a magnifying glass.
    static func layOut(row: NSView, of command: BarCommand?) {
        guard let own = layer(row, "highlight") as? CAShapeLayer else { return }
        var parent = row.superview
        while let view = parent, !view.isKind(of: RTClass(RTRadianSearchField)) { parent = view.superview }
        let color = isOn ? parent.flatMap(color(in:)) : nil, selected = Value(row, "content")?["isSelected"]?.get(Bool.self) == true
        SymbolLayer.show(command?.symbol ?? (color == nil ? nil : "magnifyingglass"), over: Value(row, "icon"), in: row, color: color != nil && selected ? .white : nil, opacity: color != nil && selected ? 1 : 0.65)
        let old = row.layer?.sublayers?.lazy.compactMap { $0 as? Tint }.first
        let key = layer(row, "returnKey")
        guard selected, let color else {
            guard let old else { return }
            key?.isHidden = false
            return old.removeFromSuperlayer()
        }
        quietly {
            let tint = old ?? Tint()
            if old == nil { row.layer?.insertSublayer(tint, above: own) }
            (tint.frame, tint.path, tint.fillColor) = (own.frame, own.path, color.cgColor)
            (layer(row, "title") as? CATextLayer)?.foregroundColor = .white
            key?.isHidden = true  // Arc has none
        }
    }
}
