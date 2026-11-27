// Chat Console: an FX Console-style quick switcher for Claude chats.
// Option+Space anywhere -> popup of Claude Code chats, most recently used first.
// Type to filter, Up/Down to pick, Enter to open the chat in Claude, Esc to close.

import Cocoa
import Carbon.HIToolbox

enum ChatState { case idle, working, finished }

struct Chat {
    let id: String
    let title: String
    let folder: String
    let last: Double
    let cwd: String
    let cliId: String
    let focused: Double
    var state: ChatState = .idle
}

// MARK: - Working / finished detection
// A Claude Code transcript ends each turn with a `system` row of subtype
// `stop_hook_summary`. If the newest user/assistant row comes after the newest
// one of those, the chat is mid-turn (working). A finished turn newer than the
// last time the chat was focused is "finished, not looked at yet" (blue dot).

let iso: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

func transcriptURL(cwd: String, cliId: String) -> URL? {
    let projects = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
    let encoded = String(cwd.map { $0.isLetter || $0.isNumber ? $0 : "-" })
    let guess = projects.appendingPathComponent(encoded).appendingPathComponent(cliId + ".jsonl")
    if FileManager.default.fileExists(atPath: guess.path) { return guess }
    return nil
}

func tailLines(_ url: URL, bytes: Int = 200_000) -> [Substring] {
    guard let h = try? FileHandle(forReadingFrom: url) else { return [] }
    defer { try? h.close() }
    let size = (try? h.seekToEnd()) ?? 0
    let start = size > UInt64(bytes) ? size - UInt64(bytes) : 0
    try? h.seek(toOffset: start)
    guard let data = try? h.readToEnd(), let text = String(data: data, encoding: .utf8) else { return [] }
    var lines = text.split(separator: "\n")
    if start > 0, !lines.isEmpty { lines.removeFirst() } // first line is probably cut
    return lines
}

func computeState(_ c: Chat, isCurrent: Bool) -> ChatState {
    guard let url = transcriptURL(cwd: c.cwd, cliId: c.cliId) else { return .idle }
    let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    for line in tailLines(url).reversed() {
        guard line.contains("\"type\":\"user\"") || line.contains("\"type\":\"assistant\"") || line.contains("stop_hook_summary"),
              let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              let type = obj["type"] as? String else { continue }
        if type == "system" {
            guard (obj["subtype"] as? String) == "stop_hook_summary" else { continue }
            let doneAt = (obj["timestamp"] as? String).flatMap { iso.date(from: $0) }?.timeIntervalSince1970 ?? 0
            if isCurrent { return .idle }
            return doneAt * 1000 > c.focused + 1500 ? .finished : .idle
        }
        if type == "user" || type == "assistant" {
            if (obj["isMeta"] as? Bool) == true { continue }
            if let m = obj["message"] as? [String: Any], let s = m["content"] as? String, s.hasPrefix("[Request interrupted") {
                return .idle
            }
            // Guard against a turn that died without a summary row: the newest real
            // message must be recent (renames and other bookkeeping don't count).
            let at = (obj["timestamp"] as? String).flatMap { iso.date(from: $0) } ?? mtime
            return Date().timeIntervalSince(at) < 30 * 60 ? .working : .idle
        }
    }
    return .idle
}

func withStates(_ chats: [Chat], recentOnly: Bool) -> [Chat] {
    let claudeFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.anthropic.claudefordesktop"
    let currentId = claudeFront ? chats.max(by: { $0.focused < $1.focused })?.id : nil
    let cutoff = (Date().timeIntervalSince1970 - 3 * 86400) * 1000
    return chats.map { c in
        var c = c
        if !recentOnly || c.last > cutoff { c.state = computeState(c, isCurrent: c.id == currentId) }
        return c
    }
}

