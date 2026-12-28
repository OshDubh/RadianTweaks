// Puts commands between the results of Radian's command bar.
//
// Each time Radian has made its list of results, the ones for commands are added to it, as open tabs that aren't there.
// So Radian draws them and handles the keyboard and mouse itself, and asks to switch to that tab when one is chosen.
import AppKit

@objc(RTBarCommands) final class BarCommands: NSObject {
    @objc static var isOn = false

    // Swift passes a function on in another way when its type is generic, so this is read and written as it is.
    private struct SwitchToTab { var call: ((UUID) -> Void)? }
    // Laid out like Radian's.
    private struct SiteSearch: Decodable { var id: String, name: String, shortcut: String, address: String }

    private static let search = RTRadianSearchField, scheme = "radiantweaks-command"
    private static let model = RTClass("OmniboxModel").flatMap(Layout.fields(ofClass:)) ?? []
    private static let contentType = RTClass(search).flatMap(Layout.fields(ofClass:))?.first { $0.name == "content" }?.type
    private static let suggestion = model.first { $0.name == "_localResults" }.flatMap { Layout.element($0.type) }

    /// Whether this Radian keeps all of this the way the code here expects.
    @objc static var isPossible: Bool {
        func names(_ type: Any.Type?) -> [String] { type.map { Layout.fields(ofStruct: $0).map { "\($0.name): \(_typeName($0.type, qualified: true))" } } ?? [] }
        func has(_ fields: [String], _ expected: [String]) -> Bool { expected.allSatisfy(fields.contains) }
        guard let cache = model.first(where: { $0.name == "suggestionCache" }).flatMap({ Layout.wrapped($0.type) }), let site = model.first(where: { $0.name == "_siteSearch" }).flatMap({ Layout.wrapped($0.type) }),
              let content = RTClass(RTRadianResultRow).flatMap(Layout.fields(ofClass:))?.first(where: { $0.name == "content" }) else { return false }
        return has(model.map { "\($0.name): \(_typeName($0.type, qualified: true))" }, [
            "switchToTab: Swift.Optional<(Radian.BrowserSessionID) -> ()>", "_text: Swift.String", "_presentation: Radian.OmniboxPresentation", "siteSearchTrigger: Swift.String", "_sources: Radian.OmniboxSources",
        ]) && has(names(Layout.element(0, ofTuple: cache)?.type), ["text: Swift.String", "siteSearch: Swift.Optional<Radian.SiteSearch>"])
            && Layout.element(1, ofTuple: cache).flatMap { Layout.element($0.type) }.map(ObjectIdentifier.init) == suggestion.map(ObjectIdentifier.init)
            && names(site) == ["id: Swift.String", "name: Swift.String", "shortcut: Swift.String", "address: Swift.String"]
            && names(suggestion) == [
                "value: Swift.String", "kind: Radian.OmniboxSuggestion.Kind", "title: Swift.Optional<Swift.String>", "visitCount: Swift.Int",
                "lastVisit: Swift.Optional<Foundation.Date>", "tab: Swift.Optional<Radian.BrowserSessionID>", "savedTab: Swift.Optional<Foundation.UUID>",
            ] && has(names(contentType), ["text: Swift.String", "showsResults: Swift.Bool", "siteSearch: Swift.Optional<Radian.SiteSearch>", "offeredSiteSearch: Swift.Optional<Radian.SiteSearch>", "tabTakesOffer: Swift.Bool"]) && has(names(content.type), ["title: Swift.String", "pill: Swift.Optional<Swift.String>"])
            && ["site", "face", "fill", "label"].allSatisfy { name in RTClass(RTRadianSearchChip).flatMap(Layout.fields(ofClass:))?.contains { $0.name == name } == true }
            && RTClass(RTRadianResultRow).flatMap(Layout.fields(ofClass:))?.contains { $0.name == "icon" && _typeName($0.type, qualified: true) == "Radian.OmniboxIconLayers" } == true
    }

    // MARK: Results

    private static var places: [UnsafeRawPointer: Int] = [:]  // where each type has what the bar shows, or -1

    /// Whether this is what a command bar shows, or a page with one in it.
    @objc static func draws(_ type: UnsafeRawPointer) -> Bool {
        guard isOn else { return false }
        if let place = places[type] { return place >= 0 }
        let any = unsafeBitCast(type, to: Any.Type.self)
        places[type] = any == contentType ? 0 : Layout.fields(ofStruct: any).first { $0.type == contentType }?.offset ?? -1
        return places[type]! >= 0
    }

