import SwiftUI

struct SkyColors: Equatable {
    /// 0xRRGGBB. The sky from under the notch down to the horizon; the notch itself is black.
    let high: UInt32, low: UInt32
    let rock: UInt32, rockShade: UInt32, cap: UInt32
    let hill: UInt32, pine: UInt32
    let snow: UInt32, snowEdge: UInt32
    let stars: Float

    static let night = SkyColors(high: 0x080D24, low: 0x1A2858, rock: 0x35478A, rockShade: 0x27366F, cap: 0x93A9DF,
                                 hill: 0x151E43, pine: 0x0C1230, snow: 0x7388BD, snowEdge: 0xBCCBF2, stars: 0.9)
    static let dawn = SkyColors(high: 0x1A1436, low: 0x633A62, rock: 0x74517F, rockShade: 0x553D6C, cap: 0xE8B0BE,
                                hill: 0x2D2249, pine: 0x1C1535, snow: 0x9C88B2, snowEdge: 0xEBCDDD, stars: 0.4)
    static let day = SkyColors(high: 0x0B2139, low: 0x2B5A7C, rock: 0x4B7999, rockShade: 0x386482, cap: 0xD5E8F5,
                               hill: 0x1C4059, pine: 0x112D41, snow: 0x9DBCD2, snowEdge: 0xE8F4FC, stars: 0)
    static let dusk = SkyColors(high: 0x1D153A, low: 0x7D444E, rock: 0x7D4F6C, rockShade: 0x593B61, cap: 0xF0B99D,
                                hill: 0x2E2044, pine: 0x1C1432, snow: 0x9683AB, snowEdge: 0xE9C6C1, stars: 0.5)

    static var now: SkyColors { at(hour: Calendar.current.component(.hour, from: Date())) }

    // shortcut: the same hours all year, not the real sunrise; use the user's location if that ever matters
    static func at(hour: Int) -> SkyColors {
        switch hour {
        case 5..<8: dawn
        case 8..<17: day
        case 17..<20: dusk
        default: night
        }
    }

    private func lit(_ high: UInt32, _ low: UInt32) -> SkyColors {
        SkyColors(high: high, low: low, rock: rock, rockShade: rockShade, cap: cap, hill: hill, pine: pine, snow: snow, snowEdge: snowEdge, stars: stars)
    }

    /// By the quarter of an hour since midnight: dawn, day, dusk and night flow into one another.
    static let quarters: [SkyColors] = (0..<96).map { quarter in
        let hour = Double(quarter) / 4
        // Brighter than behind the whole panel, to tell day from night at a glance.
        let (early, noon, late) = (dawn.lit(0x3B2A5E, 0xB5647F), day.lit(0x1D4F82, 0x4F8DB8), dusk.lit(0x47295A, 0xC96F55))
        let turns: [(hour: Double, sky: SkyColors)] = [(0, night), (5, night), (6.5, early), (8.5, noon), (16.5, noon), (18.5, late), (20.5, night), (24, night)]
        let next = turns.firstIndex { $0.hour > hour }!, (from, to) = (turns[next - 1], turns[next]), share = (hour - from.hour) / (to.hour - from.hour)
        func mix(_ part: KeyPath<SkyColors, UInt32>) -> UInt32 {
            [16, 8, 0].reduce(0) { color, bits in
                let (a, b) = (Double(from.sky[keyPath: part] >> bits & 255), Double(to.sky[keyPath: part] >> bits & 255))
                return color | UInt32(a + (b - a) * share) << bits
            }
        }
        return SkyColors(high: mix(\.high), low: mix(\.low), rock: mix(\.rock), rockShade: mix(\.rockShade), cap: mix(\.cap), hill: mix(\.hill), pine: mix(\.pine),
                         snow: mix(\.snow), snowEdge: mix(\.snowEdge), stars: from.sky.stars + (to.sky.stars - from.sky.stars) * Float(share))
    }
}

/// The mountains behind the open notch. Every tab is a place along one range, and changing tabs travels there.
/// The range is ready-made pictures that the window server moves, so it never holds up the app.
final class LandscapeView: NSView {
    /// Points per pixel of the art, the same as the cub's on the Home tab.
    private static let pixel: CGFloat = 2
    /// How far each range moves per tab, in points: what is near moves more.
    private static let steps: [CGFloat] = [14, 44, 110]
    /// And how far each sinks.
    private static let sinks: [CGFloat] = [72, 26, 0]
    /// After this many columns the snow on the ground repeats.
    static let groundPeriod = 320
    private static let width = 800 + Int(steps[2]) * (Tab.allCases.count - 1)

    private let sky = CAGradientLayer(), cover = CALayer(), shade = CAGradientLayer(), stars = CALayer()
    private let root = CALayer(), ranges = steps.map { _ in CALayer() }
    private let snows: Bool
    private var flakes: [(layer: CALayer, x: Double, y: Double, speed: Double)] = [], snowTimer: Timer?
    private var colors: SkyColors?, art: NSImage?, place: Int?, isHigh = true

