import SwiftUI

/// Something small for a pause: the cub, games and breathing.
struct BreakView: View {
    @ObservedObject var model: NotchModel
    @AppStorage("bestRun") private var bestRun = 0
    @AppStorage("bestFish") private var bestFish = 0
    @AppStorage("best2048") private var best2048 = 0
    @AppStorage("bestBlocks") private var bestBlocks = 0
    @AppStorage("bestMines") private var bestMines = 0
    @AppStorage("bestTyping") private var bestTyping = 0
    @AppStorage("bestDarts") private var bestDarts = 0

    var body: some View {
        Group {
            switch model.activity {
            case .run: GameView(best: $bestRun, hint: "Space or a click jumps", make: { RunGame(width: $0) }, onEnd: end, onStart: start, onQuit: quit)
            case .fish: GameView(best: $bestFish, hint: "The pointer or the arrow keys move the cub", make: { FishGame(width: $0) }, onEnd: end, onStart: start, onQuit: quit)
            case .merge: MergeView(onEnd: end, onStart: start, onQuit: quit)
            case .blocks: BlocksView(onEnd: end, onStart: start, onQuit: quit)
            case .mines: MinesView(onEnd: end, onStart: start, onQuit: quit)
            case .typing: TypingView(onEnd: end, onStart: start, onQuit: quit)
            case .darts: DartsView(onEnd: end, onStart: start, onQuit: quit)
            case .breathe: BreatheView(onQuit: quit).onAppear(perform: start)
            case nil:
                HStack(spacing: 18) {
                    CubCare(cub: model.cub).frame(width: 206)
                    LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: 4), spacing: 8) {
                        ForEach(Activity.allCases, id: \.self) { activity in
                            Tile(title: activity.rawValue, icon: icon(activity), detail: detail(activity), height: 77) { model.activity = activity }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, -8)
            }
        }
        .onDisappear(perform: quit) // Also when the notch closes.
    }

    /// While a game goes on the pointer may leave the notch.
    private func start() { model.holdsOpen = true }
    private func end() {
        model.holdsOpen = false
        model.cub.earn()
    }
    private func quit() {
        model.activity = nil
        model.holdsOpen = false
    }

    private func icon(_ activity: Activity) -> String {
        switch activity {
        case .run: "hare"
        case .fish: "fish"
        case .merge: "square.grid.2x2"
        case .blocks: "square.stack.3d.up"
        case .mines: "flag"
        case .typing: "keyboard"
        case .darts: "target"
        case .breathe: "wind"
        }
    }
    private func detail(_ activity: Activity) -> String {
        let best = switch activity {
        case .run: bestRun
        case .fish: bestFish
        case .merge: best2048
        case .blocks: bestBlocks
        case .mines: bestMines
        case .typing: bestTyping
        case .darts: bestDarts
        case .breathe: 0
        }
        if activity == .breathe { return "Slow down" }
        if activity == .merge && MergeView.kept != nil || activity == .blocks && BlocksView.kept != nil || activity == .mines && MinesView.kept != nil { return "Go on" }
        return best == 0 ? "No best yet" : "Best \(activity == .mines ? clockText(Double(best)) : "\(best)")"
    }
}

private struct GameView: View {
    @Binding var best: Int
    let hint: String, make: (Double) -> any Game, onEnd: () -> Void, onStart: () -> Void, onQuit: () -> Void
    @State private var score = 0
    @State private var isOver = false
    @State private var round = 0

    var body: some View {
        ZStack(alignment: .top) {
            GameField(make: make, onScore: { score = $0 }, onEnd: end, onQuit: onQuit)
                .id(round)
                // The whole width of the panel, down to the snow.
                .padding(.horizontal, -30).padding(.bottom, -18)
            HStack(spacing: 10) {
                IconButton("Back", icon: "chevron.left", action: onQuit)
                PixelTime(text: "\(score)", pixel: 3)
                Spacer()
                Text(isOver ? "Best \(best)" : hint).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            }
            if isOver {
                Button("Play again", action: start).buttonStyle(PillButton(prominent: true)).keyboardShortcut(.space, modifiers: [])
                    .frame(maxHeight: .infinity).padding(.bottom, 30)
            }
        }
        .onAppear(perform: onStart)
    }

