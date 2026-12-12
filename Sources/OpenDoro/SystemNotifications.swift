import AppKit
import UserNotifications

/// Real macOS notifications for a session or break ending: macOS draws the banner, keeps it in
/// Notification Center until you clear it, follows Focus and Do Not Disturb, and lists OpenDoro in
/// System Settings → Notifications. Each has an Open action, and clicking one opens OpenDoro.
///
/// macOS asks once for permission. If notifications aren't allowed, Settings → Notifications says
/// so, with a button to allow them or to open System Settings. (Outside its app bundle, as in
/// development and the checks, OpenDoro posts none.)
@MainActor
final class SystemNotifications: NSObject, ObservableObject {
    static let shared = SystemNotifications()

    enum Status { case unavailable, notDetermined, allowed, denied }
    @Published private(set) var status: Status = .unavailable

    static let category = "completion"
    static let openAction = "open"

    /// UserNotifications works only for an app bundle: `swift run` and the checks run a bare binary,
    /// and asking for its notification centre there would stop the app.
    static var available: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    private var center: UNUserNotificationCenter? { Self.available ? .current() : nil }

    /// Called at launch: takes clicks on OpenDoro's notifications, adds their Open action, and asks
    /// for permission the first time if Notifications is on.
    func setUp(askIfNeeded: Bool) {
        guard let center else { return }
        center.delegate = self
        let open = UNNotificationAction(identifier: Self.openAction, title: "Open", options: [.foreground])
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [open],
                                                                 intentIdentifiers: [], options: [])])
        // You may change OpenDoro's notifications in System Settings while it runs.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SystemNotifications.shared.refresh() }
        }
        refresh { [weak self] in if askIfNeeded, self?.status == .notDetermined { self?.requestPermission() } }
    }

    /// Reads whether macOS lets OpenDoro post.
    func refresh(then: (() -> Void)? = nil) {
        guard let center else { status = .unavailable; then?(); return }
        center.getNotificationSettings { s in
            let st: Status
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: st = .allowed
            case .denied: st = .denied
            case .notDetermined: st = .notDetermined
            @unknown default: st = .denied
            }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                SystemNotifications.shared.status = st
                then?()
            } }
        }
    }

    /// Asks macOS, once, whether OpenDoro may show notifications. (After that, only System Settings
    /// can change it.)
    func requestPermission() {
        guard let center else { return }
        center.requestAuthorization(options: [.alert]) { _, error in
            if let error { NSLog("OpenDoro: notifications not allowed: \(error.localizedDescription)") }
            DispatchQueue.main.async { MainActor.assumeIsolated { SystemNotifications.shared.refresh() } }
        }
    }

    /// Posts a notification, if macOS allows it. OpenDoro plays its own sound (with its own volume),
    /// so the notification is silent. Returns whether it was handed to macOS.
    @discardableResult
    func post(title: String, body: String) -> Bool {
        guard let center, status == .allowed else {
            if status == .notDetermined { requestPermission() }
            return false
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = Self.category
        content.threadIdentifier = "timer"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request) { error in
            if let error { NSLog("OpenDoro: notification not delivered: \(error.localizedDescription)") }
        }
        return true
    }

    /// System Settings → Notifications → OpenDoro.
    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!
        NSWorkspace.shared.open(url)
    }
}

extension SystemNotifications: UNUserNotificationCenterDelegate {
    /// Show the banner even while OpenDoro's window is open, and keep it in Notification Center.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    /// Clicking the notification, or its Open action, opens OpenDoro on the timer.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        if action == UNNotificationDefaultActionIdentifier || action == Self.openAction {
            DispatchQueue.main.async { MainActor.assumeIsolated { WindowManager.shared.showMainWindow() } }
        }
        completionHandler()
    }
}
