import AppKit

/// A Touch Bar button that draws itself. AppKit still follows the finger.
final class TouchTile: NSButton {
    static let height: CGFloat = 30

    var paint: (CGRect, CGContext) -> Void { didSet { needsDisplay = true } }
    /// Places whatever moves on top.
    var arrange: ((CGRect) -> Void)?
    private let width: CGFloat, run: () -> Void

    init(_ label: String, width: CGFloat, run: @escaping () -> Void, paint: @escaping (CGRect, CGContext) -> Void) {
        (self.width, self.run, self.paint) = (width, run, paint)
        super.init(frame: CGRect(x: 0, y: 0, width: width, height: Self.height))
        (title, isBordered, target, action) = ("", false, self, #selector(fire))
        setAccessibilityLabel(label)
        setContentHuggingPriority(.defaultHigh, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: width, height: Self.height) }
    override var isFlipped: Bool { false }
    override var wantsUpdateLayer: Bool { false }
    // A finger on the cub is a finger on the tile.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    @objc private func fire() { run() }

    override func layout() {
        super.layout()
        arrange?(bounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).addClip()
        context.setAlpha(isEnabled ? 1 : 0.45)
        paint(bounds, context)
        if isHighlighted {
            NSColor.white.withAlphaComponent(0.2).setFill()
            bounds.fill(using: .sourceOver)
        }
    }
}

/// What the tiles are made of.
@MainActor enum TouchArt {
    static let ice = NSColor(srgbRed: 0.55, green: 0.80, blue: 1, alpha: 1), lavender = NSColor(srgbRed: 0.76, green: 0.70, blue: 1, alpha: 1)
    static let card = NSColor(white: 0.17, alpha: 1), chosen = NSColor(srgbRed: 0.27, green: 0.31, blue: 0.62, alpha: 1)
    static let quiet = NSColor(white: 1, alpha: 0.62)

    /// Ice for the 5 hours and lavender for the week, until they run low.
    static func color(_ limit: Limit) -> NSColor { limit.pct >= 70 ? NSColor(levelColors(limit.pct)[0]) : limit.isWeekly ? lavender : ice }

    static func line(_ text: String, _ size: CGFloat, _ color: NSColor = .white, _ weight: NSFont.Weight = .semibold, _ side: NSTextAlignment = .left) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        (style.alignment, style.lineBreakMode) = (side, .byTruncatingTail)
        return NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style])
    }
    static func width(_ lines: [NSAttributedString], most: CGFloat) -> CGFloat { min(lines.map { ceil($0.size().width) + 1 }.max() ?? 0, most) }

    /// One line or two, in the middle of the height.
    static func draw(_ lines: [NSAttributedString], in rect: CGRect) {
        let heights = lines.map { ceil($0.size().height) - 2 }
        var top = rect.midY + heights.reduce(0, +) / 2
        for (line, height) in zip(lines, heights) {
            line.draw(in: CGRect(x: rect.minX, y: top - height - 1, width: rect.width, height: height + 2))
            top -= height
        }
    }

    static func draw(symbol name: String, _ size: CGFloat, _ color: NSColor, at center: CGPoint) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold).applying(.init(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        image.draw(in: CGRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2, width: image.size.width, height: image.size.height))
    }

    static func ring(_ percent: Double, _ color: NSColor, at center: CGPoint, radius: CGFloat) {
        for (share, color) in [(100, NSColor(white: 1, alpha: 0.18)), (min(percent, 100), color)] where share > 0 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 3.6 * share, clockwise: true)
            (arc.lineWidth, arc.lineCapStyle) = (2.6, .round)
            color.setStroke()
            arc.stroke()
        }
    }

    /// The middle of a picture that is not square, as players show it.
    static func draw(cover: NSImage, in rect: CGRect) {
        let side = min(cover.size.width, cover.size.height)
        cover.draw(in: rect, from: CGRect(x: (cover.size.width - side) / 2, y: (cover.size.height - side) / 2, width: side, height: side), operation: .sourceOver, fraction: 1)
    }

    /// The valley, with the way to the limit through its snow: `walked` is the part behind the cub, and the flag stands where the limit is.
    static func valley(_ bounds: CGRect, _ context: CGContext, trail: ClosedRange<CGFloat>, walked: CGFloat, percent: Double) {
        let sky = SkyColors.now
        NSGradient(colors: [NSColor(cgColor: .rgb(sky.high))!, NSColor(cgColor: .rgb(sky.low))!])!.draw(in: bounds, angle: -90)
        context.interpolationQuality = .none
        for (picture, y) in zip(LandscapeView.pictures(sky), [-13, -5, -2]) {
            context.draw(picture, in: CGRect(x: 0, y: y, width: picture.width, height: picture.height))
        }
        // Dark behind the words at both ends.
        for (from, to, angle) in [(bounds.minX, trail.lowerBound + 14, 0.0), (trail.upperBound - 14, bounds.maxX, 180.0)] {
            NSGradient(colorsAndLocations: (NSColor(white: 0, alpha: 0.72), 0), (NSColor(white: 0, alpha: 0.55), 0.7), (.clear, 1))!
                .draw(in: CGRect(x: from, y: 0, width: to - from, height: bounds.height), angle: angle)
        }
        let way = CGRect(x: trail.lowerBound, y: 1, width: trail.upperBound - trail.lowerBound, height: 3)
        NSColor(white: 0, alpha: 0.45).setFill()
        way.fill(using: .sourceOver)
        NSGradient(colors: levelColors(percent).map { NSColor($0) })!.draw(in: CGRect(x: way.minX, y: way.minY, width: max(0, walked - way.minX), height: way.height), angle: 0)
        NSColor.white.setFill()
        CGRect(x: trail.upperBound - 1, y: 1, width: 1, height: 17).fill()
        NSColor(cgColor: .rgb(0xFF6B85))!.setFill()
        for (row, length) in [7, 6, 4, 6, 7].enumerated() { CGRect(x: trail.upperBound - 1 - CGFloat(length), y: 17 - CGFloat(row), width: CGFloat(length), height: 1).fill() }
    }
}
