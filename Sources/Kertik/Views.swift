import SwiftUI

extension Color {
    static let ice = Color(red: 0.55, green: 0.80, blue: 1.0)
    static let lavender = Color(red: 0.72, green: 0.66, blue: 1.0)
    static let flag = Color(red: 1.0, green: 0.60, blue: 0.38)
}

let iceGradient = LinearGradient(colors: [.ice, .lavender], startPoint: .leading, endPoint: .trailing)

extension View {
    func card(_ opacity: Double = 0.08, radius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(Color.white.opacity(opacity), in: shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(opacity), .white.opacity(opacity * 0.2)], startPoint: .top, endPoint: .bottom)))
    }
}

struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { (top, bottom) = (newValue.first, newValue.second) }
    }

    // The top corners flare outward into the edge of the screen, like the real notch.
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY + top), control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.minX + top + bottom, y: r.maxY), control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - top, y: r.maxY - bottom), control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct OpenView: View {
    @ObservedObject var model: NotchModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let row = max(model.closedSize.height, 30)
        Group {
            switch model.tabPlace {
            case .top:
                VStack(spacing: 10) {
                    HStack(spacing: 2) { TabButtons(model: model); Spacer(minLength: 8); actions }.frame(height: row)
                    pages
                }
            case .bottom:
                VStack(spacing: 10) {
                    pages.padding(.top, model.hasNotch ? row : 6)
                    HStack(spacing: 2) { TabButtons(model: model); Spacer(minLength: 8); actions }.frame(height: 30)
                        // Dark, because it lies over the snow.
                        .padding(.horizontal, 6).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).padding(.horizontal, -6)
                }
                .padding(.bottom, -6)
            case .left:
                HStack(alignment: .top, spacing: 14) {
                    TabButtons(model: model, isColumn: true).padding(.leading, -10).padding(.top, 3)
                    VStack(spacing: 10) {
                        HStack(spacing: 2) { Text(model.tab.rawValue).font(.system(size: 15, weight: .bold)); Spacer(minLength: 8); actions }.frame(height: row)
                        pages
                    }
                }
            }
        }
        .padding(.horizontal, 30)
        .padding(.top, 4)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .modifier(PanelText())
    }

    private var pages: some View { Pages(model: model, page: .tab(model.tab)) }

    @ViewBuilder private var actions: some View {
        // The Home and Music tabs have their own, larger one.
        if model.tab != .home, model.tab != .music { MiniPlayer(player: model.nowPlaying, compact: model.hasNotch || model.tabPlace != .top) }
        IconButton(model.pinned ? "Unpin" : "Keep open", icon: model.pinned ? "pin.fill" : "pin", active: model.pinned) {
            model.pinned.toggle()
        }
        QuackMenu(volume: $model.quack)
        IconButton("Settings", icon: "gearshape") { SettingsWindow.shared.show(model) }
    }
}

private struct TabButtons: View {
    @ObservedObject var model: NotchModel
    var isColumn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let gap: CGFloat = isColumn ? 1 : 2, place = CGFloat(model.tabs.firstIndex(of: model.tab) ?? 0)
        (isColumn ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))) {
            ForEach(model.tabs, id: \.self) { tab in
                IconButton(tab.rawValue, icon: tab.icon, active: model.tab == tab, highlighted: false) { model.tab = tab }
            }
        }
        // One highlight that slides from tab to tab.
        .background(alignment: .topLeading) {
            Color.clear.frame(width: IconButton.size.width, height: IconButton.size.height).card(0.18, radius: 8)
                .offset(x: isColumn ? 0 : place * (IconButton.size.width + gap), y: isColumn ? place * (IconButton.size.height + gap) : 0)
                .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: model.tab)
        }
    }
}

struct PanelText: ViewModifier {
    func body(content: Content) -> some View { content.foregroundStyle(.white).font(.system(size: 13)).fontDesign(.rounded).environment(\.colorScheme, .dark) }
}