    /// `result` is what Radian is about to show. `again` has it made once more.
    @objc(add:type:again:) static func add(_ result: UnsafeMutableRawPointer, type: UnsafeRawPointer, again: () -> Void) {
        Page.follow()
        let changed = RTViews(search).compactMap(bar).map { add(to: $0.model, in: $0.window) }
        if changed.contains(true) {
            func clear<T>(_: T.Type) { result.assumingMemoryBound(to: T.self).deinitialize(count: 1) }
            _openExistential(unsafeBitCast(type, to: Any.Type.self), do: clear)
            again()
        }
        if let contentType, let place = places[type], place >= 0 { offer(in: Value(contentType, at: result + place, in: self)) }
    }

    private struct Weak { weak var object: AnyObject? }

    /// The bar over a page, or the one on a new tab. The one that opens from other apps has no window to do commands in.
    private static func bar(_ view: NSView) -> (model: AnyObject, window: NSWindow)? {
        guard let window = view.window else { return nil }
        var parent = view.superview
        while let view = parent, !view.isKind(of: RTClass(RTRadianCommandBar)) { parent = view.superview }
        guard let bar = parent else { return Value(view, "model")?.memory.assumingMemoryBound(to: Weak.self).pointee.object.map { ($0, window) } }
        guard bar.superview?.isKind(of: RTClass(RTRadianCommandBarOverlay)) == true else { return nil }
        return Value(bar, "model").map { ($0.memory.load(as: AnyObject.self), window) }
    }

    private static var listed: [UUID: BarCommand] = [:]
    private static var named: [String: BarCommand] = [:]  // by what Radian has as the title
    private struct List {
        let all: [BarCommand], made = Date()
        var text: String?  // what `found` is for
        var found: [BarCommand] = []
        var first = 0  // in view
        static let room = 5  // in view, like Radian's own results
        var last: Int { max(0, found.count - Self.room) }
        var shown: ArraySlice<BarCommand> { found.dropFirst(first).prefix(Self.room) }
    }
    private static var lists: [ObjectIdentifier: List] = [:]  // of each bar that's open
    /// Nobody sees this. It keeps a command apart from a page with the same title.
    private static func title(_ command: BarCommand) -> String { command.title + "\u{2060}" }

    /// Looks up what can be done now. Not while Radian is drawing, because its menus are asked too.
    private static func look(for model: AnyObject, in window: NSWindow) {
        DispatchQueue.main.async {
            let all = BarCommand.all(for: window)
            if listed.count > 2000 { listed = [:] }  // there can be a bar in each new tab
            lists[ObjectIdentifier(model)] = List(all: all)
            for command in all { listed[command.id] = command; named[title(command)] = command }
            Page.update()
        }
    }

    /// Adds to the results Radian has made and keeps until something else is typed. Whether it changed them.
    private static func add(to model: AnyObject, in window: NSWindow) -> Bool {
        let key = ObjectIdentifier(model), only = isOnlyCommands(model), presentation = Value(model, "_presentation")?.caseName
        if join(model) { lists[key] = nil }  // another tab can be showing now
        guard only || site(model) == nil else { return false }  // a search of one website
        guard only || presentation == "suggestions" else {
            if presentation == "shortcuts", lists[key] == nil { look(for: model, in: window) }
            return false
        }
        guard let cache = Value(model, "suggestionCache"), cache.unwrapped != nil, let made = Layout.wrapped(cache.type).map({ Value($0, at: cache.memory, in: model) }),
              let inputs = made[0], let results = made[1], let text = inputs["text"]?.get(String.self) else { return false }
        guard var list = lists[key] else {
            look(for: model, in: window)
            return false
        }
        var rows = results.elements
        // A new tab's bar can have been open for a while.
        if list.text == nil, list.made.timeIntervalSinceNow < -2 { look(for: model, in: window) }
        if list.text != text {
            (list.text, list.found, list.first) = (text, BarCommand.matching(text, in: list.all), 0)
            lists[key] = list
        }
        guard !rows.contains(where: isCommand) else { return false }
        let found = list.found
        guard !only else {
            guard !found.isEmpty || !rows.isEmpty else { return false }
            results.set(elements: list.shown.map { row($0, text) })
            return true
        }
        guard BarSource.isOn, text.count > 1, !found.isEmpty else { return false }

        // What's typed comes first, or a site's address that starts with it and then what's typed.
        let typed = rows.prefix { ["search", "url"].contains($0["kind"]!.caseName) }.count
        let lead = found.first { $0.isNamed(by: text) }
        let before = Set(order(model).prefix(BarSource.place))
        let place = rows.indices.first { $0 >= typed && !before.contains(source(rows[$0])) } ?? rows.count
        rows.insert(contentsOf: found.filter { $0.id != lead?.id }.map { row($0, text) }, at: place)
        if let lead { rows.insert(row(lead, text), at: typed > 1 ? typed : 0) }
        results.set(elements: Array(rows.prefix(max(List.room, results.elements.count))))
        return true
    }

