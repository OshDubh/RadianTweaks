// Commands as one of the search results in Radian's settings, to turn off or move like the others.
import AppKit

enum BarSource {
    private static let id = "commands", offKey = "barCommandsHidden", placeKey = "barCommandsPlace"

    static var isOn: Bool { !RTDefaults().bool(forKey: offKey) }
    /// How many of Radian's own come before it. After tabs unless it was moved.
    static var place: Int { RTDefaults().object(forKey: placeKey) as? Int ?? 1 }

    // Laid out like Radian's.
    private struct Check { var isOn: Bool; var tint: UInt32; var set: (Bool) -> Void }
    private struct Reorder { var call: ([String]) -> Void }
    private struct Menu { var make: () -> NSMenu? }

    static func add(to pages: Value) {
        guard BarCommands.isOn else { return }
        let all = pages.elements
        for page in all {
            guard let sections = page["sections"] else { continue }
            let list = sections.elements
            guard let section = list.first(where: { $0["id"]?.get(String.self) == "sources" }), add(to: section) else { continue }
            sections.set(elements: list)
            return pages.set(elements: all)
        }
    }

    private static func add(to section: Value) -> Bool {
        guard let rows = section["rows"], let reorder = section["reorder"], reorder.type == Optional<([String]) -> Void>.self,
              let move = reorder.memory.load(as: Reorder?.self) else { return false }
        var list = rows.elements
        guard let last = list.last, let check = last["check"], let type = Layout.wrapped(check.type), let menu = last["menu"], menu.type == Optional<() -> NSMenu?>.self,
              Layout.fields(ofStruct: type).map({ "\($0.offset) \($0.name): \(_typeName($0.type, qualified: true))" }) == ["0 isOn: Swift.Bool", "4 tint: Swift.UInt32", "8 set: (Swift.Bool) -> ()"],
              let tint = check.memory.load(as: Check?.self)?.tint else { return false }
        let row = Page.make(Row(id: id, title: "Commands", control: .none), like: last)
        row["check"]!.memory.assumingMemoryBound(to: Check?.self).pointee = Check(isOn: isOn, tint: tint) { save($0 ? nil : true, offKey) }
        list.insert(row, at: min(place, list.count))

        let ids = list.compactMap { $0["id"]!.get(String.self) }
        func order(_ ids: [String]) {
            move.call(ids.filter { $0 != id })
            if let place = ids.firstIndex(of: id) { save(place, placeKey) }
        }
        for (index, row) in list.enumerated() {
            row["menu"]!.memory.assumingMemoryBound(to: Menu?.self).pointee = Menu {
                let menu = NSMenu()
                menu.autoenablesItems = false
                for (title, other) in [("Move Up", index - 1), ("Move Down", index + 1)] {
                    let item = MenuItem(title) {
                        var moved = ids
                        moved.swapAt(index, other)
                        order(moved)
                    }
                    item.isEnabled = ids.indices.contains(other)
                    menu.addItem(item)
                }
                return menu
            }
        }
        reorder.memory.assumingMemoryBound(to: Reorder?.self).pointee = Reorder(call: order)
        rows.set(elements: list)
        return true
    }

    private static func save(_ value: Any?, _ key: String) {
        RTDefaults().set(value, forKey: key)
        Page.update()
    }

    private final class MenuItem: NSMenuItem {
        private let run: () -> Void
        init(_ title: String, run: @escaping () -> Void) {
            self.run = run
            super.init(title: title, action: #selector(choose), keyEquivalent: "")
            target = self
        }
        required init(coder: NSCoder) { fatalError() }
        @objc private func choose() { run() }
    }
}