    init(snows: Bool) {
        self.snows = snows
        super.init(frame: .zero)
        root.masksToBounds = true
        layer = root
        wantsLayer = true
        // From the top: black like the notch, so that the panel grows out of it.
        for gradient in [sky, shade] { (gradient.startPoint, gradient.endPoint) = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0)) }
        sky.locations = [0.08, 0.5, 1]
        shade.colors = [0xFF, 0x8C, 0x59].map { CGColor(gray: 0, alpha: CGFloat($0) / 255) }
        shade.locations = [0.05, 0.5, 1]
        cover.contentsGravity = .resizeAspectFill
        stars.contents = Self.starPicture
        for layer in [stars] + ranges {
            layer.magnificationFilter = .nearest
            layer.anchorPoint = .zero
        }
        for layer in [sky, cover, shade, stars] + ranges { root.addSublayer(layer) }
        setAccessibilityHidden(true)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        still {
            for layer in [sky, cover, shade] { layer.frame = bounds }
            // Below the row of tabs: between its icons they look like dust.
            stars.position = CGPoint(x: 0, y: bounds.height - 44 - stars.bounds.height)
        }
    }

    func show(_ colors: SkyColors, art: NSImage?) {
        guard colors != self.colors || art !== self.art else { return }
        still {
            if colors != self.colors {
                sky.colors = [CGColor.black, CGColor.rgb(colors.high), CGColor.rgb(colors.low)]
                stars.bounds.size = Self.size(of: Self.starPicture)
                for (range, picture) in zip(ranges, Self.pictures(colors)) {
                    range.contents = picture
                    range.bounds.size = Self.size(of: picture)
                }
            }
            cover.contents = art.flatMap(Self.blurred)
            (cover.isHidden, shade.isHidden) = (cover.contents == nil, cover.contents == nil)
        }
        (self.colors, self.art) = (colors, art)
        still(showStars)
    }

    /// Only where they are not in the way of words.
    private func showStars() { stars.opacity = isHigh && cover.isHidden ? colors?.stars ?? 0 : 0 }

    func travel(to place: Int, isHigh: Bool, animated: Bool) {
        guard place != self.place || isHigh != self.isHigh else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated || self.place == nil)
        CATransaction.setAnimationDuration(0.75)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1))
        for (i, range) in ranges.enumerated() {
            range.position = CGPoint(x: -Self.steps[i] * CGFloat(place), y: isHigh ? 0 : -Self.sinks[i])
        }
        (self.place, self.isHigh) = (place, isHigh)
        showStars()
        CATransaction.commit()
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        snowTimer?.invalidate()
        // In steps, like the cub. Smooth snow made the window server draw the whole panel 60 times a second.
        snowTimer = window == nil || !snows ? nil : .common(every: 0.1) { [weak self] in self?.snow() }
    }

    private func snow() {
        guard bounds.width > 0 else { return }
        let width = Double(bounds.width / Self.pixel), height = Double(bounds.height / Self.pixel)
        still {
            if flakes.isEmpty {
                for n in 0..<38 {
                    let layer = CALayer()
                    layer.backgroundColor = .rgb(0xE4F0FF)
                    layer.bounds.size = CGSize(width: Self.pixel, height: Self.pixel)
                    layer.anchorPoint = .zero
                    root.insertSublayer(layer, below: ranges[2])
                    flakes.append((layer, .random(in: 0...width), .random(in: 0...height), [0.6, 0.9, 1.3][n % 3]))
                }
            }
            for i in flakes.indices {
                flakes[i].y -= flakes[i].speed
                flakes[i].x += .random(in: -0.5...0.35)
                if flakes[i].y < 0 { (flakes[i].x, flakes[i].y) = (.random(in: 0...width), height) }
                // Faint up where the words are, clear in front of the mountains. Where words are everywhere, only by the ground.
                flakes[i].layer.opacity = Float(0.8 * pow(1 - flakes[i].y / height, isHigh ? 1 : 6))
                flakes[i].layer.position = CGPoint(x: flakes[i].x.rounded() * Self.pixel, y: flakes[i].y.rounded() * Self.pixel)
            }
        }
    }

    // MARK: Pictures, one pixel per pixel of the art

    static func draw(_ width: Int, _ height: Int, _ body: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(context)
        return context.makeImage()!
    }
    private static func size(of picture: CGImage) -> CGSize {
        CGSize(width: CGFloat(picture.width) * pixel, height: CGFloat(picture.height) * pixel)
    }

    private static var drawn: (colors: SkyColors, pictures: [CGImage])?
    static func pictures(_ colors: SkyColors) -> [CGImage] {
        if let drawn, drawn.colors == colors { return drawn.pictures }
        let pictures = [mountains(colors), hills(colors), ground(colors, columns: width / Int(pixel))]
        drawn = (colors, pictures)
        return pictures
    }

    private static func mountains(_ colors: SkyColors) -> CGImage {
        let columns = width / Int(pixel)
        let heights = [31, 23, 38, 27, 20, 35, 29, 41, 24, 33, 26, 37], gaps = [27, 21, 33, 25, 19, 30]
        var peaks: [(x: Int, height: Int)] = [], x = 9
        while x < columns + 40 {
            peaks.append((x, heights[peaks.count % heights.count]))
            x += gaps[peaks.count % gaps.count]
        }
        return draw(columns, 44) { context in
            for x in 0..<columns {
                let jag = [0, 0, 1, 1, 0, 1, 0][x % 7]
                func top(_ peak: (x: Int, height: Int)) -> Int { peak.height - abs(x - peak.x) * 9 / 10 - (x == peak.x ? 0 : jag) }
                let peak = peaks.max { top($0) < top($1) }!, height = max(top(peak), 4)
                // Light comes from the left.
                context.fill(x, 0, 1, height, x > peak.x ? colors.rockShade : colors.rock)
                let cap = (height - 20) / 2 + [0, 2, 1, 3, 0, 1][x % 6]
                if height > 20 { context.fill(x, height - cap, 1, cap, colors.cap, alpha: x > peak.x ? 0.55 : 0.85) }
            }
        }
    }

    private static func hills(_ colors: SkyColors) -> CGImage {
        let columns = width / Int(pixel)
        func height(_ x: Int) -> Int { Int(9 + 3 * sin(Double(x) / 23) + 1.5 * sin(Double(x) / 9.5)) }
        return draw(columns, 30) { context in
            for x in 0..<columns { context.fill(x, 0, 1, height(x), colors.hill) }
            let gaps = [8, 13, 6, 27, 9, 7, 19, 11, 34], sizes = [10, 13, 8, 11, 15, 9, 12]
            var x = 5, n = 0
            while x < columns {
                let size = sizes[n % sizes.count], foot = height(x) - 1
                for row in 0..<size { // from the tip down, in tiers
                    let half = min(row / 3 + row % 3, size / 3)
                    context.fill(x - half, foot + size - row, 2 * half + 1, 1, colors.pine)
                }
                context.fill(x, foot + size, 1, 1, colors.cap, alpha: 0.6)
                x += gaps[n % gaps.count]
                n += 1
            }
        }
    }

    static func ground(_ colors: SkyColors, columns: Int) -> CGImage {
        draw(columns, 10) { context in
            for x in 0..<columns {
                let turn = 2 * Double.pi * Double(x) / Double(groundPeriod)
                let height = Int((6 + 1.1 * sin(3 * turn) + 0.8 * sin(8 * turn)).rounded())
                context.fill(x, 0, 1, height, colors.snow)
                context.fill(x, height - 1, 1, 1, colors.snowEdge)
            }
        }
    }

    private static let starPicture = draw(350, 56) { context in
        for n in 0..<20 {
            // Scattered, but the same every time.
            context.fill((n * 83 + n * n * 7) % 350, (n * 37 + n * n * 3) % 56, 1, 1, 0xFFFFFF, alpha: [0.2, 0.4, 0.3, 0.6, 0.25][n % 5])
        }
    }

    /// The cover's colors without its picture. Making it tiny and large again costs a millisecond, once; a blur costs that for every frame.
    static func blurred(_ image: NSImage) -> CGImage? {
        guard let image = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        func scaled(_ image: CGImage, to side: Int) -> CGImage {
            draw(side, side) { $0.interpolationQuality = .high; $0.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side)) }
        }
        return scaled(scaled(image, to: 6), to: 160)
    }
}