/// The tabs, and the tools in theirs, each made once and then kept: making the Claude tab anew took a tenth of a second every time.
struct Pages: NSViewRepresentable {
    let model: NotchModel, page: PagesView.Page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeNSView(context: Context) -> PagesView { PagesView(model) }
    func updateNSView(_ view: PagesView, context: Context) { view.show(page, moves: !reduceMotion) }
    /// All there is. Left to AppKit, it would measure everything on the page, in every frame of an animation around it.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PagesView, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }
}

final class PagesView: NSView {
    enum Page: Hashable { case tab(Tab), tool(Utility) }
    private static var kept: [Page: NSView] = [:]
    private let model: NotchModel
    private var shown: Page?

    init(_ model: NotchModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// Makes them ahead of the first time they are opened, one at a time.
    static func prepare(_ pages: [Page], _ model: NotchModel) {
        for (n, page) in pages.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2 + 0.3 * Double(n)) {
                let page = view(page, model)
                if page.window == nil {
                    // Rather too high: a text that had to grow later would open scrolled.
                    page.frame.size = CGSize(width: model.openSize.width - 60, height: 260)
                    page.layoutSubtreeIfNeeded()
                }
            }
        }
    }

    private static func view(_ page: Page, _ model: NotchModel) -> NSView {
        if let view = kept[page] { return view }
        let content = Group {
            switch page {
            case .tab(.home): HomeView(model: model)
            case .tab(.claude): ClaudeView(claude: model.claude)
            case .tab(.music): MusicView(model: model, player: model.nowPlaying)
            case .tab(.shelf): ShelfView(model: model, shelf: model.shelf)
            case .tab(.clipboard): ClipboardView(clipboard: model.clipboard)
            case .tab(.timer): TimerView(timer: model.timer)
            case .tab(.tools): ToolsView(model: model, tools: model.tools)
            case .tab(.rest): BreakView(model: model)
            case .tool(let tool): ToolView(model: model, tool: tool)
            }
        }
        let view = host(content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(PanelText()))
        kept[page] = view
        return view
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        subviews.forEach(fit)
    }

    /// Not to nothing while this has no size yet, texts would lose their place.
    private func fit(_ page: NSView) { if !bounds.isEmpty { page.frame = bounds } }

    /// The old one is gone at once, the new one rises into place.
    func show(_ next: Page, moves: Bool) {
        guard next != shown else { return }
        let isFirst = shown == nil, page = Self.view(next, model)
        shown = next
        subviews.forEach { $0.removeFromSuperview() }
        fit(page)
        addSubview(page)
        guard !isFirst else { return }
        let fade = CABasicAnimation(keyPath: "opacity"), rise = CABasicAnimation(keyPath: "transform.translation.y")
        (fade.fromValue, rise.fromValue) = (0, moves ? 10 : 0)
        for animation in [fade, rise] {
            (animation.duration, animation.timingFunction) = (0.22, CAMediaTimingFunction(name: .easeOut))
            page.layer?.add(animation, forKey: animation.keyPath)
        }
    }
}

struct IconButton: View {
    static let size = CGSize(width: 30, height: 24)
    let title: String, icon: String, active: Bool, highlighted: Bool, turning: Bool, action: () -> Void
    @State private var hovering = false
    /// `highlighted` is off where something else marks the active one. `turning` is for the refresh arrow, while it works.
    init(_ title: String, icon: String, active: Bool = false, highlighted: Bool = true, turning: Bool = false, action: @escaping () -> Void) {
        (self.title, self.icon, self.active, self.highlighted, self.turning, self.action) = (title, icon, active, highlighted, turning, action)
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .modifier(Turning(on: turning))
                .frame(width: Self.size.width, height: Self.size.height)
                .card(active ? (highlighted ? 0.18 : 0) : hovering ? 0.08 : 0, radius: 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? .white : .white.opacity(hovering ? 0.9 : 0.6))
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Turns "arrow.clockwise" one whole turn at a time, so it always comes to rest upright.
private struct Turning: ViewModifier {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turns = 0.0

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(turns * 360), anchor: UnitPoint(x: 0.5, y: 0.575)) // The middle of its circle, not of the symbol.
            .opacity(on && reduceMotion ? 0.4 : 1)
            .task(id: on) {
                while on, !reduceMotion, !Task.isCancelled {
                    withAnimation(.easeInOut(duration: 0.8)) { turns += 1 }
                    try? await Task.sleep(for: .seconds(0.8))
                }
            }
    }
}