    private func start() {
        (score, isOver) = (0, false)
        round += 1
        onStart()
    }
    private func end() {
        best = max(best, score)
        isOver = true
        onEnd()
    }
}

struct BreathPattern: Hashable {
    struct Step: Hashable { let title: String, seconds: Int, isWide: Bool }
    let name: String, steps: [Step]

    private static func make(_ name: String, _ inhale: Int, _ hold: Int, _ exhale: Int, _ rest: Int) -> BreathPattern {
        BreathPattern(name: name, steps: [
            Step(title: "Breathe in", seconds: inhale, isWide: true), Step(title: "Hold", seconds: hold, isWide: true),
            Step(title: "Breathe out", seconds: exhale, isWide: false), Step(title: "Hold", seconds: rest, isWide: false),
        ].filter { $0.seconds > 0 })
    }
    static let all = [make("Calm 5-5", 5, 0, 5, 0), make("Box 4-4-4-4", 4, 4, 4, 4), make("Sleep 4-7-8", 4, 7, 8, 0)]

    /// What to do that many seconds after the start, how long still, and how many breaths are behind.
    func at(_ elapsed: Int) -> (step: Step, left: Int, breaths: Int) {
        let round = steps.reduce(0) { $0 + $1.seconds }
        var rest = max(0, elapsed) % round
        for step in steps {
            if rest < step.seconds { return (step, step.seconds - rest, max(0, elapsed) / round) }
            rest -= step.seconds
        }
        fatalError("unreachable: rest is less than the round")
    }
}

private struct BreatheView: View {
    let onQuit: () -> Void
    @State private var pattern = BreathPattern.all[0]
    @State private var start = Date()

    var body: some View {
        ZStack(alignment: .topLeading) {
            IconButton("Back", icon: "chevron.left", action: onQuit)
            HStack(spacing: 36) {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    let now = pattern.at(Int(context.date.timeIntervalSince(start).rounded()))
                    HStack(spacing: 32) {
                        ZStack {
                            BreathCircle(isWide: now.step.isWide, seconds: Double(now.left)).id(start)
                            PetView(mood: .sleep, pixel: 2)
                        }
                        .frame(width: 140, height: 140)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(now.step.title).font(.system(size: 22, weight: .bold))
                            HStack(alignment: .bottom, spacing: 12) {
                                PixelTime(text: "\(now.left)", pixel: 5)
                                if now.breaths > 0 {
                                    Text("^[\(now.breaths) breath](inflect: true)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                        .frame(width: 150, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(BreathPattern.all, id: \.self) { choice in
                        Button(choice.name) { (pattern, start) = (choice, Date()) }
                            .buttonStyle(PillButton(prominent: choice == pattern))
                            .accessibilityAddTraits(choice == pattern ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Grows while breathing in and shrinks while breathing out. The window server moves it.
private struct BreathCircle: NSViewRepresentable {
    let isWide: Bool, seconds: Double
    func makeNSView(context: Context) -> BreathCircleView { BreathCircleView() }
    func updateNSView(_ view: BreathCircleView, context: Context) { view.breathe(isWide: isWide, seconds: seconds) }
}

private final class BreathCircleView: NSView {
    private static let small = 0.5
    private let edge = CAShapeLayer(), air = CAGradientLayer(), round = CAShapeLayer()
    private var isWide = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        (edge.fillColor, edge.strokeColor, edge.lineWidth) = (nil, CGColor(gray: 1, alpha: 0.18), 2)
        air.colors = [NSColor(.ice).withAlphaComponent(0.75).cgColor, NSColor(.lavender).withAlphaComponent(0.75).cgColor]
        air.mask = round
        layer?.addSublayer(air)
        layer?.addSublayer(edge)
        air.transform = CATransform3DMakeScale(Self.small, Self.small, 1)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        air.bounds = bounds
        air.position = CGPoint(x: bounds.midX, y: bounds.midY)
        for shape in [edge, round] {
            shape.frame = bounds
            shape.path = CGPath(ellipseIn: bounds.insetBy(dx: 1, dy: 1), transform: nil)
        }
        CATransaction.commit()
    }

    func breathe(isWide: Bool, seconds: Double) {
        guard isWide != self.isWide else { return }
        self.isWide = isWide
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        air.transform = isWide ? CATransform3DIdentity : CATransform3DMakeScale(Self.small, Self.small, 1)
        CATransaction.commit()
    }
}