    private static func isCommand(_ row: Value) -> Bool { row["title"]?.get(String?.self)??.hasSuffix("\u{2060}") == true }

    private static func order(_ model: AnyObject) -> [String] { Value(model, "_sources")?["order"]?.elements.compactMap(\.caseName) ?? [] }

    /// Which of the sources in Radian's settings a result is from.
    private static func source(_ row: Value) -> String {
        switch row["kind"]!.caseName {
        case "openTab", "savedTab": "tabs"
        case "bookmark": "bookmarks"
        case "history": "history"
        default: "searchSuggestions"
        }
    }

    /// What's typed is its address, because Radian shows that in the field when it's selected.
    private static func row(_ command: BarCommand, _ text: String) -> Value {
        func make<T>(_: T.Type) -> Value {
            let new = UnsafeMutablePointer<T>.allocate(capacity: 1), memory = UnsafeMutableRawPointer(new)
            defer { new.deinitialize(count: 1); new.deallocate() }
            memset(memory, 0, MemoryLayout<T>.size)
            for field in Layout.fields(ofStruct: T.self) {
                let place = memory + field.offset
                switch field.name {
                case "value": place.initializeMemory(as: String.self, to: text)
                case "title": place.initializeMemory(as: String?.self, to: title(command))
                case "kind": Layout.setTag(Layout.enumCase("openTab", of: field.type)?.tag ?? 0, of: place, type: field.type)
                case "lastVisit": place.initializeMemory(as: Date?.self, to: nil)
                case "tab": place.initializeMemory(as: UUID?.self, to: command.id)
                case "savedTab": place.initializeMemory(as: UUID?.self, to: nil)
                default: break  // zero
                }
            }
            return Value(copying: Value(T.self, at: memory, in: self))
        }
        return _openExistential(suggestion!, do: make)
    }

    private static var ours: UInt?  // the address of the function Radian then has

    /// Radian sets this function again each time the bar opens. Whether it just did.
    private static func join(_ model: AnyObject) -> Bool {
        guard let place = Value(model, "switchToTab"), place.memory.load(as: UInt.self) != ours else { return false }
        let choose = place.memory.load(as: SwitchToTab.self)
        place.memory.assumingMemoryBound(to: SwitchToTab.self).pointee = SwitchToTab { id in
            guard let command = listed[id] else { return choose.call?(id) ?? () }
            // Once the bar is gone and the page has the keyboard again.
            DispatchQueue.main.async(execute: command.run)
        }
        ours = place.memory.load(as: UInt.self)
        return true
    }

    // MARK: Only commands

    // Radian can search one website, with its name in front of what's typed. Commands are one more of those.

    private static func site(_ model: AnyObject) -> String? { Value(model, "_siteSearch")?.memory.load(as: SiteSearch?.self)?.id }
    private static func isOnlyCommands(_ model: AnyObject) -> Bool { site(model) == scheme }

    /// `typed` comes back when you delete the name.
    private static func enterCommands(_ model: AnyObject, in editor: NSTextView, from typed: String) {
        editor.selectAll(nil)
        editor.insertText("", replacementRange: editor.selectedRange())
        Value(model, "siteSearchTrigger")?.set(typed)
        Value(model, "_siteSearch")?.memory.assumingMemoryBound(to: SiteSearch?.self).pointee = SiteSearch(id: scheme, name: "Commands", shortcut: "/", address: scheme + ":%s")
        Page.update()
    }

    /// The bar that's typed in, if it isn't already for one website or commands.
    private static func model(of editor: NSTextView) -> AnyObject? {
        guard isOn, !editor.hasMarkedText(), let view = RTViews(search).first(where: { editor.isDescendant(of: $0) }), let model = bar(view)?.model,
              site(model) == nil, Value(model, "_mode")?.caseName == "search" else { return nil }
        return model
    }

    /// Tab. Whether that was all it had to do.
    @objc(tabIn:) static func tab(in editor: NSTextView) -> Bool {
        let typed = editor.string
        guard let model = model(of: editor) else { return false }
        if typed.isEmpty {
            enterCommands(model, in: editor, from: "")
            return true
        }
        if Searches.saved?.tabActivatesSiteSearch == true { finish(model, in: editor, with: "") }
        return false
    }

