// Fast accessibility reader for the GUI walks (AppleScript's `entire contents` takes minutes on a full case screen).
// Built by scripts/gui-walk/lib.sh with swiftc on first use. Walks the app's windows (and their sheets) through the
// AX API directly.
//   axq dump              → role|title|description|value|identifier, one element per line
//   axq click <id>        → presses the element with that accessibility identifier ("clicked" / "not found")
//   axq focus <id>        → focuses it ("focused" / "not found")
//   axq press <label> [n] → presses the n-th (default 1st) button / menu button / checkbox / link whose title or
//                           description is exactly <label>, or the element with that identifier
//   axq ctx <id|label> <item> → opens the element's context menu (AXShowMenu) and presses the item with that title
//   axq menut <id|label> <item> [n] → like `menu`, the (n-th) menu button / pop-up found by its identifier, title,
//                           description or shown value
//   axq mouse <id|label> [right] → a real mouse click at the element's centre (rows, canvas items)
//   axq frame <id|label>  → x,y,w,h of the element
//   axq items             → the titles of every menu item open now (a context menu, a pop-up)
//   axq moveto <x> <y>    → moves the pointer there and leaves it (a hover: the case map's card shows after its dwell)
//   axq drag <x1> <y1> <x2> <y2> → presses at the first point, drags in steps to the second and lets go (the map's link handle)
import AppKit
import ApplicationServices

let bundleID = "ecosanskritiinnovation.Kalsmritikosh"
guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { print("no app"); exit(2) }
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root, 5)

func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
func str(_ e: AXUIElement, _ name: String) -> String {
    guard let v = attr(e, name) else { return "" }
    if let s = v as? String { return s.replacingOccurrences(of: "\n", with: " ") }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}
func children(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }

func walk(_ e: AXUIElement, depth: Int = 0, _ visit: (AXUIElement) -> Bool) -> Bool {
    if visit(e) { return true }
    guard depth < 60 else { return false }
    for c in children(e) where walk(c, depth: depth + 1, visit) { return true }
    return false
}
let windows = (attr(root, kAXWindowsAttribute) as? [AXUIElement]) ?? []
let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "dump" {
case "dump":
    // axq dump sheet → only what the windows' sheets hold (an answer sheet, without the case behind it)
    var roots = windows
    if args.count > 2 && args[2] == "sheet" {
        roots = []
        for w in windows { _ = walk(w) { e in if str(e, kAXRoleAttribute) == "AXSheet" { roots.append(e) }; return false } }
    }
    for w in roots {
        _ = walk(w) { e in
            var line = [str(e, kAXRoleAttribute), str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute),
                        str(e, kAXValueAttribute), str(e, kAXIdentifierAttribute)]
            // a text field's placeholder, as a sixth field (only when it has one)
            let ph = str(e, kAXPlaceholderValueAttribute)
            if !ph.isEmpty { line.append(ph) }
            if !(line[1] + line[2] + line[3] + line[4] + ph).isEmpty { print(line.joined(separator: "|")) }
            return false
        }
    }
