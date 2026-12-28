// One of macOS's symbols in place of a website's icon in the command bar.
import AppKit

final class SymbolLayer: CALayer {
    private var covered: Any?  // what Radian had there
    private static var images: [String: CGImage] = [:]

    /// `icon` is Radian's icon in `view`. Nil brings that back.
    static func show(_ name: String?, over icon: Value?, in view: NSView?, size: CGFloat = 13, color: CGColor? = nil, opacity: Float = 0.65) {
        guard let layer = view?.layer, let picture = icon?["image"]?.memory.load(as: CALayer.self), let glyph = icon?["glyph"]?.memory.load(as: CALayer.self) else { return }
        let old = layer.sublayers?.lazy.compactMap { $0 as? SymbolLayer }.first
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let name else {
            guard let old else { return }
            old.removeFromSuperlayer()
            picture.mask = nil
            if glyph.mask?.contents == nil { glyph.mask?.contents = old.covered }
            return
        }
        let new = old ?? SymbolLayer()
        // Radian looks for a website's icon and shows it once it has it. An empty mask keeps that from being seen.
        if picture.mask == nil { picture.mask = CALayer() }
        if let contents = glyph.mask?.contents { new.covered = contents }
        glyph.mask?.contents = nil
        new.frame = glyph.frame
        new.backgroundColor = color ?? glyph.backgroundColor
        new.opacity = opacity
        let mask = new.mask ?? CALayer()
        mask.frame = new.bounds
        mask.contents = image(name, size)
        new.mask = mask
        if old == nil { layer.addSublayer(new) }
    }

    private static func image(_ name: String, _ size: CGFloat) -> CGImage? {
        let key = "\(name) \(size)"
        if let image = images[key] { return image }
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: size > 13 ? .medium : .regular)),
              let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: 2, y: 2)
        let fit = min(1, 16 / max(symbol.size.width, symbol.size.height)), room = NSSize(width: symbol.size.width * fit, height: symbol.size.height * fit)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        symbol.draw(in: NSRect(x: (16 - room.width) / 2, y: (16 - room.height) / 2, width: room.width, height: room.height))
        NSGraphicsContext.restoreGraphicsState()
        images[key] = context.makeImage()
        return images[key]
    }
}
