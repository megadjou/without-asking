// Everything this app reads. No function here asks for a permission, opens a
// private file, or sends anything anywhere.
import Cocoa
import Carbon
import CoreAudio
import CoreMediaIO
import AVFoundation
import IOKit
import IOKit.hid

struct WindowBox: Identifiable { let id: Int; let app: String; let frame: CGRect }

enum Reads {
    // MARK: You
    static var fullName: String { NSFullUserName() }
    static var languages: [String] {
        Locale.preferredLanguages.map { Locale.current.localizedString(forLanguageCode: Locale(identifier: $0).language.languageCode?.identifier ?? $0) ?? $0 }
    }
    static var keyboards: [String] {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any] as CFDictionary
        let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        return list.compactMap { src in
            guard let p = TISGetInputSourceProperty(src, kTISPropertyLocalizedName) else { return nil }
            return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
        }
    }
    /// How many keys were pressed. macOS gives the count, never which keys.
    static func count(_ type: CGEventType) -> Int { Int(CGEventSource.counterForEventType(.hidSystemState, eventType: type)) }
    static var secondsSinceTouched: Double {
        let any = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any)
    }

    // MARK: What you're doing
    static var openApps: [String] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap(\.localizedName).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    static var runningPrograms: Int { NSWorkspace.shared.runningApplications.count }
    /// Windows on screen, front to back. Titles are not readable without permission.
    static var windows: [WindowBox] {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return raw.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = w[kCGWindowNumber as String] as? Int, let app = w[kCGWindowOwnerName as String] as? String,
                  w[kCGWindowOwnerPID as String] as? Int32 != getpid(),
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
                  r.width > 80, r.height > 80 else { return nil }
            return WindowBox(id: id, app: app, frame: r)
        }
    }
    static var copies: Int { NSPasteboard.general.changeCount }

    // MARK: Microphone and camera: is something using them?
    private static func audio<T>(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector, _ type: T.Type) -> [T] {
        var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &n) == 0, n > 0 else { return [] }
        let c = Int(n) / MemoryLayout<T>.stride, buf = UnsafeMutablePointer<T>.allocate(capacity: c)
        defer { buf.deallocate() }
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, buf) == 0 else { return [] }
        return Array(UnsafeBufferPointer(start: buf, count: Int(n) / MemoryLayout<T>.stride))
    }
    private static func audioName(_ id: AudioObjectID) -> String? {
        audio(id, kAudioObjectPropertyName, Unmanaged<CFString>.self).first?.takeRetainedValue() as String?
    }
    static var soundDevices: [String] {
        audio(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices, AudioObjectID.self).compactMap(audioName)
    }
    static var microphoneUsers: [String] {
        guard #available(macOS 14.2, *) else { return [] }
        return audio(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList, AudioObjectID.self)
            .filter { (audio($0, kAudioProcessPropertyIsRunningInput, UInt32.self).first ?? 0) != 0 }
            .compactMap { audio($0, kAudioProcessPropertyPID, pid_t.self).first }
            .map(programName)
    }
    /// Helpers inside an app get the app's name, as "Slack" for Slack.app/.../Slack Helper.
    private static func programName(_ pid: pid_t) -> String {
        var b = [CChar](repeating: 0, count: 4096)
        if proc_pidpath(pid, &b, 4096) > 0 {
            let path = String(cString: b)
            if let app = path.split(separator: "/").first(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
            if let last = path.split(separator: "/").last { return String(last) }
        }
        return NSRunningApplication(processIdentifier: pid)?.localizedName ?? "A background program"
    }
    static var cameraOn: Bool {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                          mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: 0)
        var n: UInt32 = 0, used: UInt32 = 0
        let sys = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(sys, &a, 0, nil, &n) == 0, n > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(n) / 4)
        guard CMIOObjectGetPropertyData(sys, &a, 0, nil, n, &used, &ids) == 0 else { return false }
        a.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return ids.contains { id in
            var on: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &on) == 0 && on != 0
        }
    }

    // MARK: Your Mac
    static func services(_ cls: String) -> [io_service_t] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &it) == 0 else { return [] }
        defer { IOObjectRelease(it) }
        var r = [io_service_t]()
        while case let s = IOIteratorNext(it), s != 0 { r.append(s) }
        return r
    }
    static func prop(_ s: io_service_t, _ k: String) -> Any? {
        IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
    private static func first(_ cls: String, _ key: String) -> Any? {
        let all = services(cls); defer { all.forEach { IOObjectRelease($0) } }
        return all.first.flatMap { prop($0, key) }
    }
    static var serial: String { first("IOPlatformExpertDevice", "IOPlatformSerialNumber") as? String ?? "" }
    static var computerName: String { Host.current().localizedName ?? "" }
    static var model: String {
        var n = 0; sysctlbyname("hw.model", nil, &n, nil, 0)
        var b = [CChar](repeating: 0, count: max(n, 1)); sysctlbyname("hw.model", &b, &n, nil, 0)
        return String(cString: b)
    }
    static var started: Date {
        var t = timeval(), n = MemoryLayout<timeval>.size
        sysctlbyname("kern.boottime", &t, &n, nil, 0)
        return Date(timeIntervalSince1970: Double(t.tv_sec))
    }
    static var installedApps: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) ?? []
        return names.filter { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    static var appTraces: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/Library/Application Support").count) ?? 0
    }

    // MARK: Private files. We ask macOS "could I read this?" and stop there.
    static let privatePlaces: [(path: String, what: String)] = [
        (".zsh_history", "What you typed in Terminal"), (".bash_history", "What you typed in Terminal (bash)"),
        (".ssh", "Your SSH keys folder"), (".aws/credentials", "Your Amazon cloud login"),
        (".config/gcloud", "Your Google Cloud login folder"), (".kube/config", "Your Kubernetes login"),
        (".docker/config.json", "Your Docker settings"), (".npmrc", "Your npm settings"), (".netrc", "Saved server logins"),
        (".gitconfig", "Your Git name and email"), (".claude", "Your Claude Code folder"),
        (".codex", "Your Codex folder"), (".cursor", "Your Cursor folder"),
    ]
    static var readablePlaces: [(path: String, what: String)] {
        privatePlaces.filter { access(NSHomeDirectory() + "/" + $0.path, R_OK) == 0 }
    }

    // MARK: Which permissions does this app have? Checking never shows a prompt.
    static var permissions: [(name: String, granted: Bool)] {
        [("Camera", AVCaptureDevice.authorizationStatus(for: .video) == .authorized),
         ("Microphone", AVCaptureDevice.authorizationStatus(for: .audio) == .authorized),
         ("Accessibility", AXIsProcessTrusted()),
         ("Screen recording", CGPreflightScreenCaptureAccess()),
         ("Input monitoring", IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted)]
    }
}