/// Looks like an IconButton.
private struct QuackMenu: View {
    @Binding var volume: Int
    @State private var hovering = false

    var body: some View {
        Menu {
            Picker("Keyboard sound", selection: $volume) {
                Text("Off").tag(0)
                ForEach(1..<11) { Text("\($0 * 10)%").tag($0 * 10) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Keyboard sound", systemImage: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 30, height: 24)
                .card(hovering ? 0.08 : 0, radius: 8)
                .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .foregroundStyle(.white.opacity(hovering ? 0.9 : 0.6))
        .onHover { hovering = $0 }
        .help("Keyboard sound: \(volume == 0 ? "off" : "\(volume)%")")
        .accessibilityValue(volume == 0 ? "Off" : "\(volume)%")
    }
}

struct PillButton: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Pill(prominent: prominent)).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Pill: ViewModifier {
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled
    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? 1 : 0.5)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(prominent ? .black : .white)
            .background(.white.opacity(prominent ? isEnabled ? 1 : 0.4 : 0.14), in: Capsule())
    }
}

// MARK: - Home

private struct HomeView: View {
    let model: NotchModel

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                HomeClock()
                WeatherView(weather: model.weather)
            }
            .frame(width: 156, alignment: .leading)
            VStack(alignment: .leading, spacing: 10) {
                Greeting(model: model)
                NowPlayingView(player: model.nowPlaying)
            }
            .frame(width: 176, alignment: .leading)
            TodoView(todos: model.todos)
        }
        .padding(.top, 4)
        .padding(.bottom, 32) // Leaves the snow to the cub.
        .overlay(alignment: .bottom) { PetView(mood: .stroll, pixel: 2).offset(y: 9) }
    }
}

private struct Greeting: View {
    @ObservedObject var model: NotchModel
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(DayWords.greeting(hour: Calendar.current.component(.hour, from: context.date), name: model.name)).font(.system(size: 15, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

enum DayWords {
    static func greeting(hour: Int, name: String) -> String {
        let words = switch hour {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        case 18..<23: "Good evening"
        default: "Good night"
        }
        return name.isEmpty ? words : "\(words), \(name)"
    }

    private static let quotes = [
        ("Drop by drop, a lake is made", "Uzbek proverb"), ("Fortune favors the bold", "Virgil"), ("Make haste slowly", "Augustus"),
        ("The sun is new each day", "Heraclitus"), ("Measure seven times, cut once", "Uzbek proverb"), ("I dwell in Possibility", "Emily Dickinson"),
        ("No great thing is created suddenly", "Epictetus"), ("Well begun is half done", "Aristotle"), ("Little by little, one goes far", "Proverb"),
        ("A journey of a thousand miles begins with one step", "Laozi"), ("Simplify, simplify", "Henry David Thoreau"),
    ]
    static func quote(day: Int) -> (words: String, who: String) { quotes[day % quotes.count] }
}

private struct HomeClock: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            let time = context.date.formatted(.dateTime.hour().minute())
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    PixelTime(text: time.filter { $0.isNumber || $0.isPunctuation }, pixel: 5)
                    Text(time.filter(\.isLetter)).fontWeight(.semibold) // AM or PM, where the region has it
                }
                .padding(.bottom, 9)
                Text(context.date, format: .dateTime.weekday(.wide)).font(.system(size: 15, weight: .bold))
                Text("\(context.date.formatted(.dateTime.day().month(.wide))), week \(Calendar.current.component(.weekOfYear, from: context.date))")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

private struct NowPlayingView: View {
    @ObservedObject var player: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let track = player.track {
                HStack(spacing: 11) {
                    Artwork(player: player, size: 48)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title ?? "").fontWeight(.semibold)
                        Text(track.artist ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    }
                    .lineLimit(1)
                }
                PlayerButtons(player: player).frame(maxWidth: .infinity)
            } else {
                let quote = DayWords.quote(day: Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text("“\(quote.words).”").font(.system(size: 12, weight: .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(quote.who).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                }
                StartButton(player: player)
            }
        }
    }
}

struct Artwork: View {
    @ObservedObject var player: NowPlaying
    let size: CGFloat

