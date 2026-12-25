import SwiftUI

extension Color {
    static let ice = Color(red: 0.55, green: 0.80, blue: 1.0)
    static let lavender = Color(red: 0.72, green: 0.66, blue: 1.0)
}

private let iceGradient = LinearGradient(colors: [.ice, .lavender], startPoint: .leading, endPoint: .trailing)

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
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(NotchModel.tabs, id: \.self) { tab in
                        IconButton(tab.rawValue, icon: tab.icon, active: model.tab == tab, highlighted: false) { model.tab = tab }
                    }
                }
                // One highlight that slides from tab to tab.
                .background(alignment: .leading) {
                    Color.clear.frame(width: IconButton.size.width, height: IconButton.size.height).card(0.18, radius: 8)
                        .offset(x: CGFloat(NotchModel.tabs.firstIndex(of: model.tab) ?? 0) * (IconButton.size.width + 2))
                        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: model.tab)
                }
                Spacer(minLength: 8)
                // The Home and Music tabs have their own, larger one.
                if model.tab != .home, model.tab != .music { MiniPlayer(player: model.nowPlaying, compact: model.hasNotch) }
                IconButton(model.pinned ? "Unpin" : "Keep open", icon: model.pinned ? "pin.fill" : "pin", active: model.pinned) {
                    model.pinned.toggle()
                }
                QuackMenu(volume: $model.quack)
                IconButton("Quit Kertik", icon: "power") { NSApp.terminate(nil) }
            }
            .frame(height: max(model.closedSize.height, 30))
            Pages(model: model, tab: model.tab, moves: !reduceMotion).padding(.top, 10)
        }
        .padding(.horizontal, 30)
        .padding(.top, 4)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .modifier(PanelText())
    }
}

struct PanelText: ViewModifier {
    func body(content: Content) -> some View { content.foregroundStyle(.white).font(.system(size: 13)).fontDesign(.rounded).environment(\.colorScheme, .dark) }
}

/// The tabs, each made once and then kept: making the Claude tab anew took a tenth of a second every time.
private struct Pages: NSViewRepresentable {
    let model: NotchModel, tab: Tab, moves: Bool
    func makeNSView(context: Context) -> PagesView { PagesView(model) }
    func updateNSView(_ view: PagesView, context: Context) { view.show(tab, moves: moves) }
}

final class PagesView: NSView {
    private static var kept: [Tab: NSView] = [:]
    private let model: NotchModel
    private var tab: Tab?

    init(_ model: NotchModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    /// Makes the tabs ahead of the first time they are opened, one at a time.
    static func prepare(_ model: NotchModel) {
        for (n, tab) in NotchModel.tabs.enumerated() where tab != .rest {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2 + 0.3 * Double(n)) {
                let page = page(tab, model)
                if page.window == nil {
                    page.frame.size = CGSize(width: model.openSize.width - 60, height: 180)
                    page.layoutSubtreeIfNeeded()
                }
            }
        }
    }

