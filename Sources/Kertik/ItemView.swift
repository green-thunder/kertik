import SwiftUI

/// The closed notch: the cub, what is going on, and the meters.
/// On a Mac with a real notch it is a menu bar item beside it, the same without the black shape.
struct ItemView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var timer: TimerStore
    @ObservedObject var player: NowPlaying

    init(model: NotchModel) { (self.model, timer, player) = (model, model.timer, model.nowPlaying) }

    /// How much is left out where the menu bar is crowded: 1 the art and the room for a stroll,
    /// 2 also the cub while there is something else to show, 3 also processor, memory and disk.
    static let squeezes = 0...3

    private enum Part { case cub, time, art, controls, prayer, meters }
    private static let control: CGFloat = 18, gap: CGFloat = 5
    private static let commands: [NowPlaying.Command] = [.previous, .toggle, .next]

    private static func padding(_ model: NotchModel, _ squeeze: Int) -> CGFloat { model.hasNotch ? 6 : squeeze == 0 ? 16 : 12 }

    /// From left to right. Fixed widths: the window or menu bar item has to know its length, and a number that changes must not move the rest.
    private static func parts(_ model: NotchModel, _ squeeze: Int) -> [(part: Part, width: CGFloat)] {
        let timing = model.timer.isActive, media = model.nowPlaying.showsControls
        let controls: [(Part, CGFloat)] = media ? [(.controls, control * 3)] : []
        let cub: [(Part, CGFloat)] = squeeze < 2 || !(timing || media) ? [(.cub, timing || media || squeeze > 0 || model.hasNotch ? 26 : 66)] : []
        let left = timing ? cub + [(.time, model.timer.text.count > 5 ? 62 : 42)] + controls : media ? (squeeze == 0 ? [(.art, 16)] : []) + controls + cub : cub
        let prayer: [(Part, CGFloat)] = model.prayers.isInNotch && model.prayers.city != nil ? [(.prayer, PrayerMeter.width)] : []
        return left + prayer + [(.meters, Meters.width(system: squeeze < 3))]
    }

    /// Even: windows begin on whole points, and half of it goes to each side of the middle.
    static func width(_ model: NotchModel, squeeze: Int) -> CGFloat {
        let widths = parts(model, squeeze).map(\.width)
        return ((padding(model, squeeze) * 2 + widths.reduce(0, +) + gap * CGFloat(widths.count - 1)) / 2).rounded(.up) * 2
    }

    /// The music button at this distance from the left edge, if there is one.
    static func command(at x: CGFloat, _ model: NotchModel) -> NowPlaying.Command? {
        var start = padding(model, model.squeeze)
        for (part, width) in parts(model, model.squeeze) {
            if part == .controls, x >= start, x < start + width { return commands[Int((x - start) / control)] }
            start += width + gap
        }
        return nil
    }

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(Self.parts(model, model.squeeze), id: \.part) { part, width in
                view(part, width).frame(width: width)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fontDesign(.rounded)
        .modifier(DrawnNotch(isOn: !model.hasNotch))
    }

    @ViewBuilder private func view(_ part: Part, _ width: CGFloat) -> some View {
        switch part {
        case .cub:
            // Worn out when the Claude limit is.
            let idle: PetView.Mood = (model.claude.active?.worst ?? 0) >= 90 ? .sleep : width > 26 ? .stroll : .calm
            PetView(mood: timer.isRunning && !timer.isBreak ? .run : timer.isActive ? .calm : player.track?.isPlaying == true ? .dance : idle)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 3)
        case .time:
            Text(timer.text).font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(timer.isRunning ? AnyShapeStyle(Color.ice) : AnyShapeStyle(.secondary))
        case .art:
            Artwork(player: player, size: width)
        case .controls:
            // Pictures only: the click arrives at the controller, which asks command(at:).
            HStack(spacing: 0) {
                ForEach(["backward.fill", player.track?.isPlaying == true ? "pause.fill" : "play.fill", "forward.fill"], id: \.self) {
                    Image(systemName: $0).font(.system(size: 9.5)).frame(width: Self.control)
                }
            }
        case .prayer:
            PrayerMeter(prayers: model.prayers)
        case .meters:
            Meters(stats: model.stats, claude: model.claude, system: model.squeeze < 3)
        }
    }
}

private struct DrawnNotch: ViewModifier {
    let isOn: Bool
    func body(content: Content) -> some View {
        if isOn {
            content.foregroundStyle(.white).background(NotchShape(top: 6, bottom: 9).fill(.black)).environment(\.colorScheme, .dark)
        } else {
            content
        }
    }
}

/// Claude's two limits, then processor, memory and free disk space.
private struct Meters: View {
    @ObservedObject var stats: SystemStats
    @ObservedObject var claude: ClaudeStore
    let system: Bool

    private static let column: CGFloat = 36, diskColumn: CGFloat = 40, divider: CGFloat = 11
    static func width(system: Bool) -> CGFloat {
        let machine = column * 2 + diskColumn, limits = column * 2
        return !ClaudeStore.isInstalled ? machine : system ? limits + divider + machine : limits
    }

    var body: some View {
        HStack(spacing: 0) {
            if ClaudeStore.isInstalled {
                let account = claude.active, old = claude.problem != nil || account?.stale?.isEmpty == false
                Group {
                    ForEach(["five_hour", "seven_day"], id: \.self) { key in
                        let limit = account?.limits.first { $0.key == key }
                        meter(key == "five_hour" ? "5H" : "7D", limit.map { "\(Int($0.pct.rounded()))%" } ?? "–", limit?.pct ?? 0, tint: .lavender, warnAt: 70)
                    }
                }
                .opacity(old ? 0.5 : 1)
                if system { Rectangle().fill(.primary.opacity(0.2)).frame(width: 1, height: 15).frame(width: Self.divider) }
            }
            if system || !ClaudeStore.isInstalled {
                meter("CPU", "\(stats.reading.cpu)%", Double(stats.reading.cpu))
                meter("RAM", "\(stats.reading.memory)%", Double(stats.reading.memory))
                meter("FREE", free, Double(stats.reading.disk), width: Self.diskColumn)
            }
        }
    }

    private var free: String {
        let gigabytes = stats.reading.diskFree
        return gigabytes >= 1000 ? String(format: "%.1fT", Double(gigabytes) / 1000) : "\(gigabytes)G"
    }

    /// A Mac at work often uses 80% of its memory, so the machine's own numbers take color later.
    private func meter(_ label: String, _ value: String, _ percent: Double, tint: Color = .ice, warnAt: Double = 90, width: CGFloat = column) -> some View {
        VStack(spacing: -2.5) {
            Text(label).font(.system(size: 8, weight: .heavy)).foregroundStyle(tint)
            Text(value).font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundStyle(percent >= warnAt ? AnyShapeStyle(levelGradient(percent)) : AnyShapeStyle(.primary))
        }
        .fixedSize()
        .frame(width: width)
    }
}
