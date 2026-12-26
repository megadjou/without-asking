import SwiftUI

// macOS shows an orange dot when an app uses the microphone. Nothing here gets a
// dot, so the whole window is one.
let dot = Color(red: 1.0, green: 0.62, blue: 0.04)
let ink = Color(red: 0.10, green: 0.05, blue: 0.0)

struct Root: View {
    @ObservedObject var w: Watcher
    @State var introDone: Bool
    var body: some View {
        ZStack {
            dot.ignoresSafeArea()
            if introDone { Board(w: w) } else { Intro(w: w) { withAnimation(.easeInOut(duration: 0.35)) { introDone = true } } }
        }
        .foregroundStyle(ink).tint(ink).environment(\.colorScheme, .light)
        .frame(minWidth: 820, minHeight: 640)
    }
}

// MARK: Opening
struct IntroLines: View {
    let lines: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                Text(l).font(.system(size: 34, weight: .bold)).opacity(i == lines.count - 1 ? 1 : 0.62)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct Intro: View {
    @ObservedObject var w: Watcher
    let done: () -> Void
    @State private var lines: [String] = []
    @State private var finished = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            IntroLines(lines: lines)
            Spacer()
            Button(finished ? "Show me everything" : "Skip to everything", action: done).buttonStyle(Plain())
                .keyboardShortcut(.defaultAction)
        }
        .padding(48).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task { await run() }
    }
    private func line(_ s: String, _ wait: Double) async { lines.append(s); try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)) }
    private func run() async {
        try? await Task.sleep(nanoseconds: 700_000_000)
        await line("Hello, \(w.firstName).", 1.8)
        await line("I didn't ask for any permissions.", 2.2)
        await line(w.front.isEmpty ? "You have \(w.openApps.count) apps open." : "You have \(w.openApps.count) apps open. You were just in \(w.front).", 2.8)
        await line("You've pressed \(w.keys.formatted()) keys since you logged in.", 2.8)
        if w.hasMotion {
            await line("Tap the table next to your Mac.", 0.6)
            let from = Date(); var felt = false
            while Date().timeIntervalSince(from) < 8, !Task.isCancelled {
                if Motion.shared.lastBump > from { felt = true; break }
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            await line(felt ? "I felt that." : "No? Your lid is open \(w.lid ?? 0)°, by the way.", 2.2)
        }
        if let p = w.places.first { await line("I could open this too: \(p.what.prefix(1).lowercased() + p.what.dropFirst()). I won't.", 2.8) }
        await line("Any app you download can do this.", 1.2)
        finished = true
    }
}

struct Plain: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(dot).background(ink.opacity(c.isPressed ? 0.75 : 1), in: Rectangle()).contentShape(Rectangle())
    }
}

struct Tick: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            HStack(spacing: 6) {
                ZStack { Rectangle().stroke(ink, lineWidth: 1.5); if c.isOn { Rectangle().fill(ink).padding(3) } }.frame(width: 14, height: 14)
                c.label
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(c.isOn ? "on" : "off")
    }
}