extension CGColor {
    static func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension CGContext {
    func fill(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: UInt32, alpha: CGFloat = 1) {
        setFillColor(.rgb(color, alpha: alpha))
        fill(CGRect(x: x, y: y, width: width, height: height))
    }
}

/// A time in the cub's kind of pixels.
struct PixelTime: View {
    let text: String, pixel: CGFloat

    var body: some View {
        PixelDigits(text: text)
            .frame(width: CGFloat(PixelDigits.columns(text)) * pixel, height: 7 * pixel)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

private struct PixelDigits: Shape {
    let text: String

    // Five bits a row, the highest on the left.
    private static let digits: [[UInt8]] = [
        [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        [0b11111, 0b00001, 0b00010, 0b00100, 0b00100, 0b01000, 0b01000],
        [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
    ]

    static func columns(_ text: String) -> Int { max(0, text.reduce(-1) { $0 + ($1.isNumber ? 6 : 2) }) }

    func path(in rect: CGRect) -> Path {
        var path = Path(), x = 0
        let pixel = rect.height / 7
        func dot(_ column: Int, _ row: Int) {
            path.addRect(CGRect(x: CGFloat(column) * pixel, y: CGFloat(row) * pixel, width: pixel, height: pixel))
        }
        for character in text {
            if let digit = character.wholeNumberValue, digit < 10 {
                for (row, bits) in Self.digits[digit].enumerated() {
                    for column in 0..<5 where bits >> (4 - column) & 1 == 1 { dot(x + column, row) }
                }
                x += 6
            } else { // whatever the region writes between hours and minutes
                dot(x, 2)
                dot(x, 4)
                x += 2
            }
        }
        return path
    }
}
