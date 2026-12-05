import Darwin

/// Directed broadcast addresses of the active IPv4 interfaces.
public enum InterfaceList {
    public static func broadcastHosts() -> [String] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return [] }
        defer { freeifaddrs(head) }
        var hosts: [String] = []
        for pointer in sequence(first: head, next: { $0?.pointee.ifa_next }).compactMap({ $0 }) {
            let interface = pointer.pointee
            let flags = Int32(interface.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_BROADCAST != 0, flags & IFF_LOOPBACK == 0,
                let address = ipv4(interface.ifa_addr), let mask = ipv4(interface.ifa_netmask),
                let host = directedBroadcast(address: address, mask: mask), !hosts.contains(host)
            else { continue }
            hosts.append(host)
        }
        return hosts
    }

    /// Host-order addresses. Nil when the network has no broadcast address (/31, /32).
    static func directedBroadcast(address: UInt32, mask: UInt32) -> String? {
        guard ~mask > 1 else { return nil }
        return dotted(address | ~mask)
    }

    /// Unlike `inet_ntoa`, shares no buffer between threads.
    static func dotted(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String((address >> $0) & 0xFF) }.joined(separator: ".")
    }

    private static func ipv4(_ pointer: UnsafeMutablePointer<sockaddr>?) -> UInt32? {
        guard let pointer, pointer.pointee.sa_family == sa_family_t(AF_INET) else { return nil }
        return pointer.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
        }
    }
}