// MARK: Everything
struct Board: View {
    @ObservedObject var w: Watcher
    @AppStorage("onTop") private var onTop = false
    @State private var saved: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(headline).font(.system(size: 38, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                HStack(spacing: 22) {
                    ForEach(w.moments.dropLast().suffix(3).reversed()) { m in
                        (Text(m.at, format: .dateTime.hour().minute()) + Text("  " + (w.hide ? m.hidden : m.text)))
                            .font(.system(size: 12)).lineLimit(1).opacity(0.8)
                    }
                }.frame(height: 16)
            }.padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 16)
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    ScreenMap(w: w).frame(width: mapWidth, height: 178)
                    Text("Where your windows are, live").font(.system(size: 12))
                }
                VStack(alignment: .leading, spacing: 6) {
                    MotionTrace(pulse: w.pulse).frame(height: 178)
                    Text(w.hasMotion ? "Shaking felt by the sensor under your keyboard. Type and watch." : "This Mac didn't give any motion data.").font(.system(size: 12))
                }
            }.padding(.horizontal, 28).padding(.bottom, 14)
            Rectangle().fill(ink).frame(height: 2)
            ScrollView { VStack(alignment: .leading, spacing: 0) { ForEach(facts(w)) { FactRow(f: $0) } }.padding(.horizontal, 28).padding(.bottom, 20) }
            Rectangle().fill(ink).frame(height: 2)
            HStack(spacing: 18) {
                Text(w.granted == 0 ? "Permissions this app has: none" : "Permissions this app has: \(w.permissions.filter(\.granted).map(\.name).joined(separator: ", "))")
                    .font(.system(size: 13, weight: .semibold))
                    .help("Checked: " + w.permissions.map(\.name).joined(separator: ", "))
                Spacer()
                if let saved { Text(saved).font(.system(size: 12)) }
                Toggle("Hide private details", isOn: $w.hide)
                Toggle("Stay on top", isOn: $onTop)
                Button { Report.fillForm() } label: { Text("Report a problem").underline() }.buttonStyle(.plain)
                    .help("Opens a form on GitHub in your browser. It includes your Mac model, macOS version and which readings work. You send it, not the app.")
                Button("Save a picture") { saved = Share.save(w) }.buttonStyle(Plain())
            }.toggleStyle(Tick()).font(.system(size: 13)).padding(.horizontal, 28).padding(.vertical, 12)
        }
        .onAppear { level() }.onChange(of: onTop) { _ in level() }
    }
    private var headline: String {
        guard let m = w.moments.last else { return "Go on. Use your Mac. I'll tell you what I notice." }
        return w.hide ? m.hidden : m.text
    }
    private var mapWidth: CGFloat {
        guard let f = w.screens.first else { return 280 }
        let all = w.screens.dropFirst().reduce(f) { $0.union($1) }
        return min(460, max(200, 174 * all.width / all.height + 4))
    }
    private func level() { NSApp?.windows.filter { $0.styleMask.contains(.titled) }.forEach { $0.level = onTop ? .floating : .normal } }
}

struct ScreenMap: View {
    @ObservedObject var w: Watcher
    var body: some View {
        Canvas { g, size in
            guard let first = w.screens.first else { return }
            let all = w.screens.dropFirst().reduce(first) { $0.union($1) }
            let k = min((size.width - 4) / all.width, (size.height - 4) / all.height)
            func place(_ r: CGRect) -> CGRect { CGRect(x: (r.minX - all.minX) * k + 2, y: (r.minY - all.minY) * k + 2, width: r.width * k, height: r.height * k) }
            for s in w.screens { g.stroke(Path(place(s)), with: .color(ink), lineWidth: 2) }
            for (i, b) in w.windows.enumerated().reversed() {
                let r = place(b.frame), top = i == 0
                g.fill(Path(r), with: .color(top ? ink : dot)); g.stroke(Path(r), with: .color(ink), lineWidth: 1)
                guard r.width > 34, r.height > 16 else { continue }
                var c = g; c.clip(to: Path(r))
                c.draw(Text(w.hide ? "app" : b.app).font(.system(size: 11, weight: .semibold)).foregroundColor(top ? dot : ink),
                       at: CGPoint(x: r.minX + 5, y: r.minY + 4), anchor: .topLeading)
            }
        }
        .accessibilityLabel("Map of \(w.windows.count) windows on your screen")
    }
}

struct MotionTrace: View {
    @ObservedObject var pulse: Pulse
    var body: some View {
        let trace = pulse.trace
        Canvas { g, size in
            let step = size.width / CGFloat(trace.count), mid = size.height / 2
            var p = Path()
            for (i, v) in trace.enumerated() {
                let h = max(0.75, min(1, sqrt(max(0, v - 0.0015) / 0.12)) * (mid - 2)), x = (CGFloat(i) + 0.5) * step
                p.move(to: CGPoint(x: x, y: mid - h)); p.addLine(to: CGPoint(x: x, y: mid + h))
            }
            g.stroke(p, with: .color(ink), lineWidth: max(1, step * 0.6))
        }.accessibilityLabel("Live motion")
    }
}

