// The motion and lid sensors under the keyboard. macOS shows no prompt and no
// dot when an app reads them.
import Foundation
import IOKit
import IOKit.hid

final class Motion {
    static let shared = Motion()
    private(set) var trace = [Double](repeating: 0, count: 240)   // shake, in g, newest last
    private(set) var samples = 0
    private(set) var lastBump = Date.distantPast
    private var device: IOHIDDevice?, lid: IOHIDDevice?
    private var smooth = [Double](repeating: 0, count: 3), warm = 0
    private var changedDrivers: [(io_service_t, CFNumber)] = []
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
    var hasMotion: Bool { samples > 0 }

    func start() {
        for s in Reads.services("AppleSPUHIDDevice") {
            defer { IOObjectRelease(s) }
            let usage = Reads.prop(s, "PrimaryUsage") as? Int
            guard usage == 3 || usage == 138, let d = IOHIDDeviceCreate(kCFAllocatorDefault, s), IOHIDDeviceOpen(d, 0) == kIOReturnSuccess else { continue }
            if usage == 138 { lid = d; continue }
            device = d
            IOHIDDeviceRegisterInputReportCallback(d, buffer, 4096, { _, _, _, _, _, report, length in
                Motion.shared.take(report, length)
            }, nil)
            IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        }
        // The sensor sleeps until someone asks for samples. If it already runs, leave it alone.
        for s in Reads.services("AppleSPUHIDDriver") where Reads.prop(s, "PrimaryUsage") as? Int == 3 {
            guard let now = Reads.prop(s, "ReportInterval") as? NSNumber, now.intValue == 0 else { continue }
            for k in ["SensorPropertyReportingState", "SensorPropertyPowerState"] { IORegistryEntrySetCFProperty(s, k as CFString, 1 as CFNumber) }
            IORegistryEntrySetCFProperty(s, "ReportInterval" as CFString, 10000 as CFNumber)   // 100 per second
            changedDrivers.append((s, now as CFNumber))
        }
    }
    /// Put the sensor back to sleep if we woke it.
    func stop() { changedDrivers.forEach { IORegistryEntrySetCFProperty($0.0, "ReportInterval" as CFString, $0.1) }; changedDrivers = [] }

    private func take(_ p: UnsafeMutablePointer<UInt8>, _ n: CFIndex) {
        guard n >= 18 else { return }
        let raw = UnsafeRawPointer(p)
        let v = (0..<3).map { Double(raw.loadUnaligned(fromByteOffset: 6 + 4 * $0, as: Int32.self)) / 65536 }
        warm += 1
        if warm < 5 { smooth = v; return }
        let shake = sqrt(zip(v, smooth).map { ($0 - $1) * ($0 - $1) }.reduce(0, +))
        for i in 0..<3 { smooth[i] += (v[i] - smooth[i]) * 0.1 }
        samples += 1
        trace.removeFirst(); trace.append(shake)
        if shake > 0.02, samples > 50 { lastBump = Date() }
    }
    var lidAngle: Int? {
        guard let lid else { return nil }
        var b = [UInt8](repeating: 0, count: 8), n = 8
        guard IOHIDDeviceGetReport(lid, kIOHIDReportTypeFeature, 1, &b, &n) == kIOReturnSuccess, n >= 3 else { return nil }
        let a = Int(b[2]) << 8 | Int(b[1])
        return (0...360).contains(a) ? a : nil
    }
    /// Programs that hold the motion sensor open right now, other than this one.
    static var readers: [String] {
        var out = Set<String>()
        for s in Reads.services("AppleSPUHIDDevice") {
            defer { IOObjectRelease(s) }
            guard Reads.prop(s, "PrimaryUsage") as? Int == 3 else { continue }
            var it: io_iterator_t = 0
            IORegistryEntryCreateIterator(s, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it)
            defer { IOObjectRelease(it) }
            while case let c = IOIteratorNext(it), c != 0 {
                defer { IOObjectRelease(c) }
                guard let who = Reads.prop(c, "IOUserClientCreator") as? String else { continue }
                let parts = who.replacingOccurrences(of: "pid ", with: "").components(separatedBy: ", ")
                if parts.count == 2, Int32(parts[0]) != getpid() { out.insert(parts[1]) }
            }
        }
        return out.sorted()
    }
}
