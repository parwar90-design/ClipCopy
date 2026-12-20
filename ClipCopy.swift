import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement

// MARK: - Start at login

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("ClipCopy: login item change failed: \(error)")
        }
    }

    /// Turn it on once by default, the first time the app runs from Applications.
    static func enableByDefaultOnce() {
        let flag = "loginItemConfigured"
        guard !UserDefaults.standard.bool(forKey: flag),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        set(true)
        UserDefaults.standard.set(true, forKey: flag)
    }
}

struct LoginToggle: View {
    @State private var on = LoginItem.isOn

    var body: some View {
        Toggle("Start at login", isOn: Binding(
            get: { on },
            set: { LoginItem.set($0); on = LoginItem.isOn }))
            .toggleStyle(.switch)
            .controlSize(.small)
            .onAppear { on = LoginItem.isOn }
    }
}

// MARK: - Model

struct Snippet: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
}

struct PickItem: Identifiable {
    let text: String
    let pinned: Bool
    var id: String { (pinned ? "p:" : "r:") + text }
}

@MainActor
final class Store: ObservableObject {
    @Published var snippets: [Snippet] = [] { didSet { save() } }
    @Published var history: [String] = []
    @Published var lastCopied: String?

    private let key = "snippets"
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Snippet].self, from: data) {
            snippets = saved
        }
        // Watch the clipboard so anything you copy elsewhere shows up in Recent.
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    /// Pinned snippets first, then recent clipboard items (like Windows' Win+V list).
    var pickerItems: [PickItem] {
        let pinned = snippets.map { PickItem(text: $0.text, pinned: true) }
        let recent = history
            .filter { h in !snippets.contains { $0.text == h } }
            .map { PickItem(text: $0, pinned: false) }
        return pinned + recent
    }

    private func save() {
        if let data = try? JSONEncoder().encode(snippets) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if let s = pb.string(forType: .string), !s.isEmpty { remember(s) }
    }

    private func remember(_ s: String) {
        history.removeAll { $0 == s }
        history.insert(s, at: 0)
        if history.count > 25 { history.removeLast(history.count - 25) }
    }

    func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChange = pb.changeCount
        remember(text)
        lastCopied = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.lastCopied == text { self?.lastCopied = nil }
        }
    }

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !snippets.contains(where: { $0.text == t }) else { return }
        snippets.append(Snippet(text: t))
    }
}

// MARK: - Menu bar popover (manage snippets)

struct Row: View {
    let text: String
    let copied: Bool
    var onCopy: () -> Void
    var onDelete: (() -> Void)?
    var onPin: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onCopy) {
                HStack {
                    Text(text.replacingOccurrences(of: "\n", with: " ⏎ "))
                        .lineLimit(1).truncationMode(.tail)
                    Spacer()
                    Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                        .foregroundStyle(copied ? .green : .secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Click to copy")
            if let onPin {
                Button(action: onPin) { Image(systemName: "pin") }
                    .buttonStyle(.borderless).help("Save as snippet")
            }
            if let onDelete {
                Button(action: onDelete) { Image(systemName: "trash") }
                    .buttonStyle(.borderless).help("Delete")
            }
        }
        .padding(.vertical, 3)
    }
}

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ClipCopy").font(.headline)
                Spacer()
                Text("⌃V: list at cursor").font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                TextField("Type text to copy…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { store.copy(draft) }
                Button("Copy") { store.copy(draft) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.isEmpty)
                Button { store.add(draft); draft = "" } label: { Image(systemName: "plus") }
                    .help("Save as snippet")
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Divider()
            Text("Saved snippets").font(.subheadline).foregroundStyle(.secondary)
            if store.snippets.isEmpty {
                Text("Nothing saved yet. Type above and press +.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(store.snippets) { s in
                Row(text: s.text, copied: store.lastCopied == s.text,
                    onCopy: { store.copy(s.text) },
                    onDelete: { store.snippets.removeAll { $0.id == s.id } })
            }

            Divider()
            Text("Recent clipboard").font(.subheadline).foregroundStyle(.secondary)
            if store.history.isEmpty {
                Text("Copy something anywhere and it shows up here.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(store.history.prefix(10), id: \.self) { h in
                Row(text: h, copied: store.lastCopied == h,
                    onCopy: { store.copy(h) },
                    onPin: { store.add(h) })
            }

            Divider()
            LoginToggle()
            HStack {
                if !store.history.isEmpty {
                    Button("Clear recent") { store.history.removeAll() }
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 340)
    }
}

// MARK: - Pop-up list at the cursor (the Win+V style list)

@MainActor
final class PickerModel: ObservableObject {
    @Published var selected = 0
    var onChoose: (String) -> Void = { _ in }
}

struct PickerView: View {
    @EnvironmentObject var store: Store
    @ObservedObject var model: PickerModel

    var body: some View {
        let items = store.pickerItems
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Clipboard").font(.headline)
                Spacer()
                Text("↑↓  ⏎ paste  1–9  esc").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            Divider()
            if items.isEmpty {
                Text("Nothing here yet. Copy something first.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                HStack(alignment: .top, spacing: 8) {
                                    if item.pinned {
                                        Image(systemName: "pin.fill")
                                            .font(.caption).foregroundStyle(.orange)
                                            .padding(.top, 2)
                                    }
                                    Text(item.text)
                                        .lineLimit(2).truncationMode(.tail)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if i < 9 {
                                        Text("\(i + 1)").font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(i == model.selected ? Color.accentColor.opacity(0.28) : .clear))
                                .contentShape(Rectangle())
                                .onHover { if $0 { model.selected = i } }
                                .onTapGesture { model.onChoose(item.text) }
                                .id(i)
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: model.selected) { v in proxy.scrollTo(v) }
                }
            }
        }
        .frame(width: 360, height: 400)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.12)))
    }
}