    private static func page(_ tab: Tab, _ model: NotchModel) -> NSView {
        if let page = kept[tab] { return page }
        let content = Group {
            switch tab {
            case .home: HomeView(model: model)
            case .claude: ClaudeView(claude: model.claude)
            case .music: MusicView(player: model.nowPlaying)
            case .shelf: ShelfView(shelf: model.shelf)
            case .clipboard: ClipboardView(clipboard: model.clipboard)
            case .timer: TimerView(timer: model.timer)
            case .rest: BreakView(model: model)
            }
        }
        let page = host(content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).modifier(PanelText()))
        page.autoresizingMask = [.width, .height]
        // Not the games: leaving that tab ends one.
        if tab != .rest { kept[tab] = page }
        return page
    }

    /// The old tab is gone at once, the new one rises into place.
    func show(_ tab: Tab, moves: Bool) {
        guard tab != self.tab else { return }
        let isFirst = self.tab == nil, page = Self.page(tab, model)
        self.tab = tab
        subviews.forEach { $0.removeFromSuperview() }
        page.frame = bounds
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
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(prominent ? .black : .white)
            .background(prominent ? Color.white : Color.white.opacity(0.14), in: Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - Home

private struct HomeView: View {
    let model: NotchModel

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            HomeClock().frame(width: 156, alignment: .leading)
            NowPlayingView(player: model.nowPlaying).frame(width: 176, alignment: .leading)
            TodoView(todos: model.todos)
        }
        .padding(.top, 4)
        .padding(.bottom, 32) // Leaves the snow to the cub.
        .overlay(alignment: .bottom) { PetView(mood: .stroll, pixel: 2).offset(y: 9) }
    }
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
        VStack(alignment: .leading, spacing: 14) {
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
                Text("Nothing is playing").foregroundStyle(.white.opacity(0.7))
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
                        .frame(maxWidth: 130, alignment: .leading).fixedSize(horizontal: true, vertical: false)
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

/// For when nothing is playing. Without the Spotify app Kertik plays it itself.
private struct StartButton: View {
    @ObservedObject var player: NowPlaying

    var body: some View {
        if NowPlaying.hasSpotifyApp {
            Button("Open Spotify") { player.openPlayer() }.buttonStyle(PillButton(prominent: true))
        } else {
            Button { player.startSpotify() } label: { Label(player.isStarting ? "Starting…" : "Play Spotify", systemImage: "play.fill") }
                .buttonStyle(PillButton(prominent: true)).disabled(player.isStarting)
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
            HStack {
                Text("To-do").font(.system(size: 15, weight: .bold))
                Spacer()
                if todos.items.contains(where: \.done) {
                    Button("Clear done") { todos.items.removeAll(where: \.done) }
                        .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ice)
                }
            }
            TextField("Add a task", text: $draft)
                .textFieldStyle(.plain)
                .onSubmit { todos.add(draft); draft = "" }
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach($todos.items) { $todo in
                        Button { todo.done.toggle() } label: {
                            HStack(spacing: 7) {
                                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(todo.done ? Color.ice : .secondary)
                                Text(todo.text).strikethrough(todo.done).opacity(todo.done ? 0.5 : 1).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(todo.done ? "Done" : "Not done")
                    }
                }
            }
        }
    }
}

// MARK: - Music

private struct MusicView: View {
    @ObservedObject var player: NowPlaying

    var body: some View {
        if let track = player.track {
            HStack(spacing: 20) {
                Artwork(player: player, size: 136).shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title ?? "").font(.system(size: 20, weight: .bold))
                    Text(track.artist ?? "").fontWeight(.medium).foregroundStyle(.white.opacity(0.85))
                    Text(track.album ?? "").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    Spacer(minLength: 0)
                    if let duration = track.duration, duration > 0 {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            SeekBar(position: track.position(at: context.date), duration: duration) { player.seek(to: $0) }
                        }
                    }
                    HStack {
                        PlayerButtons(player: player)
                        Spacer()
                        shortcutSwitch
                        Button("Show Player") { player.openPlayer() }.buttonStyle(PillButton())
                    }
                }
                .lineLimit(1)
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

private struct SeekBar: View {
    let position: Double, duration: Double
    let seek: (Double) -> Void
    @State private var dragged: Double?

    var body: some View {
        let shown = dragged ?? position
        HStack(spacing: 10) {
            Text(clockText(shown.rounded(.down)))
            GeometryReader { area in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(.white).frame(width: max(6, area.size.width * shown / duration))
                }
                .frame(height: dragged == nil ? 5 : 8)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragged = min(max($0.location.x / area.size.width, 0), 1) * duration }
                    .onEnded { _ in
                        if let dragged { seek(dragged) }
                        dragged = nil
                    })
            }
            .accessibilityRepresentation {
                Slider(value: Binding(get: { shown }, set: seek), in: 0...duration) { Text("Position") }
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
                HStack {
                    Text("^[\(shelf.files.count) item](inflect: true)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear") { shelf.clear() }.buttonStyle(PillButton())
                }
                .padding(.bottom, 8) // above the snow
            }
        }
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
            EmptyHint(text: "Text you copy shows up here until you quit Kertik")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search", text: $search).textFieldStyle(.plain)
                    Button("Clear") { clipboard.clear() }.buttonStyle(PillButton())
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        ForEach(clipboard.items.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) }) { row($0) }
                    }
                }
            }
        }
    }

    private func row(_ item: ClipboardStore.Item) -> some View {
        Button {
            clipboard.copy(item)
            copied = item.id
        } label: {
            HStack {
                Text(item.text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")).lineLimit(1)
                Spacer()
                if copied == item.id { Text("Copied").foregroundStyle(Color.ice) }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .card(radius: 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Timer

private struct TimerView: View {
    @ObservedObject var timer: TimerStore

    var body: some View {
        let active = timer.remaining > 0
        HStack(spacing: 24) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: active ? timer.remaining / timer.total : 1)
                    .stroke(iceGradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                PetView(mood: timer.isRunning ? .run : .calm, pixel: 3)
            }
            .padding(3.5)
            .frame(width: 120, height: 120)
            VStack(alignment: .leading, spacing: 12) {
                PixelTime(text: clockText(active ? timer.remaining : TimeInterval(timer.minutes * 60)), pixel: 6).padding(.bottom, 4)
                HStack(spacing: 8) {
                    if active {
                        Button(timer.isRunning ? "Pause" : "Resume") { timer.isRunning ? timer.pause() : timer.resume() }
                            .buttonStyle(PillButton(prominent: true))
                        Button("Cancel") { timer.cancel() }.buttonStyle(PillButton())
                    } else {
                        Button("Start") { timer.start() }.buttonStyle(PillButton(prominent: true))
                        ForEach([5, 10, 25, 45], id: \.self) { minutes in
                            Button("\(minutes) min") { timer.minutes = minutes }
                                .buttonStyle(PillButton())
                                .overlay { if timer.minutes == minutes { Capsule().stroke(Color.ice, lineWidth: 1.5) } }
                                .accessibilityAddTraits(timer.minutes == minutes ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EmptyHint: View {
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
