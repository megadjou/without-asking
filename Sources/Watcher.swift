// Turns the readings into sentences.
import Cocoa
import SwiftUI

/// The live trace, kept apart so 20 updates a second only redraw the trace.
final class Pulse: ObservableObject { @Published var trace = [Double](repeating: 0, count: 240) }

struct Moment: Identifiable { let id = UUID(); let at: Date; let text: String; let hidden: String }

final class Watcher: ObservableObject {
    @Published var name = ""
    @Published var computerName = ""
    @Published var serial = ""
    @Published var model = ""
    @Published var languages: [String] = []
    @Published var keyboards: [String] = []
    @Published var openApps: [String] = []
    @Published var windows: [WindowBox] = []
    @Published var front = ""
    @Published var copies = 0
    @Published var keys = 0
    @Published var clicks = 0
    @Published var idle = 0.0
    @Published var micUsers: [String] = []
    @Published var cameraOn = false
    @Published var sound: [String] = []
    @Published var installed: [String] = []
    @Published var traces = 0
    @Published var started = Date()
    @Published var places: [(path: String, what: String)] = []
    let pulse = Pulse()
    @Published var lid: Int?
    @Published var hasMotion = false
    @Published var readers: [String] = []
    @Published var permissions: [(name: String, granted: Bool)] = []
    @Published var moments: [Moment] = []
    @Published var hide = false
    @Published var more = More()
    private var reading = false, readAt = Date.distantPast
    var screens: [CGRect] = []
    var drawing = true   // false while the window is closed or covered
    let demo: Bool
    private var burst = 0, lastKeyAt = Date.distantPast, wasAway = 0.0, steadyLid: Int?, movingLid = 0, timers: [Timer] = []