case "click", "focus", "menu", "segment":
    guard args.count > 2 else { exit(2) }
    let id = args[2]
    var found: AXUIElement?
    for w in windows where found == nil {
        _ = walk(w) { e in
            if str(e, kAXIdentifierAttribute) == id { found = e; return true }
            return false
        }
    }
    guard let e = found else { print("not found"); exit(1) }
    switch args[1] {
    case "focus":
        AXUIElementSetAttributeValue(e, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        print("focused")
    case "menu":
        // axq menu <id> <item title>: open the pop-up / menu button, press the item with that title
        guard args.count > 3 else { exit(2) }
        AXUIElementPerformAction(e, kAXPressAction as CFString)
        var item: AXUIElement?
        for _ in 0..<20 where item == nil {
            usleep(150_000)
            _ = walk(e) { m in
                if str(m, kAXRoleAttribute) == "AXMenuItem" && str(m, kAXTitleAttribute) == args[3] { item = m; return true }
                return false
            }
        }
        guard let item else {
            var names: [String] = []
            _ = walk(e) { m in if str(m, kAXRoleAttribute) == "AXMenuItem" { names.append(str(m, kAXTitleAttribute)) }; return false }
            AXUIElementPerformAction(e, kAXCancelAction as CFString)
            print("no item: " + names.joined(separator: " / ")); exit(1)
        }
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        print("chosen")
    case "segment":
        // axq segment <id> <text>: press the radio button (segment) whose title or description contains the text
        guard args.count > 3 else { exit(2) }
        var seg: AXUIElement?
        _ = walk(e) { r in
            if str(r, kAXRoleAttribute) == "AXRadioButton" && (str(r, kAXTitleAttribute) + " " + str(r, kAXDescriptionAttribute)).contains(args[3]) { seg = r; return true }
            return false
        }
        guard let seg else { print("no segment"); exit(1) }
        AXUIElementPerformAction(seg, kAXPressAction as CFString)
        print("clicked")
    default:
        AXUIElementPerformAction(e, kAXPressAction as CFString)
        print("clicked")
    }
case "press", "ctx", "menut", "mouse", "frame", "field":
    // axq field <id|placeholder|label> [n] → focuses the n-th text field with that placeholder / title / description
    guard args.count > 2 else { exit(2) }
    let key = args[2]
    let nth = ((args[1] == "press" || args[1] == "field") && args.count > 3) ? (Int(args[3]) ?? 1)
        : (args[1] == "menut" && args.count > 4) ? (Int(args[4]) ?? 1) : 1
    let controls: Set<String> = ["AXButton", "AXMenuButton", "AXCheckBox", "AXLink", "AXPopUpButton", "AXRadioButton"]
    let anyRole: Set<String> = controls.union(["AXCell", "AXRow", "AXStaticText", "AXGroup", "AXImage", "AXTextField", "AXTextArea"])
    let roles = args[1] == "field" ? ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
        : (args[1] == "press" || args[1] == "menut") ? controls : anyRole
    var seen = 0
    var found: AXUIElement?
    // an identifier first, then an exact title / description (a text's value) on an element of the wanted roles
    for w in windows where found == nil {
        _ = walk(w) { e in if str(e, kAXIdentifierAttribute) == key { found = e; return true }; return false }
    }
    if found == nil {
        for w in windows where found == nil {
            _ = walk(w) { e in
                let role = str(e, kAXRoleAttribute)
                guard roles.contains(role) else { return false }
                if str(e, kAXTitleAttribute) == key || str(e, kAXDescriptionAttribute) == key
                    || ((role == "AXStaticText" || role == "AXPopUpButton") && str(e, kAXValueAttribute) == key)
                    || (args[1] == "field" && str(e, kAXPlaceholderValueAttribute) == key) {
                    seen += 1
                    if seen == nth { found = e; return true }
                }
                return false
            }
        }
    }
    guard let e = found else { print("not found"); exit(1) }
    func frame(_ e: AXUIElement) -> CGRect {
        var p = CGPoint.zero, sz = CGSize.zero
        if let v = attr(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
        if let v = attr(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &sz) }
        return CGRect(origin: p, size: sz)
    }
    func openMenuItem(_ title: String) -> AXUIElement? {
        var item: AXUIElement?
        for _ in 0..<20 where item == nil {
            usleep(150_000)
            _ = walk(root) { m in
                if str(m, kAXRoleAttribute) == "AXMenuItem" && str(m, kAXTitleAttribute) == title { item = m; return true }
                return false
            }
        }
        return item
    }
    func click(_ p: CGPoint, right: Bool) {
        let (dn, up, b): (CGEventType, CGEventType, CGMouseButton) = right ? (.rightMouseDown, .rightMouseUp, .right) : (.leftMouseDown, .leftMouseUp, .left)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        usleep(100_000)
        CGEvent(mouseEventSource: nil, mouseType: dn, mouseCursorPosition: p, mouseButton: b)?.post(tap: .cghidEventTap)
        usleep(60_000)
        CGEvent(mouseEventSource: nil, mouseType: up, mouseCursorPosition: p, mouseButton: b)?.post(tap: .cghidEventTap)
    }
    switch args[1] {
    case "field":
        AXUIElementSetAttributeValue(e, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        print("focused")
    case "frame":
        let f = frame(e); print("\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))")
    case "mouse":
        // off screen (a lazy list, a long answer scrolled under a header): scroll it into view first
        if AXUIElementPerformAction(e, "AXScrollToVisible" as CFString) == .success { usleep(600_000) }
        let f = frame(e)
        click(CGPoint(x: f.midX, y: f.midY), right: args.count > 3 && args[3] == "right")
        print("clicked")
    case "ctx":
        guard args.count > 3 else { exit(2) }
        if AXUIElementPerformAction(e, kAXShowMenuAction as CFString) != .success {
            let f = frame(e); click(CGPoint(x: f.midX, y: f.midY), right: true)
        }
        guard let item = openMenuItem(args[3]) else {
            var names: [String] = []
            _ = walk(root) { m in if str(m, kAXRoleAttribute) == "AXMenuItem" && !str(m, kAXTitleAttribute).isEmpty { names.append(str(m, kAXTitleAttribute)) }; return false }
            print("no item: " + names.suffix(30).joined(separator: " / ")); exit(1)
        }
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        print("chosen")
    case "menut":
        guard args.count > 3 else { exit(2) }
        AXUIElementPerformAction(e, kAXPressAction as CFString)
        var inMenu: AXUIElement?
        for _ in 0..<20 where inMenu == nil {
            usleep(150_000)
            _ = walk(e) { m in
                if str(m, kAXRoleAttribute) == "AXMenuItem" && str(m, kAXTitleAttribute) == args[3] { inMenu = m; return true }
                return false
            }
        }
        guard let item = inMenu ?? openMenuItem(args[3]) else {
            var names: [String] = []
            _ = walk(e) { m in if str(m, kAXRoleAttribute) == "AXMenuItem" { names.append(str(m, kAXTitleAttribute)) }; return false }
            AXUIElementPerformAction(e, kAXCancelAction as CFString); print("no item: " + names.joined(separator: " / ")); exit(1)
        }
        AXUIElementPerformAction(item, kAXPressAction as CFString)
        print("chosen")
    default:
        AXUIElementPerformAction(e, kAXPressAction as CFString)
        print("clicked")
    }
case "pick":
    // axq pick <title> → presses the open menu's item with that title (after `press` opened a pop-up)
    guard args.count > 2 else { exit(2) }
    var item: AXUIElement?
    for _ in 0..<20 where item == nil {
        usleep(150_000)
        _ = walk(root) { m in
            if str(m, kAXRoleAttribute) == "AXMenuItem" && str(m, kAXTitleAttribute) == args[2] { item = m; return true }
            return false
        }
    }
    guard let item else { print("no item"); exit(1) }
    AXUIElementPerformAction(item, kAXPressAction as CFString)
    print("chosen")
case "clickat":
    // axq clickat <x> <y> → a real mouse click at that screen point (e.g. a panel's title bar, to make it key)
    guard args.count > 3, let x = Double(args[2]), let y = Double(args[3]) else { exit(2) }
    let p = CGPoint(x: x, y: y)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(100_000)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(60_000)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    print("clicked")
case "moveto":
    guard args.count > 3, let x = Double(args[2]), let y = Double(args[3]) else { exit(2) }
    let p = CGPoint(x: x, y: y)
    // Two moves a little apart, so the view sees the pointer arrive and rest.
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x - 6, y: y - 6), mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(120_000)
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    print("moved")
case "drag":
    guard args.count > 5, let x1 = Double(args[2]), let y1 = Double(args[3]), let x2 = Double(args[4]), let y2 = Double(args[5]) else { exit(2) }
    let a = CGPoint(x: x1, y: y1), b = CGPoint(x: x2, y: y2)
    // One source for the whole gesture, a click count of 1 on every event and the movement in each dragged event: AppKit then
    // treats it as one press-drag-release of the left button (2026-12-12; bare events reached the map in 2 of 9 runs).
    let src = CGEventSource(stateID: .hidSystemState)
    func post(_ type: CGEventType, _ p: CGPoint, from last: CGPoint? = nil) {
        guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
        if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: 1) }
        if let last {
            e.setIntegerValueField(.mouseEventDeltaX, value: Int64((p.x - last.x).rounded()))
            e.setIntegerValueField(.mouseEventDeltaY, value: Int64((p.y - last.y).rounded()))
        }
        e.post(tap: .cghidEventTap)
    }
    post(.mouseMoved, a)
    usleep(300_000)
    post(.leftMouseDown, a)
    usleep(150_000)
    var last = a
    for k in 1...20 {
        let t = Double(k) / 20
        let q = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        post(.leftMouseDragged, q, from: last)
        last = q
        usleep(30_000)
    }
    usleep(150_000)
    post(.leftMouseUp, b)
    print("dragged")
