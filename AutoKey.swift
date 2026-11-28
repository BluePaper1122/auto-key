// AutoKey — hold down or auto-tap any keys on macOS, switched on/off with a hotkey.
// While running it keeps your Mac awake, so it keeps going when you're AFK.
import Cocoa
import ApplicationServices
import IOKit.pwr_mgt

struct Key { let code: CGKeyCode; let name: String }

// Display names for keys that don't type a normal character.
let specialNames: [CGKeyCode: String] = [
    49: "Space", 36: "Return", 48: "Tab", 53: "Esc", 51: "Delete",
    123: "←", 124: "→", 125: "↓", 126: "↑",
    122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
    98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
]

final class AutoKey: NSObject, NSApplicationDelegate {
    var keys = [Key(code: 49, name: "Space"), Key(code: 13, name: "W")]
    var hotkey = Key(code: 97, name: "F6")
    var recording: NSButton?                 // the "Set" button currently listening for keys
    var timer: Timer?
    var awakeTimer: Timer?
    var activity: NSObjectProtocol?
    var userActivityID: IOPMAssertionID = 0
    let source = CGEventSource(stateID: .hidSystemState)
    var running: Bool { timer != nil }

    // Swapped out by the tests so no real keys get pressed.
    var sendEvent: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }
    var isTrusted: () -> Bool = { AXIsProcessTrusted() }

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let keysLabel = NSTextField(labelWithString: "")
    let hotkeyLabel = NSTextField(labelWithString: "")
    let setKeys = NSButton(title: "Set", target: nil, action: nil)
    let setHotkey = NSButton(title: "Set", target: nil, action: nil)
    let mode = NSSegmentedControl(labels: ["Hold", "Tap"], trackingMode: .selectOne, target: nil, action: nil)
    let interval = NSTextField(string: "100")
    let startButton = NSButton(title: "", target: nil, action: nil)
    let status = NSTextField(labelWithString: "")

    // MARK: - Window

    func applicationDidFinishLaunching(_ notification: Notification) {
        for button in [setKeys, setHotkey] { button.target = self; button.action = #selector(record(_:)) }
        startButton.target = self
        startButton.action = #selector(toggle)
        startButton.controlSize = .large
        mode.target = self
        mode.action = #selector(refresh)
        mode.selectedSegment = 0
        interval.widthAnchor.constraint(equalToConstant: 60).isActive = true
        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        for label in [keysLabel, status] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Keys:"), keysLabel, setKeys],
            [NSTextField(labelWithString: "Toggle key:"), hotkeyLabel, setHotkey],
            [NSTextField(labelWithString: "Mode:"), mode, NSGridCell.emptyContentView],
            [NSTextField(labelWithString: "Tap every (ms):"), interval, NSGridCell.emptyContentView],
        ])
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing

        let stack = NSStackView(views: [grid, startButton, status])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)

        refresh()
        window.contentView = stack
        window.setContentSize(NSSize(width: 320, height: stack.fittingSize.height))
        window.title = "AutoKey"
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)

        // Menu bar with Quit (⌘Q).
        let menu = NSMenu(), appMenu = NSMenu(), item = NSMenuItem()
        appMenu.addItem(withTitle: "Quit AutoKey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = appMenu
        menu.addItem(item)
        NSApp.mainMenu = menu

        // Accessibility access is needed to send keys and to hear the hotkey inside other apps.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in self.keyPressedHere(event) }
        _ = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == self.hotkey.code && !event.isARepeat { self.toggle() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if running { stop() }                // never leave keys stuck down
    }

    @objc func refresh() {
        keysLabel.stringValue = keys.isEmpty ? "—" : keys.map(\.name).joined(separator: " + ")
        hotkeyLabel.stringValue = hotkey.name
        startButton.title = "\(running ? "Stop" : "Start") (\(hotkey.name))"
        interval.isEnabled = mode.selectedSegment == 1
        status.stringValue =
            recording === setHotkey ? "Press your toggle key…" :
            recording != nil ? "Press the keys to send, then click Done" :
            !isTrusted() ? "Grant Accessibility access, then reopen" :
            running ? "Running — your Mac will stay awake" :
            keys.isEmpty ? "Click Set to choose keys" : "Stopped"
    }

    // MARK: - Choosing keys

    @objc func record(_ sender: NSButton) {
        let startRecording = recording !== sender      // clicking "Done" just stops
        stopRecording()
        if startRecording {
            if running { stop() }
            recording = sender
            sender.title = "Done"
            if sender === setKeys { keys = [] }
        }
        refresh()
    }

    func stopRecording() {
        recording?.title = "Set"
        recording = nil
    }

    /// Keys pressed while the AutoKey window is in front.
    func keyPressedHere(_ event: NSEvent) -> NSEvent? {
        if event.modifierFlags.contains(.command) { return event }   // keep ⌘Q etc. working
        guard let button = recording else {
            if event.keyCode == hotkey.code {
                if !event.isARepeat { toggle() }
                return nil
            }
            return event
        }
        let name = specialNames[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "Key \(event.keyCode)"
        let key = Key(code: event.keyCode, name: name)
        if button === setHotkey {
            hotkey = key
            keys.removeAll { $0.code == key.code }
            stopRecording()
        } else if key.code != hotkey.code && !keys.contains(where: { $0.code == key.code }) {
            keys.append(key)
        }
        refresh()
        return nil
    }

    // MARK: - Running

    @objc func toggle() {
        if running { stop() } else { start() }
        refresh()
    }

    func start() {
        guard !keys.isEmpty, isTrusted() else { return }
        stopRecording()

        // AFK: keep the screen and Mac awake, and stop macOS from slowing us down in the background.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled, .latencyCritical], reason: "AutoKey is running")
        stayAwake()
        awakeTimer = repeating(every: 30, #selector(stayAwake))

        if mode.selectedSegment == 1 {               // Tap
            let ms = min(max(10, interval.doubleValue), 60_000)   // 10 ms … 1 min
            interval.integerValue = Int(ms)
            timer = repeating(every: ms / 1000, #selector(tapTick))
        } else {                                     // Hold
            keys.forEach { post($0.code, down: true) }
            timer = repeating(every: 0.05, #selector(holdTick))
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        awakeTimer?.invalidate()
        awakeTimer = nil
        NSObject.cancelPreviousPerformRequests(withTarget: self)   // drop any half-finished tap
        releaseKeys()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        IOPMAssertionRelease(userActivityID)
        userActivityID = 0
    }

    /// Hold mode: keep sending "still held" events, just like a real held-down key.
    @objc func holdTick() { keys.forEach { post($0.code, down: true, isRepeat: true) } }

    /// Tap mode: press the keys, then let go a moment later.
    @objc func tapTick() {
        keys.forEach { post($0.code, down: true) }
        let pressLength = min(0.03, (timer?.timeInterval ?? 0.1) / 2)
        perform(#selector(releaseKeys), with: nil, afterDelay: pressLength, inModes: [.common])
    }

    @objc func releaseKeys() { keys.forEach { post($0.code, down: false) } }

    /// Tells macOS the user is active, so the screen saver, auto-lock and sleep never kick in.
    @objc func stayAwake() {
        _ = IOPMAssertionDeclareUserActivity("AutoKey" as CFString, kIOPMUserActiveLocal, &userActivityID)
    }

    func post(_ code: CGKeyCode, down: Bool, isRepeat: Bool = false) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        if isRepeat { event.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
        sendEvent(event)
    }

    func repeating(every seconds: TimeInterval, _ action: Selector) -> Timer {
        let timer = Timer(timeInterval: seconds, target: self, selector: action, userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

#if !TESTING   // the tests bring their own entry point
@main enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AutoKey()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
#endif