    init(demo: Bool) { self.demo = demo; demo ? fillDemo() : begin() }

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? "you" }
    var granted: Int { permissions.filter(\.granted).count }
    func say(_ text: String, hidden: String? = nil) {
        moments.append(Moment(at: Date(), text: text, hidden: hidden ?? text))
        if moments.count > 40 { moments.removeFirst() }
    }

    private func begin() {
        name = Reads.fullName; computerName = Reads.computerName; serial = Reads.serial; model = Reads.model
        languages = Reads.languages; keyboards = Reads.keyboards; started = Reads.started
        copies = Reads.copies; keys = Reads.count(.keyDown)
        front = Reads.windows.first?.app ?? ""
        Motion.shared.start(); slow(); quick(); steadyLid = lid
        let c = NSWorkspace.shared.notificationCenter
        c.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  a.processIdentifier != getpid(), let app = a.localizedName, app != self.front else { return }
            self.front = app; self.say("You just switched to \(app).", hidden: "You just switched to another app.")
        }
        for (note, verb) in [(NSWorkspace.didLaunchApplicationNotification, "opened"), (NSWorkspace.didTerminateApplicationNotification, "closed")] {
            c.addObserver(forName: note, object: nil, queue: .main) { [weak self] n in
                guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, a.activationPolicy == .regular,
                      a.processIdentifier != getpid(), let app = a.localizedName else { return }
                self?.say("You just \(verb) \(app).", hidden: "You just \(verb) an app.")
            }
        }
        add(0.05) { [weak self] in
            guard let self, self.drawing else { return }
            self.pulse.trace = Motion.shared.trace
        }
        add(0.25) { [weak self] in self?.quick() }
        add(3) { [weak self] in self?.slow() }
    }
    private func add(_ every: Double, _ f: @escaping () -> Void) {
        let t = Timer(timeInterval: every, repeats: true) { _ in f() }
        RunLoop.main.add(t, forMode: .common); timers.append(t)
    }

    /// Redraw only when something really changed.
    private func set<T: Equatable>(_ path: ReferenceWritableKeyPath<Watcher, T>, _ v: T) { if self[keyPath: path] != v { self[keyPath: path] = v } }

    private func quick() {
        let k = Reads.count(.keyDown), fresh = k - keys
        if fresh > 0 { burst += fresh; lastKeyAt = Date() }
        set(\.hasMotion, Motion.shared.hasMotion)
        set(\.keys, k); set(\.clicks, Reads.count(.leftMouseDown))
        if burst > 0, Date().timeIntervalSince(lastKeyAt) > 1.2 {
            if burst >= 4 { say("You just pressed \(burst) keys.") }
            burst = 0
        }
        let away = Reads.secondsSinceTouched
        set(\.idle, away < 5 ? 0 : away.rounded(.down))
        if away > wasAway { wasAway = away } else {
            if wasAway >= 30 { say("You're back. You were gone \(Self.span(wasAway)).") }
            wasAway = away
        }
        let c = Reads.copies
        if c > copies { say("You just copied something.") }
        set(\.copies, c)
        if drawing { screens = Self.screenFrames; set(\.windows, Reads.windows) }
        if let l = Motion.shared.lidAngle {
            if let s = steadyLid, abs(l - s) >= 4 {
                movingLid = l == lid ? movingLid + 1 : 0
                if movingLid >= 2 { say("You just moved the lid to \(l)°."); steadyLid = l; movingLid = 0 }
            }
            set(\.lid, l)
        }
    }
    private func slow() {
        set(\.openApps, Reads.openApps)
        permissions = Reads.permissions
        if drawing { deep() }
        if drawing {   // the long list is only on show in the window
            set(\.sound, Reads.soundDevices); set(\.installed, Reads.installedApps); set(\.traces, Reads.appTraces)
            places = Reads.readablePlaces; set(\.readers, Motion.readers)
        }
        let mics = Array(Set(Reads.microphoneUsers)).sorted()
        for m in mics where !micUsers.contains(m) { say("\(m) is using your microphone.", hidden: "An app is using your microphone.") }
        for m in micUsers where !mics.contains(m) { say("\(m) stopped using your microphone.", hidden: "An app stopped using your microphone.") }
        set(\.micUsers, mics)
        let cam = Reads.cameraOn
        if cam != cameraOn { say(cam ? "Your camera just turned on." : "Your camera just turned off.") }
        set(\.cameraOn, cam)
    }

    /// The slower readings, every 15 seconds and away from the main thread.
    private func deep() {
        guard !reading, Date().timeIntervalSince(readAt) > 15 else { return }
        reading = true
        let shown = NSScreen.screens.map { "\($0.localizedName), \(Int($0.frame.width)) by \(Int($0.frame.height))" }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var m = More.read(); m.screens = shown
            DispatchQueue.main.async { guard let self else { return }; self.set(\.more, m); self.reading = false; self.readAt = Date() }
        }
    }

    /// Screens in the same top-left coordinates the window list uses.
    static var screenFrames: [CGRect] {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.map { CGRect(x: $0.frame.minX, y: h - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height) }
    }
    static func span(_ s: Double) -> String {
        let n = Int(s)
        func u(_ v: Int, _ w: String) -> String { "\(v) \(w)\(v == 1 ? "" : "s")" }
        if n < 60 { return u(n, "second") }; if n < 3600 { return u(n / 60, "minute") }
        if n < 86400 { return u(n / 3600, "hour") }; return u(n / 86400, "day")
    }

    /// Invented data, for the pictures in the README. Nothing here is read from the Mac.
    private func fillDemo() {
        more = More.demo
        name = "Robin Vale"; computerName = "Robin's MacBook Pro"; serial = "DEMO000000"; model = "Mac15,6"
        languages = ["English", "Portuguese"]; keyboards = ["U.S.", "Portuguese"]
        openApps = ["Calendar", "Finder", "Mail", "Music", "Notes", "Preview", "Safari", "Terminal"]
        front = "Notes"; copies = 212; keys = 48_212; clicks = 9_640; idle = 1
        sound = ["MacBook Pro Speakers", "MacBook Pro Microphone", "Robin's AirPods"]
        installed = ["Chess", "GarageBand", "Keynote", "Pages", "Safari"]; traces = 88; started = Date().addingTimeInterval(-6 * 86400 - 900)
        places = Array(Reads.privatePlaces.prefix(3)); readers = ["WindowServer"]; lid = 112; hasMotion = true
        permissions = ["Camera", "Microphone", "Accessibility", "Screen recording", "Input monitoring"].map { ($0, false) }
        pulse.trace = (0..<240).map { i in
            let beats = [40, 58, 71, 96, 104, 150, 163, 171, 196].map { b in i >= b ? 0.05 * exp(-Double(i - b) / 4) * abs(cos(Double(i - b) * 1.7)) : 0 }
            return 0.0015 + beats.reduce(0, +)
        }
        screens = [CGRect(x: 0, y: 0, width: 1512, height: 982)]
        windows = [WindowBox(id: 1, app: "Notes", frame: CGRect(x: 690, y: 330, width: 700, height: 520)),
                   WindowBox(id: 2, app: "Safari", frame: CGRect(x: 90, y: 70, width: 960, height: 700)),
                   WindowBox(id: 3, app: "Music", frame: CGRect(x: 1010, y: 60, width: 440, height: 330))]
        let now = Date()
        for (ago, t) in [(64.0, "You just opened Safari."), (41, "You just copied something."), (22, "You just switched to Notes."), (9, "You just pressed 31 keys."), (0, "You're back. You were gone 4 minutes.")] {
            moments.append(Moment(at: now.addingTimeInterval(-ago), text: t, hidden: t))
        }
    }
}
