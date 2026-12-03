// ODE BAR 🐰✨ — Claude Code on the MacBook Touch Bar.
// https://github.com/TracySteel/ode-bar
// Reads the little state files the hook writes (~/.ode-bar/sessions/*.json)
// and draws a hopping pixel bunny + a shimmering status verb on the Touch Bar.

import AppKit

// MARK: - Session state (written by hooks/ode-bar-hook.sh)

struct Session {
    var id: String
    var state: String          // idle | working | needs | done
    var tool: String?
    var tools: Int
    var message: String?
    var cwd: String?
    var ts: Double
    var turnStart: Double?
    var doneAt: Double?

    var project: String {
        guard let cwd = cwd, !cwd.isEmpty else { return "" }
        return (cwd as NSString).lastPathComponent
    }
}

final class SessionStore {
    let dir = (NSHomeDirectory() as NSString).appendingPathComponent(".ode-bar/sessions")

    func load() -> [Session] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: dir) else { return [] }
        let now = Date().timeIntervalSince1970
        var out: [Session] = []
        for f in files where f.hasSuffix(".json") {
            let path = (dir as NSString).appendingPathComponent(f)
            guard let data = fm.contents(atPath: path),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let ts = (obj["ts"] as? NSNumber)?.doubleValue ?? 0
            // Forget sessions that have been silent for half a day (crashed / closed without SessionEnd).
            if now - ts > 12 * 3600 { try? fm.removeItem(atPath: path); continue }
            out.append(Session(
                id: obj["session"] as? String ?? f,
                state: obj["state"] as? String ?? "idle",
                tool: obj["tool"] as? String,
                tools: (obj["tools"] as? NSNumber)?.intValue ?? 0,
                message: obj["message"] as? String,
                cwd: obj["cwd"] as? String,
                ts: ts,
                turnStart: (obj["turn_start"] as? NSNumber)?.doubleValue,
                doneAt: (obj["done_at"] as? NSNumber)?.doubleValue))
        }
        return out
    }

    /// The session most worth showing: needs-you beats working beats just-done beats idle; newest wins ties.
    static func pick(_ sessions: [Session]) -> Session? {
        func rank(_ s: Session) -> Int {
            switch s.state {
            case "needs": return 3
            case "working": return 2
            case "done": return 1
            default: return 0
            }
        }
        return sessions.max { a, b in
            rank(a) != rank(b) ? rank(a) < rank(b) : a.ts < b.ts
        }
    }
}

// MARK: - Words

enum Words {
    private static let file: [String: [String]] = {
        guard let url = Bundle.main.url(forResource: "verbs", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: [String]] else {
            return ["featured": ["Shimmering"], "words": ["Hopping", "Noodling", "Pondering"]]
        }
        return obj
    }()

    /// The favourite words (Shimmering, Hopping, ...). They show up more often, and photo mode shows each one.
    static let featured: [String] = file["featured"] ?? ["Shimmering"]

    static let all: [String] = {
        // Give the featured words a bit of extra weight so they show up often.
        return (file["words"] ?? []) + featured + featured + featured
    }()

    static func random(excluding old: String? = nil) -> String {
        var w = all.randomElement() ?? "Shimmering"
        if w == old, all.count > 1 { w = all.randomElement() ?? w }
        return w
    }

    static func toolLabel(_ tool: String?) -> String? {
        guard let t = tool, !t.isEmpty else { return nil }
        switch t {
        case "Read": return "Reading files"
        case "Edit", "Write", "MultiEdit", "NotebookEdit": return "Editing files"
        case "Bash": return "Running commands"
        case "Grep", "Glob", "LS": return "Searching"
        case "WebFetch", "WebSearch": return "Browsing the web"
        case "Agent", "Task": return "Herding subagents"
        case "TodoWrite", "TaskCreate", "TaskUpdate": return "Planning"
        case "Skill": return "Reading a skill"
        case "Compact": return "Compacting memories"
        case "AskUserQuestion": return "Asking you something"
        case "ExitPlanMode": return "Showing you the plan"
        default:
            if t.hasPrefix("mcp__") {
                let parts = t.split(separator: "_", omittingEmptySubsequences: true)
                if parts.count >= 2 { return "Using \(parts[1])" }
            }
            if t.contains("update_plan") { return "Planning" }
            return "Using \(t)"
        }
    }

