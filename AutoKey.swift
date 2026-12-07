// AutoKey — hold down or auto-tap any keys and mouse buttons on macOS, switched on/off with a hotkey.
// Sends to whatever app is in front, or straight to one chosen app while you use other apps.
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
    var targetApp: NSRunningApplication?     // while running: the chosen app, or nil = whatever is in front
    var clicks: [CGMouseButton] = []         // while running: the mouse buttons in use
    var pressed = false                      // Hold mode: is everything held down right now?
    var tapHeld = false                      // Tap mode: is a tap pressed and waiting to be let go?
    var hotkeyMonitor: Any?                  // listens for the toggle key in other apps
    var permissionTimer: Timer?
    let source = CGEventSource(stateID: .hidSystemState)
    var running: Bool { timer != nil }

    // Swapped out by the tests so nothing real gets pressed.
    var sendEvent: (CGEvent, pid_t?) -> Void = { event, pid in
        if let pid { event.postToPid(pid) } else { event.post(tap: .cghidEventTap) }
    }
    var isTrusted: () -> Bool = { AXIsProcessTrusted() }
    var isSelfInFront: () -> Bool = { NSRunningApplication.current.isActive }

    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 300),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    let keysLabel = NSTextField(labelWithString: "")
    let hotkeyLabel = NSTextField(labelWithString: "")
    let setKeys = NSButton(title: "Set", target: nil, action: nil)
    let setHotkey = NSButton(title: "Set", target: nil, action: nil)
    let mouse = NSSegmentedControl(labels: ["Left", "Right", "Middle"], trackingMode: .selectAny, target: nil, action: nil)
    let mode = NSSegmentedControl(labels: ["Hold", "Tap"], trackingMode: .selectOne, target: nil, action: nil)
    let interval = NSTextField(string: "100")
    let sendTo = NSPopUpButton(frame: .zero, pullsDown: false)
    let startButton = NSButton(title: "", target: nil, action: nil)
    let status = NSTextField(labelWithString: "")

    var chosenButtons: [CGMouseButton] {
        let all: [CGMouseButton] = [.left, .right, .center]
        return (0..<all.count).filter { mouse.isSelected(forSegment: $0) }.map { all[$0] }
    }

    // MARK: - Window

    func applicationDidFinishLaunching(_ notification: Notification) {
        for button in [setKeys, setHotkey] { button.target = self; button.action = #selector(record(_:)) }
        startButton.target = self
        startButton.action = #selector(toggle)
        startButton.controlSize = .large
        for control in [mouse, mode] { control.target = self; control.action = #selector(refresh) }
        mode.selectedSegment = 0
        interval.widthAnchor.constraint(equalToConstant: 60).isActive = true
        sendTo.widthAnchor.constraint(equalToConstant: 170).isActive = true
        reloadTargets()
        status.font = .systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        for label in [keysLabel, status] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Keys:"), keysLabel, setKeys],
            [NSTextField(labelWithString: "Mouse:"), mouse, NSGridCell.emptyContentView],
            [NSTextField(labelWithString: "Toggle key:"), hotkeyLabel, setHotkey],
            [NSTextField(labelWithString: "Mode:"), mode, NSGridCell.emptyContentView],
            [NSTextField(labelWithString: "Tap every (ms):"), interval, NSGridCell.emptyContentView],
            [NSTextField(labelWithString: "Send to:"), sendTo, NSGridCell.emptyContentView],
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
        window.setContentSize(NSSize(width: 340, height: stack.fittingSize.height))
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

        // Accessibility access is needed to send input and to hear the hotkey inside other apps.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in self.keyPressedHere(event) }
        checkPermission()
        permissionTimer = repeating(every: 1, #selector(checkPermission))
    }

    /// Notices when Accessibility access is granted (no reopen needed), then listens for the toggle key in other apps.
    @objc func checkPermission() {
        if isTrusted() && hotkeyMonitor == nil {
            hotkeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == self.hotkey.code && !event.isARepeat { self.toggle() }
            }
        }
        if status.stringValue != statusText() { refresh() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !running { reloadTargets() }      // pick up apps opened since last time
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if running { stop() }                // never leave keys stuck down
    }

    /// Fills the "Send to" list with open apps, keeping the current choice.
    func reloadTargets() {
        let chosen = sendTo.titleOfSelectedItem
        sendTo.removeAllItems()
        sendTo.addItem(withTitle: "Front app")
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
        for app in apps {
            sendTo.addItem(withTitle: app.localizedName ?? "App \(app.processIdentifier)")
            sendTo.lastItem?.representedObject = app
        }
        if let chosen, let item = sendTo.item(withTitle: chosen) { sendTo.select(item) }   // also survives an app restart
    }

    @objc func refresh() {
        keysLabel.stringValue = keys.isEmpty ? "—" : keys.map(\.name).joined(separator: " + ")
        hotkeyLabel.stringValue = hotkey.name
        startButton.title = "\(running ? "Stop" : "Start") (\(hotkey.name))"
        interval.isEnabled = mode.selectedSegment == 1
        status.stringValue = statusText()
    }

    func statusText() -> String {
        if recording === setHotkey { return "Press your toggle key…" }
        if recording != nil { return "Press the keys to send, then click Done" }
        if !isTrusted() { return "Turn on AutoKey in Accessibility settings" }
        if running { return "Running → \(targetApp?.localizedName ?? "front app") · Mac stays awake" }
        if keys.isEmpty && chosenButtons.isEmpty { return "Choose keys or mouse buttons" }
        return "Stopped"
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
        let buttons = chosenButtons
        guard !keys.isEmpty || !buttons.isEmpty, isTrusted() else { return }
        stopRecording()
        clicks = buttons
        targetApp = sendTo.selectedItem?.representedObject as? NSRunningApplication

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
            timer = repeating(every: 0.05, #selector(holdTick))
            holdTick()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        awakeTimer?.invalidate()
        awakeTimer = nil
        NSObject.cancelPreviousPerformRequests(withTarget: self)   // drop any half-finished tap
        releaseAll()
        pressed = false
        tapHeld = false
        clicks = []
        targetApp = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        IOPMAssertionRelease(userActivityID)
        userActivityID = 0
    }

    /// With "Front app" chosen, wait while AutoKey itself is in front instead of typing into its own window.
    var paused: Bool { targetApp == nil && isSelfInFront() }

    /// Hold mode: keep everything down, sending "still held" key events like a real held-down key.
    @objc func holdTick() {
        if paused {
            if pressed { releaseAll(); pressed = false }
        } else if pressed {
            keys.forEach { postKey($0.code, down: true, isRepeat: true) }
        } else {
            pressAll()
            pressed = true
        }
    }

    /// Tap mode: press everything, then let go a moment later.
    @objc func tapTick() {
        if paused { return }
        // When the Mac is busy a tick can arrive before the last tap was let go. Let go first,
        // so every press always gets its release (a key is never pressed twice in a row).
        if tapHeld {
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(endTap), object: nil)
            endTap()
        }
        pressAll()
        tapHeld = true
        let pressLength = min(0.03, (timer?.timeInterval ?? 0.1) / 2)
        perform(#selector(endTap), with: nil, afterDelay: pressLength, inModes: [.common])
    }

    /// Tap mode: the end of one tap.
    @objc func endTap() {
        releaseAll()
        tapHeld = false
    }

    func pressAll() {
        keys.forEach { postKey($0.code, down: true) }
        clicks.forEach { postClick($0, down: true) }
    }

    @objc func releaseAll() {
        keys.forEach { postKey($0.code, down: false) }
        clicks.forEach { postClick($0, down: false) }
    }

    /// Tells macOS the user is active, so the screen saver, auto-lock and sleep never kick in.
    @objc func stayAwake() {
        _ = IOPMAssertionDeclareUserActivity("AutoKey" as CFString, kIOPMUserActiveLocal, &userActivityID)
    }

    func postKey(_ code: CGKeyCode, down: Bool, isRepeat: Bool = false) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        if isRepeat { event.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
        sendEvent(event, targetApp?.processIdentifier)
    }

    /// Clicks wherever the mouse pointer is.
    func postClick(_ button: CGMouseButton, down: Bool) {
        let type: CGEventType
        switch button {
        case .left: type = down ? .leftMouseDown : .leftMouseUp
        case .right: type = down ? .rightMouseDown : .rightMouseUp
        default: type = down ? .otherMouseDown : .otherMouseUp
        }
        let pointer = CGEvent(source: nil)?.location ?? .zero
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: pointer, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        sendEvent(event, targetApp?.processIdentifier)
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
