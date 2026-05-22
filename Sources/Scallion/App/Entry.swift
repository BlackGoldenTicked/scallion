import AppKit

@main
@MainActor
enum ScallionMain {
    static func main() {
        terminateIfAlreadyRunning()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    /// Only one Scallion may own the global hotkey. A second launch while the
    /// menu-bar instance is alive would otherwise become a zombie:
    /// RegisterEventHotKey fails (existing process owns ⌥Space) and
    /// `applicationShouldHandleReopen` suppresses any window — the user sees
    /// "nothing happened" on every subsequent ⌥Space press.
    private static func terminateIfAlreadyRunning() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "com.local.scallion"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != myPID }
        if !others.isEmpty { exit(0) }
    }
}