case "rightclickat":
    // axq rightclickat <x> <y> → a real secondary click at that screen point (the 3D map's record menu)
    guard args.count > 3, let x = Double(args[2]), let y = Double(args[3]) else { exit(2) }
    let p = CGPoint(x: x, y: y)
    let src = CGEventSource(stateID: .hidSystemState)
    CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .right)?.post(tap: .cghidEventTap)
    usleep(150_000)
    for t in [CGEventType.rightMouseDown, .rightMouseUp] {
        let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .right)
        e?.setIntegerValueField(.mouseEventClickState, value: 1)
        e?.post(tap: .cghidEventTap)
        usleep(80_000)
    }
    print("clicked")
case "holddrag":
    // axq holddrag <x1> <y1> <x2> <y2> [holdMs] → press, stay still for holdMs (default 800), then drag and release: the 3D
    // map's pick-up-and-carry (owner 2026-12-17). With x2 = x1 and y2 = y1 it is a long press released in place.
    guard args.count > 5, let x1 = Double(args[2]), let y1 = Double(args[3]), let x2 = Double(args[4]), let y2 = Double(args[5]) else { exit(2) }
    let hold = args.count > 6 ? (UInt32(args[6]) ?? 800) : 800
    let a = CGPoint(x: x1, y: y1), b = CGPoint(x: x2, y: y2)
    let src = CGEventSource(stateID: .hidSystemState)
    func post(_ type: CGEventType, _ p: CGPoint, from last: CGPoint? = nil) {
        guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: p, mouseButton: .left) else { return }
        if type != .mouseMoved { e.setIntegerValueField(.mouseEventClickState, value: 1) }
        if let last {
            e.setIntegerValueField(.mouseEventDeltaX, value: Int64((p.x - last.x).rounded()))
            e.setIntegerValueField(.mouseEventDeltaY, value: Int64((p.y - last.y).rounded()))
        }
        e.post(tap: .cghidEventTap)
    }
    post(.mouseMoved, a)
    usleep(300_000)
    post(.leftMouseDown, a)
    usleep(hold * 1000)
    var last = a
    if a != b {
        for k in 1...24 {
            let t = Double(k) / 24
            let q = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            post(.leftMouseDragged, q, from: last)
            last = q
            usleep(35_000)
        }
        usleep(250_000)
    }
    post(.leftMouseUp, b)
    print("dragged")
