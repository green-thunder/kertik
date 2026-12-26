import WebKit

/// Spotify's own web player in a window of Kertik's, for a Mac without the Spotify app: no browser has to stay open.
/// The user signs in there once. After that the notch can start the music without showing it, and controls it like any
/// other player. Closing the window leaves the music playing.
@MainActor final class SpotifyWindow: NSObject, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate {
    static let shared = SpotifyWindow()
    private var window: NSWindow?, web: WKWebView?
    private var rest: Timer?, quietSince: Date?
    /// The app the user was in, which gets the keyboard back afterwards.
    private var before: NSRunningApplication?

    /// Goes on with the last song, in the background. False when it is up to the user: to sign in, or to pick something.
    // shortcut: presses the button on Spotify's page, which a new page may name otherwise; then the window opens instead
    func play(until isPlaying: () -> Bool) async -> Bool {
        let web = prepare().web
        var pressed: Date?
        for _ in 0..<50 { // The page takes about six seconds, and this waits 25.
            if isPlaying() { return true }
            // Early on the button may do nothing yet. Pressed again too soon it would pause.
            let mayPress = pressed.map { Date().timeIntervalSince($0) > 5 } ?? true
            let answer = try? await web.evaluateJavaScript("""
                (() => {
                    const button = document.querySelector('[data-testid="control-button-playpause"]');
                    if (navigator.mediaSession.playbackState === 'playing') {
                        // It played all along, behind another player. macOS shows the one that started last.
                        if (\(pressed == nil) && button) { button.click(); setTimeout(() => button.click(), 300); }
                        return 'playing';
                    }
                    if (document.querySelector('[data-testid="login-button"]')) return 'sign in';
                    if (!\(mayPress) || !button || button.disabled) return 'wait';
                    button.click();
                    return 'pressed';
                })()
                """) as? String
            switch answer {
            case "playing": return true
            case "sign in": return false
            case "pressed": pressed = Date()
            default: break
            }
            try? await Task.sleep(for: .seconds(0.5))
        }
        return false
    }

    func show() {
        let window = prepare().window
        Self.addEditMenu()
        if !NSApp.isActive { before = NSWorkspace.shared.frontmostApplication }
        NSApp.activate(ignoringOtherApps: true) // plain activate() may leave it behind the app in front
        window.makeKeyAndOrderFront(nil)
    }

    // shortcut: finds the buttons on Spotify's page by the names it gives them; under other names ours are not shown
    private static let buttons = """
        const bar = document.querySelector('[data-testid="now-playing-bar"]') || document;
        const find = {
            shuffle: bar.querySelector('[data-testid="control-button-shuffle"], button[role="switch"][aria-label*="shuffle" i]'),
            loop: bar.querySelector('[data-testid="control-button-repeat"]'),
            like: bar.querySelector('[data-testid="now-playing-widget"] button[aria-checked], [data-testid="add-button"]'),
        };
        """

    func options() async -> (shuffle: Track.Shuffle?, loop: Track.Loop?, liked: Bool?)? {
        let answer = try? await web?.evaluateJavaScript("""
            (() => {
                \(Self.buttons)
                return Object.fromEntries(Object.entries(find).map(([name, button]) => [name, button && !button.disabled ? button.getAttribute('aria-checked') || '' : '']));
            })()
            """)
        guard let states = answer as? [String: String] else { return nil }
        return (["true": .songs, "mixed": .songs, "false": .off][states["shuffle"]!], ["true": .all, "mixed": .one, "false": .off][states["loop"]!], ["true": true, "false": false][states["like"]!])
    }

    func press(_ option: NowPlaying.Option) async {
        // A second press of the heart would open the page's list of playlists.
        _ = try? await web?.evaluateJavaScript("""
            (() => {
                \(Self.buttons)
                const button = find['\(option)'];
                if (button && !button.disabled && !('\(option)' === 'like' && button.getAttribute('aria-checked') === 'true')) button.click();
            })()
            """)
        try? await Task.sleep(for: .seconds(0.5))
    }

    /// Sound starts only in a page that is in a window, though the window need not be on screen.
    private func prepare() -> (window: NSWindow, web: WKWebView) {
        let web = web ?? load()
        let window = window ?? NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1040, height: 720), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        if self.window == nil {
            (window.title, window.isReleasedWhenClosed, window.delegate, window.appearance) = ("Spotify", false, self, NSAppearance(named: .darkAqua))
            window.minSize = CGSize(width: 800, height: 500) // the web player's own least size
            window.center()
            window.setFrameAutosaveName("Spotify")
            self.window = window
        }
        if window.contentView !== web { window.contentView = web }
        return (window, web)
    }

    func windowWillClose(_ notification: Notification) { before?.activate() }

    private func load() -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.applicationNameForUserAgent = "Version/18.3 Safari/605.1.15" // the same engine; without it Spotify sends the page for phones
        setup.mediaTypesRequiringUserActionForPlayback = [] // the notch presses play too
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 1040, height: 720), configuration: setup)
        (web.uiDelegate, web.navigationDelegate) = (self, self)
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

    /// Spotify and the sign-ins it offers. Any other link belongs in the browser.
    nonisolated static func staysHere(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return host == "spotify.com" || host.hasSuffix(".spotify.com") || ["accounts.google.com", "appleid.apple.com", "www.facebook.com", "m.facebook.com"].contains(host)
    }
    private func openOutside(_ url: URL?) {
        if let url, ["https", "http"].contains(url.scheme) { NSWorkspace.shared.open(url) }
    }

    // Only links the user clicks: a sign-in passes through other addresses by itself. The title says where that led.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        window?.title = webView.url?.host() ?? "Spotify"
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.navigationType == .linkActivated, action.targetFrame?.isMainFrame == true, !Self.staysHere(action.request.url) else { return .allow }
        openOutside(action.request.url)
        return .cancel
    }
    // Links that ask for a new window.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if Self.staysHere(action.request.url) { webView.load(action.request) } else { openOutside(action.request.url) }
        return nil
    }

    /// Without it an app that has no menu bar cannot paste a password.
    static func addEditMenu() {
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
