import SwiftUI

/// The rules of a small game, in pixels of the art. They know nothing of drawing, so that the self-check can play them.
protocol Game {
    var score: Int { get }
    var isOver: Bool { get }
    /// How far the ground has moved.
    var scrolled: Double { get }
    /// The middle of the cub, and its feet.
    var cub: (x: Double, y: Double, pose: Pose) { get }
    var things: [(sprite: Sprite, x: Double, y: Double)] { get }
    mutating func press()
    mutating func aim(at x: Double)
    mutating func step(_ seconds: Double)
}

/// The cub runs, and jumps over the pines.
struct RunGame: Game {
    static let cubX = 44.0
    let width: Double
    private(set) var isOver = false, scrolled = 0.0
    private(set) var pines: [(x: Double, size: Int)] = []
    private(set) var height = 0.0
    private var rise = 0.0, time = 0.0, gap = 60.0, pressed = -1.0

    init(width: Double) { self.width = width }

    var speed: Double { min(95 + time * 2.2, 200) }
    var score: Int { Int(scrolled / 10) }
    var cub: (x: Double, y: Double, pose: Pose) {
        var pose = Pose()
        pose.stride = height > 0 ? 0 : Int(scrolled / 9) % 2
        pose.tail = Int(scrolled / 18) % 2
        if isOver { pose.eyes = .closed }
        return (Self.cubX, height, pose)
    }
    var things: [(sprite: Sprite, x: Double, y: Double)] { pines.map { (.pine($0.size), $0.x, 0) } }

    mutating func press() { pressed = time }
    mutating func aim(at x: Double) {}
    mutating func step(_ seconds: Double) {
        guard !isOver else { return }
        time += seconds
        scrolled += speed * seconds
        for i in pines.indices { pines[i].x -= speed * seconds }
        pines.removeAll { $0.x < -10 }
        if (pines.last?.x ?? 0) < width + 20 - gap {
            pines.append((width + 20, [9, 12, 15].randomElement()!))
            gap = speed * .random(in: 1.05...1.95) // always time to land and jump again
        }
        // A press just before landing counts too.
        if height == 0, time - pressed < 0.12, pressed >= 0 { (rise, pressed) = (150, -1) }
        rise -= 420 * seconds
        height = max(0, height + rise * seconds)
        if height == 0 { rise = 0 }
        isOver = pines.contains { abs($0.x - Self.cubX) < 8 + Double($0.size) / 5 && height < Double($0.size) - 3 }
    }
}

/// The cub follows the pointer and catches fish; the first icicle ends it.
struct FishGame: Game {
    let width: Double
    private(set) var isOver = false, score = 0
    private(set) var falling: [(x: Double, y: Double, isFish: Bool)] = []
    private var x: Double, target: Double, time = 0.0, next = 0.5, facesLeft = false
    let scrolled = 0.0

    init(width: Double) { (self.width, x, target) = (width, width / 2, width / 2) }

    var cub: (x: Double, y: Double, pose: Pose) {
        var pose = Pose()
        if abs(target - x) > 1 { pose.stride = Int(time * 8) % 2 }
        pose.tail = Int(time * 3) % 2
        pose.flipped = facesLeft
        pose.eyes = isOver ? .closed : .open
        return (x, 0, pose)
    }
    var things: [(sprite: Sprite, x: Double, y: Double)] { falling.map { ($0.isFish ? .fish : .icicle, $0.x, $0.y) } }

    mutating func press() {}
    mutating func aim(at x: Double) { target = min(max(x, 14), width - 14) }
    mutating func step(_ seconds: Double) {
        guard !isOver else { return }
        time += seconds
        let way = target - x
        if abs(way) > 1 { facesLeft = way < 0 }
        x += min(max(way, -260 * seconds), 260 * seconds)
        next -= seconds
        if next < 0 {
            falling.append((.random(in: 16...width - 16), 84, .random(in: 0...1) > min(0.25 + time / 200, 0.5)))
            next = max(0.9 - time / 100, 0.35)
        }
        for i in falling.indices { falling[i].y -= min(38 + time * 0.8, 95) * seconds }
        let caught = falling.filter { $0.y < 14 && abs($0.x - x) < ($0.isFish ? 13 : 9) }
        score += caught.count(where: \.isFish)
        isOver = caught.contains { !$0.isFish }
        // What nobody catches sinks into the snow.
        falling.removeAll { $0.y < 1 || $0.isFish && $0.y < 14 && abs($0.x - x) < 13 }
    }
}

private extension Array {
    func count(where matches: (Element) -> Bool) -> Int { reduce(0) { $0 + (matches($1) ? 1 : 0) } }
}

enum Sprite: Hashable {
    case pine(Int), fish, icicle