case "setval", "value":
    // axq setval <id|label> <number> → sets a slider's value through accessibility (the 3D map's Depth slider);
    // axq value <id|label>           → prints the slider's value
    guard args.count > 2 else { exit(2) }
    var slider: AXUIElement?
    for w in windows where slider == nil {
        _ = walk(w) { e in
            guard str(e, kAXRoleAttribute) == "AXSlider" else { return false }
            if str(e, kAXIdentifierAttribute) == args[2] || str(e, kAXTitleAttribute) == args[2] || str(e, kAXDescriptionAttribute) == args[2] {
                slider = e; return true
            }
            return false
        }
    }
    guard let slider else { print("not found"); exit(1) }
    if args[1] == "setval" {
        guard args.count > 3, let v = Double(args[3]) else { exit(2) }
        let r = AXUIElementSetAttributeValue(slider, kAXValueAttribute as CFString, NSNumber(value: v))
        print(r == .success ? "set" : "refused \(r.rawValue)")
    } else {
        print(str(slider, kAXValueAttribute))
    }
case "items":
    _ = walk(root) { m in if str(m, kAXRoleAttribute) == "AXMenuItem" && !str(m, kAXTitleAttribute).isEmpty { print(str(m, kAXTitleAttribute)) }; return false }
default:
    exit(2)
}
