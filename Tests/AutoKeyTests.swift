// AutoKey tests. No real keys are pressed: key events are captured instead of sent.
// Run with: sh test.sh   (GitHub Actions also runs them on every push)
import Cocoa

struct Sent: Equatable { let code: CGKeyCode; let down: Bool; let isRepeat: Bool }

@main @MainActor enum Tests {
    static var sent: [Sent] = []
    static var failures = 0

    static func main() {
        _ = NSApplication.shared
        defaults()
        holdMode()
        tapMode()
        tapSpeedInput()
        choosingKeys()
        choosingToggleKey()
        toggleKey()
        commandShortcuts()
        safetyChecks()
        changingKeysMidRun()
        quitting()
        rapidToggling()
        afk()
        print(failures == 0 ? "\nAll tests passed ✅" : "\n\(failures) check(s) failed ❌")
        exit(failures == 0 ? 0 : 1)
    }

    // MARK: - Tests

    static func defaults() {
        print("Defaults")
        let app = makeApp()
        app.refresh()
        check(app.keys.map(\.name) == ["Space", "W"], "default keys are Space + W")
        check(app.hotkey.name == "F6", "default toggle key is F6")
        check(!app.running && app.startButton.title == "Start (F6)", "starts stopped, button shows the toggle key")
        check(!app.interval.isEnabled, "tap speed is greyed out in Hold mode")
    }

    static func holdMode() {
        print("Hold mode")
        let app = makeApp()
        app.toggle()
        check(app.running && app.startButton.title == "Stop (F6)", "starts")
        check(sent == [Sent(code: 49, down: true, isRepeat: false), Sent(code: 13, down: true, isRepeat: false)],
              "presses Space and W right away")
        wait(0.3)
        let repeats = sent.filter(\.isRepeat).count
        check(repeats >= 3, "keeps them held while running (\(repeats) 'still held' events in 0.3 s)")
        check(!sent.contains { !$0.down }, "never lets go while running")
        app.toggle()
        check(!app.running && heldKeys().isEmpty, "stops and lets go of every key")
        let count = sent.count
        wait(0.2)
        check(sent.count == count, "sends nothing after stopping")
    }

    static func tapMode() {
        print("Tap mode")
        let app = makeApp()
        app.mode.selectedSegment = 1
        app.interval.stringValue = "40"
        app.toggle()
        wait(0.5)
        app.toggle()
        let count = sent.count
        wait(0.2)
        check(sent.count == count, "sends nothing after stopping (no half-finished taps)")
        for key in app.keys {
            let events = sent.filter { $0.code == key.code }
            let taps = events.filter(\.down).count
            check(taps >= 5, "\(key.name) is tapped repeatedly (\(taps) taps in 0.5 s at 40 ms)")
            check(zip(events, events.dropFirst()).allSatisfy { !($0.down && $1.down) },
                  "\(key.name) is let go before every next tap")
        }
        check(heldKeys().isEmpty, "nothing is left held down")
        check(!sent.contains(where: \.isRepeat), "never sends 'still held' events")
    }

    static func tapSpeedInput() {
        print("Tap speed input")
        for (typed, expected) in [("0", 10), ("5", 10), ("-50", 10), ("abc", 10), ("", 10), ("250", 250),
                                  ("99999999999", 60_000)] {
            let app = makeApp()
            app.mode.selectedSegment = 1
            app.interval.stringValue = typed
            app.toggle()
            check(app.interval.integerValue == expected && app.timer?.timeInterval == Double(expected) / 1000,
                  "\"\(typed)\" becomes \(expected) ms")
            app.toggle()
        }
    }

    static func choosingKeys() {
        print("Choosing keys")
        let app = makeApp()
        app.record(app.setKeys)
        check(app.recording === app.setKeys && app.setKeys.title == "Done" && app.keys.isEmpty, "Set clears the list and listens")
        check(press(app, 0, "a") == nil, "pressed keys are captured, not typed")
        press(app, 0, "a")                    // duplicate
        press(app, 97, "\u{F709}")            // F6, the toggle key, can't also be held
        press(app, 49, " ")
        press(app, 126, "\u{F700}")           // ↑
        check(app.keys.map(\.name) == ["A", "Space", "↑"], "records A, Space, ↑ (no duplicates, not the toggle key)")
        app.record(app.setKeys)
        check(app.recording == nil && app.setKeys.title == "Set", "Done stops listening")
        check(press(app, 2, "d") != nil && app.keys.count == 3, "keys typed after Done pass through")
    }

