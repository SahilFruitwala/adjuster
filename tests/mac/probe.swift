// Drives a window manager the way a person does, with key presses and mouse drags, and watches what
// happens to a real window. Knows nothing about which app is running, so it can test any of them.
import AppKit
import ApplicationServices

let args = CommandLine.arguments
let cmd = args.count > 1 ? args[1] : ""

func windowBounds(_ owner: String) -> CGRect? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where w[kCGWindowOwnerName as String] as? String == owner && w[kCGWindowLayer as String] as? Int == 0 {
        if let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.height > 100 { return r }
    }
    return nil
}
func show(_ r: CGRect?) -> String { r.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" } ?? "none" }

let source = CGEventSource(stateID: .hidSystemState)
func press(_ key: CGKeyCode, _ modifiers: CGEventFlags) {
    // A real keyboard marks arrow keys this way, and macOS won't match the shortcut without it.
    let flags = (123...126).contains(key) ? modifiers.union([.maskNumericPad, .maskSecondaryFn]) : modifiers
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }
}
var pointer = CGPoint.zero
func mouse(_ type: CGEventType, _ p: CGPoint) {
    let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!
    e.setIntegerValueField(.mouseEventClickState, value: 1)
    e.setIntegerValueField(.mouseEventDeltaX, value: Int64(p.x - pointer.x))
    e.setIntegerValueField(.mouseEventDeltaY, value: Int64(p.y - pointer.y))
    pointer = p
    e.post(tap: .cghidEventTap)
    usleep(12_000)
}
/// Every window over `p`, front to back.
func under(_ p: CGPoint) -> String {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { w -> String? in
        guard let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.contains(p) else { return nil }
        return "\(w[kCGWindowOwnerName as String] ?? "?")@\(w[kCGWindowLayer as String] ?? "?")[\(show(r))]"
    }.joined(separator: " ")
}
/// Milliseconds until the window differs from `old`, then until it stops moving.
func settle(_ owner: String, from old: CGRect, since t0: UInt64) -> (first: Double, last: CGRect)? {
    var first: Double?
    var last = old
    var lastChange = DispatchTime.now().uptimeNanoseconds
    while DispatchTime.now().uptimeNanoseconds - t0 < 3_000_000_000 {
        let now = DispatchTime.now().uptimeNanoseconds
        if let b = windowBounds(owner), b != last {
            if first == nil { first = Double(now - t0) / 1e6 }
            last = b
            lastChange = now
        }
        if first != nil && now - lastChange > 250_000_000 { return (first!, last) }
        usleep(500)
    }
    return nil
}

func mainWindow(_ owner: String) -> AXUIElement? {
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == owner }) else { return nil }
    app.activate()
    let el = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(el, 2)
    var win: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, kAXMainWindowAttribute as CFString, &win) == .success, let win else { return nil }
    return (win as! AXUIElement)
}
func position(_ win: AXUIElement) -> CGPoint {
    var v: CFTypeRef?
    var p = CGPoint.zero
    if AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    return p
}
func move(_ win: AXUIElement, _ to: CGPoint) {
    var p = to
    AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
}

