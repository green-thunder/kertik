import AppKit

if CommandLine.arguments.contains("--self-check") {
    MainActor.assumeIsolated { selfCheck() }
    exit(0)
}

if let code = MainActor.assumeIsolated({ Tool.run(Array(CommandLine.arguments.dropFirst())) }) { exit(code) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var controller: NotchController?
// A window shown before the app has finished launching would make it the active app.
DispatchQueue.main.async { MainActor.assumeIsolated { controller = NotchController() } }
app.run()