    var body: some View {
        Group {
            if let image = player.artwork {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if let icon = player.playerIcon {
                Color.white.opacity(size > 20 ? 0.14 : 0).overlay { Image(nsImage: icon).resizable().padding(size > 20 ? size * 0.2 : 0) }
            } else {
                Color.white.opacity(0.14).overlay { Image(systemName: "music.note").font(.system(size: size * 0.4)) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18))
        .accessibilityHidden(true)
    }
}

/// What is playing and its buttons, for the row of tabs. Compact beside a real notch, which hides the middle.
private struct MiniPlayer: View {
    @ObservedObject var player: NowPlaying
    let compact: Bool

    var body: some View {
        if player.showsControls, let track = player.track {
            HStack(spacing: 0) {
                if !compact {
                    Artwork(player: player, size: 20).padding(.trailing, 7)
                    Text(track.title ?? "").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        .frame(maxWidth: 96, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                }
                IconButton("Previous", icon: "backward.fill") { player.send(.previous) }
                IconButton(track.isPlaying ? "Pause" : "Play", icon: track.isPlaying ? "pause.fill" : "play.fill") { player.send(.toggle) }
                IconButton("Next", icon: "forward.fill") { player.send(.next) }
            }
            .padding(.leading, compact ? 0 : 5)
            .card(0.07, radius: 9)
            .padding(.trailing, 6)
        }
    }
}

/// For when nothing is playing, or something else is. Without the Spotify app Kertik plays it itself.
private struct StartButton: View {
    @ObservedObject var player: NowPlaying
    var prominent = true

    var body: some View {
        if NowPlaying.hasSpotifyApp {
            Button("Open Spotify") { player.openSpotify() }.buttonStyle(PillButton(prominent: prominent))
        } else {
            Button { player.startSpotify() } label: { Label(player.isStarting ? "Starting…" : "Play Spotify", systemImage: "play.fill") }
                .buttonStyle(PillButton(prominent: prominent)).disabled(player.isStarting)
                .help("Goes on with your last song, without a window")
        }
    }
}

private struct PlayerButtons: View {
    @ObservedObject var player: NowPlaying

    var body: some View {
        let playing = player.track?.isPlaying == true
        HStack(spacing: 8) {
            IconButton("Previous", icon: "backward.fill") { player.send(.previous) }
            Button { player.send(.toggle) } label: {
                Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(.white, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            IconButton("Next", icon: "forward.fill") { player.send(.next) }
        }
    }
}

private struct TodoView: View {
    @ObservedObject var todos: TodoStore
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Choices(values: TodoStore.lists, chosen: $todos.list) { $0 }.padding(.leading, -10).padding(.top, -3)
            HStack {
                TextField("Add a task", text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit { todos.add(draft); draft = "" }
                if todos.items.contains(where: { $0.done && todos.isShown($0) }) {
                    Button("Clear done") { todos.clearDone() }
                        .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ice)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach($todos.items) { $todo in
                        if todos.isShown(todo) { Button { todo.done.toggle() } label: {
                            HStack(spacing: 7) {
                                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(todo.done ? Color.ice : .secondary)
                                Text(todo.text).strikethrough(todo.done).opacity(todo.done ? 0.5 : 1).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(todo.done ? "Done" : "Not done") }
                    }
                }
            }
        }
    }
}

// MARK: - Music

private struct MusicView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var player: NowPlaying

    var body: some View {
        if let track = player.track {
            HStack(spacing: 20) {
                Artwork(player: player, size: 136).shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 16) {
                        Text(track.title ?? "").font(.system(size: 20, weight: .bold))
                        Spacer(minLength: 0)
                        MacVolume(volume: model.volume).frame(width: 130)
                    }
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.artist ?? "").fontWeight(.medium).foregroundStyle(.white.opacity(0.85))
                            Text(track.album ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                        }
                        Spacer(minLength: 0)
                        if player.isElsewhere { StartButton(player: player, prominent: false).fixedSize().padding(.top, 4) }
                    }
                    Spacer(minLength: 0)
                    if let duration = track.duration, duration > 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            SeekBar(position: track.position(at: context.date), duration: duration) { player.seek(to: $0) }
                        }
                    }
                    HStack(spacing: 4) {
                        PlayerButtons(player: player).padding(.leading, -8)
                        if let shuffle = track.shuffle {
                            IconButton("Shuffle", icon: "shuffle", active: shuffle != .off) { player.change(.shuffle) }.accessibilityValue(shuffle == .off ? "Off" : "On")
                        }
                        if let loop = track.loop {
                            IconButton("Repeat", icon: loop == .one ? "repeat.1" : "repeat", active: loop != .off) { player.change(.loop) }.accessibilityValue(loop == .off ? "Off" : loop == .one ? "One song" : "All")
                        }
                        if let liked = track.liked {
                            IconButton(liked ? "You like this song" : "Like", icon: liked ? "heart.fill" : "heart", active: liked) { player.change(.like) }
                        }
                        Spacer(minLength: 0)
                        shortcutSwitch
                        Button("Player") { player.openPlayer() }.buttonStyle(PillButton()).fixedSize().help("Show the app that plays this")
                    }
                }
                .lineLimit(1)
            }
            .task(id: "\(model.shows(.music)) \(track.title ?? "")") {
                guard model.shows(.music) else { return }
                await model.volume.refresh()
                // A page shows a new song's heart a moment after its name.
                for wait in [0, 1.5] {
                    try? await Task.sleep(for: .seconds(wait))
                    if !Task.isCancelled { await player.readOptions() }
                }
            }
        } else {
            VStack(spacing: 0) {
                EmptyHint(text: "Play something in Spotify or any other player")
                HStack(spacing: 8) {
                    StartButton(player: player)
                    if !NowPlaying.hasSpotifyApp { Button("Open Spotify") { player.openPlayer() }.buttonStyle(PillButton()) }
                }
            }
        }
    }

    private var shortcutSwitch: some View {
        Button { player.usesShortcuts.toggle() } label: {
            Label(PlayerShortcuts.name, systemImage: "keyboard").font(.system(size: 11, weight: .medium))
                .strikethrough(!player.usesShortcuts)
                .foregroundStyle(.white.opacity(player.usesShortcuts ? 0.7 : 0.35))
                .padding(.horizontal, 8).padding(.vertical, 6).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Previous, play or pause, and next, from any app while music is on. Click to turn \(player.usesShortcuts ? "off" : "on").")
        .accessibilityLabel("Shortcuts, Control Option Command J, K and L")
        .accessibilityValue(player.usesShortcuts ? "On" : "Off")
    }
}

