import AppKit
import Carbon.HIToolbox

// MARK: - Theme

enum Theme {
    static let accent    = NSColor(srgbRed: 0.36, green: 0.95, blue: 0.62, alpha: 1.0)  // signal only
    static let panel     = NSColor.black.withAlphaComponent(0.55)
    static let border    = NSColor.white.withAlphaComponent(0.11)
    static let hairline   = NSColor.white.withAlphaComponent(0.08)
    static let textSel    = NSColor.white.withAlphaComponent(0.95)
    static let textUnsel  = NSColor.white.withAlphaComponent(0.50)
    static let placeholder = NSColor.white.withAlphaComponent(0.24)
}

let nameFont = NSFont.monospacedSystemFont(ofSize: 14, weight: .medium)

// MARK: - Model

struct AppItem { let name: String; let path: String }

// MARK: - Fuzzy match (score + matched indices, one pass each)

func fuzzyScore(_ q: String, _ t: String) -> Double? {
    if q.isEmpty { return 0 }
    let query = Array(q.lowercased()), target = Array(t.lowercased())
    var qi = 0, score = 0.0, last = -2
    for (ti, ch) in target.enumerated() where qi < query.count && ch == query[qi] {
        var b = 1.0
        if ti == 0 { b += 8 } else {
            let p = target[ti - 1]
            if p == " " || p == "-" || p == "_" || p == "." { b += 5 }
        }
        if last == ti - 1 { b += 4 }
        score += b; last = ti; qi += 1
    }
    if qi < query.count { return nil }
    return score - Double(target.count) * 0.04
}

func matchedSet(_ q: String, _ t: String) -> Set<Int> {
    if q.isEmpty { return [] }
    let query = Array(q.lowercased()), target = Array(t.lowercased())
    var qi = 0, set = Set<Int>()
    for (ti, ch) in target.enumerated() where qi < query.count && ch == query[qi] { set.insert(ti); qi += 1 }
    return set
}

func styledName(_ name: String, query: String, selected: Bool) -> NSAttributedString {
    let matched = matchedSet(query, name)
    let dim = selected ? Theme.textSel : Theme.textUnsel
    let out = NSMutableAttributedString()
    for (i, ch) in name.enumerated() {
        out.append(NSAttributedString(string: String(ch), attributes: [
            .font: nameFont,
            .foregroundColor: matched.contains(i) ? Theme.accent : dim]))
    }
    return out
}

// MARK: - Frecency

final class Frecency {
    private var counts: [String: Int] = [:]
    private var last: [String: Double] = [:]
    private let url: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QuickLaunch", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent("frecency.json")
        if let d = try? Data(contentsOf: url),
           let o = try? JSONSerialization.jsonObject(with: d) as? [String: [String: Double]] {
            for (k, v) in o { counts[k] = Int(v["count"] ?? 0); last[k] = v["last"] ?? 0 }
        }
    }
    func known(_ p: String) -> Bool { (counts[p] ?? 0) > 0 }
    func boost(_ p: String) -> Double {
        let c = Double(counts[p] ?? 0); if c == 0 { return 0 }
        let age = Date().timeIntervalSince1970 - (last[p] ?? 0)
        return log(c + 1) * 6 + max(0, 1 - age / (60*60*24*30)) * 6
    }
    func record(_ p: String) {
        counts[p, default: 0] += 1; last[p] = Date().timeIntervalSince1970
        var o: [String: [String: Double]] = [:]
        for (k, c) in counts { o[k] = ["count": Double(c), "last": last[k] ?? 0] }
        if let d = try? JSONSerialization.data(withJSONObject: o) { try? d.write(to: url) }
    }
}

// MARK: - Panel (keyboard-capable, green caret)

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    private var editor: NSTextView?
    override func fieldEditor(_ flag: Bool, for object: Any?) -> NSText? {
        if editor == nil {
            let tv = NSTextView()
            tv.isFieldEditor = true
            tv.insertionPointColor = Theme.accent
            tv.drawsBackground = false
            tv.isRichText = false
            tv.isAutomaticQuoteSubstitutionEnabled = false
            tv.isAutomaticSpellingCorrectionEnabled = false
            editor = tv
        }
        return editor
    }
}

final class Flipped: NSView { override var isFlipped: Bool { true } }

// MARK: - Row (text only — no icon)

final class RowView: NSView {
    private let bar = NSView()
    let name = NSTextField(labelWithString: "")
    var onClick: (() -> Void)?

