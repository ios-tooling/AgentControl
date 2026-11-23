import Foundation

/// One parsed HTTP/1.1 request.
struct HTTPRequest: Sendable {
	var method: String
	/// The request target as sent, such as `/mcp?x=1`.
	var target: String
	var version: String
	var headers: HTTPHeaders
	var body: Data

	/// The target without its query.
	var path: String {
		String(target.prefix { $0 != "?" })
	}

	/// Whether the client asked to close the connection after this request.
	var closesConnection: Bool {
		let connection = headers["Connection"]?.lowercased() ?? ""
		if version == "HTTP/1.0" { return !connection.contains("keep-alive") }
		return connection.contains("close")
	}
}

/// Header fields in arrival order, looked up without regard to case.
struct HTTPHeaders: Sendable {
	private(set) var fields: [(name: String, value: String)] = []

	init(_ fields: [(name: String, value: String)] = []) {
		self.fields = fields
	}

	/// The first field named `name`, compared case-insensitively.
	subscript(name: String) -> String? {
		fields.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value
	}

	mutating func add(_ name: String, _ value: String) {
		fields.append((name, value))
	}
}