/// Floating panel that can take keyboard input without pulling focus from the app you're in,
/// so the paste lands back where you were typing.
final class PickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - App

private var hotKeyTarget: AppDelegate?

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = Store()
    let model = PickerModel()
    var statusItem: NSStatusItem!
    let popover = NSPopover()
    var panel: PickerPanel!
    var keyMonitor: Any?
    var hotKeyRef: EventHotKeyRef?

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ClipCopy")
            button.action = #selector(togglePopover)
            button.target = self
            button.toolTip = "ClipCopy (⌃V opens the list at your cursor)"
        }
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: ContentView().environmentObject(store))

        panel = PickerPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 400),
                            styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.delegate = self
        panel.contentView = NSHostingView(
            rootView: PickerView(model: model).environmentObject(store))
        model.onChoose = { [weak self] text in self?.choose(text) }

        registerHotKey()
        LoginItem.enableByDefaultOnce()
    }

    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    // Show the list right under the mouse pointer, kept on screen.
    func togglePicker() {
        if panel.isVisible { hidePicker(); return }
        model.selected = 0
        let size = panel.frame.size
        let m = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(m, $0.frame, false) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = min(max(m.x, vf.minX), vf.maxX - size.width)
        let y = min(max(m.y - size.height, vf.minY), vf.maxY - size.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.makeKeyAndOrderFront(nil)
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, self.panel.isKeyWindow else { return e }
                return self.handleKey(e)
            }
        }
    }

    func hidePicker() {
        panel.orderOut(nil)
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }

    func windowDidResignKey(_ notification: Notification) { hidePicker() }

    private func handleKey(_ e: NSEvent) -> NSEvent? {
        let items = store.pickerItems
        switch Int(e.keyCode) {
        case kVK_Escape:
            hidePicker(); return nil
        case kVK_DownArrow:
            if !items.isEmpty { model.selected = min(model.selected + 1, items.count - 1) }
            return nil
        case kVK_UpArrow:
            model.selected = max(model.selected - 1, 0); return nil
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if items.indices.contains(model.selected) { choose(items[model.selected].text) }
            return nil
        default:
            if let c = e.charactersIgnoringModifiers, let n = Int(c), (1...9).contains(n), n <= items.count {
                choose(items[n - 1].text); return nil
            }
            return e
        }
    }

    /// Copy the item, close the list, and paste it into the app you were in.
    private func choose(_ text: String) {
        store.copy(text)
        hidePicker()
        if AXIsProcessTrusted() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { Self.sendPaste() }
        } else {
            // Ask macOS once for permission to send ⌘V; until granted, the item is just copied.
            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
    }

    private static func sendPaste() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let v = CGKeyCode(kVK_ANSI_V)
        let down = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    /// Control-V, system-wide. Carbon hotkeys need no special permission.
    private func registerHotKey() {
        hotKeyTarget = self
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { hotKeyTarget?.togglePicker() } }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x434C4950), id: 1) // 'CLIP'
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(controlKey), id,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }
}

@main
enum ClipCopyMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { AppDelegate() }
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
