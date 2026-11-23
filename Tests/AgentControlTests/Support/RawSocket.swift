import Darwin
import Foundation

/// A plain TCP client for sending bytes no HTTP library would send, such as a head whose body never follows.
enum RawSocket {
	struct Failure: Error {
		let reason: String
	}

	/// Connects to `127.0.0.1:port`, sends `text`, and returns what comes back until the server closes the connection
	/// or `timeout` passes with nothing more.
	static func exchange(_ text: String, port: UInt16, timeout: Duration = .seconds(3)) async throws -> String {
		try await Task.detached { try blockingExchange(text, port: port, timeout: timeout) }.value
	}

	private static func blockingExchange(_ text: String, port: UInt16, timeout: Duration) throws -> String {
		let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
		guard socket >= 0 else { throw Failure(reason: "socket() failed") }
		defer { close(socket) }
		var wait = timeval(tv_sec: Int(timeout.components.seconds), tv_usec: 0)
		setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
		var address = sockaddr_in()
		address.sin_family = sa_family_t(AF_INET)
		address.sin_port = port.bigEndian
		address.sin_addr.s_addr = inet_addr("127.0.0.1")
		let connected = withUnsafePointer(to: &address) { pointer in
			pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
		}
		guard connected == 0 else { throw Failure(reason: "connect() failed") }
		let bytes = Array(text.utf8)
		guard send(socket, bytes, bytes.count, 0) == bytes.count else { throw Failure(reason: "send() failed") }
		var received: [UInt8] = []
		var buffer = [UInt8](repeating: 0, count: 4096)
		while true {
			let count = recv(socket, &buffer, buffer.count, 0)
			guard count > 0 else { break }
			received += buffer.prefix(count)
		}
		return String(decoding: received, as: UTF8.self)
	}
}
