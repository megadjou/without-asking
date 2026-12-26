// The orange eye in the menu bar. Click it to see what the app just noticed.
import Cocoa
import SwiftUI

final class MenuBar: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    init(_ w: Watcher, showWindow: @escaping () -> Void) {
        super.init()
        item.button?.image = Self.eye; item.button?.target = self; item.button?.action = #selector(toggle)
        item.button?.setAccessibilityLabel("Without Asking"); item.button?.toolTip = "Without Asking"
        popover.behavior = .transient; popover.appearance = NSAppearance(named: .aqua)
        popover.contentViewController = NSHostingController(rootView: Glance(w: w) { [weak self] in self?.popover.performClose(nil); showWindow() })
    }
    static let eye = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor(dot).setFill(); NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 14, height: 14)).fill()
        NSColor(ink).setFill(); NSBezierPath(ovalIn: NSRect(x: 6, y: 6, width: 6, height: 6)).fill()
        return true
    }
    @objc private func toggle() {
        guard let b = item.button else { return }
        if popover.isShown { popover.performClose(nil) } else {
            popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY); popover.contentViewController?.view.window?.makeKey()
        }
    }
}

struct Glance: View {
    @ObservedObject var w: Watcher
    let showWindow: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(w.moments.last.map { w.hide ? $0.hidden : $0.text } ?? "Go on. Use your Mac. I'll tell you what I notice.")
                .font(.system(size: 22, weight: .bold)).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(w.moments.dropLast().suffix(6).reversed()) { m in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(m.at, format: .dateTime.hour().minute()).monospacedDigit().frame(width: 58, alignment: .leading)
                        Text(w.hide ? m.hidden : m.text).lineLimit(1)
                    }.font(.system(size: 12))
                }
            }
            Rectangle().fill(ink).frame(height: 1)
            Text("\(w.keys.formatted()) keys pressed. \(w.openApps.count) apps open.\(w.lid.map { " Lid at \($0)°." } ?? "")\nPermissions this app has: \(w.granted == 0 ? "none" : "\(w.granted)")").font(.system(size: 12))
            HStack(spacing: 16) {
                Button("Show everything", action: showWindow).buttonStyle(Plain())
                Spacer()
                Button { NSApp.terminate(nil) } label: { Text("Quit").underline() }.buttonStyle(.plain).font(.system(size: 13))
            }
        }
        .padding(18).frame(width: 330, alignment: .leading)
        .foregroundStyle(ink).environment(\.colorScheme, .light).background(dot.padding(-40))   // the padding colours the arrow too
    }
}
