import Cocoa
import SwiftUI

let args = CommandLine.arguments

// --report [file]: which readings work on this Mac. Yes or no only, nothing personal.
if let i = args.firstIndex(of: "--report") {
    Motion.shared.start(); RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    let checks: [(String, Bool)] = [
        ("full name", !Reads.fullName.isEmpty), ("serial number", !Reads.serial.isEmpty), ("open apps", !Reads.openApps.isEmpty),
        ("windows: app, size, place", !Reads.windows.isEmpty), ("keys pressed, count", Reads.count(.keyDown) > 0),
        ("time since last touch", Reads.secondsSinceTouched >= 0), ("clipboard counter", Reads.copies > 0),
        ("installed apps", !Reads.installedApps.isEmpty), ("sound device names", !Reads.soundDevices.isEmpty),
        ("hidden files in home folder", !Reads.readablePlaces.isEmpty), ("motion sensor, live", Motion.shared.hasMotion), ("lid angle", Motion.shared.lidAngle != nil),
    ]
    Motion.shared.stop()
    let v = ProcessInfo.processInfo.operatingSystemVersion
    var out = "Without Asking, macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion), \(Reads.model)\n"
    out += "permissions this app has: \(Reads.permissions.filter(\.granted).map(\.name).joined(separator: ", "))".trimmingCharacters(in: .whitespaces) + "\n"
    out += checks.map { "\($0.1 ? "yes" : "no ")  \($0.0)" }.joined(separator: "\n") + "\n"
    if args.count > i + 1 { try? out.write(toFile: args[i + 1], atomically: true, encoding: .utf8) } else { print(out, terminator: "") }
    exit(0)
}

final class App: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    let demo = args.contains("--demo")
    lazy var watcher = Watcher(demo: demo)
    func applicationDidFinishLaunching(_: Notification) {
        let shot = args.firstIndex(of: "--pictures").flatMap { args.count > $0 + 1 ? args[$0 + 1] : nil }
        let view = NSHostingView(rootView: Root(w: watcher, introDone: args.contains("--no-intro") || (demo && shot != nil)))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = demo ? "Without Asking (made-up data)" : "Without Asking"
        window.titlebarAppearsTransparent = true; window.backgroundColor = NSColor(dot); window.appearance = NSAppearance(named: .aqua)
        window.contentView = view; window.center(); window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if demo, let shot { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.pictures(shot, view) } }
    }
    /// README pictures. Only with --demo, so a real person's data can't end up in them.
    @MainActor func pictures(_ dir: String, _ view: NSView) {
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/window.png"))
        }
        try? Share.png(watcher)?.write(to: URL(fileURLWithPath: dir + "/share.png"))
        NSApp.terminate(nil)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
    func applicationWillTerminate(_: Notification) { Motion.shared.stop() }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu()
sub.addItem(withTitle: "Hide Without Asking", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
sub.addItem(withTitle: "Quit Without Asking", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
item.submenu = sub; menu.addItem(item); app.mainMenu = menu
app.run()
