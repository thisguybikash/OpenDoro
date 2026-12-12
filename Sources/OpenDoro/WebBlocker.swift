import AppKit

struct Browser: Identifiable, Hashable {
    let name: String
    let bundleID: String
    var id: String { bundleID }

    static let all: [Browser] = [
        Browser(name: "Safari", bundleID: "com.apple.Safari"),
        Browser(name: "Chrome", bundleID: "com.google.Chrome"),
        Browser(name: "Edge", bundleID: "com.microsoft.edgemac"),
        Browser(name: "Brave", bundleID: "com.brave.Browser"),
        Browser(name: "Vivaldi", bundleID: "com.vivaldi.Vivaldi"),
        Browser(name: "Opera", bundleID: "com.operasoftware.Opera"),
        Browser(name: "Sidekick", bundleID: "com.pushplaylabs.sidekick"),
        Browser(name: "Arc", bundleID: "company.thebrowser.Browser"),
    ]
}

/// Website blocking the way Flow does it: every couple of seconds during a running session,
/// AppleScript rewrites the URL of every matching tab in each running, selected browser
/// to a local "blocked" page. Block mode matches listed entries; Allow mode matches
/// everything that isn't listed. Browsers that aren't running are never launched.
@MainActor
final class WebBlocker {
    private var timer: Timer?
    private var entries: [String] = []
    private var listType: WebListType = .block
    private var browsers: [Browser] = []
    private let queue = DispatchQueue(label: "opendoro.webblocker")
    private var busy = false
    var onPermissionProblem: ((String) -> Void)?
    private var warned: Set<String> = []

    var isActive: Bool { timer != nil }

    /// The page blocked tabs are sent to, written in the session colour each time blocking starts.
    static var blockedPageURL: URL {
        let url = Store.directory.appendingPathComponent("blocked.html")
        let p = Theme.palette(.focus)
        let html = blockedHTML.replacingOccurrences(of: "#7C3AED", with: p.textLight.hexString)
            .replacingOccurrences(of: "#B180FF", with: p.textDark.hexString)
        if (try? String(contentsOf: url, encoding: .utf8)) != html { try? html.write(to: url, atomically: true, encoding: .utf8) }
        return url
    }

    func activate(entries: [String], listType: WebListType, browserIDs: [String]) {
        let clean = entries.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        self.entries = clean
        self.listType = listType
        self.browsers = Browser.all.filter { browserIDs.contains($0.bundleID) }
        guard (listType == .allow || !clean.isEmpty), !browsers.isEmpty else { deactivate(); return }
        if timer == nil {
            let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sweep() } }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        sweep()
    }

    func deactivate() {
        timer?.invalidate()
        timer = nil
    }

    /// Keyword matching from Flow's docs: entries match anywhere in the URL; a `*` prefix
    /// matches one exact URL (and paths under it) without matching other subdomains.
    nonisolated static func matches(_ url: String, entry: String) -> Bool {
        let u = url.lowercased()
        if entry.hasPrefix("*") {
            let exact = String(entry.dropFirst()).lowercased()
            let trimmed = exact.hasSuffix("/") ? String(exact.dropLast()) : exact
            return u == trimmed || u.hasPrefix(trimmed + "/") || u.hasPrefix(trimmed + "?") || u.hasPrefix(trimmed + "#")
        }
        return u.contains(entry.lowercased())
    }

    private func sweep() {
        guard !busy else { return }
        let running = browsers.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty }
        guard !running.isEmpty else { return }
        let scripts = running.map { ($0, script(for: $0)) }
        busy = true
        queue.async { [weak self] in
            var failures: [(String, String)] = []
            for (b, src) in scripts {
                var err: NSDictionary?
                NSAppleScript(source: src)?.executeAndReturnError(&err)
                if let err, let msg = err[NSAppleScript.errorMessage] as? String { failures.append((b.name, msg)) }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.busy = false
                    for (name, msg) in failures where !self.warned.contains(name) {
                        self.warned.insert(name)
                        self.onPermissionProblem?("\(name): \(msg)")
                    }
                }
            }
        }
    }

    /// Builds a script that loops over tabs and replaces blocked ones. Matching is done
    /// in AppleScript so the URL list never leaves the browser process.
    private func script(for b: Browser) -> String {
        let blocked = Self.blockedPageURL.absoluteString
        let list = "{" + entries.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"" }.joined(separator: ", ") + "}"
        let isAllow = listType == .allow ? "true" : "false"
        // Safari and the Chromium family both expose `URL` on tabs.
        let tabURL = "URL of t"
        let setURL = "set URL of t to blockedPage"
        return """
        on matchesEntry(u, e)
            if e starts with "*" then
                set ex to text 2 thru -1 of e
                if u is ex or u starts with (ex & "/") or u starts with (ex & "?") or u starts with (ex & "#") then return true
                return false
            end if
            return u contains e
        end matchesEntry
        set entryList to \(list)
        set blockedPage to "\(blocked)"
        set isAllow to \(isAllow)
        try
            tell application id "\(b.bundleID)"
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to \(tabURL)
                        if u is not missing value then
                            set u to u as text
                            if u starts with "http" then
                                set hit to false
                                repeat with e in entryList
                                    if my matchesEntry(u, e as text) then
                                        set hit to true
                                        exit repeat
                                    end if
                                end repeat
                                if (hit and not isAllow) or ((not hit) and isAllow) then \(setURL)
                            end if
                        end if
                    end repeat
                end repeat
            end tell
        on error errMsg number errNum
            if errNum is -1743 then error errMsg number errNum
        end try
        """
    }

    private static let blockedHTML = """
    <!doctype html><html><head><meta charset="utf-8"><title>Blocked by OpenDoro</title>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <style>
    :root{color-scheme:light dark;--bg:#FAF8FF;--fg:#1F1A2B;--muted:#635C73;--accent:#7C3AED}
    @media (prefers-color-scheme:dark){:root{--bg:#16141C;--fg:#EEEAF5;--muted:#A9A2B8;--accent:#B180FF}}
    body{margin:0;height:100vh;display:grid;place-items:center;background:var(--bg);color:var(--fg);
    font:16px -apple-system,BlinkMacSystemFont,"SF Pro Text",sans-serif}
    .c{text-align:center;max-width:420px;padding:24px}
    .dot{width:64px;height:64px;border-radius:50%;margin:0 auto 20px;background:var(--accent);opacity:.9}
    h1{font-size:22px;margin:0 0 8px}p{color:var(--muted);line-height:1.5;margin:0}
    </style></head><body><div class="c"><div class="dot"></div>
    <h1>This site is blocked during your session</h1>
    <p>You chose to make time for what matters. It'll still be here afterwards.</p>
    </div></body></html>
    """
}
