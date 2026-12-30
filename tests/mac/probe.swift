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
func press(_ key: CGKeyCode, _ flags: CGEventFlags) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }
}
func mouse(_ type: CGEventType, _ p: CGPoint) {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap)
    usleep(12_000)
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

switch cmd {
case "trusted":
    print(AXIsProcessTrusted())
case "screen":
    let s = NSScreen.screens[0], v = s.visibleFrame
    print("\(Int(v.minX)),\(Int(s.frame.height - v.maxY)),\(Int(v.width)),\(Int(v.height))")
case "frame":
    print(show(windowBounds(args[2])))
case "reset": // reset OWNER X Y W H: bring the app forward and put its window there
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == args[2] }) else { print("none"); exit(1) }
    app.activate()
    let el = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(el, 2)
    var win: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, kAXMainWindowAttribute as CFString, &win) == .success, let win else { print("no window"); exit(1) }
    var p = CGPoint(x: Double(args[3])!, y: Double(args[4])!), z = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    AXUIElementSetAttributeValue(win as! AXUIElement, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
    AXUIElementSetAttributeValue(win as! AXUIElement, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &z)!)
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
case "drag": // drag OWNER X Y: by the title bar
    guard let b = windowBounds(args[2]) else { print("none"); exit(1) }
    let from = CGPoint(x: b.midX + 60, y: b.minY + 10), to = CGPoint(x: Double(args[3])!, y: Double(args[4])!)
    mouse(.mouseMoved, from)
    mouse(.leftMouseDown, from)
    for i in 1...40 { let t = Double(i) / 40; mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)) }
    usleep(400_000)
    mouse(.leftMouseDragged, to)
    usleep(300_000)
    mouse(.leftMouseUp, to)
    usleep(1_000_000)
    print(show(windowBounds(args[2])))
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
