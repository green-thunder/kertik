import WebKit

/// Spotify's own web player in a window of Kertik's, for a Mac without the Spotify app: no browser has to stay open.
/// The user signs in there once. Closing the window leaves the music playing, and the notch controls it like any other player.
@MainActor final class SpotifyWindow: NSObject, NSWindowDelegate, WKUIDelegate {
    static let shared = SpotifyWindow()
    private var window: NSWindow?, web: WKWebView?
    private var rest: Timer?, quietSince: Date?
    /// The app the user was in, which gets the keyboard back afterwards.
    private var before: NSRunningApplication?

    func show() {
        let web = web ?? load()
        let window = window ?? NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1040, height: 720), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        if self.window == nil {
            (window.title, window.isReleasedWhenClosed, window.delegate, window.appearance) = ("Spotify", false, self, NSAppearance(named: .darkAqua))
            window.minSize = CGSize(width: 800, height: 500) // the web player's own least size
            window.center()
            window.setFrameAutosaveName("Spotify")
            self.window = window
        }
        window.contentView = web
        Self.addEditMenu()
        if !NSApp.isActive { before = NSWorkspace.shared.frontmostApplication }
        NSApp.activate(ignoringOtherApps: true) // plain activate() may leave it behind the app in front
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { before?.activate() }

    private func load() -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.applicationNameForUserAgent = "Version/18.3 Safari/605.1.15" // the same engine; without it Spotify sends the page for phones
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1040, height: 720), configuration: setup)
        web.uiDelegate = self
        web.load(URLRequest(url: URL(string: "https://open.spotify.com/")!))
        self.web = web
        rest = .common(every: 60) { [weak self] in self?.unloadIfQuiet() }
        rest?.tolerance = 10
        return web
    }

    /// The page needs a few hundred megabytes, so it goes once it has been closed and silent for ten minutes.
    private func unloadIfQuiet() {
        Task {
            guard let web, window?.isVisible != true, await web.requestMediaPlaybackState() != .playing else { return quietSince = nil }
            let since = quietSince ?? Date()
            quietSince = since
            guard Date().timeIntervalSince(since) > 540 else { return }
            rest?.invalidate()
            window?.contentView = nil
            (self.web, quietSince) = (nil, nil)
        }
    }

    // Links that ask for a new window.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        webView.load(action.request)
        return nil
    }

    /// Without it an app that has no menu bar cannot paste a password.
    private static func addEditMenu() {
        guard NSApp.mainMenu == nil else { return }
        let edit = NSMenu(title: "Edit"), all = NSMenu(), item = NSMenuItem()
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"), ("Close", "performClose:", "w")] {
            edit.addItem(withTitle: title, action: Selector((action)), keyEquivalent: key)
        }
        item.submenu = edit
        for item in [NSMenuItem(), item] { all.addItem(item) } // The first is the app's own.
        NSApp.mainMenu = all
    }
}
