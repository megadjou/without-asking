// Slower readings: this Mac, its permanent IDs, its network and every running
// program. Same rules as Reads.swift: no permission, no file opened, no command
// run, nothing sent.
import Cocoa
import IOKit
import Metal
import Security
import SystemConfiguration

@_silgen_name("csr_get_active_config") private func csr_get_active_config(_ out: UnsafeMutablePointer<UInt32>) -> Int32

struct More: Equatable {
    var login = "", admin = false, timeZone = "", region = "", homeMade: Date?
    var programs: [String] = [], commands = 0
    var listening: [String] = [], connected: [String] = []
    var addresses: [String] = [], router = "", dns: [String] = [], vpn = false, proxy = false, certificates: [String] = []
    var hardwareID = "", networkID = "", bootID = ""
    var system = "", chip = "", cores = 0, memory: Int64 = 0, graphics: [String] = []
    var disk = "", diskSize: Int64 = 0, diskFree: Int64 = 0, screens: [String] = [], plugged: [String] = []
    var charge: Int?, cycles: Int?, charging = false
    var protected: Bool?, virtual = false

    static func read() -> More {
        var m = More()
        m.login = NSUserName(); m.admin = isAdmin
        m.timeZone = TimeZone.current.identifier
        m.region = Locale.current.region.flatMap { Locale.current.localizedString(forRegionCode: $0.identifier) } ?? ""
        m.homeMade = (try? FileManager.default.attributesOfItem(atPath: NSHomeDirectory()))?[.creationDate] as? Date
        readPrograms(&m); readNetwork(&m)
        m.certificates = certificates
        m.hardwareID = Reads.first("IOPlatformExpertDevice", "IOPlatformUUID") as? String ?? ""
        m.bootID = text("kern.bootsessionuuid")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        m.system = "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "") + " (\(text("kern.osversion")))"
        m.chip = text("machdep.cpu.brand_string"); m.cores = ProcessInfo.processInfo.processorCount
        m.memory = Int64(ProcessInfo.processInfo.physicalMemory)
        m.graphics = MTLCopyAllDevices().map(\.name)
        m.disk = (Reads.first("IONVMeController", "Model Number") as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        if let r = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]) {
            m.diskSize = Int64(r.volumeTotalCapacity ?? 0); m.diskFree = Int64(r.volumeAvailableCapacity ?? 0)
        }
        m.plugged = all("IOUSBHostDevice", "USB Product Name")
        let b = Reads.services("AppleSmartBattery"); defer { b.forEach { IOObjectRelease($0) } }
        if let s = b.first {
            if let now = Reads.prop(s, "CurrentCapacity") as? Int, let full = Reads.prop(s, "MaxCapacity") as? Int, full > 0 { m.charge = now * 100 / full }
            m.cycles = Reads.prop(s, "CycleCount") as? Int; m.charging = Reads.prop(s, "ExternalConnected") as? Bool ?? false
        }
        var c: UInt32 = 0
        if csr_get_active_config(&c) == 0 { m.protected = c == 0 }
        m.virtual = number("kern.hv_vmm_present") == 1
        return m
    }

    // MARK: Small helpers
    private static func text(_ key: String) -> String {
        var n = 0; guard sysctlbyname(key, nil, &n, nil, 0) == 0, n > 0 else { return "" }
        var b = [CChar](repeating: 0, count: n + 1); sysctlbyname(key, &b, &n, nil, 0)
        return String(cString: b)
    }
    private static func number(_ key: String) -> Int32 { var v: Int32 = 0, n = 4; return sysctlbyname(key, &v, &n, nil, 0) == 0 ? v : -1 }
    private static func all(_ cls: String, _ key: String) -> [String] {
        let s = Reads.services(cls); defer { s.forEach { IOObjectRelease($0) } }
        return Array(Set(s.compactMap { (Reads.prop($0, key) as? String)?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })).sorted()
    }
    private static var isAdmin: Bool {
        var n: Int32 = 128; var g = [Int32](repeating: 0, count: 128)
        guard let me = getpwuid(getuid()) else { return false }
        getgrouplist(me.pointee.pw_name, Int32(me.pointee.pw_gid), &g, &n)
        return g.prefix(Int(max(0, min(n, 128)))).contains(80)
    }
    /// Certificates somebody added and told this Mac to trust. Work laptops and traffic filters add these.
    private static var certificates: [String] {
        var names = Set<String>()
        for d in [SecTrustSettingsDomain.user, .admin] {
            var a: CFArray?
            guard SecTrustSettingsCopyCertificates(d, &a) == errSecSuccess, let list = a as? [SecCertificate] else { continue }
            for c in list { names.insert(SecCertificateCopySubjectSummary(c) as String? ?? "unnamed") }
        }
        return names.sorted()
    }

    // MARK: Programs, and who they talk to
    private static func readPrograms(_ m: inout More) {
        var pids = [pid_t](repeating: 0, count: 8192)
        let got = Int(proc_listallpids(&pids, Int32(pids.count * 4)))
        var names = Set<String>(), listen = Set<String>(), talk = Set<String>()
        var most: Int32 = 0, len = 4; sysctlbyname("kern.argmax", &most, &len, nil, 0)
        var args = [UInt8](repeating: 0, count: max(Int(most), 4096))
        for pid in pids.prefix(max(0, got)) where pid > 0 && pid != getpid() {
            let name = Reads.programName(pid)
            names.insert(name)
            // The command that started it. We count the ones we may read and keep nothing.
            var mib = [CTL_KERN, KERN_PROCARGS2, pid], n = args.count
            if sysctl(&mib, 3, &args, &n, nil, 0) == 0, n > 4 { m.commands += 1 }
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard size > 0 else { continue }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / MemoryLayout<proc_fdinfo>.stride)
            let used = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, size)
            for f in fds.prefix(max(0, Int(used) / MemoryLayout<proc_fdinfo>.stride)) where f.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                var s = socket_fdinfo(); let want = Int32(MemoryLayout<socket_fdinfo>.size)
                guard proc_pidfdinfo(pid, f.proc_fd, PROC_PIDFDSOCKETINFO, &s, want) == want, s.psi.soi_kind == Int32(SOCKINFO_TCP) else { continue }
                let t = s.psi.soi_proto.pri_tcp, i = t.tcpsi_ini
                if t.tcpsi_state == Int32(TSI_S_LISTEN) { listen.insert("\(name), port \(UInt16(truncatingIfNeeded: i.insi_lport).byteSwapped)") }
                else if t.tcpsi_state == Int32(TSI_S_ESTABLISHED), let a = far(i), !a.hasPrefix("127."), a != "::1", !a.hasPrefix("fe80") { talk.insert("\(name) to \(a)") }
            }
        }
        func sort(_ s: Set<String>) -> [String] { s.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } }
        m.programs = sort(names); m.listening = sort(listen); m.connected = sort(talk)
    }
    private static func far(_ i: in_sockinfo) -> String? {
        var b = [CChar](repeating: 0, count: 64)
        if i.insi_vflag & UInt8(INI_IPV4) != 0 { var a = i.insi_faddr.ina_46.i46a_addr4; return inet_ntop(AF_INET, &a, &b, 64) == nil ? nil : String(cString: b) }
        var a = i.insi_faddr.ina_6; return inet_ntop(AF_INET6, &a, &b, 64) == nil ? nil : String(cString: b)
    }

    // MARK: Network
    private static func readNetwork(_ m: inout More) {
        var list: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&list) == 0 {
            defer { freeifaddrs(list) }
            var p = list
            while let i = p {
                defer { p = i.pointee.ifa_next }
                guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), i.pointee.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
                var b = [CChar](repeating: 0, count: 64)
                a.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { s in var x = s.pointee.sin_addr; inet_ntop(AF_INET, &x, &b, 64) }
                m.addresses.append(String(cString: b))
                let name = String(cString: i.pointee.ifa_name)
                if ["utun", "ppp", "ipsec", "tun", "wg"].contains(where: name.hasPrefix) { m.vpn = true }
            }
        }
        func net(_ k: String) -> [String: Any] { SCDynamicStoreCopyValue(nil, "State:/Network/Global/\(k)" as CFString) as? [String: Any] ?? [:] }
        m.router = net("IPv4")["Router"] as? String ?? ""
        m.dns = net("DNS")["ServerAddresses"] as? [String] ?? []
        let x = SCDynamicStoreCopyProxies(nil) as? [String: Any] ?? [:]
        m.proxy = ["HTTPEnable", "HTTPSEnable", "SOCKSEnable", "ProxyAutoConfigEnable"].contains { (x[$0] as? Int ?? 0) == 1 }
        let cards = Reads.services("IONetworkInterface"); defer { cards.forEach { IOObjectRelease($0) } }
        for c in cards where Reads.prop(c, "BSD Name") as? String == "en0" {
            let d = IORegistryEntrySearchCFProperty(c, kIOServicePlane, "IOMACAddress" as CFString, kCFAllocatorDefault, IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)) as? Data
            m.networkID = d?.map { String(format: "%02x", $0) }.joined(separator: ":") ?? ""
        }
    }

    /// Invented, for the pictures in the README.
    static let demo = More(login: "robin", admin: true, timeZone: "Europe/Lisbon", region: "Portugal", homeMade: Date(timeIntervalSince1970: 1_741_000_000),
        programs: (1...214).map { "Program \($0)" }, commands: 187, listening: ["Music, port 7000", "node, port 3000"], connected: (1...17).map { "Safari to 192.0.2.\($0)" },
        addresses: ["192.0.2.44"], router: "192.0.2.1", dns: ["192.0.2.1"], vpn: false, proxy: false, certificates: [],
        hardwareID: "DEMO0000-0000-0000", networkID: "00:00:5e:00:53:01", bootID: "DEMO1111-1111-1111", system: "macOS 26.2 (25C56)", chip: "Apple M3 Pro", cores: 12,
        memory: 38_654_705_664, graphics: ["Apple M3 Pro"], disk: "APPLE SSD", diskSize: 494_000_000_000, diskFree: 121_000_000_000, screens: ["Built-in Display, 1512 by 982"],
        plugged: ["USB Keyboard"], charge: 82, cycles: 143, charging: false, protected: true, virtual: false)
}