// MARK: The list
struct Fact: Identifiable { var id: String { title }; let title: String; let value: String; var more: String = ""; let why: String; let help: String }

func facts(_ w: Watcher) -> [Fact] {
    func h(_ s: String) -> String { w.hide ? "hidden" : s }
    func list(_ a: [String]) -> String { w.hide ? "Hidden." : a.joined(separator: ", ") }
    func n(_ c: Int, _ one: String, _ many: String) -> String { "\(c.formatted()) \(c == 1 ? one : many)" }
    let nothing = "There is no switch for this. Only run apps you trust."
    var f: [Fact] = [
        Fact(title: "Your name", value: h(w.name), why: "Every program can look up the name on the account it runs in.", help: "Change it in System Settings, Users & Groups, if you'd rather not use your real name."),
        Fact(title: "App you used last", value: h(w.front), why: "Apps get a message each time you switch, so menus and shortcuts can follow you.", help: nothing),
        Fact(title: "Apps you have open", value: n(w.openApps.count, "app", "apps"), more: list(w.openApps), why: "The list of running apps is open to every app.", help: nothing),
        Fact(title: "Windows on screen", value: n(w.windows.count, "window", "windows"), why: "An app can see who owns each window, and its size and place. Window titles and contents do need permission.", help: "Never give Screen Recording to an app that doesn't need it."),
        Fact(title: "Keys pressed since you logged in", value: w.keys.formatted(), why: "macOS counts them and shares the count. It does not share which keys.", help: "Which keys you press is protected by Input Monitoring. Check who has it in System Settings, Privacy & Security."),
        Fact(title: "Clicks since you logged in", value: w.clicks.formatted(), why: "Counted the same way as keys.", help: nothing),
        Fact(title: "Last time you touched your Mac", value: w.idle < 5 ? "just now" : Watcher.span(w.idle) + " ago", why: "Chat apps use this to show you as away. Any app can use it to learn when you leave your desk.", help: nothing),
        Fact(title: "Microphone", value: w.micUsers.isEmpty ? "nobody is using it" : h("used by " + w.micUsers.joined(separator: ", ")), why: "Listening needs permission. Knowing that another app is listening does not, so any app can tell when you're in a call.", help: nothing),
        Fact(title: "Camera", value: w.cameraOn ? "on" : "off", why: "Seeing through it needs permission. Knowing that it's on does not.", help: nothing),
        Fact(title: "Clipboard changes", value: w.copies.formatted(), why: "The counter goes up each time you copy. This app watches the counter and never reads what you copied.", help: "Clear it after copying a password by copying something else."),
    ]
    f.append(Fact(title: "Motion under the keyboard", value: w.hasMotion ? "live" : "not available", why: "MacBooks with Apple chips have a motion sensor. Reading it shows no prompt and no dot. Researchers have used it to guess typing.", help: "Type passwords on a separate keyboard if this worries you."))
    if let l = w.lid { f.append(Fact(title: "Lid", value: "open \(l)°", why: "The hinge has an angle sensor that any app can read.", help: nothing)) }
    f += [
        Fact(title: "Programs reading the motion sensor now", value: w.readers.isEmpty ? "none, except this one" : w.readers.joined(separator: ", "), why: "WindowServer and locationd are parts of macOS. Any other name here is an app.", help: "Quit an app you don't expect to see here, and ask its maker why."),
        Fact(title: "Private files it could open", value: n(w.places.count, "place", "places"), more: w.places.map { "\($0.what) (~/\($0.path))" }.joined(separator: "\n"), why: "Hidden files in your home folder have no prompt. Documents, Desktop and Downloads do. This app asked macOS if it could read them, and did not open them.", help: "Put a password on your SSH keys. Apps from the Mac App Store run in a sandbox and can't read these."),
        Fact(title: "Apps you have installed", value: n(w.installed.count, "app", "apps"), more: list(w.installed), why: "The Applications folder is open to every app.", help: nothing),
        Fact(title: "Folders left by apps you use or used", value: n(w.traces, "folder", "folders"), why: "Their names stay in your Library after you delete the app.", help: "Remove leftovers by hand, or with an uninstaller."),
        Fact(title: "Sound devices", value: n(w.sound.count, "device", "devices"), more: list(w.sound), why: "The names are open to every app. Headphones often carry their owner's name.", help: "Rename your headphones in Bluetooth settings."),
        Fact(title: "Serial number", value: h(w.serial), why: "Any app can read it. It never changes, so it works as a permanent ID for your Mac.", help: nothing),
        Fact(title: "Name of this Mac", value: h(w.computerName), why: "Any app can read it, and so can devices on your network.", help: "Change it in System Settings, General, About."),
        Fact(title: "Languages and keyboards", value: h((w.languages + w.keyboards).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")), why: "Apps need these to show the right language. Together they hint at where you're from.", help: nothing),
        Fact(title: "Last restart", value: Watcher.span(Date().timeIntervalSince(w.started)) + " ago", why: "Open to every program.", help: nothing),
    ]
    return f
}

struct FactRow: View {
    let f: Fact
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { open.toggle() } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(f.title).font(.system(size: 14)).frame(width: 290, alignment: .leading)
                    Text(f.value).font(.system(size: 14, weight: .bold)).monospacedDigit().lineLimit(1).truncationMode(.tail)
                    Spacer()
                    Text(open ? "Close" : "Why").font(.system(size: 12)).underline()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    if !f.more.isEmpty { Text(f.more).textSelection(.enabled) }
                    Text(f.why); Text("What you can do: \(f.help)")
                }.font(.system(size: 13)).frame(maxWidth: 560, alignment: .leading).padding(.leading, 290)
            }
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.25)).frame(height: 1) }
    }
}