    static func choosingToggleKey() {
        print("Choosing the toggle key")
        let app = makeApp()
        app.record(app.setHotkey)
        press(app, 100, "\u{F70B}")           // F8
        check(app.hotkey.name == "F8" && app.recording == nil, "one press sets it and stops listening")
        check(app.startButton.title == "Start (F8)", "button shows the new toggle key")
        app.record(app.setHotkey)
        press(app, 13, "w")
        check(app.hotkey.name == "W" && app.keys.map(\.name) == ["Space"], "a held key chosen as toggle key is removed from held keys")
    }

    static func toggleKey() {
        print("Toggle key")
        let app = makeApp()
        check(press(app, 97, "\u{F709}") == nil && app.running, "F6 starts")
        press(app, 97, "\u{F709}", isRepeat: true)
        check(app.running, "holding F6 down doesn't flicker on and off")
        press(app, 97, "\u{F709}")
        check(!app.running && heldKeys().isEmpty, "F6 again stops and lets go")
        check(press(app, 7, "x") != nil && !app.running, "other keys pass through untouched")
    }

    static func commandShortcuts() {
        print("⌘ shortcuts")
        let app = makeApp()
        app.record(app.setKeys)
        check(press(app, 12, "q", flags: .command) != nil && app.keys.isEmpty, "⌘Q still works while choosing keys")
    }

    static func safetyChecks() {
        print("Safety checks")
        let empty = makeApp()
        empty.keys = []
        empty.toggle()
        check(!empty.running && sent.isEmpty && empty.status.stringValue == "Click Set to choose keys", "won't start with no keys")
        let locked = makeApp()
        locked.isTrusted = { false }
        locked.toggle()
        check(!locked.running && sent.isEmpty, "won't start without Accessibility permission")
        check(locked.status.stringValue.contains("Accessibility"), "says which permission is missing")
    }

    static func changingKeysMidRun() {
        print("Changing keys mid-run")
        let app = makeApp()
        app.toggle()
        app.record(app.setKeys)
        check(!app.running && heldKeys().isEmpty, "clicking Set stops and lets go of the old keys")
    }

    static func quitting() {
        print("Quitting")
        let app = makeApp()
        app.toggle()
        app.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        check(!app.running && heldKeys().isEmpty, "quitting while running never leaves keys stuck down")
    }

    static func rapidToggling() {
        print("Stress")
        for (segment, name) in [(0, "Hold"), (1, "Tap")] {
            let app = makeApp()
            app.mode.selectedSegment = segment
            app.interval.stringValue = "10"
            for _ in 0..<100 { app.toggle(); wait(0.003) }
            wait(0.1)
            check(!app.running && heldKeys().isEmpty, "100 rapid on/off toggles in \(name) mode leave no key stuck")
        }
    }

    static func afk() {
        print("AFK")
        let app = makeApp()
        app.toggle()
        wait(0.2)
        check(powerAssertions().contains("AutoKey is running"), "while running, macOS is told not to sleep or dim the screen")
        app.toggle()
        wait(0.5)
        check(!powerAssertions().contains("AutoKey is running"), "after stopping, normal sleep is allowed again")
    }

    // MARK: - Helpers

    static func check(_ ok: Bool, _ what: String) {
        print(ok ? "  ✓ \(what)" : "  ✗ \(what)")
        if !ok { failures += 1 }
    }

    /// A fresh AutoKey that records key events instead of sending them, with permission granted.
    static func makeApp() -> AutoKey {
        sent = []
        let app = AutoKey()
        app.isTrusted = { true }
        app.sendEvent = { event in
            Tests.sent.append(Sent(code: CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)),
                                   down: event.type == .keyDown,
                                   isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) == 1))
        }
        return app
    }

    /// Simulates pressing a key while the AutoKey window is in front.
    @discardableResult
    static func press(_ app: AutoKey, _ code: UInt16, _ chars: String,
                      isRepeat: Bool = false, flags: NSEvent.ModifierFlags = []) -> NSEvent? {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                     windowNumber: 0, context: nil, characters: chars,
                                     charactersIgnoringModifiers: chars, isARepeat: isRepeat, keyCode: code)!
        return app.keyPressedHere(event)
    }

    /// Keys that are down after replaying every captured event.
    static func heldKeys() -> Set<CGKeyCode> {
        var held = Set<CGKeyCode>()
        for event in sent { if event.down { held.insert(event.code) } else { held.remove(event.code) } }
        return held
    }

    /// Lets timers fire for a while.
    static func wait(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { RunLoop.main.run(until: min(end, Date().addingTimeInterval(0.01))) }
    }

    static func powerAssertions() -> String {
        let pmset = Process()
        pmset.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        pmset.arguments = ["-g", "assertions"]
        let pipe = Pipe()
        pmset.standardOutput = pipe
        guard (try? pmset.run()) != nil else { return "" }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        pmset.waitUntilExit()
        return String(decoding: output, as: UTF8.self)
    }
}