func loadChats() -> [Chat] {
    let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
    guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
    var chats: [Chat] = []
    for case let url as URL in walker where url.pathExtension == "json" {
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = obj["sessionId"] as? String else { continue }
        if (obj["isArchived"] as? Bool) == true { continue }
        let cwd = obj["cwd"] as? String ?? ""
        let folder = (cwd as NSString).lastPathComponent
        var title = (obj["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { title = folder.isEmpty ? "Untitled chat" : folder }
        let focused = obj["lastFocusedAt"] as? Double ?? 0
        let active = obj["lastActivityAt"] as? Double ?? 0
        let created = obj["createdAt"] as? Double ?? 0
        let cli = obj["lastAssistantCliSessionId"] as? String ?? obj["cliSessionId"] as? String ?? ""
        chats.append(Chat(id: id, title: title, folder: folder, last: max(focused, active, created),
                          cwd: cwd, cliId: cli, focused: focused))
    }
    return chats.sorted { $0.last > $1.last }
}

// Made-up chats for screenshots: `CHATCONSOLE_DEMO=1 ChatConsole --snapshot out.png`
let demoMode = ProcessInfo.processInfo.environment["CHATCONSOLE_DEMO"] != nil

func demoChats() -> [Chat] {
    let now = Date().timeIntervalSince1970 * 1000
    let rows: [(String, String, Double, ChatState)] = [
        ("🦖 Teach the T-rex to do push-ups", "Dino Fitness", 0.5, .working),
        ("🍕 Pizza drone delivery route planner", "Pizza Drone", 3, .finished),
        ("🐙 Octopus-proof the fish tank lid", "Aquarium", 18, .idle),
        ("🚀 Moon launch for one very small hamster", "Space Hamster", 25, .working),
        ("🌮 Taco Tuesday menu, but for robots", "Robo Tacos", 47, .finished),
        ("🧀 Rank every cheese, scientifically", "Cheese Lab", 70, .idle),
        ("🦄 Unicorn horn polish product shoot", "Sparkle Co", 140, .idle),
        ("🍌 Banana for scale: the documentary", "Banana Doc", 300, .idle),
        ("🐝 Bee choir rehearsal schedule", "Hive Mind", 900, .idle),
    ]
    return rows.map { r in
        var c = Chat(id: "demo", title: r.0, folder: r.1, last: now - r.2 * 60_000, cwd: "", cliId: "", focused: 0)
        c.state = r.3
        return c
    }
}

func ago(_ ms: Double) -> String {
    let s = Date().timeIntervalSince1970 - ms / 1000
    if s < 60 { return "now" }
    if s < 3600 { return "\(Int(s / 60))m" }
    if s < 86400 { return "\(Int(s / 3600))h" }
    return "\(Int(s / 86400))d"
}

// MARK: - Emoji tint
// The emoji at the start of a chat's name sets the colour of its row's glass:
// the emoji is drawn into a small bitmap and its vivid pixels are averaged.

func splitEmoji(_ title: String) -> (String?, String) {
    guard let first = title.first, let lead = first.unicodeScalars.first else { return (nil, title) }
    let scalars = first.unicodeScalars
    let isEmoji = scalars.contains { $0.properties.isEmojiPresentation }
        || (lead.properties.isEmoji && scalars.count > 1)
    guard isEmoji else { return (nil, title) }
    return (String(first), String(title.dropFirst()).trimmingCharacters(in: .whitespaces))
}

// Fixed colours for the project emojis (some, like 📁 or 🎬, are grey when drawn).
// Any other emoji gets its colour worked out from how it looks.
var tintCache: [String: NSColor] = [
    "🏃": .systemRed,
    "🛠️": .systemTeal,
    "🌐": .systemPurple,
    "📣": .systemPink,
    "🪑": .systemOrange,
    "🌪️": .systemBlue,
    "📁": .systemYellow,
    "📅": .systemGreen,
    "🎨": .systemBrown,
    "💪": NSColor(deviceRed: 0.6, green: 0.9, blue: 0.2, alpha: 1),
    "🎬": .white,
    "💬": .systemGray,
]

func tintColor(for emoji: String) -> NSColor {
    if let c = tintCache[emoji] { return c }
    let size = 32
    var result = NSColor.gray
    if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        (emoji as NSString).draw(at: NSPoint(x: 1, y: 2), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
        NSGraphicsContext.restoreGraphicsState()
        var r = 0.0, g = 0.0, b = 0.0, w = 0.0
        for y in 0..<size {
            for x in 0..<size {
                guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.5 else { continue }
                let sat = Double(c.saturationComponent)
                let weight = 0.1 + sat * sat // favour the vivid parts over outlines and shading
                r += Double(c.redComponent) * weight
                g += Double(c.greenComponent) * weight
                b += Double(c.blueComponent) * weight
                w += weight
            }
        }
        if w > 0 {
            let avg = NSColor(deviceRed: r / w, green: g / w, blue: b / w, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, a: CGFloat = 0
            avg.getHue(&h, saturation: &s, brightness: &br, alpha: &a)
            result = NSColor(deviceHue: h, saturation: min(1, s * 1.35), brightness: max(0.6, min(1, br * 1.2)), alpha: 1)
        }
    }
    tintCache[emoji] = result
    return result
}

final class TintRow: NSTableRowView {
    var tint: NSColor?
    var shape: NSBezierPath { NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 1.5), xRadius: 9, yRadius: 9) }
    override func drawBackground(in dirtyRect: NSRect) {
        guard let t = tint else { return }
        t.withAlphaComponent(0.3).setFill()
        shape.fill()
    }
    override func drawSelection(in dirtyRect: NSRect) {
        let t = tint ?? .white
        let p = shape
        t.withAlphaComponent(tint == nil ? 0.16 : 0.5).setFill()
        p.fill()
        t.withAlphaComponent(0.95).setStroke()
        p.lineWidth = 2
        p.stroke()
    }
    override var isEmphasized: Bool { get { true } set {} }
}

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class Console: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate, NSWindowDelegate {
    let panel: KeyPanel
    let field = NSTextField()
    let table = NSTableView()
    var all: [Chat] = []
    var shown: [Chat] = []
    var previousApp: NSRunningApplication?

    override init() {
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
                         styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        super.init()
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.appearance = NSAppearance(named: .darkAqua)

        let bg = NSVisualEffectView()
        bg.material = .hudWindow
        bg.state = .active
        bg.blendingMode = .behindWindow
        panel.contentView = bg

        field.placeholderString = "Search Claude chats…"
        field.font = .systemFont(ofSize: 20, weight: .light)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(field)

        let col = NSTableColumn(identifier: .init("c"))
        table.addTableColumn(col)
        table.headerView = nil
        table.rowHeight = 46
        table.backgroundColor = .clear
        table.style = .plain
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openSelected)

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsetsZero
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        bg.addSubview(scroll)

        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: bg.topAnchor, constant: 30),
            field.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 18),
            field.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -18),
            scroll.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: bg.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: bg.trailingAnchor, constant: -8),
            scroll.bottomAnchor.constraint(equalTo: bg.bottomAnchor, constant: -8),
        ])
    }

    func toggle() {
        if panel.isVisible { hide(); return }
        previousApp = NSWorkspace.shared.frontmostApplication
        all = demoMode ? demoChats() : withStates(loadChats(), recentOnly: true)
        field.stringValue = ""
        filter()
        // Like Cmd-Tab: the top row is usually the chat you're in, so start on the one before it.
        if shown.count > 1 { select(1) }
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.midY - panel.frame.height / 2 + 80))
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        panel.contentView?.layoutSubtreeIfNeeded()
        table.scroll(.zero) // start at the top; the picked row is always on screen
    }

    func hide(restoreFocus: Bool = true) {
        panel.orderOut(nil)
        if restoreFocus { previousApp?.activate() }
    }

    // Called by the app's poll while the pop-up is open, so dots update live.
    func refreshStates(_ fresh: [Chat]) {
        guard panel.isVisible else { return }
        let byId = Dictionary(fresh.map { ($0.id, $0.state) }, uniquingKeysWith: { a, _ in a })
        var changed = false
        for i in all.indices { if let s = byId[all[i].id], s != all[i].state { all[i].state = s; changed = true } }
        guard changed else { return }
        for i in shown.indices { if let s = byId[shown[i].id] { shown[i].state = s } }
        let sel = table.selectedRow
        table.reloadData()
        if sel >= 0 { select(sel) }
    }

    func filter() {
        let words = field.stringValue.lowercased().split(separator: " ").map(String.init)
        shown = words.isEmpty ? all : all.filter { c in
            let hay = (c.title + " " + c.folder).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        table.reloadData()
        select(0)
    }

    func select(_ i: Int) {
        guard !shown.isEmpty else { return }
        let r = min(max(i, 0), shown.count - 1)
        table.selectRowIndexes([r], byExtendingSelection: false)
        table.scrollRowToVisible(r)
    }

    @objc func openSelected() {
        let r = table.selectedRow
        guard r >= 0, r < shown.count else { return }
        let id = shown[r].id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? shown[r].id
        hide(restoreFocus: false)
        if let url = URL(string: "claude://code/continue?session=\(id)&source=desktop_action") {
            NSWorkspace.shared.open(url)
        }
    }

    // Keys typed in the search field: arrows move the list, Enter opens, Esc closes.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.moveDown(_:)): select(table.selectedRow + 1); return true
        case #selector(NSResponder.moveUp(_:)): select(table.selectedRow - 1); return true
        case #selector(NSResponder.insertNewline(_:)): openSelected(); return true
        case #selector(NSResponder.cancelOperation(_:)): hide(); return true
        case #selector(NSResponder.scrollPageDown(_:)), #selector(NSResponder.pageDown(_:)): select(table.selectedRow + 8); return true
        case #selector(NSResponder.scrollPageUp(_:)), #selector(NSResponder.pageUp(_:)): select(table.selectedRow - 8); return true
        default: return false
        }
    }

    func controlTextDidChange(_ obj: Notification) { filter() }
    func windowDidResignKey(_ notification: Notification) { hide(restoreFocus: false) }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let v = TintRow()
        v.tint = splitEmoji(shown[row].title).0.map(tintColor(for:))
        return v
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let c = shown[row]
        let cell = NSView()
        let (emoji, name) = splitEmoji(c.title)
        let icon = NSTextField(labelWithString: emoji ?? "")
        icon.font = .systemFont(ofSize: 24)
        icon.alignment = .center
        let title = NSTextField(labelWithString: name)
        title.font = .systemFont(ofSize: 14, weight: .medium)
        title.lineBreakMode = .byTruncatingTail
        let sub = NSTextField(labelWithString: c.folder)
        sub.font = .systemFont(ofSize: 11)
        sub.textColor = .secondaryLabelColor
        sub.lineBreakMode = .byTruncatingMiddle
        let when = NSTextField(labelWithString: ago(c.last))
        when.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        when.textColor = .tertiaryLabelColor
        when.alignment = .right
        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 5
        switch c.state {
        case .working:
            dot.layer?.backgroundColor = NSColor.systemOrange.cgColor
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1.0; pulse.toValue = 0.25; pulse.duration = 0.7
            pulse.autoreverses = true; pulse.repeatCount = .infinity
            dot.layer?.add(pulse, forKey: "pulse")
            when.stringValue = "working"
            when.textColor = .systemOrange
        case .finished:
            dot.layer?.backgroundColor = NSColor.systemBlue.cgColor
            dot.layer?.borderColor = NSColor.white.cgColor
            dot.layer?.borderWidth = 1.5
            when.stringValue = "done · " + when.stringValue
            when.textColor = .labelColor
        case .idle:
            dot.layer?.backgroundColor = NSColor.clear.cgColor
        }
        for v in [icon, dot, title, sub, when] { v.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(v) }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 34),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            title.topAnchor.constraint(equalTo: cell.topAnchor, constant: 6),
            title.trailingAnchor.constraint(lessThanOrEqualTo: when.leadingAnchor, constant: -10),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 1),
            sub.trailingAnchor.constraint(lessThanOrEqualTo: when.leadingAnchor, constant: -10),
            dot.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
            dot.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            when.trailingAnchor.constraint(equalTo: dot.leadingAnchor, constant: -8),
            when.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            when.widthAnchor.constraint(equalToConstant: 70),
        ])
        return cell
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let console = Console()
    var statusItem: NSStatusItem?
    var hotKeyRef: EventHotKeyRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `ChatConsole --snapshot out.png` draws the pop-up to an image and quits (for checking the look).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            console.toggle()
            // The live blur doesn't show in a saved image, so paint the glass's usual dark tone.
            if let glass = console.panel.contentView {
                let dark = NSView(frame: glass.bounds)
                dark.wantsLayer = true
                dark.layer?.backgroundColor = NSColor(calibratedRed: 0.11, green: 0.11, blue: 0.13, alpha: 1).cgColor
                dark.autoresizingMask = [.width, .height]
                glass.addSubview(dark, positioned: .below, relativeTo: nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let view = self.console.panel.contentView!.superview ?? self.console.panel.contentView!
                if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[i + 1]))
                }
                exit(0)
            }
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "◆"
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Chat Console (⌥Space)", action: #selector(show), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Chat Console", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
        registerHotKey()
        poll()
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.poll() }
    }

    // Menu bar: ◆, then an orange count of chats working and a blue count of finished ones you haven't looked at.
    let pollQueue = DispatchQueue(label: "chatconsole.poll")
    var polling = false
    func poll() {
        guard !polling, !demoMode else { return }
        polling = true
        pollQueue.async {
            let chats = withStates(loadChats(), recentOnly: true)
            DispatchQueue.main.async {
                self.polling = false
                let working = chats.filter { $0.state == .working }.count
                let finished = chats.filter { $0.state == .finished }.count
                let t = NSMutableAttributedString(string: "◆")
                let f = NSFont.menuBarFont(ofSize: 0)
                if working > 0 {
                    t.append(NSAttributedString(string: " ● \(working)", attributes: [.foregroundColor: NSColor.systemOrange, .font: f]))
                }
                if finished > 0 {
                    t.append(NSAttributedString(string: " ● \(finished)", attributes: [.foregroundColor: NSColor.systemBlue, .font: f]))
                }
                self.statusItem?.button?.attributedTitle = t
                self.console.refreshStates(chats)
            }
        }
    }

    @objc func show() { console.toggle() }

    // Option+Space, system-wide (Carbon hot keys need no Accessibility permission).
    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, user in
            let d = Unmanaged<AppDelegate>.fromOpaque(user!).takeUnretainedValue()
            DispatchQueue.main.async { d.console.toggle() }
            return noErr
        }, 1, &spec, me, nil)
        let id = EventHotKeyID(signature: OSType(0x4346_434E), id: 1) // "CFCN"
        let status = RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr { NSLog("Chat Console: could not register Option+Space (status \(status))") }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
