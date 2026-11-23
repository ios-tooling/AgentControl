import Foundation

/// The MCP methods this server implements, shaped for the revision the request was made under.
struct MCPMethods {
	let settings: MCPRouter.Settings
	let registry: ToolRegistry
	let era: ProtocolEra

	/// `server/discover` (2026-07-28; answered for legacy clients too).
	func discover() -> JSONValue {
		var result: [String: JSONValue] = [
			"supportedVersions": .array(ProtocolVersion.supported.map { .string($0) }),
			"capabilities": ["tools": [:]],
		]
		if let instructions = settings.instructions { result["instructions"] = .string(instructions) }
		return cacheable(.object(result))
	}

	/// `tools/list`: every tool, sorted by name, on a single page.
	func listTools() -> JSONValue {
		cacheable(["tools": .array(registry.all.map(\.definition))])
	}

	/// `tools/call`. An unknown tool or malformed params is a protocol error; bad arguments, a thrown error or a
	/// failure the tool reports come back as a result with `isError`, so the agent can read it and try again.
	func callTool(_ params: [String: JSONValue]) async throws(RPCError) -> JSONValue {
		guard let name = params["name"]?.stringValue else { throw .invalidParams("tools/call needs params.name.") }
		guard let tool = registry.tool(named: name) else { throw .invalidParams("Unknown tool: \(name)") }
		let arguments: [String: JSONValue]
		switch params["arguments"] {
		case nil, .null?: arguments = [:]
		case .object(let members)?: arguments = members
		default: throw .invalidParams("params.arguments must be an object.")
		}
		let issues = SchemaValidator.issues(in: .object(arguments), against: tool.inputSchema)
		guard issues.isEmpty else {
			return ToolResult.failure("Invalid arguments for \(name):\n- " + issues.joined(separator: "\n- ")).payload
		}
		do {
			return try await tool.handler(ToolArguments(arguments)).payload
		} catch {
			return ToolResult.failure("\(name) failed: \(error.localizedDescription)").payload
		}
	}

	/// Adds what every 2026-07-28 result carries: `resultType` and the server's identity in `_meta`.
	func decorate(_ result: JSONValue) -> JSONValue {
		guard era.isModern, case .object(var members) = result else { return result }
		members["resultType"] = "complete"
		let serverInfo: JSONValue = ["name": .string(settings.serverName), "version": .string(settings.serverVersion)]
		members["_meta"] = [ProtocolVersion.MetaKey.serverInfo: serverInfo]
		return .object(members)
	}

	/// The 2026-07-28 caching hints: the tool list can change at any moment and depends on the token, so it is
	/// immediately stale and private.
	private func cacheable(_ result: JSONValue) -> JSONValue {
		guard era.isModern, case .object(var members) = result else { return result }
		members["ttlMs"] = 0
		members["cacheScope"] = "private"
		return .object(members)
	}
}