    /// Backspace. With nothing to bring back Radian would type the shortcut, so this leaves commands itself. Whether it did.
    @objc(deleteIn:) static func delete(in editor: NSTextView) -> Bool {
        guard isOn, editor.string.isEmpty, let view = RTViews(search).first(where: { editor.isDescendant(of: $0) }), let model = onlyCommands(in: view),
              Value(model, "siteSearchTrigger")?.get(String.self) == "" else { return false }
        Value(model, "_siteSearch")?.memory.assumingMemoryBound(to: SiteSearch?.self).pointee = nil
        Page.update()
        return true
    }

    /// Something was typed. Whether it was a space after a shortcut that Radian doesn't know.
    @objc(typedIn:) static func typed(in editor: NSTextView) -> Bool {
        guard editor.string.hasSuffix(" "), let model = model(of: editor) else { return false }
        let typed = String(editor.string.dropLast())
        if typed == "/" {
            enterCommands(model, in: editor, from: typed)
            return true
        }
        return Searches.saved?.spaceActivatesSiteSearch == true && finish(model, in: editor, with: " ")
    }

    // MARK: Shortcuts

    /// The website searches in Radian's settings.
    private struct Searches: Decodable {
        let siteSearches: [SiteSearch], tabActivatesSiteSearch: Bool, spaceActivatesSiteSearch: Bool

        static var saved: Searches? { UserDefaults.standard.data(forKey: "searchPreferences").flatMap { try? JSONDecoder().decode(Searches.self, from: $0) } }

        /// The first one with a shortcut that starts with `typed`. Nil for a whole shortcut, which Radian knows itself, and for
        /// letters, because those can be the start of any search.
        func first(for typed: String) -> SiteSearch? {
            let typed = typed.lowercased()
            guard typed.count > 1, let sign = typed.first, !sign.isLetter, !sign.isNumber, !siteSearches.contains(where: { $0.shortcut.lowercased() == typed }) else { return nil }
            return siteSearches.first { $0.shortcut.lowercased().hasPrefix(typed) }
        }
    }

    /// Types the rest of the shortcut and then `end`, so Radian goes on as always. Only what you typed comes back when you
    /// delete the name. Whether there was one.
    @discardableResult private static func finish(_ model: AnyObject, in editor: NSTextView, with end: String) -> Bool {
        let typed = String(editor.string.dropLast(end.count))
        guard let search = Searches.saved?.first(for: typed) else { return false }
        editor.selectAll(nil)
        editor.insertText(search.shortcut + end, replacementRange: editor.selectedRange())
        DispatchQueue.main.async { if site(model) == search.id { Value(model, "siteSearchTrigger")?.set(typed) } }
        return true
    }

    /// Before Radian does what a click on the offer does.
    @objc(choose:) static func choose(_ offer: NSView) {
        guard let bar = offer.superview, bar.isKind(of: RTClass(search)), let editor = (RTObject(bar, "editor") as? NSTextField)?.currentEditor() as? NSTextView, let model = model(of: editor) else { return }
        finish(model, in: editor, with: "")
    }

    /// Shows which website it would be, like Radian does for a whole shortcut.
    private static func offer(in content: Value) {
        guard let offered = content["offeredSiteSearch"], offered.unwrapped == nil, content["siteSearch"]?.unwrapped == nil, content["mode"]?.caseName == "search",
              let typed = content["text"]?.get(String.self), let searches = Searches.saved, let site = searches.first(for: typed) else { return }
        offered.memory.assumingMemoryBound(to: SiteSearch?.self).pointee = site
        content["tabTakesOffer"]?.set(searches.tabActivatesSiteSearch)
    }

    private static func onlyCommands(in view: NSView) -> AnyObject? { bar(view).map(\.model).flatMap { isOnlyCommands($0) ? $0 : nil } }

    /// Shows the commands from another one on. The selected one stays the same while it's in view.
    private static func scroll(_ model: AnyObject, to first: Int, keepsPlace: Bool = false) {
        let key = ObjectIdentifier(model)
        guard var list = lists[key], let text = list.text, first != list.first, let cache = Value(model, "suggestionCache"), cache.unwrapped != nil, let type = Layout.wrapped(cache.type),
              let results = Value(type, at: cache.memory, in: model)[1], let selection = Value(model, "_selection"), let selected = selection.get(Int.self) else { return }
        if !keepsPlace, selected >= 0 { selection.set(min(max(selected + list.first - first, 0), List.room - 1)) }
        list.first = first
        lists[key] = list
        results.set(elements: list.shown.map { row($0, text) })
        Page.update()
    }

