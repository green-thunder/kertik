import SwiftUI

/// An ordinary window, because the notch closes while the user looks around for what they have changed.
@MainActor final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show(_ model: NotchModel) {
        if window == nil {
            let new = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 440, height: 680), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            (new.title, new.isReleasedWhenClosed) = ("Kertik Settings", false)
            new.contentView = NSHostingView(rootView: SettingsView(model: model, player: model.nowPlaying, screenTime: model.screenTime))
            new.center()
            window = new
        }
        SpotifyWindow.addEditMenu()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct SettingsView: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var player: NowPlaying
    @ObservedObject var screenTime: ScreenTimeStore

    var body: some View {
        Form {
            Section("Where the tabs are") {
                HStack(spacing: 12) { ForEach(TabPlace.allCases, id: \.self) { place in placeButton(place) } }.frame(maxWidth: .infinity)
            }
            Section {
                List {
                    ForEach(model.tabOrder, id: \.self) { tab in
                        Toggle(isOn: Binding(get: { !model.hiddenTabs.contains(tab) }, set: { if $0 { model.hiddenTabs.remove(tab) } else { model.hiddenTabs.insert(tab) } })) {
                            Label(tab.rawValue, systemImage: tab.icon)
                        }
                        .toggleStyle(.switch).controlSize(.mini).frame(height: 22)
                        .disabled(model.tabs == [tab]) // One has to stay.
                    }
                    .onMove { model.tabOrder.move(fromOffsets: $0, toOffset: $1) }
                }
                .frame(height: CGFloat(model.tabOrder.count) * 30 + 10)
            } header: { Text("Tabs") } footer: { Text("Drag them into any order.").foregroundStyle(.secondary) }
            Section("General") {
                TextField("Your name", text: $model.name, prompt: Text("For the greeting"))
                Picker("Keyboard sound", selection: $model.quack) {
                    Text("Off").tag(0)
                    ForEach(1..<11) { Text("\($0 * 10)%").tag($0 * 10) }
                }
                Toggle("Player shortcuts, \(PlayerShortcuts.name)", isOn: $player.usesShortcuts)
                Toggle("Count screen time", isOn: $screenTime.isOn)
            }
            Section { Button("Quit Kertik") { NSApp.terminate(nil) } }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 680)
    }

    private func placeButton(_ place: TabPlace) -> some View {
        let isChosen = model.tabPlace == place
        return Button { model.tabPlace = place } label: {
            VStack(spacing: 6) {
                NotchShape(top: 4, bottom: 9).fill(.black).frame(width: 92, height: 46)
                    .overlay(alignment: [.top: .topLeading, .bottom: .bottom, .left: .leading][place]!) {
                        (place == .left ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))) {
                            ForEach(0..<5, id: \.self) { _ in Circle().fill(.white).frame(width: 4, height: 4) }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                    }
                    .padding(10)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isChosen ? Color.accentColor : .clear, lineWidth: 2))
                Text(place.rawValue).fontWeight(isChosen ? .semibold : .regular)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
