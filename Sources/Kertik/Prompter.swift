import SwiftUI

/// The words of a speech, moving by right under the camera.
struct PrompterView: View {
    let model: NotchModel
    @ObservedObject var tools: OpenTool
    @AppStorage("promptText") private var text = ""
    @AppStorage("promptSpeed") private var speed = 130 // words a minute
    @AppStorage("promptSize") private var size = 26
    @State private var wasPinned = false

    private var words: Int { text.split(whereSeparator: \.isWhitespace).count }

    var body: some View {
        if tools.isPrompting {
            RunningPrompt(text: text, size: CGFloat(size), speed: $speed, seconds: Double(max(words, 1)) / Double(speed) * 60, onStop: stop)
                .onDisappear(perform: stop)
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 14) {
                    TextEditor(text: $text).font(.system(size: 14)).lineSpacing(3).scrollContentBackground(.hidden).scrollIndicators(.never).padding(.horizontal, 7).padding(.vertical, 10).card()
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty { Text("Paste or write your speech here").font(.system(size: 14)).foregroundStyle(.white.opacity(0.5)).padding(.horizontal, 12).padding(.vertical, 10).allowsHitTesting(false) }
                        }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Text size").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                        Choices(values: [20, 26, 34], chosen: $size) { [20: "S", 26: "M"][$0] ?? "L" }.padding(2).card(0.06, radius: 10)
                        Text("Speed").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
                        SpeedButtons(speed: $speed).padding(.vertical, 2).card(0.06, radius: 10)
                    }
                    .fixedSize().frame(maxHeight: .infinity, alignment: .top)
                }
                ToolFooter { Text(words == 0 ? "The words will move by right under the camera" : "\(words) words, \(clockText(Double(words) / Double(speed) * 60))") } actions: {
                    Button {
                        // It has to stay while the user clicks in the app they are speaking in.
                        (wasPinned, model.pinned, tools.isPrompting) = (model.pinned, true, true)
                    } label: { Label("Start", systemImage: "play.fill") }
                    .buttonStyle(PillButton(prominent: true)).disabled(words == 0)
                }
            }
        }
    }

    private func stop() {
        guard tools.isPrompting else { return }
        (tools.isPrompting, model.pinned) = (false, wasPinned)
    }
}

private struct SpeedButtons: View {
    @Binding var speed: Int
    var body: some View {
        HStack(spacing: 0) {
            IconButton("Slower", icon: "minus") { speed = max(40, speed - 10) }
            Text("\(speed) wpm").font(.system(size: 12, weight: .semibold).monospacedDigit()).fixedSize().frame(minWidth: 58).help("Words a minute")
            IconButton("Faster", icon: "plus") { speed = min(400, speed + 10) }
        }
    }
}

private struct RunningPrompt: View {
    let text: String, size: CGFloat
    @Binding var speed: Int
    let seconds: Double, onStop: () -> Void
    /// How much of the text is behind, up to when it last changed pace.
    @State private var done = 0.0
    @State private var since: Date? = Date()
    @State private var height: CGFloat = 0

    private func part(at date: Date) -> Double { min(done + (since.map { max(0, date.timeIntervalSince($0)) } ?? 0) / seconds, 1) }

    var body: some View {
        VStack(spacing: 6) {
            TimelineView(.animation(paused: since == nil)) { context in
                GeometryReader { area in
                    Text(text).font(.system(size: size, weight: .bold)).lineSpacing(4).multilineTextAlignment(.center)
                        .frame(width: area.size.width).fixedSize(horizontal: false, vertical: true)
                        .background { GeometryReader { Color.clear.preference(key: Height.self, value: $0.size.height) } }
                        // The words being said are a third of the way down, close to the camera.
                        .offset(y: area.size.height / 3 - size * 0.6 - (height - size * 1.2) * part(at: context.date))
                }
            }
            .onPreferenceChange(Height.self) { height = $0 }
            .mask { LinearGradient(stops: [.init(color: .white.opacity(0.1), location: 0), .init(color: .white, location: 0.25), .init(color: .white, location: 0.5), .init(color: .white.opacity(0.15), location: 1)], startPoint: .top, endPoint: .bottom) }
            .clipped()
            ToolFooter {
                HStack(spacing: 2) {
                    IconButton(since == nil ? "Go on" : "Pause", icon: since == nil ? "play.fill" : "pause.fill", action: toggle).padding(.leading, -8)
                    IconButton("From the start", icon: "backward.end.fill") { (done, since) = (0, Date()) }
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("\(clockText((1 - part(at: context.date)) * seconds)) left").font(.system(size: 12, weight: .medium).monospacedDigit())
                    }
                }
            } actions: {
                SpeedButtons(speed: $speed)
                Button(action: onStop) { Label("Stop", systemImage: "xmark") }.buttonStyle(PillButton())
            }
        }
        .background {
            InputArea(onKey: { event in
                switch event.keyCode {
                case 49: toggle() // space
                case 53: onStop() // esc
                default: return false
                }
                return true
            })
        }
        // What has been said stays said at another pace.
        .onChange(of: speed) { old, new in
            guard since != nil else { return }
            done = min(done + Date().timeIntervalSince(since!) / (seconds * Double(new) / Double(old)), 1)
            since = Date()
        }
    }

    private func toggle() {
        if since == nil { since = Date() } else { (done, since) = (part(at: Date()), nil) }
    }

    private struct Height: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }
}