private struct MacVolume: View {
    @ObservedObject var volume: VolumeStore
    var body: some View {
        if let main = volume.main { VolumeSlider(volume: main, set: volume.set) }
    }
}

private struct SeekBar: View {
    let position: Double, duration: Double
    let seek: (Double) -> Void
    @State private var dragged: Double?

    var body: some View {
        let shown = dragged ?? position
        HStack(spacing: 10) {
            Text(clockText(shown.rounded(.down)))
            DragBar(title: "Position", value: shown / duration) { share, isOver in
                dragged = isOver ? nil : share * duration
                if isOver { seek(share * duration) }
            }
            Text(clockText(duration.rounded(.down)))
        }
        .frame(height: 16)
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(.white.opacity(0.7))
    }
}

// MARK: - Shelf

private struct ShelfView: View {
    let model: NotchModel
    @ObservedObject var shelf: ShelfStore

    var body: some View {
        if shelf.files.isEmpty {
            EmptyHint(text: "Drop files here, then drag them out when you need them")
        } else {
            VStack(alignment: .leading) {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(shelf.files, id: \.self) { ShelfItem(url: $0) { shelf.remove($0) } }
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Text("^[\(shelf.files.count) item](inflect: true)").foregroundStyle(.secondary)
                    Spacer()
                    Button("AirDrop") { share { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: shelf.files); _ = $0 } }.buttonStyle(PillButton())
                    Button("Share") { share { NSSharingServicePicker(items: shelf.files).show(relativeTo: .zero, of: $0, preferredEdge: .minY) } }.buttonStyle(PillButton())
                    Button("Clear") { shelf.clear() }.buttonStyle(PillButton())
                    Text("Drag all").modifier(Pill(prominent: true)).overlay { DragAll(files: shelf.files) }
                        .help("Drag this to take every file at once").accessibilityHidden(true) // VoiceOver has Share.
                }
                .padding(.bottom, 8) // above the snow
            }
        }
    }
}

