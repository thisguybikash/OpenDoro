import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = Self.makeMainMenu()
        let c = TimerController.shared
        let item = StatusItemController()
        statusItem = item
        WindowManager.shared.statusItem = item
        WindowManager.shared.setUp()
        if CommandLine.arguments.contains("--notify-check") { UICheck.notifyCheck(); return }
        // Real macOS notifications when a session or break ends (asks once, if Notifications is on).
        SystemNotifications.shared.setUp(askIfNeeded: c.settings.allowNotifications && !CommandLine.arguments.contains("--ui-check"))
        if let i = CommandLine.arguments.firstIndex(of: "--readme-shots"), CommandLine.arguments.count > i + 1 {
            UICheck.readmeShots(dir: CommandLine.arguments[i + 1])
            return
        }
        if let i = CommandLine.arguments.firstIndex(of: "--ui-check"), CommandLine.arguments.count > i + 1 {
            UICheck.start(dir: CommandLine.arguments[i + 1])
            return
        }
        c.applyLaunchSettings()
        if c.settings.showWindowAtLaunch { WindowManager.shared.showMainWindowAtLaunch() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        WindowManager.shared.showMainWindow()
        return false
    }

    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        Automation.handle(url)
    }

    /// An accessory app still needs an Edit menu so ⌘C/⌘V/⌘A work in text fields.
    static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(AppDelegate.openSettings), keyEquivalent: ",")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit OpenDoro", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = app
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        return main
    }

    @objc func openSettings() { WindowManager.shared.showSettings() }
}

let args = CommandLine.arguments
// `--data-dir <folder>` keeps settings and history in another folder, for example to
// try a development build without touching your own data.
if let i = args.firstIndex(of: "--data-dir"), args.count > i + 1 {
    let url = URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    Store.directory = url
}
if args.contains("--self-test") {
    exit(EngineSelfTest.run() ? 0 : 1)
}
if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
    let dir = args[i + 1]
    let ok = MainActor.assumeIsolated { () -> Bool in
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        return Snapshot.run(dir: dir)
    }
    exit(ok ? 0 : 1)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
