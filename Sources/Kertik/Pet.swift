import SwiftUI

/// The mascot: a pixel snow leopard cub. The parts are drawn separately, so each can move on its own.
struct PetView: View {
    enum Mood { case calm, stroll, dance, run, sleep }

    var mood = Mood.calm
    var pixel: CGFloat = 1
    var facesLeft = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PetLayer(mood: mood, pixel: pixel, facesLeft: facesLeft, still: reduceMotion)
            // A strolling cub walks the whole width it is given.
            .frame(width: mood == .stroll ? nil : CGFloat(PetArt.columns) * pixel, height: CGFloat(PetArt.rows) * pixel)
            .accessibilityHidden(true)
    }
}

/// Swaps ready-made pictures in a layer: the cub moves all day, and a SwiftUI TimelineView with a Canvas
/// used about 8% of a processor core for that.
private struct PetLayer: NSViewRepresentable {
    let mood: PetView.Mood, pixel: CGFloat, facesLeft: Bool, still: Bool

    func makeNSView(context: Context) -> PetLayerView { PetLayerView() }
    func updateNSView(_ view: PetLayerView, context: Context) {
        (view.mood, view.pixel, view.facesLeft, view.still) = (mood, pixel, facesLeft, still)
        view.tick()
    }
}

final class PetLayerView: NSView {
    var mood = PetView.Mood.calm, pixel: CGFloat = 1, facesLeft = false, still = false
    private let sprite = CALayer()
    private var ticker: Timer?
    private var shown: (pose: Pose, frame: CGRect)?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        layer?.addSublayer(sprite)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        ticker?.invalidate()
        ticker = window == nil ? nil : .common(every: Pose.frameTime) { [weak self] in self?.tick() }
        ticker?.tolerance = 0.03
    }
    override func layout() {
        super.layout()
        tick()
    }

    func tick() {
        var pose = still ? Pose() : Pose(mood, frame: Int(Date().timeIntervalSinceReferenceDate / Pose.frameTime))
        let size = CGSize(width: CGFloat(PetArt.columns) * pixel, height: CGFloat(PetArt.rows) * pixel)
        if facesLeft { pose.flipped.toggle() }
        // Whole pixels only, or the art blurs.
        let x = (pose.x * max(0, bounds.width - size.width) / pixel).rounded() * pixel
        pose.x = 0
        let frame = CGRect(origin: CGPoint(x: x, y: 0), size: size)
        if let shown, shown == (pose, frame) { return }
        let picture = PetArt.cached(pose)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if shown?.pose != pose { sprite.contents = picture }
        sprite.frame = frame
        CATransaction.commit()
        shown = (pose, frame)
    }
}

struct Pose: Hashable {
    static let frameTime = 0.1
    /// Frames for one walk across and one rest; a stroll is two of each, there and back.
    static let walk = 210, rest = 70

    enum Eyes { case open, closed, happy }
    var eyes = Eyes.open
    var stride: Int?
    var tail = 0
    var headDown = 0
    var hop = 0
    var flipped = false
    /// How far across the available width, 0 to 1.
    var x: CGFloat = 0

    init() {}

    init(_ mood: PetView.Mood, frame n: Int) {
        eyes = n % 38 < 2 ? .closed : .open
        tail = n / 6 % 2
        switch mood {
        case .calm:
            headDown = n / 12 % 2
        case .stroll:
            let half = Self.walk + Self.rest, step = n % half
            flipped = n / half % 2 == 1
            let progress = min(CGFloat(step) / CGFloat(Self.walk), 1)
            x = flipped ? 1 - progress : progress
            if step < Self.walk {
                stride = n / 2 % 2
                headDown = n / 2 % 2
            } else {
                headDown = n / 12 % 2
            }
        case .dance:
            eyes = .happy
            tail = n / 3 % 2
            headDown = n / 3 % 2
            hop = n / 6 % 4 == 3 ? 1 : 0
            flipped = n / 24 % 2 == 1
        case .sleep:
            eyes = .closed
            tail = 0
            headDown = n / 20 % 2
        case .run:
            stride = n % 2
            tail = n / 2 % 2
            hop = n % 2
        }
    }
}

enum PetArt {
    static let columns = 26, rows = 18

    @MainActor private static var pictures: [Pose: CGImage] = [:]
    @MainActor static func cached(_ pose: Pose) -> CGImage {
        if let picture = pictures[pose] { return picture }
        let picture = picture(pose)
        pictures[pose] = picture
        return picture
    }

