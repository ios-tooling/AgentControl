@testable import AgentControl
import Foundation

/// Runs `body` against a server on a free loopback port with a fixed token and two example tools, then stops it.
func withTestServer(_ body: (AgentControlServer, MCPClient) async throws -> Void) async throws {
	let configuration = AgentControlConfiguration(port: 0, token: TestServer.token, reachability: .loopback, serverName: "Test Server", serverVersion: "9.9", instructions: "Test instructions.")
	let server = AgentControlServer(configuration: configuration)
	try TestServer.registerExamples(on: server)
	let endpoint = try await server.start()
	do {
		try await body(server, MCPClient(url: endpoint.url, token: TestServer.token))
	} catch {
		await server.stop()
		throw error
	}
	await server.stop()
}

enum TestServer {
	static let token = "test-token-0123456789"

	static func registerExamples(on server: AgentControlServer) throws {
		try server.register(name: "echo", description: "Returns its text.", inputSchema: .objectSchema(["text": .stringSchema("Text to return.")], required: ["text"])) { arguments in
			.text(arguments.string("text") ?? "")
		}
		try server.register(name: "add", description: "Adds two integers.", inputSchema: .objectSchema(["a": .integerSchema("First."), "b": .integerSchema("Second.", maximum: 1000)], required: ["a", "b"])) { arguments in
			.json(["sum": .int((arguments.int("a") ?? 0) + (arguments.int("b") ?? 0))])
		}
	}

	/// The headers a 2026-07-28 client sends for `method` (and `name`, for `tools/call`).
	static func modernHeaders(_ method: String, name: String? = nil, version: String = "2026-07-28") -> [String: String] {
		var headers = ["MCP-Protocol-Version": version, "Mcp-Method": method]
		if let name { headers["Mcp-Name"] = name }
		return headers
	}

	/// A 2026-07-28 request body, with the required `_meta`.
	static func modernRequest(_ method: String, params: [String: JSONValue] = [:], version: String = "2026-07-28", id: Int = 1) -> JSONValue {
		var members = params
		members["_meta"] = [
			"io.modelcontextprotocol/protocolVersion": .string(version),
			"io.modelcontextprotocol/clientInfo": ["name": "AgentControlTests", "version": "1"],
			"io.modelcontextprotocol/clientCapabilities": [:],
		]
		return ["jsonrpc": "2.0", "id": .int(id), "method": .string(method), "params": .object(members)]
	}
}

extension MCPClient.Reply {
	/// The text of every text item in a tool result.
	var resultText: String {
		(result?["content"]?.arrayValue ?? []).compactMap { $0["text"]?.stringValue }.joined(separator: "\n")
	}

	var isToolError: Bool { result?["isError"]?.boolValue == true }
}
