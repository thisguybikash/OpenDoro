import AppKit
import Combine

/// The main window's toolbar: the Timer, Statistics and Settings tabs in the centre, then
/// "…" (More) and "↺" (Reset Cycle) at the right. These are standard AppKit items, so each
/// macOS version draws them in its own style: Liquid Glass from macOS 26, the classic look before.
@MainActor
final class MainToolbar: NSObject, NSToolbarDelegate, NSMenuDelegate, NSToolbarItemValidation {
    private let tabsID = NSToolbarItem.Identifier("tabs")
    private let moreID = NSToolbarItem.Identifier("more")
    private let resetID = NSToolbarItem.Identifier("reset")
    private weak var tabs: NSToolbarItemGroup?
    private var tabWatch: AnyCancellable?
    private var timerWatch: AnyCancellable?
    private var c: TimerController { .shared }

    func make() -> NSToolbar {
        let t = NSToolbar(identifier: "OpenDoroMain")
        t.delegate = self
        t.displayMode = .iconOnly
        t.allowsUserCustomization = false
        t.centeredItemIdentifiers = [tabsID]
        // The tabs follow the route, whatever changes it (a menu, a shortcut, a script).
        tabWatch = MainRoute.shared.$tab.sink { [weak self] tab in self?.tabs?.selectedIndex = tab.rawValue }
        // Reset follows the timer straight away, also when a shortcut changes it from another app.
        timerWatch = c.objectWillChange.receive(on: RunLoop.main).sink { [weak t] _ in t?.validateVisibleItems() }
        return t
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [tabsID, .flexibleSpace, moreID, resetID]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch id {
        case tabsID:
            let g = NSToolbarItemGroup(itemIdentifier: id, titles: MainRoute.Tab.allCases.map(\.title), selectionMode: .selectOne,
                                       labels: nil, target: self, action: #selector(tabChosen(_:)))
            g.controlRepresentation = .expanded
            // One glass capsule around all three tabs, as in Apple's own apps on macOS 26.
            if #available(macOS 26, *) { g.isBordered = true }
            g.selectedIndex = MainRoute.shared.tab.rawValue
            tabs = g
            return g
        case moreID:
            let i = NSMenuToolbarItem(itemIdentifier: id)
            i.image = Icon.more.image(size: 18)
            i.label = "More"
            i.toolTip = "More"
            i.showsIndicator = false
            let m = NSMenu()
            m.autoenablesItems = false
            m.delegate = self
            i.menu = m
            return i
        case resetID:
            let i = NSToolbarItem(itemIdentifier: id)
            i.image = Icon.reset.image(size: 18)
            i.label = "Reset Cycle"
            i.toolTip = "Reset Cycle (⌘R): back to the first session"
            i.isBordered = true
            i.target = self
            i.action = #selector(resetCycle)
            return i
        default:
            return nil
        }
    }

    @objc private func tabChosen(_ sender: Any?) {
        guard let index = (sender as? NSToolbarItemGroup ?? tabs)?.selectedIndex, let tab = MainRoute.Tab(rawValue: index) else { return }
        MainRoute.shared.tab = tab
    }

    /// Ends the session in progress (saved as incomplete) and goes back to session 1.
    @objc private func resetCycle() { c.restartCycle() }

    /// "↺" is on when there's something to reset, and off while Commitment Mode holds the session.
    /// AppKit asks again as the window updates, so it follows the timer.
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        item.itemIdentifier == resetID ? c.canRestartCycle : true
    }

    /// "…" is rebuilt each time it opens.
    /// The toolbar shows this menu as a pull-down, which treats the first item as the button's
    /// title and leaves it out of the list, so the first item is a hidden stand-in.
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        let standIn = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        standIn.isHidden = true
        m.addItem(standIn)
        m.addItem(ClosureMenuItem(title: "Mini Window", keyEquivalent: "") { WindowManager.shared.showMiniWindow() })
        m.addItem(ClosureMenuItem(title: "How It Works", keyEquivalent: "") {
            WindowManager.shared.showSettings(); SettingsNav.shared.open(.howItWorks)
        })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem(title: "Quit OpenDoro", keyEquivalent: "q") { NSApp.terminate(nil) })
    }
}