    static func duration(_ s: Double) -> String {
        let s = max(0, Int(s))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}

// MARK: - Colours (shimmer palette)

enum Palette {
    static let pink   = NSColor(srgbRed: 1.00, green: 0.66, blue: 0.82, alpha: 1)
    static let blue   = NSColor(srgbRed: 0.62, green: 0.86, blue: 1.00, alpha: 1)   // 🩵
    static let yellow = NSColor(srgbRed: 1.00, green: 0.86, blue: 0.42, alpha: 1)   // 💛
    static let mint   = NSColor(srgbRed: 0.62, green: 1.00, blue: 0.82, alpha: 1)
    static let lilac  = NSColor(srgbRed: 0.80, green: 0.70, blue: 1.00, alpha: 1)
    static let dim    = NSColor(white: 0.62, alpha: 1)
    static let faint  = NSColor(white: 0.42, alpha: 1)
    static let ink    = NSColor(srgbRed: 0.16, green: 0.10, blue: 0.22, alpha: 1)

    static func mix(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
        let a = a.usingColorSpace(.sRGB)!, b = b.usingColorSpace(.sRGB)!
        let t = min(1, max(0, t))
        return NSColor(srgbRed: a.redComponent + (b.redComponent - a.redComponent) * t,
                       green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
                       blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t,
                       alpha: 1)
    }

    /// Slow drift through the shimmer colours, used for the bunny's glow.
    static func drift(_ t: Double) -> NSColor {
        let cols = [pink, blue, yellow, lilac]
        let x = (t * 0.25).truncatingRemainder(dividingBy: Double(cols.count))
        let i = Int(x), f = CGFloat(x - Double(i))
        return mix(cols[i], cols[(i + 1) % cols.count], f)
    }
}

// MARK: - The bunny (an original little pixel sprite)

enum Bunny {
    // W body, P pink (ears, cheeks, nose), E eye, . empty
    static let sprite = [
        "..W.....W..",
        ".WPW...WPW.",
        ".WPW...WPW.",
        ".WPW...WPW.",
        "..WWWWWWW..",
        ".WWWWWWWWW.",
        ".WWEWWWEWW.",
        ".WPWWPWWPW.",
        "..WWWWWWW..",
        ".WWWWWWWWW.",
        ".WWWWWWWWW.",
        "..WW...WW..",
    ]

    /// Draw with the top-left of the sprite at `origin` (flipped coordinates).
    static func draw(at origin: CGPoint, px: CGFloat, body: NSColor, blink: Bool, earFlop: Bool) {
        for (row, line) in sprite.enumerated() {
            for (col, ch) in line.enumerated() {
                var c: NSColor?
                switch ch {
                case "W": c = body
                case "P": c = Palette.pink
                case "E": c = blink ? body : Palette.ink
                default: c = nil
                }
                guard let colour = c else { continue }
                var x = CGFloat(col), y = CGFloat(row)
                // Right ear flops sideways one pixel at the tip while hopping.
                if earFlop && row <= 1 && col >= 7 { x += 1; y += 0.5 }
                colour.setFill()
                NSRect(x: origin.x + x * px, y: origin.y + y * px, width: px, height: px).fill()
            }
        }
    }

