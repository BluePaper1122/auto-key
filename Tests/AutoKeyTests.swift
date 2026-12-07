// AutoKey tests. Nothing real gets pressed: key and mouse events are captured instead of sent.
// Run with: sh test.sh   (GitHub Actions also runs them on every push)
import Cocoa

/// One captured event, e.g. input "key 49" (Space) or "mouse 0" (left button); pid nil = sent to the front app.
struct Sent: Equatable { let input: String; let down: Bool; let isRepeat: Bool; let pid: pid_t? }

@main @MainActor enum Tests {
    static var sent: [Sent] = []
    static var failures = 0

    static func main() {
        _ = NSApplication.shared
        defaults()
        holdMode()
        tapMode()
        lateTicks()
        tapSpeedInput()
        mouseTaps()
        mouseHold()
        sendToChosenApp()
        sendToList()
        neverTypesIntoItself()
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
        check(app.keys.map(\.name) == ["Space", "W"] && app.chosenButtons.isEmpty, "default keys are Space + W, no mouse buttons")
        check(app.hotkey.name == "F6", "default toggle key is F6")
        check(!app.running && app.startButton.title == "Start (F6)", "starts stopped, button shows the toggle key")
        check(!app.interval.isEnabled, "tap speed is greyed out in Hold mode")
    }

    static func holdMode() {
        print("Hold mode")
        let app = makeApp()
        app.toggle()
        check(app.running && app.startButton.title == "Stop (F6)", "starts")
        check(sent == [Sent(input: "key 49", down: true, isRepeat: false, pid: nil),
                       Sent(input: "key 13", down: true, isRepeat: false, pid: nil)], "presses Space and W right away")
        wait(0.3)
        let repeats = sent.filter(\.isRepeat).count
        check(repeats >= 3, "keeps them held while running (\(repeats) 'still held' events in 0.3 s)")
        check(!sent.contains { !$0.down }, "never lets go while running")
        app.toggle()
        check(!app.running && held().isEmpty, "stops and lets go of every key")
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
        for input in ["key 49", "key 13"] { checkTaps(input, atLeast: 5) }
        check(held().isEmpty, "nothing is left held down")
        check(!sent.contains(where: \.isRepeat), "never sends 'still held' events")
    }

