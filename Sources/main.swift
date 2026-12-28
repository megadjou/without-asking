import Cocoa
import SwiftUI

let args = CommandLine.arguments

// --report [file]: which readings work on this Mac. Yes or no only, nothing personal.
if let i = args.firstIndex(of: "--report") {
    Motion.shared.start(); RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    let out = Report.text
    Motion.shared.stop()
    if args.count > i + 1 { try? out.write(toFile: args[i + 1], atomically: true, encoding: .utf8) } else { print(out, terminator: "") }
    exit(0)
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var bar: MenuBar?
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
        window.delegate = self; show()
        if !demo { bar = MenuBar(watcher) { [weak self] in self?.show() } }
        if demo, let shot { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.pictures(shot, view) } }
    }
    /// README pictures. Only with --demo, so a real person's data can't end up in them.
    @MainActor func pictures(_ dir: String, _ view: NSView) {
        if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? (rep.converting(to: .sRGB, renderingIntent: .default) ?? rep).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/window.png"))
        }
        let r = ImageRenderer(content: Glance(w: watcher) {}); r.scale = 2
        if let cg = r.cgImage { try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/menu-bar.png")) }
        let part = groups(watcher).filter { ["Your apps and files", "Your network", "IDs that point to this Mac"].contains($0.title) }
        let l = ImageRenderer(content: VStack(alignment: .leading, spacing: 0) {
            ForEach(part) { g in
                Text(g.title).font(.system(size: 16, weight: .bold)).padding(.top, 20).padding(.bottom, 6)
                Rectangle().fill(ink).frame(height: 1.5)
                ForEach(g.facts) { FactRow(f: $0) }
            }
        }.padding(.horizontal, 28).padding(.bottom, 24).frame(width: 860).foregroundStyle(ink).environment(\.colorScheme, .light).background(dot)); l.scale = 2
        if let cg = l.cgImage { try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/list.png")) }
        try? Share.png(watcher)?.write(to: URL(fileURLWithPath: dir + "/share.png"))
        NSApp.terminate(nil)
    }
    /// Closing the window leaves the eye in the menu bar and takes the app out of the Dock.
    func show() { NSApp.setActivationPolicy(.regular); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    func windowWillClose(_: Notification) { NSApp.setActivationPolicy(.accessory) }
    func windowDidChangeOcclusionState(_: Notification) { watcher.drawing = window.occlusionState.contains(.visible) }
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { false }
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