    /// An arrow key at the first or last one in view. Whether that was all it had to do.
    @objc(moveBy:in:) static func move(by step: Int, in editor: NSTextView) -> Bool {
        guard isOn, let view = RTViews(search).first(where: { editor.isDescendant(of: $0) }), let model = onlyCommands(in: view), let list = lists[ObjectIdentifier(model)],
              let selected = Value(model, "_selection")?.get(Int.self), selected < 0 ? step < 0 : selected == (step > 0 ? list.shown.count - 1 : 0) else { return false }
        let next = list.first + step
        guard (0...list.last).contains(next), selected >= 0 else {
            scroll(model, to: step > 0 ? 0 : list.last, keepsPlace: true)  // and Radian goes to the other end
            return false
        }
        scroll(model, to: next, keepsPlace: true)
        return true
    }

    private static var scrolled: CGFloat = 0

    /// Two fingers or a wheel over the list. Whether it's one of commands.
    @objc(scroll:) static func scroll(_ event: NSEvent) -> Bool {
        guard isOn, !lists.isEmpty, let window = event.window,
              let view = RTViews(search).first(where: { $0.window === window && $0.convert($0.bounds, to: nil).contains(event.locationInWindow) }), let model = onlyCommands(in: view), let list = lists[ObjectIdentifier(model)] else { return false }
        if event.phase == .began { scrolled = 0 }
        scrolled -= event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 38 : event.scrollingDeltaY  // the height of a row
        let steps = Int(scrolled)
        scrolled -= CGFloat(steps)
        scroll(model, to: min(max(list.first + steps, 0), list.last))
        return true
    }

    private static var waits = 0

    /// Return, which can be pressed before the results for what's typed are there. Whether to leave it to this.
    @objc(returnIn:) static func `return`(in editor: NSTextView) -> Bool {
        guard isOn, let view = RTViews(search).first(where: { editor.isDescendant(of: $0) }), let (model, window) = bar(view) else { return false }
        let only = isOnlyCommands(model)
        if only || Value(model, "_presentation")?.caseName == "suggestions", waits < 25,
           lists[ObjectIdentifier(model)] == nil || Value(model, "suggestionCache")?.unwrapped?[0]?["text"]?.get(String.self) != Value(model, "_text")?.get(String.self) {
            waits += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak editor] in
                guard let editor, editor.window?.firstResponder === editor else { return waits = 0 }
                editor.doCommand(by: #selector(NSResponder.insertNewline))
            }
            return true
        }
        waits = 0
        _ = add(to: model, in: window)  // Radian has made the results, but may not have shown them yet
        // With no command to do, it would open what's typed as an address.
        return only && Value(model, "suggestionCache")?.unwrapped?[1]?.elements.contains(where: isCommand) != true
    }

    // MARK: Drawing

    /// `layout` is Radian's own. It makes room for what's on the right.
    @objc(layOut::) static func layOut(_ row: NSView, _ layout: () -> Void) {
        let content = Value(row, "content"), command = isOn ? content?["title"]?.get(String.self).flatMap { named[$0] } : nil
        if let command { content?["pill"]?.set(command.note) }
        layout()
        BarChip.layOut(row: row, of: command)
    }

    /// The same without the layout, for a row that's now selected.
    static func draw(_ row: NSView) {
        BarChip.layOut(row: row, of: isOn ? Value(row, "content")?["title"]?.get(String.self).flatMap { named[$0] } : nil)
    }

    @objc(layOutChip::) static func layOutChip(_ chip: NSView, _ layout: () -> Void) { layout(); BarChip.layOut(chip: chip) }
    @objc(layOutBar::) static func layOutBar(_ view: NSView, _ layout: () -> Void) { BarChip.layOut(bar: view, layout) }

    /// The symbol of the selected command in a bar's `content`.
    static func symbol(of content: Value?) -> String? {
        guard let rows = content?["suggestions"]?.elements, let selected = content?["selection"]?.get(Int.self), rows.indices.contains(selected) else { return nil }
        return rows[selected]["title"]?.get(String?.self)?.flatMap { named[$0] }?.symbol
    }

    /// Nil if the menus have commands to list.
    @objc static func problem() -> String? {
        BarCommand.menuBar(nil).contains { $0.title == "New Window" } ? nil : "it can’t find the commands in the menus"
    }
}
