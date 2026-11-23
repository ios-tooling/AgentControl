import Foundation

/// Where a running server can be reached, and the token it requires, ready to show or log.
public struct AgentControlEndpoint: Sendable, Hashable {
	public let port: UInt16
	public let path: String
	public let token: String
	public let isLoopbackOnly: Bool
	/// The name a client should give the server, from the configured server name.
	public let clientName: String
	/// URLs for the MCP endpoint, best first: `localhost` when loopback only, otherwise each local-network IPv4
	/// address followed by `localhost`.
	public let urls: [URL]

	init(port: UInt16, path: String, token: String, isLoopbackOnly: Bool, serverName: String) {
		self.port = port
		self.path = path
		self.token = token
		self.isLoopbackOnly = isLoopbackOnly
		self.clientName = Self.clientName(from: serverName)
		let hosts = (isLoopbackOnly ? [] : LocalAddresses.ipv4()) + ["localhost"]
		self.urls = hosts.compactMap { URL(string: "http://\($0):\(port)\(path)") }
	}

	/// The preferred URL.
	public var url: URL { urls[0] }

	/// The `Authorization` header value every request must carry.
	public var authorizationHeader: String { "Bearer \(token)" }

	/// The command that registers this server with Claude Code.
	public func claudeCommand(url: URL? = nil) -> String {
		"claude mcp add --transport http \(clientName) \((url ?? self.url).absoluteString) --header \"Authorization: \(authorizationHeader)\""
	}

	/// A `curl` command that lists the tools, for a quick check from a terminal.
	public func curlListTools(url: URL? = nil) -> String {
		let body = #"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#
		return "curl -s \((url ?? self.url).absoluteString) -H \"Authorization: \(authorizationHeader)\" -H 'Content-Type: application/json' -d '\(body)'"
	}

	/// Several lines for the console or a debug screen: the URLs, the token and the Claude Code command.
	public var summary: String {
		var lines = ["AgentControl listening on \(isLoopbackOnly ? "loopback only" : "all interfaces"), port \(port)"]
		lines += urls.map { "  \($0.absoluteString)" }
		lines.append("  token: \(token)")
		lines.append("  \(claudeCommand())")
		return lines.joined(separator: "\n")
	}

	/// Lowercase letters, digits and hyphens, as Claude Code expects of a server name.
	static func clientName(from serverName: String) -> String {
		let mapped = serverName.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? String($0) : "-" }.joined()
		let collapsed = mapped.split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
		return collapsed.isEmpty ? "app" : collapsed
	}
}