extension ShelfView {
    /// What macOS shows for it lies outside the notch, which stays open until a click in another app.
    private func share(_ show: (NSView) -> Void) {
        guard let view = NSApp.currentEvent?.window?.contentView else { return }
        model.holdsOpen = true
        let point = view.convert(NSApp.currentEvent!.locationInWindow, from: nil), spot = NSView(frame: CGRect(origin: point, size: CGSize(width: 1, height: 1)))
        view.addSubview(spot)
        show(spot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { spot.removeFromSuperview() }
    }
}

/// SwiftUI can drag only one thing at a time.
private struct DragAll: NSViewRepresentable {
    let files: [URL]
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.files = files }

    final class DragView: NSView, NSDraggingSource {
        var files: [URL] = []
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func mouseDragged(with event: NSEvent) {
            let start = convert(event.locationInWindow, from: nil)
            let items = files.enumerated().map { n, file in
                let item = NSDraggingItem(pasteboardWriter: file as NSURL), shift = CGFloat(min(n, 4)) * 5
                item.setDraggingFrame(CGRect(x: start.x - 24 + shift, y: start.y - 24 - shift, width: 48, height: 48), contents: NSWorkspace.shared.icon(forFile: file.path))
                return item
            }
            if !items.isEmpty { beginDraggingSession(with: items, event: event, source: self) }
        }
        // A copy, as when one file is dragged out: the shelf holds links, and a move would take the files from their folder.
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    }
}

