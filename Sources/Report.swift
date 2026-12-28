// What a problem report contains: yes or no for each reading, the Mac model and
// the macOS version. No names, apps, files or serial number.
import Cocoa

enum Report {
    static var text: String {
        let m = More.read()
        let checks: [(String, Bool)] = [
            ("full name", !Reads.fullName.isEmpty), ("serial number", !Reads.serial.isEmpty), ("open apps", !Reads.openApps.isEmpty),
            ("windows: app, size, place", !Reads.windows.isEmpty), ("keys pressed, count", Reads.count(.keyDown) > 0),
            ("time since last touch", Reads.secondsSinceTouched >= 0), ("clipboard counter", Reads.copies > 0),
            ("installed apps", !Reads.installedApps.isEmpty), ("sound device names", !Reads.soundDevices.isEmpty),
            ("hidden files in home folder", !Reads.readablePlaces.isEmpty), ("motion sensor, live", Motion.shared.hasMotion), ("lid angle", Motion.shared.lidAngle != nil),
            ("all running programs", m.programs.count > 20), ("commands behind programs", m.commands > 0), ("connections of other apps", !m.connected.isEmpty || !m.listening.isEmpty),
            ("network address", !m.addresses.isEmpty), ("router or name servers", !m.router.isEmpty || !m.dns.isEmpty), ("hardware ID", !m.hardwareID.isEmpty),
            ("network card ID", !m.networkID.isEmpty), ("ID since restart", !m.bootID.isEmpty), ("processor", !m.chip.isEmpty), ("graphics chip", !m.graphics.isEmpty),
            ("disk size", m.diskSize > 0), ("battery", m.charge != nil), ("system protection", m.protected != nil), ("time zone", !m.timeZone.isEmpty),
        ]
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let app = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        var out = "Without Asking \(app), macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion), \(Reads.model)\n"
        out += "permissions this app has: \(Reads.permissions.filter(\.granted).map(\.name).joined(separator: ", "))".trimmingCharacters(in: .whitespaces) + "\n"
        return out + checks.map { "\($0.1 ? "yes" : "no ")  \($0.0)" }.joined(separator: "\n") + "\n"
    }
    /// Opens a filled-in form on GitHub in the browser. Nothing is sent until the person presses the button there.
    static func fillForm() {
        var u = URLComponents(string: "https://github.com/megadjou/without-asking/issues/new")!
        u.queryItems = [URLQueryItem(name: "title", value: ""), URLQueryItem(name: "body", value: "What happened? If everything works, just say so.\n\n\n\nReport from the app (yes or no only, nothing personal):\n```\n\(text)```\n")]
        if let url = u.url { NSWorkspace.shared.open(url) }
    }
}
