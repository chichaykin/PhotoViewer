import AppKit
import Foundation

extension Notification.Name {
    static let photoViewerOpenURLs = Notification.Name("photoViewerOpenURLs")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var pendingOpenURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard !urls.isEmpty else { return }
        AppDelegate.pendingOpenURLs = urls
        NotificationCenter.default.post(name: .photoViewerOpenURLs, object: urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
