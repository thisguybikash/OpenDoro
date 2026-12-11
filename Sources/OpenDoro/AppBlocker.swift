import AppKit

/// App blocking during a running session: apps on the block list are hidden as soon as
/// they come forward or launch, with a notice. Nothing is ever quit, so no work is lost.
@MainActor
final class AppBlocker {
    private(set) var isActive = false
    private var blocked: Set<String> = []
    private var observers: [NSObjectProtocol] = []
    var onBlocked: ((String) -> Void)?

    private static let exempt: Set<String> = [
        "com.apple.finder", "com.apple.loginwindow", "com.apple.notificationcenterui",
        "com.apple.systemuiserver", "com.apple.WindowManager", "com.apple.dock",
    ]

    func activate(bundleIDs: [String]) {
        let ids = Set(bundleIDs).subtracting(Self.exempt).subtracting([Bundle.main.bundleIdentifier ?? ""])
        blocked = ids
        guard !ids.isEmpty else { deactivate(); return }
        if !isActive {
            isActive = true
            let nc = NSWorkspace.shared.notificationCenter
            for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
                observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    MainActor.assumeIsolated {
                        guard let self, let app, self.shouldBlock(app) else { return }
                        self.block(app, announce: true)
                    }
                })
            }
            for app in NSWorkspace.shared.runningApplications where shouldBlock(app) { block(app, announce: false) }
        }
        if let front = NSWorkspace.shared.frontmostApplication, shouldBlock(front) { block(front, announce: true) }
    }

    func deactivate() {
        isActive = false
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
    }

    private func shouldBlock(_ app: NSRunningApplication) -> Bool {
        guard isActive, let id = app.bundleIdentifier else { return false }
        return blocked.contains(id)
    }

    private func block(_ app: NSRunningApplication, announce: Bool) {
        app.hide()
        if announce { onBlocked?(app.localizedName ?? app.bundleIdentifier ?? "This app") }
    }
}
