// What the command bar can do: the items in Radian's menus, and those in the menu of the tab that's showing.
import AppKit

struct BarCommand {
    let id = UUID()
    let title: String
    let symbol: String
    /// Its shortcut, or whether it's on.
    let note: String?
    /// Closes or clears more than one thing, so half of its name isn't enough to choose it.
    private let isCareful: Bool
    private let action: () -> Void
    private let words: [String]
    private let also: [String]  // what else people call it

    private init(_ title: String, symbol: String? = nil, also: String = "", note: String? = nil, action: @escaping () -> Void) {
        let known = Self.known[Self.name(title)]
        self.title = title
        self.symbol = known?.symbol ?? symbol ?? "command"
        self.note = note
        self.action = action
        words = Self.words(title)
        self.also = Self.words(also + " " + (known?.also ?? ""))
        isCareful = ["Close All Tabs", "Close Window", "Clear Cookies and Reload", "Quit Radian"].contains(title)
    }

    // MARK: Finding

    private static func name(_ title: String) -> String { title.replacingOccurrences(of: "…", with: "") }

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).components(separatedBy: .alphanumerics.inverted).filter { !$0.isEmpty }
    }

    private enum Match: Double { case start, title, other }

    /// Every word that's typed has to start one of its words.
    private func match(_ typed: [String]) -> Match? {
        func fits(_ words: [String]) -> Bool { typed.allSatisfy { word in words.contains { $0.hasPrefix(word) } } }
        if words.joined(separator: " ").hasPrefix(typed.joined(separator: " ")) { return .start }
        return fits(words) ? .title : fits(words + also) ? .other : nil
    }

    /// The best first, then what's used most, then the shortest, then in the order of the menus. All of them if nothing is typed.
    static func matching(_ text: String, in all: [BarCommand]) -> [BarCommand] {
        let typed = words(text), uses = uses, now = Date()
        // A use counts for half as much after two weeks.
        func use(_ command: BarCommand) -> Double { (uses[command.title] ?? []).reduce(0) { $0 + pow(0.5, now.timeIntervalSince($1) / (14 * 86400)) } }
        guard !typed.isEmpty || text.allSatisfy(\.isWhitespace), !text.hasPrefix("@") else { return [] }  // a website's shortcut
        let found = all.enumerated().compactMap { place, command in
            command.match(typed).map { (command, [$0.rawValue, -use(command), typed.isEmpty ? 0 : Double(command.words.count), Double(place)]) }
        }
        return found.sorted { $0.1.lexicographicallyPrecedes($1.1) }.map(\.0)
    }

    /// Enough of its name is typed for Return to do it.
    func isNamed(by text: String) -> Bool {
        let typed = Self.words(text)
        return typed.joined().count > 2 && (isCareful ? words == typed : match(typed) == .start)
    }

    // MARK: Using

    private static let usesKey = "barCommandUses"
    /// When each was last used, by title.
    private static var uses: [String: [Date]] { RTDefaults().dictionary(forKey: usesKey) as? [String: [Date]] ?? [:] }

    func run() {
        Self.uses(title)
        action()
    }

    private static func uses(_ title: String) {
        var uses = uses
        uses[title] = Array(((uses[title] ?? []) + [Date()]).suffix(15))
        RTDefaults().set(uses, forKey: usesKey)
    }

    // MARK: Listing

    static func all(for window: NSWindow?) -> [BarCommand] {
        let browser = BrowserWindow.all().first { $0.window === window }
        var titles = Set<String>()
        return (menuBar(browser) + (browser.map { tab($0) + folders($0) } ?? [])).filter { titles.insert($0.title).inserted }
    }

    /// SwiftUI only fills in a menu when it's about to open.
    private static func fill(_ menu: NSMenu) { menu.delegate?.menuNeedsUpdate?(menu) }

    static func menuBar(_ browser: BrowserWindow?) -> [BarCommand] {
        let space = browser.flatMap { browser in browser.spaces.first { $0.number == browser.space }?.name }
        return (NSApp.mainMenu?.items ?? []).flatMap { top -> [BarCommand] in
            guard let menu = top.submenu else { return [] }
            fill(menu)
            return menu.items.compactMap { item in
                // Those that macOS adds have other actions.
                guard item.isEnabled, item.submenu == nil, let action = item.action, ["menuAction:", "capture:"].contains(NSStringFromSelector(action)),
                      (item.target as? NSMenuItemValidation)?.validateMenuItem(item) != false,
                      known[Self.name(item.title)] != nil || ["Spaces", "Extensions"].contains(top.title) else { return nil }
                let name = item.title
                let choose = {
                    fill(menu)
                    if let index = menu.items.firstIndex(where: { $0.title == name && $0.isEnabled }) { menu.performActionForItem(at: index) }
                }
                let note = shortcut(item) ?? (item.state == .on ? "On" : nil)
                switch top.title {
                case "Spaces": return name == space ? nil : BarCommand("Go to \(name)", symbol: "square.stack", also: "space switch focus", note: note, action: choose)
                case "Extensions" where known[Self.name(name)] == nil: return BarCommand(name, symbol: "puzzlepiece.extension", also: "extension", note: note, action: choose)
                default: return BarCommand(name, note: note, action: choose)
                }
            }
        }
    }

    /// The rest of what the tab's own menu in the sidebar has.
    private static func tab(_ browser: BrowserWindow) -> [BarCommand] {
        guard let tab = browser.tabs.first(where: \.active) else { return [] }
        var commands: [BarCommand] = []
        if !tab.url.isEmpty {
            commands.append(BarCommand("Copy URL as Markdown") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("[\(tab.title)](\(tab.url))", forType: .string)
            })
        }
        guard let row = browser.row(of: tab.saved ?? String(tab.identifier.dropFirst(4))), let menu = RTMenuForTab(row) else { return commands }
        func add(_ item: NSMenuItem, _ title: String, _ symbol: String? = nil) {
            guard item.isEnabled, !item.isSeparatorItem, let menu = item.menu else { return }
            commands.append(BarCommand(title, symbol: symbol) { menu.performActionForItem(at: menu.index(of: item)) })
        }
        for item in menu.items {
            switch item.title {
            case "Rename": add(item, "Rename Tab")
            case "Remove from Split View": add(item, item.title)
            case "Move to":
                guard let spaces = item.submenu else { break }
                fill(spaces)
                for space in spaces.items { add(space, "Move Tab to \(space.title)", "square.stack") }
            default: break
            }
        }
        return commands
    }

    private static func folders(_ browser: BrowserWindow) -> [BarCommand] {
        browser.saved.compactMap { item in
            guard item.isFolder, item.space == browser.space, let row = browser.row(of: item.identifier) else { return nil }
            return BarCommand("\(browser.expanded.contains(item.identifier) ? "Close" : "Open") Folder \(item.title)", symbol: "folder") { RTClickRow(row) }
        }
    }

    private static func shortcut(_ item: NSMenuItem) -> String? {
        guard let key = item.keyEquivalent.unicodeScalars.first else { return nil }
        let names: [UInt32: String] = [0x09: "⇥", 0x19: "⇥", 0x0D: "↩", 0x1B: "⎋", 0x08: "⌫", 0x7F: "⌫", 0x20: "Space", 0xF700: "↑", 0xF701: "↓", 0xF702: "←", 0xF703: "→", 0xF728: "⌦"]
        let flags: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return flags.filter { item.keyEquivalentModifierMask.contains($0.0) }.map(\.1).joined() + (names[key.value] ?? item.keyEquivalent.uppercased())
    }

    /// The commands that Arc's bar has as well. The rest of the menus stays out of it.
    private static let known: [String: (symbol: String, also: String)] = [
        "About Radian": ("info.circle", "version"),
        "Check for Updates": ("arrow.triangle.2.circlepath", "upgrade"),
        "Settings": ("gearshape", "preferences options"),
        "Import from Another Browser": ("square.and.arrow.down.on.square", ""),
        "Quit Radian": ("power", "exit"),
        "New Window": ("macwindow.badge.plus", "open"),
        "New Private Window": ("eyeglasses", "incognito open"),
        "Close Tab": ("xmark", "archive"),
        "Reopen Closed Tab": ("arrow.uturn.backward", "restore undo last"),
        "Close All Tabs": ("xmark.square", "clear"),
        "Close Window": ("macwindow", ""),
        "Save Page As": ("square.and.arrow.down", "download"),
        "Share": ("square.and.arrow.up", "send"),
        "Print": ("printer", "pdf"),
        "Capture": ("camera.viewfinder", "screenshot page markup"),
        "Copy URL": ("link", "address current"),
        "Copy URL as Markdown": ("link", "address current"),
        "Find": ("magnifyingglass", "search in page"),
        "Find Next": ("chevron.down", "search"),
        "Find Previous": ("chevron.up", "search"),
        "Reload Page": ("arrow.clockwise", "refresh"),
        "Force Reload Page": ("arrow.clockwise", "hard refresh"),
        "Clear Cookies and Reload": ("trash", "delete"),
        "Zoom In": ("plus.magnifyingglass", "bigger"),
        "Zoom Out": ("minus.magnifyingglass", "smaller"),
        "Actual Size": ("1.magnifyingglass", "reset zoom"),
        "View Downloads": ("arrow.down.circle", "show open"),
        "Pop-out Video": ("pip.enter", "picture in pip popout"),
        "Show Sidebar": ("sidebar.left", "toggle"),
        "Hide Sidebar": ("sidebar.left", "toggle"),
        "Collapse All Folders": ("folder", "close"),
        "Expand All Folders": ("folder", "open"),
        "New Saved Tabs Folder": ("folder.badge.plus", "create"),
        "View Page Source": ("chevron.left.forwardslash.chevron.right", "html code"),
        "Developer Tools": ("hammer", "inspect element console devtools"),
        "Enter Full Screen": ("arrow.up.left.and.arrow.down.right", "fullscreen toggle"),
        "Exit Full Screen": ("arrow.down.right.and.arrow.up.left", "fullscreen toggle"),
        "View History": ("clock", "show open"),
        "Go Back": ("chevron.backward", ""),
        "Go Forward": ("chevron.forward", ""),
        "Duplicate Tab": ("plus.square.on.square", "copy"),
        "Pin Tab": ("pin", ""),
        "Unpin Tab": ("pin.slash", ""),
        "Save Tab": ("bookmark", ""),
        "Rename Tab": ("pencil", "title name"),
        "Remove from Split View": ("rectangle.split.2x1.slash", ""),
        "Next Tab": ("arrow.right", ""),
        "Previous Tab": ("arrow.left", "last"),
        "Manage Extensions": ("puzzlepiece.extension", ""),
        "Add Extension": ("puzzlepiece.extension", "new install"),
        "Minimize": ("minus.rectangle", "window"),
        "What’s New": ("sparkles", "release notes changelog"),
        "Send Feedback": ("envelope", "bug report"),
        "Privacy & Terms": ("hand.raised", "policy"),
    ]
}