    private static var pictures: [Sprite: CGImage] = [:]
    @MainActor var picture: CGImage {
        if let picture = Self.pictures[self] { return picture }
        let picture = PetArt.picture(of: art)
        Self.pictures[self] = picture
        return picture
    }

    private var art: [String] {
        switch self {
        case .fish: [
            "...ffff...f",
            ".ffffffg.ff",
            "fkffffffgff",
            "eeffffffgff",
            ".eeeeefg.ff",
            "...eeee...f",
        ]
        case .icicle: [
            "wggggh",
            "wggghh",
            ".wggh.",
            ".wghh.",
            "..gh..",
            "..gh..",
            "..h...",
        ]
        case .pine(let size): (0..<size).map { row in
            let half = min(row / 3 + row % 3, size / 3), side = size / 3
            return String((-side...side).map { abs($0) > half ? "." : row % 3 == 0 || row < 2 ? "w" : $0 > 0 ? "n" : "m" })
        }
        }
    }
}

/// Plays a game: moves ready-made pictures in step with the screen.
struct GameField: NSViewRepresentable {
    let make: (Double) -> any Game
    let onScore: (Int) -> Void, onEnd: () -> Void, onQuit: () -> Void

    func makeNSView(context: Context) -> GameFieldView { GameFieldView(self) }
    func updateNSView(_ view: GameFieldView, context: Context) {}
}

final class GameFieldView: NSView {
    private static let pixel: CGFloat = 2, floor: CGFloat = 5
    private let field: GameField
    private var game: (any Game)?, score = 0
    private var link: CADisplayLink?, last: CFTimeInterval = 0
    private let ground = CALayer(), cub = CALayer()
    private var sprites: [CALayer] = []

    init(_ field: GameField) {
        self.field = field
        super.init(frame: .zero)
        wantsLayer = true
        ground.contents = LandscapeView.ground(.now, columns: LandscapeView.groundPeriod * 3)
        ground.bounds.size = CGSize(width: CGFloat(LandscapeView.groundPeriod) * 3 * Self.pixel, height: 10 * Self.pixel)
        ground.isHidden = true
        for sprite in [ground, cub] { add(sprite) }
        cub.zPosition = 1
        cub.bounds.size = CGSize(width: CGFloat(PetArt.columns) * Self.pixel, height: CGFloat(PetArt.rows) * Self.pixel)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityLabel("Game")
    }
    required init?(coder: NSCoder) { fatalError() }

    private func add(_ sprite: CALayer) {
        sprite.magnificationFilter = .nearest
        sprite.anchorPoint = .zero
        layer?.addSublayer(sprite)
    }

    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        link?.invalidate()
        link = nil
        guard let window else { return }
        // Whoever starts a game wants its keys. Closing the notch gives the keyboard back.
        window.makeKey()
        window.makeFirstResponder(self)
        link = displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard bounds.width > 0 else { return }
        var game = self.game ?? field.make(bounds.width / Self.pixel)
        // After a hiccup the game goes on from where it was.
        game.step(min(link.timestamp - last, 1 / 20))
        last = link.timestamp
        self.game = game
        draw(game)
        if game.score != score {
            score = game.score
            field.onScore(score)
        }
        if game.isOver {
            link.isPaused = true
            field.onEnd()
        }
    }

    private func draw(_ game: any Game) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ground.isHidden = game.scrolled == 0
        ground.position.x = -CGFloat(game.scrolled.truncatingRemainder(dividingBy: Double(LandscapeView.groundPeriod))) * Self.pixel
        let (x, y, pose) = game.cub
        cub.contents = PetArt.cached(pose)
        cub.position = CGPoint(x: (x - Double(PetArt.columns) / 2) * Self.pixel, y: (y + Self.floor) * Self.pixel)
        while sprites.count < game.things.count {
            sprites.append(CALayer())
            add(sprites.last!)
        }
        for (i, sprite) in sprites.enumerated() {
            sprite.isHidden = i >= game.things.count
            guard !sprite.isHidden else { continue }
            let (kind, x, y) = game.things[i], picture = kind.picture
            sprite.contents = picture
            sprite.bounds.size = CGSize(width: CGFloat(picture.width) * Self.pixel, height: CGFloat(picture.height) * Self.pixel)
            sprite.position = CGPoint(x: (x - Double(picture.width) / 2) * Self.pixel, y: (y + Self.floor - 1) * Self.pixel)
        }
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) { game?.press() }
    override func mouseMoved(with event: NSEvent) { game?.aim(at: convert(event.locationInWindow, from: nil).x / Self.pixel) }
    override func mouseDragged(with event: NSEvent) { mouseMoved(with: event) }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 49, 126: game?.press() // space, up
        case 123, 124: // left, right
            guard let x = game?.cub.x else { return }
            game?.aim(at: x + (event.keyCode == 123 ? -45 : 45))
        case 53: field.onQuit() // esc
        default: super.keyDown(with: event)
        }
    }
}