    static let width = CGFloat(sprite[0].count)
    static let height = CGFloat(sprite.count)
}

// MARK: - The Touch Bar view

final class OdeView: NSView {
    var session: Session?
    var otherActive = 0
    /// Photo mode pins the verb instead of picking a random one.
    var forcedVerb: String?
    private var verb = Words.random()
    private var verbSince = Date().timeIntervalSince1970
    private var lastState = ""
    private var sparkles: [(x: CGFloat, y: CGFloat, born: Double)] = []

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 900, height: 30) }

    private let verbFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 15, weight: .semibold)
        if let d = base.fontDescriptor.withDesign(.rounded) { return NSFont(descriptor: d, size: 15) ?? base }
        return base
    }()
    private let detailFont = NSFont.systemFont(ofSize: 13, weight: .regular)
    private let smallFont = NSFont.systemFont(ofSize: 11, weight: .medium)

    func update(session: Session?, otherActive: Int) {
        let newState = session?.state ?? "idle"
        let now = Date().timeIntervalSince1970
        if newState == "working" && lastState != "working" { pickVerb(now) }
        if newState == "done" && lastState != "done" { burst(now) }
        lastState = newState
        self.session = session
        self.otherActive = otherActive
    }

    private func pickVerb(_ now: Double) {
        verb = Words.random(excluding: verb)
        verbSince = now
    }

    private func burst(_ now: Double) {
        for _ in 0..<10 {
            sparkles.append((x: CGFloat.random(in: 2...40), y: CGFloat.random(in: 2...28), born: now + Double.random(in: 0...0.6)))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()

        let now = Date().timeIntervalSince1970
        let s = session
        var state = s?.state ?? "idle"
        // A finished turn stays "Done" for a while, then quietly becomes "Ready" again.
        if state == "done", let d = s?.doneAt, now - d > 45 { state = "idle" }
        // A turn that's been "working" with no hook for ages probably got interrupted (Esc).
        if state == "working", let ts = s?.ts, now - ts > 600 { state = "idle" }

        if state == "working" && now - verbSince > 9 { pickVerb(now) }

        // --- bunny ---
        let px: CGFloat = 2.0
        let bunnyH = Bunny.height * px
        var hop: CGFloat = 0
        var earFlop = false
        switch state {
        case "working":
            let p = (now * 2.6).truncatingRemainder(dividingBy: 1)
            hop = CGFloat(max(0, sin(p * .pi))) * 3.5
            earFlop = p > 0.25 && p < 0.75
        case "needs":
            hop = CGFloat(abs(sin(now * 7))) * 3
        default:
            hop = 0
        }
        let blink = (now.truncatingRemainder(dividingBy: 4.2)) < 0.14
        let baseY = (bounds.height - bunnyH) / 2 + 1.5
        let bodyCol: NSColor = state == "working"
            ? Palette.mix(.white, Palette.drift(now), 0.35)
            : (state == "needs" ? Palette.mix(.white, Palette.yellow, 0.45) : .white)

        // soft glow puddle under the bunny
        let glow = Palette.drift(now).withAlphaComponent(state == "idle" ? 0.12 : 0.28)
        glow.setFill()
        NSBezierPath(ovalIn: NSRect(x: 10, y: bounds.height - 5, width: 22, height: 4)).fill()

        Bunny.draw(at: CGPoint(x: 10, y: baseY - hop), px: px, body: bodyCol, blink: blink, earFlop: earFlop)

        // sparkles (done burst)
        sparkles.removeAll { now - $0.born > 1.4 }
        for sp in sparkles where now >= sp.born {
            let age = CGFloat(now - sp.born)
            let a = max(0, 1 - age / 1.4)
            let size: CGFloat = 1.5 + 2 * (1 - a)
            Palette.drift(now + Double(sp.x)).withAlphaComponent(a).setFill()
            NSRect(x: sp.x, y: sp.y - age * 6, width: size, height: size).fill()
        }

        // --- verb + detail ---
        var x: CGFloat = 46
        let mainText: NSAttributedString
        var detail = ""
        let elapsed = s?.turnStart.map { now - $0 }

        switch state {
        case "working":
            mainText = shimmer((forcedVerb ?? verb) + "…", t: now)
            var bits: [String] = []
            if let label = Words.toolLabel(s?.tool) { bits.append(label) }
            if let n = s?.tools, n > 0 { bits.append("\(n) \(n == 1 ? "step" : "steps")") }
            if let e = elapsed { bits.append(Words.duration(e)) }
            detail = bits.joined(separator: " · ")
        case "needs":
            let pulse = CGFloat(0.65 + 0.35 * sin(now * 5))
            mainText = NSAttributedString(string: "Needs you!", attributes: [
                .font: verbFont, .foregroundColor: Palette.yellow.withAlphaComponent(pulse)])
            detail = s?.message ?? Words.toolLabel(s?.tool) ?? "Waiting on you"
        case "done":
            mainText = NSAttributedString(string: "Done ✨", attributes: [
                .font: verbFont, .foregroundColor: Palette.mint])
            var bits: [String] = []
            if let e = s?.turnStart.flatMap({ start in s?.doneAt.map { $0 - start } }) { bits.append("in \(Words.duration(e))") }
            if let n = s?.tools, n > 0 { bits.append("\(n) \(n == 1 ? "step" : "steps")") }
            detail = bits.joined(separator: " · ")
        default:
            mainText = NSAttributedString(string: "Ready", attributes: [
                .font: verbFont, .foregroundColor: NSColor(white: 0.92, alpha: 1)])
            detail = s == nil ? "Ode is napping · start Claude Code" : "Waiting for your prompt"
        }

        let mainSize = mainText.size()
        mainText.draw(at: NSPoint(x: x, y: (bounds.height - mainSize.height) / 2))
        x += mainSize.width + 16

        // right side: project name (+ other busy sessions)
        var right = s?.project ?? ""
        if otherActive > 0 { right += right.isEmpty ? "+\(otherActive)" : "  +\(otherActive)" }
        var rightWidth: CGFloat = 0
        if !right.isEmpty {
            let r = NSAttributedString(string: right, attributes: [.font: smallFont, .foregroundColor: Palette.faint])
            let rs = r.size()
            rightWidth = rs.width + 14
            r.draw(at: NSPoint(x: bounds.width - rs.width - 8, y: (bounds.height - rs.height) / 2))
        }

        if !detail.isEmpty {
            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byTruncatingTail
            let d = NSAttributedString(string: detail, attributes: [
                .font: detailFont, .foregroundColor: Palette.dim, .paragraphStyle: para])
            let h = d.size().height
            let w = max(0, bounds.width - x - rightWidth - 6)
            d.draw(with: NSRect(x: x, y: (bounds.height - h) / 2, width: w, height: h),
                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    /// Claude-Code-style glimmer: a bright band sweeps across the letters.
    private func shimmer(_ text: String, t: Double) -> NSAttributedString {
        let chars = Array(text)
        let out = NSMutableAttributedString()
        let span = Double(chars.count + 8)
        let pos = (t * 11).truncatingRemainder(dividingBy: span) - 4
        let base = Palette.mix(Palette.pink, Palette.drift(t), 0.4)
        for (i, ch) in chars.enumerated() {
            let d = abs(Double(i) - pos)
            let k = CGFloat(max(0, 1 - d / 3.0))
            out.append(NSAttributedString(string: String(ch), attributes: [
                .font: verbFont, .foregroundColor: Palette.mix(base, .white, k)]))
        }
        return out
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate {
    let store = SessionStore()
    let view = OdeView()
    var touchBar: NSTouchBar!
    var trayItem: NSCustomTouchBarItem!
    var trayButton: NSButton!
    var statusItem: NSStatusItem!
    var tick: Timer?
    var lastState = ""

    static let statusID = NSTouchBarItem.Identifier("com.odebar.status")
    static let trayID = NSTouchBarItem.Identifier("com.odebar.tray")

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? FileManager.default.createDirectory(atPath: store.dir, withIntermediateDirectories: true)

        touchBar = NSTouchBar()
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [Self.statusID]

        // Little button in the Control Strip that brings the bar back after you close it.
        trayButton = NSButton(title: "🐰", target: self, action: #selector(showBar))
        trayButton.bezelColor = .black
        trayItem = NSCustomTouchBarItem(identifier: Self.trayID)
        trayItem.view = trayButton
        NSTouchBarItem.addSystemTrayItem(trayItem)
        DFRElementSetControlStripPresenceForIdentifier(Self.trayID, true)
        DFRSystemModalShowsCloseBoxWhenFrontMost(true)

        setUpMenuBar()
        if CommandLine.arguments.contains("--photo") { togglePhotoMode() }
        refresh()
        showBar()

        tick = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.frame() }
        RunLoop.main.add(tick!, forMode: .common)
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard identifier == Self.statusID else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        view.translatesAutoresizingMaskIntoConstraints = false
        let wide = view.widthAnchor.constraint(equalToConstant: 860)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([view.widthAnchor.constraint(greaterThanOrEqualToConstant: 420), wide])
        item.view = view
        return item
    }

    @objc func showBar() {
        NSTouchBar.presentSystemModalTouchBar(touchBar, systemTrayItemIdentifier: Self.trayID)
    }

    @objc func hideBar() {
        NSTouchBar.minimizeSystemModalTouchBar(touchBar)
    }

    private var frameCount = 0
    private func frame() {
        frameCount += 1
        if frameCount % 12 == 0 { refresh() }   // re-read state ~2.5x a second
        view.needsDisplay = true
    }

    // MARK: Photo mode 📸 — steps through every state so they can all be photographed.

    struct PhotoStep { let state: String; let verb: String?; let tool: String?; let message: String?; let secs: Double }

    static let photoSteps: [PhotoStep] = {
        var steps = [PhotoStep(state: "idle", verb: nil, tool: nil, message: nil, secs: 6)]
        let tools = ["Edit", "Read", "Bash", "mcp__github__search_code", "Grep", "Agent", "WebSearch"]
        for (i, word) in Words.featured.enumerated() {
            steps.append(PhotoStep(state: "working", verb: word, tool: tools[i % tools.count], message: nil, secs: 6))
        }
        steps.append(PhotoStep(state: "needs", verb: nil, tool: "Bash", message: "Wants to use Bash", secs: 7))
        steps.append(PhotoStep(state: "done", verb: nil, tool: nil, message: nil, secs: 7))
        return steps
    }()

    var photoStart: Double?
    var photoItem: NSMenuItem!

    @objc func togglePhotoMode() {
        photoStart = photoStart == nil ? Date().timeIntervalSince1970 : nil
        photoItem.state = photoStart == nil ? .off : .on
        view.forcedVerb = nil
        if photoStart != nil { showBar() }
        refresh()
    }

    private func photoSession() -> Session? {
        guard let start = photoStart else { return nil }
        let now = Date().timeIntervalSince1970
        let total = Self.photoSteps.reduce(0) { $0 + $1.secs }
        var t = (now - start).truncatingRemainder(dividingBy: total)
        var stepIndex = 0
        while t >= Self.photoSteps[stepIndex].secs { t -= Self.photoSteps[stepIndex].secs; stepIndex += 1 }
        let step = Self.photoSteps[stepIndex]
        let stepStart = now - t
        view.forcedVerb = step.verb
        return Session(id: "photo", state: step.state, tool: step.tool,
                       tools: step.state == "idle" ? 0 : 3 + stepIndex * 2,
                       message: step.message, cwd: "/my-project", ts: now,
                       turnStart: step.state == "done" ? stepStart - 83 : stepStart - 12 - Double(stepIndex * 7),
                       doneAt: step.state == "done" ? stepStart : nil)
    }

    private func refresh() {
        let sessions = store.load()
        var shown = SessionStore.pick(sessions)
        var busy = sessions.filter { ($0.state == "working" || $0.state == "needs") && $0.id != shown?.id }.count
        if let photo = photoSession() { shown = photo; busy = 0 }
        view.update(session: shown, otherActive: busy)

        let state = shown?.state ?? "idle"
        if state != lastState {
            trayButton.title = ["working": "🌀", "needs": "🙋", "done": "✨"][state] ?? "🐰"
            statusItem.button?.title = trayButton.title
            // Pop the bar back up when Claude needs you, even if it was closed.
            if state == "needs" { showBar() }
            lastState = state
        }
    }

    private func setUpMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐰"
        let menu = NSMenu()
        menu.addItem(withTitle: "ODE BAR 🐰✨", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show on Touch Bar", action: #selector(showBar), keyEquivalent: "s").target = self
        menu.addItem(withTitle: "Hide from Touch Bar", action: #selector(hideBar), keyEquivalent: "h").target = self
        menu.addItem(.separator())
        photoItem = menu.addItem(withTitle: "Photo mode 📸", action: #selector(togglePhotoMode), keyEquivalent: "p")
        photoItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ODE BAR", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