    /// One picture pixel per art pixel; the layer scales it up.
    static func picture(_ pose: Pose) -> CGImage {
        var pixels = [UInt32](repeating: 0, count: columns * rows)
        func draw(_ art: [String], x: Int, y: Int) {
            for (row, line) in art.enumerated() {
                for (column, key) in line.enumerated() {
                    guard let color = colors[key] else { continue }
                    let across = pose.flipped ? columns - 1 - (x + column) : x + column
                    pixels[(y + row) * columns + across] = color.bigEndian
                }
            }
        }
        let y = 1 - pose.hop
        draw(tails[pose.tail], x: 0, y: y + 4)
        draw(body, x: 4, y: y + 9)
        draw(pose.stride.map { strides[$0] } ?? standing, x: 0, y: y + 15)
        draw(head(pose.eyes), x: 12, y: y + pose.headDown)
        return image(pixels, columns, rows)
    }

    /// Anything else in the same colors.
    static func picture(of art: [String]) -> CGImage {
        image(art.flatMap { $0.map { (colors[$0] ?? 0).bigEndian } }, art[0].count, art.count)
    }

    private static func image(_ pixels: [UInt32], _ columns: Int, _ rows: Int) -> CGImage {
        let data = pixels.withUnsafeBytes { Data($0) }
        return CGImage(width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    // RGBA
    private static let colors: [Character: UInt32] = [
        "o": 0xE0E8F5FF, // fur
        "d": 0xA8B5CCFF, // shade, far legs
        "s": 0x73829EFF, // spots
        "w": 0xFFFFFFFF,
        "k": 0x1F243BFF, // eyes, mouth
        "i": 0x5C9EF5FF, // light in the eyes
        "p": 0xFF8CA8FF, // nose, ears
        "c": 0xFFBDC9FF, // cheeks
        "f": 0xFF9A62FF, "e": 0xFFD3AEFF, // fish
        "g": 0xBFE3FFFF, "h": 0x78B4E8FF, // ice; its gills too
        "m": 0x4F9C86FF, "n": 0x2F6E66FF, // pine
        "y": 0xFFD76AFF, "a": 0xE0A03CFF, "l": 0xB8A8FFFF, // gold, its shade, and lavender, for the tools
    ]

    static func head(_ eyes: Pose.Eyes) -> [String] {
        let face = switch eyes {
        case .open: ["oowkooooowkoo", "ookkoooookkoo", "ooiiwwpwwiioo"]
        case .closed: ["ooooooooooooo", "ookkoooookkoo", "oooowwpwwoooo"]
        case .happy: ["ookkoooookkoo", "okookoookooko", "oooowwpwwoooo"]
        }
        return [
            ".oo.......oo.",
            "oppo.....oppo",
            "ooooooooooooo",
            "oosoososoosoo",
            "oooooosoooooo",
        ] + face + [
            "occwwwkwwwcco",
            ".ooowkwkwooo.",
            "...ooooooo...",
        ]
    }
    static let body = [
        "...oooodooooo",
        ".ooosoodsoooo",
        "oosoooosooooo",
        "ooooosooooodd",
        "osooooooosooo",
        "oowwwwwwwwwoo",
    ]
    static let tails = [
        [".sss...", "ssss...", "ooo....", "sss....", "ooo....", "ssoo...", ".oooo..", "..ooooo", "...oooo"],
        ["..sss..", "..ssss.", "..ooo..", ".sss...", ".ooo...", ".ssoo..", ".oooo..", "..ooooo", "...oooo"],
    ]
    static let standing = [".....ooo.dd.ddooo.........", ".....www.dd.ddwww........."]
    static let strides = [
        ["....ooo..dd..dd.ooo.......", "...www....dd..dd.www......"],
        ["......ooodd.dd.ooo........", "......www.....www........."],
    ]
}

/// Every line of a part must be equally long, and every pose must fit the grid (drawing outside it would crash).
@MainActor func checkPetArt() {
    let parts = [Pose.Eyes.open, .closed, .happy].map(PetArt.head) + [PetArt.body, PetArt.standing] + PetArt.tails + PetArt.strides
    precondition(parts.allSatisfy { Set($0.map(\.count)).count == 1 }, "ragged pet art")
    precondition(PetArt.standing[0].count == PetArt.columns)
    for mood in [PetView.Mood.calm, .stroll, .dance, .run, .sleep] { for n in 0..<240 { _ = PetArt.picture(Pose(mood, frame: n)) } }
    let trip = 2 * (Pose.walk + Pose.rest)
    for n in 0..<trip {
        let a = Pose(.stroll, frame: n).x, b = Pose(.stroll, frame: n + 1).x
        precondition((0...1).contains(a) && abs(a - b) < 0.03, "the cub never jumps while strolling")
    }
}
