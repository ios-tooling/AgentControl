import Darwin
import Foundation

/// The device's IPv4 addresses on Wi-Fi, Ethernet and Personal Hotspot interfaces, without link-local ones.
enum LocalAddresses {
	static func ipv4() -> [String] {
		var first: UnsafeMutablePointer<ifaddrs>?
		guard getifaddrs(&first) == 0, let first else { return [] }
		defer { freeifaddrs(first) }
		var found: [String] = []
		for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
			let entry = pointer.pointee
			let flags = Int32(entry.ifa_flags)
			let name = String(cString: entry.ifa_name)
			guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
			guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0 else { continue }
			guard name.hasPrefix("en") || name.hasPrefix("bridge") else { continue }
			var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
			guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
			let text = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
			if !text.hasPrefix("169.254.") { found.append(text) }
		}
		return found
	}
}