    static func lateTicks() {
        print("Busy Mac (late timer ticks)")
        let app = makeApp()
        app.mode.selectedSegment = 1
        app.interval.stringValue = "1000"     // the ticks below come from this test, not from the timer
        app.mouse.setSelected(true, forSegment: 0)
        app.toggle()
        app.tapTick()
        app.tapTick()                         // the next tick arrives before the first tap was let go…
        app.tapTick()
        app.toggle()
        for input in ["key 49", "key 13", "mouse 0"] {
            let presses = sent.filter { $0.input == input }.map(\.down)
            check(presses == [true, false, true, false, true, false], "\(input) is still let go before every next press")
        }
        check(held().isEmpty, "nothing is left held down")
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

    static func mouseTaps() {
        print("Mouse clicks")
        let app = makeApp()
        app.keys = []
        app.mouse.setSelected(true, forSegment: 0)    // Left
        app.mouse.setSelected(true, forSegment: 2)    // Middle
        app.mode.selectedSegment = 1
        app.interval.stringValue = "40"
        app.toggle()
        check(app.running, "starts with only mouse buttons chosen")
        wait(0.4)
        app.mouse.setSelected(false, forSegment: 0)   // changing the choice mid-run…
        app.toggle()
        wait(0.1)
        checkTaps("mouse 0", atLeast: 4)
        checkTaps("mouse 2", atLeast: 4)
        check(!sent.contains { $0.input == "mouse 1" }, "right button untouched")
        check(held().isEmpty, "…still leaves no button stuck down")
    }

    static func mouseHold() {
        print("Mouse hold")
        let app = makeApp()
        app.mouse.setSelected(true, forSegment: 1)    // Right
        app.toggle()
        wait(0.2)
        let right = sent.filter { $0.input == "mouse 1" }
        check(right.count == 1 && right[0].down, "right button is pressed once and held down")
        app.toggle()
        check(held().isEmpty, "and let go when stopped")
    }

    static func sendToChosenApp() {
        print("Send to a chosen app")
        let app = makeApp()
        app.sendTo.addItem(withTitle: "Test app")
        app.sendTo.lastItem?.representedObject = NSRunningApplication.current
        app.sendTo.select(app.sendTo.lastItem)
        app.mouse.setSelected(true, forSegment: 0)
        app.toggle()
        wait(0.1)
        check(app.status.stringValue.hasPrefix("Running → "), "status shows where input is going")
        app.toggle()
        check(!sent.isEmpty && sent.allSatisfy { $0.pid == getpid() }, "every key and click goes straight to the chosen app")
        check(held().isEmpty, "and is let go when stopped")
        let front = makeApp()
        front.toggle()
        front.toggle()
        check(!sent.isEmpty && sent.allSatisfy { $0.pid == nil }, "\"Front app\" sends to whatever is in front")
    }

    static func sendToList() {
        print("Send-to list")
        let app = makeApp()
        app.reloadTargets()
        check(app.sendTo.itemTitles.first == "Front app", "list starts with \"Front app\"")
        let apps = app.sendTo.itemArray.compactMap { $0.representedObject as? NSRunningApplication }
        check(!apps.contains { $0.processIdentifier == getpid() }, "AutoKey never lists itself")
        guard app.sendTo.numberOfItems > 1 else { return }
        app.sendTo.selectItem(at: 1)
        let chosen = app.sendTo.titleOfSelectedItem
        app.reloadTargets()
        check(app.sendTo.titleOfSelectedItem == chosen, "keeps your choice when the list refreshes")
    }

    static func neverTypesIntoItself() {
        print("AutoKey's own window")
        let app = makeApp()
        var autoKeyInFront = true
        app.isSelfInFront = { autoKeyInFront }
        app.toggle()
        wait(0.15)
        check(app.running && sent.isEmpty, "never presses keys into AutoKey's own window")
        autoKeyInFront = false
        wait(0.15)
        check(held() == ["key 49", "key 13"], "starts holding as soon as you switch to another app")
        autoKeyInFront = true
        wait(0.15)
        check(held().isEmpty, "lets go if you switch back to AutoKey")
        app.toggle()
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
        check(!app.running && held().isEmpty, "F6 again stops and lets go")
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
        check(!empty.running && sent.isEmpty && empty.status.stringValue == "Choose keys or mouse buttons",
              "won't start with nothing chosen")
        let locked = makeApp()
        locked.isTrusted = { false }
        locked.toggle()
        check(!locked.running && sent.isEmpty, "won't start without Accessibility permission")
        check(locked.status.stringValue.contains("Accessibility"), "says which permission is missing")
        locked.isTrusted = { true }               // you switch it on in System Settings…
        locked.checkPermission()
        check(locked.status.stringValue == "Stopped", "…and AutoKey notices right away, no reopen needed")
        locked.toggle()
        check(locked.running, "then it starts normally")
        locked.toggle()
    }

    static func changingKeysMidRun() {
        print("Changing keys mid-run")
        let app = makeApp()
        app.toggle()
        app.record(app.setKeys)
        check(!app.running && held().isEmpty, "clicking Set stops and lets go of the old keys")
    }

    static func quitting() {
        print("Quitting")
        let app = makeApp()
        app.mouse.setSelected(true, forSegment: 0)
        app.toggle()
        app.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        check(!app.running && held().isEmpty, "quitting while running never leaves keys or buttons stuck down")
    }

    static func rapidToggling() {
        print("Stress")
        for (segment, name) in [(0, "Hold"), (1, "Tap")] {
            let app = makeApp()
            app.mode.selectedSegment = segment
            app.interval.stringValue = "10"
            app.mouse.setSelected(true, forSegment: 0)
            for _ in 0..<100 { app.toggle(); wait(0.003) }
            wait(0.1)
            check(!app.running && held().isEmpty, "100 rapid on/off toggles in \(name) mode leave nothing stuck")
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
        if !ok {
            failures += 1
            // On GitHub, also list the failure on the run's summary page, so nobody has to dig through logs.
            if ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" { print("::error title=Test failed::\(what)") }
        }
    }

    /// Checks an input was tapped repeatedly and let go before every next tap.
    static func checkTaps(_ input: String, atLeast minimum: Int) {
        let events = sent.filter { $0.input == input }
        let taps = events.filter(\.down).count
        check(taps >= minimum, "\(input) is tapped repeatedly (\(taps) taps)")
        check(zip(events, events.dropFirst()).allSatisfy { !($0.down && $1.down) }, "\(input) is let go before every next tap")
    }

    /// A fresh AutoKey that records events instead of sending them, with permission granted.
    static func makeApp() -> AutoKey {
        sent = []
        let app = AutoKey()
        app.isTrusted = { true }
        app.isSelfInFront = { false }
        app.sendEvent = { event, pid in
            let isKey = event.type == .keyDown || event.type == .keyUp
            let downTypes: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            let input = isKey ? "key \(event.getIntegerValueField(.keyboardEventKeycode))"
                              : "mouse \(event.getIntegerValueField(.mouseEventButtonNumber))"
            Tests.sent.append(Sent(input: input, down: downTypes.contains(event.type),
                                   isRepeat: isKey && event.getIntegerValueField(.keyboardEventAutorepeat) == 1, pid: pid))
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

    /// Inputs that are still down after replaying every captured event.
    static func held() -> Set<String> {
        var held = Set<String>()
        for event in sent { if event.down { held.insert(event.input) } else { held.remove(event.input) } }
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