    override init(frame f: NSRect) {
        super.init(frame: f)
        wantsLayer = true
        layer?.cornerRadius = 6
        bar.wantsLayer = true
        bar.layer?.backgroundColor = Theme.accent.cgColor
        bar.layer?.cornerRadius = 1.5
        bar.layer?.shadowColor = Theme.accent.cgColor
        bar.layer?.shadowRadius = 5
        bar.layer?.shadowOpacity = 0.9
        bar.layer?.shadowOffset = .zero
        bar.isHidden = true
        addSubview(bar); addSubview(name)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ s: Bool) {
        bar.isHidden = !s
        layer?.backgroundColor = s ? Theme.accent.withAlphaComponent(0.07).cgColor : NSColor.clear.cgColor
    }
    override func layout() {
        super.layout()
        bar.frame = NSRect(x: 8, y: 8, width: 3, height: bounds.height - 16)
        name.frame = NSRect(x: 26, y: (bounds.height - 18) / 2, width: bounds.width - 40, height: 18)
    }
    override func mouseDown(with e: NSEvent) { onClick?() }
}

// MARK: - Launcher

final class Launcher: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private let width: CGFloat = 560
    private let searchH: CGFloat = 56
    private let rowH: CGFloat = 40
    private let pad: CGFloat = 8
    private let maxRows = 8

    private var panel: LauncherPanel!
    private var field: NSTextField!
    private var results: Flipped!
    private var hair: NSView!
    private var empty: NSTextField!
    private var rows: [RowView] = []

    private var apps: [AppItem] = []
    private let frecency = Frecency()
    private var filtered: [AppItem] = []
    private var selected = 0
    private var topY: CGFloat = 0
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyRef2: EventHotKeyRef?

    // Build

    func buildUI() {
        indexApps()
        installMenu()

        panel = LauncherPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: searchH),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .modalPanel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.delegate = self
        panel.appearance = NSAppearance(named: .vibrantDark)

        let blur = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: searchH))
        blur.material = .hudWindow
        blur.state = .active
        blur.blendingMode = .behindWindow
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 14
        blur.layer?.masksToBounds = true
        blur.layer?.borderWidth = 1
        blur.layer?.borderColor = Theme.border.cgColor
        panel.contentView = blur

        let dark = NSView(frame: blur.bounds)
        dark.autoresizingMask = [.width, .height]
        dark.wantsLayer = true
        dark.layer?.backgroundColor = Theme.panel.cgColor
        blur.addSubview(dark)

        let root = Flipped(frame: blur.bounds)
        root.autoresizingMask = [.width, .height]
        blur.addSubview(root)

        let prompt = NSTextField(labelWithAttributedString: NSAttributedString(string: "›", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 26, weight: .bold), .foregroundColor: Theme.accent]))
        prompt.frame = NSRect(x: 22, y: 14, width: 20, height: 30)
        root.addSubview(prompt)

        field = NSTextField(frame: NSRect(x: 46, y: 14, width: width - 68, height: 30))
        field.font = NSFont.monospacedSystemFont(ofSize: 22, weight: .regular)
        field.textColor = Theme.textSel
        field.backgroundColor = .clear
        field.isBordered = false; field.isBezeled = false; field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        field.placeholderAttributedString = NSAttributedString(string: "", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .regular), .foregroundColor: Theme.placeholder])
        if let c = field.cell as? NSTextFieldCell { c.usesSingleLineMode = true; c.wraps = false }
        root.addSubview(field)

        hair = NSView(); hair.wantsLayer = true; hair.layer?.backgroundColor = Theme.hairline.cgColor
        root.addSubview(hair)

        results = Flipped(frame: .zero)
        root.addSubview(results)

        for _ in 0..<maxRows {
            let r = RowView(frame: NSRect(x: pad, y: 0, width: width - pad * 2, height: rowH))
            r.isHidden = true
            results.addSubview(r)
            rows.append(r)
        }
        for (i, r) in rows.enumerated() { r.onClick = { [weak self] in self?.selected = i; self?.launch() } }

        empty = NSTextField(labelWithAttributedString: NSAttributedString(string: "NO MATCH", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: Theme.textUnsel, .kern: 2]))
        empty.isHidden = true
        root.addSubview(empty)

        relayout()
    }

    private func installMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut",  action: #selector(NSText.cut(_:)),  keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }

    private func indexApps() {
        let fm = FileManager.default
        let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications",
                    "/System/Applications/Utilities", "/System/Library/CoreServices/Applications",
                    (NSHomeDirectory() as NSString).appendingPathComponent("Applications")]
        var seen = Set<String>(), out: [AppItem] = []
        for dir in dirs {
            guard let es = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for e in es where e.hasSuffix(".app") {
                let name = (e as NSString).deletingPathExtension
                if seen.insert(name.lowercased()).inserted {
                    out.append(AppItem(name: name, path: (dir as NSString).appendingPathComponent(e)))
                }
            }
        }
        apps = out.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    // Search — pure text, no I/O, reuses the row pool → instant per keystroke

    func controlTextDidChange(_ n: Notification) { search(field.stringValue) }

    private func search(_ q: String) {
        let query = q.trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            let recent = apps.filter { frecency.known($0.path) }.sorted { frecency.boost($0.path) > frecency.boost($1.path) }
            filtered = Array((recent.isEmpty ? apps : recent).prefix(maxRows))
        } else {
            var scored: [(AppItem, Double)] = []
            for a in apps { if let s = fuzzyScore(query, a.name) { scored.append((a, s + frecency.boost(a.path))) } }
            scored.sort { $0.1 > $1.1 }
            filtered = scored.prefix(maxRows).map { $0.0 }
        }
        selected = 0
        render()
    }

    private func render() {
        let q = field.stringValue.trimmingCharacters(in: .whitespaces)
        for (i, r) in rows.enumerated() {
            if i < filtered.count {
                r.isHidden = false
                r.name.attributedStringValue = styledName(filtered[i].name, query: q, selected: i == selected)
                r.setSelected(i == selected)
            } else { r.isHidden = true }
        }
        empty.isHidden = !(filtered.isEmpty && !q.isEmpty)
        relayout()
    }

    private func restyle() {
        let q = field.stringValue.trimmingCharacters(in: .whitespaces)
        for (i, r) in rows.enumerated() where i < filtered.count {
            r.name.attributedStringValue = styledName(filtered[i].name, query: q, selected: i == selected)
            r.setSelected(i == selected)
        }
    }

    private func selectNext() { if !filtered.isEmpty { selected = (selected + 1) % filtered.count; restyle() } }
    private func selectPrev() { if !filtered.isEmpty { selected = (selected - 1 + filtered.count) % filtered.count; restyle() } }

    private func launch() {
        guard selected < filtered.count else { return }
        let item = filtered[selected]
        frecency.record(item.path)
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: item.path),
                                           configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        hide()
    }

    private func relayout() {
        let q = field.stringValue.trimmingCharacters(in: .whitespaces)
        let hasRows = !filtered.isEmpty
        let showEmpty = filtered.isEmpty && !q.isEmpty
        let resultsH = hasRows ? CGFloat(filtered.count) * rowH + pad * 2 : (showEmpty ? 52 : 0)
        let total = searchH + (hasRows || showEmpty ? 1 + resultsH : 0)

        hair.frame = NSRect(x: 0, y: searchH, width: width, height: 1)
        hair.isHidden = !(hasRows || showEmpty)
        results.frame = NSRect(x: 0, y: searchH + 1, width: width, height: resultsH)
        for (i, r) in rows.enumerated() where i < filtered.count {
            r.frame = NSRect(x: pad, y: pad + CGFloat(i) * rowH, width: width - pad * 2, height: rowH)
        }
        empty.sizeToFit()
        empty.frame.origin = NSPoint(x: (width - empty.frame.width) / 2, y: searchH + 1 + 18)

        var f = panel.frame
        f.size = NSSize(width: width, height: total)
        if topY > 0 { f.origin.y = topY - total }
        panel.setFrame(f, display: true)
    }

    // Show / hide

    func toggle() { panel.isVisible ? hide() : show() }
    func show() {
        let sf = (NSScreen.main ?? NSScreen.screens.first!).frame
        topY = sf.maxY - sf.height * 0.22
        field.stringValue = ""
        search("")
        var f = panel.frame
        f.origin.x = sf.midX - width / 2
        f.origin.y = topY - f.height
        panel.setFrame(f, display: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }
    func hide() { panel.orderOut(nil) }
    func windowDidResignKey(_ n: Notification) { hide() }

    // Keyboard

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.moveDown(_:)):        selectNext(); return true
        case #selector(NSResponder.moveUp(_:)):          selectPrev(); return true
        case #selector(NSResponder.insertNewline(_:)):   launch(); return true
        case #selector(NSResponder.cancelOperation(_:)): hide(); return true
        default: return false
        }
    }

    // Global hotkey (Option+Space)

    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { (_, _, _) -> OSStatus in
            DispatchQueue.main.async { gLauncher?.toggle() }; return noErr
        }, 1, &spec, nil, nil)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey),
                            EventHotKeyID(signature: OSType(0x514C4E43), id: 1),
                            GetApplicationEventTarget(), 0, &hotKeyRef)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey),
                            EventHotKeyID(signature: OSType(0x514C4E43), id: 2),
                            GetApplicationEventTarget(), 0, &hotKeyRef2)
    }
}

// MARK: - Entry

var gLauncher: Launcher?
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let launcher = Launcher()
gLauncher = launcher
launcher.buildUI()
launcher.registerHotKey()
launcher.show()
app.run()