/// The first control of an app's windows with this label or title.
func control(_ owner: String, _ name: String) -> AXUIElement? {
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == owner }) else { return nil }
    let el = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(el, 2)
    var queue = (attribute(el, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    while !queue.isEmpty {
        let e = queue.removeFirst()
        if attribute(e, kAXDescriptionAttribute) as? String == name || attribute(e, kAXTitleAttribute) as? String == name { return e }
        queue += (attribute(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }
    return nil
}
func attribute(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}

switch cmd {
case "trusted":
    print(AXIsProcessTrusted())
case "screen":
    let s = NSScreen.screens[0], v = s.visibleFrame
    print("\(Int(v.minX)),\(Int(s.frame.height - v.maxY)),\(Int(v.width)),\(Int(v.height))")
case "frame":
    print(show(windowBounds(args[2])))
case "reset": // reset OWNER X Y W H: bring the app forward and put its window there
    guard let win = mainWindow(args[2]) else { print("no window"); exit(1) }
    var z = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    move(win, CGPoint(x: Double(args[3])!, y: Double(args[4])!))
    AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &z)!)
    usleep(500_000)
    print(show(windowBounds(args[2])))
case "press": // press OWNER KEYCODE [shift|cmd]
    guard let before = windowBounds(args[2]) else { print("none"); exit(1) }
    var flags: CGEventFlags = [.maskControl, .maskAlternate]
    if args.contains("shift") { flags.insert(.maskShift) }
    if args.contains("cmd") { flags.insert(.maskCommand) }
    let t0 = DispatchTime.now().uptimeNanoseconds
    press(CGKeyCode(args[3])!, flags)
    print(show(settle(args[2], from: before, since: t0)?.last ?? before))
case "latency": // latency OWNER COUNT: alternate left and right halves
    var times: [Double] = []
    for i in 0..<Int(args[3])! {
        guard let before = windowBounds(args[2]) else { exit(1) }
        let t0 = DispatchTime.now().uptimeNanoseconds
        press(i % 2 == 0 ? 124 : 123, [.maskControl, .maskAlternate])
        if let r = settle(args[2], from: before, since: t0) { times.append(r.first) }
    }
    times.sort()
    if times.isEmpty { print("moved=0"); exit(1) }
    print(String(format: "moved=%d median_ms=%.1f p90_ms=%.1f", times.count, times[times.count / 2], times[times.count * 9 / 10]))
case "drag": // drag OWNER X Y SHOT: by the title bar
    // CI Macs don't start a real window drag for simulated events, so the probe moves the window
    // along with the pointer. The app under test sees the same mouse events and window moves.
    guard let b = windowBounds(args[2]), let win = mainWindow(args[2]) else { print("none"); exit(1) }
    let from = CGPoint(x: b.maxX - 60, y: b.minY + 12), to = CGPoint(x: Double(args[3])!, y: Double(args[4])!)
    mouse(.mouseMoved, from)
    usleep(300_000)
    FileHandle.standardError.write(Data("    grabbing \(from) over \(under(from))\n".utf8))
    mouse(.leftMouseDown, from)
    usleep(200_000)
    for i in 1...40 {
        let t = Double(i) / 40
        // Whole points: macOS rounds window positions, which would add up over the steps.
        let p = CGPoint(x: (from.x + (to.x - from.x) * t).rounded(), y: (from.y + (to.y - from.y) * t).rounded())
        // Relative to where it is now, as macOS does, so a move by the app under test sticks.
        let now = position(win)
        move(win, CGPoint(x: now.x + p.x - pointer.x, y: max(25, now.y + p.y - pointer.y)))
        mouse(.leftMouseDragged, p)
        usleep(20_000)
    }
    usleep(400_000)
    mouse(.leftMouseDragged, to)
    usleep(300_000)
    FileHandle.standardError.write(Data("    holding at \(to) over \(under(to))\n".utf8))
    let shot = Process()
    shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    shot.arguments = ["-x", args[5]]
    try? shot.run()
    shot.waitUntilExit()
    mouse(.leftMouseUp, to)
    usleep(1_000_000)
    print(show(windowBounds(args[2])))
case "click": // click OWNER LABEL
    guard let c = control(args[2], args[3]) else { print("no \(args[3])"); exit(1) }
    AXUIElementPerformAction(c, kAXPressAction as CFString)
    usleep(500_000)
case "title": // title OWNER LABEL
    print(control(args[2], args[3]).flatMap { attribute($0, kAXTitleAttribute) as? String } ?? "none")
case "key": // key KEYCODE [ctrl] [opt] [shift] [cmd]
    let names: [(String, CGEventFlags)] = [("ctrl", .maskControl), ("opt", .maskAlternate), ("shift", .maskShift), ("cmd", .maskCommand)]
    press(CGKeyCode(args[2])!, names.reduce(into: []) { if args.contains($1.0) { $0.insert($1.1) } })
    usleep(500_000)
case "taps": // taps PID: the event taps a process has
    var n: UInt32 = 0
    CGGetEventTapList(0, nil, &n)
    var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n))
    CGGetEventTapList(n, &list, &n)
    let mine = list.prefix(Int(n)).filter { $0.tappingProcess == pid_t(args[2])! }
    print(mine.isEmpty ? "none" : mine.map { "enabled=\($0.enabled) options=\($0.options.rawValue) mask=\($0.eventsOfInterest)" }.joined(separator: "; "))
case "wiggle": // wiggle SECONDS: drag over the desktop, for measuring CPU use
    let end = Date().addingTimeInterval(Double(args[2])!)
    mouse(.leftMouseDown, CGPoint(x: 400, y: 700))
    var i = 0.0
    while Date() < end { i += 0.1; mouse(.leftMouseDragged, CGPoint(x: 400 + 200 * sin(i), y: 650 + 100 * cos(i))) }
    mouse(.leftMouseUp, CGPoint(x: 400, y: 700))
default:
    print("usage: probe trusted|screen|frame|press|latency|drag|wiggle ...")
    exit(2)
}