// MARK: Picture to share. Counts only: no names, apps, files or serial number.
struct ShareCard: View {
    @ObservedObject var w: Watcher
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("An app on my Mac knows all this.\nIt never asked.").font(.system(size: 52, weight: .bold)).lineSpacing(-2)
            Spacer()
            VStack(alignment: .leading, spacing: 9) {
                row("\(w.keys.formatted())", "keys I've pressed since I logged in")
                row("\(w.openApps.count)", "apps I have open, by name")
                row("\(w.installed.count)", "apps I have installed, by name")
                if let l = w.lid { row("\(l)°", "how far my lid is open") }
                row("\(w.places.count)", "private files and folders it could open")
                row("\(w.granted)", "permissions it has")
            }
            Spacer()
            Text("Without Asking  github.com/megadjou/without-asking").font(.system(size: 17, weight: .semibold))
        }
        .foregroundStyle(ink).padding(56).frame(width: 1200, height: 675, alignment: .leading).background(dot)
    }
    private func row(_ a: String, _ b: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(a).font(.system(size: 30, weight: .bold)).monospacedDigit().frame(width: 170, alignment: .leading)
            Text(b).font(.system(size: 24))
        }
    }
}

enum Share {
    @MainActor static func png(_ w: Watcher) -> Data? {
        let r = ImageRenderer(content: ShareCard(w: w)); r.scale = 2
        guard let cg = r.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
    /// You pick the place, so macOS needs no permission for the folder.
    @MainActor static func save(_ w: Watcher) -> String? {
        guard let data = png(w) else { return "Couldn't make the picture" }
        let p = NSSavePanel(); p.nameFieldStringValue = "without-asking.png"; p.level = .modalPanel
        guard p.runModal() == .OK, let u = p.url else { return nil }
        do { try data.write(to: u); return "Picture saved" } catch { return "Couldn't save it there" }
    }
}