private struct ShelfItem: View {
    let url: URL
    let remove: (URL) -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 52, height: 52)
            Text(url.lastPathComponent).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
        }
        .frame(width: 78)
        .padding(8)
        .card(hovering ? 0.14 : 0.08)
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(object: url as NSURL) }
        .overlay(alignment: .topTrailing) {
            Button { remove(url) } label: {
                Label("Remove \(url.lastPathComponent) from the shelf", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(5)
            .opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
        .help(url.path)
    }
}

// MARK: - Clipboard

private struct ClipboardView: View {
    @ObservedObject var clipboard: ClipboardStore
    @State private var search = ""
    @State private var copied: UUID?

    var body: some View {
        if clipboard.items.isEmpty {
            EmptyHint(text: "Text you copy shows up here until you quit Kertik, and what you pin stays")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $search).textFieldStyle(.plain)
                    Button("Clear") { clipboard.clear() }.buttonStyle(PillButton())
                }
                let found = clipboard.items.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) }
                if found.isEmpty {
                    Text("Nothing you copied has “\(search)” in it").lineLimit(1).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) { ForEach(found) { row($0) } }
                }
                .frame(maxHeight: found.isEmpty ? 0 : nil)
            }
        }
    }

    private func row(_ item: ClipboardStore.Item) -> some View {
        HStack(spacing: 0) {
            Button {
                clipboard.copy(item)
                copied = item.id
            } label: {
                HStack {
                    Text(item.text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")).lineLimit(1)
                    Spacer()
                    Text(copied == item.id ? "Copied" : appName(item) ?? "").font(.system(size: 11)).foregroundStyle(copied == item.id ? Color.ice : .white.opacity(0.6)).fixedSize()
                }
                .padding(.vertical, 6)
                .padding(.leading, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            IconButton(item.isPinned ? "Unpin" : "Pin. Pinned text stays on this Mac after Kertik quits", icon: item.isPinned ? "pin.fill" : "pin", active: item.isPinned, highlighted: false) { clipboard.togglePin(item) }
        }
        .card(item.isPinned ? 0.14 : 0.08, radius: 9)
    }

    private func appName(_ item: ClipboardStore.Item) -> String? {
        item.app.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }?.deletingPathExtension().lastPathComponent
    }
}

// MARK: - Timer

private struct TimerView: View {
    @ObservedObject var timer: TimerStore

    var body: some View {
        let stopwatch = timer.mode == .stopwatch
        HStack(spacing: 24) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: stopwatch ? timer.seconds.truncatingRemainder(dividingBy: 60) / 60 : timer.isActive ? timer.seconds / timer.total : 1)
                    .stroke(iceGradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                PetView(mood: timer.isBreak ? .sleep : timer.isRunning ? .run : .calm, pixel: 3)
            }
            .padding(3.5)
            .frame(width: 120, height: 120)
            VStack(alignment: .leading, spacing: 12) {
                Group {
                    if timer.isActive { Text(state).fontWeight(.semibold).foregroundStyle(.white.opacity(0.7)) } else { modes }
                }
                .frame(height: 24)
                HStack(spacing: 18) {
                    PixelTime(text: timer.text, pixel: 6)
                    if timer.mode == .pomodoro { rounds }
                }
                .padding(.bottom, 4)
                HStack(spacing: 8) {
                    if timer.isActive {
                        Button(timer.isRunning ? "Pause" : "Resume") { timer.isRunning ? timer.pause() : timer.resume() }
                            .buttonStyle(PillButton(prominent: true))
                        Button(timer.isBreak ? "Skip break" : stopwatch ? "Reset" : "Cancel") { timer.isBreak ? timer.endBreak() : timer.cancel() }
                            .buttonStyle(PillButton())
                    } else {
                        Button("Start") { timer.start() }.buttonStyle(PillButton(prominent: true)).fixedSize()
                        if timer.mode == .timer {
                            ForEach([5, 10, 25, 45], id: \.self) { minutes in
                                Button("\(minutes) min") { timer.minutes = minutes }
                                    .buttonStyle(PillButton())
                                    .overlay { if timer.minutes == minutes { Capsule().stroke(Color.ice, lineWidth: 1.5) } }
                                    .accessibilityAddTraits(timer.minutes == minutes ? .isSelected : [])
                            }
                        } else if timer.mode == .pomodoro {
                            MinuteDial(title: "Focus", minutes: $timer.focus, range: 5...120, step: 5)
                            MinuteDial(title: "Break", minutes: $timer.rest, range: 1...30, step: 1)
                            MinuteDial(title: "Long break", minutes: $timer.longRest, range: 5...60, step: 5)
                        }
                    }
                }
            }
            .frame(width: 350, alignment: .leading) // The same in every mode, so that nothing moves aside.
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var modes: some View {
        HStack(spacing: 2) {
            ForEach(TimerStore.Mode.allCases, id: \.self) { mode in
                let active = timer.mode == mode
                Button { timer.mode = mode } label: {
                    Text(mode.rawValue).font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10).frame(height: 24)
                        .card(active ? 0.18 : 0, radius: 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(active ? 1 : 0.6))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(.leading, -10) // Its words line up with the time below.
    }

    /// One mark for each focus, lit once it is done.
    private var rounds: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(phase).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            HStack(spacing: 4) {
                ForEach(1...TimerStore.rounds, id: \.self) { n in
                    let isDone = n < timer.round || n == timer.round && timer.isBreak
                    Capsule().fill(isDone ? AnyShapeStyle(iceGradient) : AnyShapeStyle(.white.opacity(0.15)))
                        .overlay { if n == timer.round, !isDone { Capsule().strokeBorder(Color.ice, lineWidth: 1.5) } }
                        .frame(width: 20, height: 7)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private var phase: String { timer.isBreak ? timer.round == TimerStore.rounds ? "Long break" : "Break" : "Focus \(timer.round) of \(TimerStore.rounds)" }
    private var state: String {
        let name = timer.mode == .pomodoro ? phase : timer.mode.rawValue
        return !timer.isRunning ? "\(name), paused" : timer.mode == .stopwatch ? name : "\(name) until \(timer.zero.formatted(date: .omitted, time: .shortened))"
    }
}

/// Minutes between a minus and a plus; holding one goes on.
private struct MinuteDial: View {
    let title: String
    @Binding var minutes: Int
    let range: ClosedRange<Int>, step: Int

    var body: some View {
        HStack(spacing: 0) {
            button("minus", by: -step)
            Text("\(minutes) min").font(.system(size: 12, weight: .semibold).monospacedDigit()).fixedSize().frame(maxWidth: .infinity)
            button("plus", by: step)
        }
        .frame(width: 88, height: 27)
        .background(.white.opacity(0.14), in: Capsule())
        .overlay(alignment: .bottom) { Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).fixedSize().offset(y: 17) }
        .accessibilityRepresentation { Stepper("\(title), \(minutes) minutes", value: $minutes, in: range, step: step) }
    }

    private func button(_ icon: String, by change: Int) -> some View {
        let new = min(max(minutes + change, range.lowerBound), range.upperBound)
        return Button { minutes = new } label: { Image(systemName: icon).font(.system(size: 9, weight: .bold)).frame(width: 21, height: 27).contentShape(Rectangle()) }
            .buttonStyle(.plain).buttonRepeatBehavior(.enabled).disabled(new == minutes)
            .foregroundStyle(.white.opacity(new == minutes ? 0.3 : 1))
    }
}

/// A bar to drag anywhere, thicker meanwhile.
struct DragBar: View {
    let title: String
    /// From 0 to 1.
    let value: Double
    var fill = AnyShapeStyle(.white)
    let change: (Double, _ isOver: Bool) -> Void
    @State private var dragging = false

    var body: some View {
        GeometryReader { area in
            let share = { (x: CGFloat) in min(max(Double(x / area.size.width), 0), 1) }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(fill).frame(width: max(6, area.size.width * min(max(value, 0), 1)))
            }
            .frame(height: dragging ? 8 : 5)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { (dragging, _) = (true, change(share($0.location.x), false)) }
                .onEnded { (dragging, _) = (false, change(share($0.location.x), true)) })
        }
        .frame(height: 16)
        .accessibilityRepresentation { Slider(value: Binding(get: { value }, set: { change($0, true) }), in: 0...1) { Text(title) } }
    }
}

struct EmptyHint: View {
    let text: String
    var body: some View {
        VStack(spacing: 12) {
            PetView(pixel: 3)
            Text(text)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
