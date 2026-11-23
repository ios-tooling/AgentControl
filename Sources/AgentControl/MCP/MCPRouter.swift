import Foundation

/// Turns each HTTP request into an MCP answer: the endpoint checks first, then JSON-RPC dispatch.
struct MCPRouter: Sendable {
	struct Settings: Sendable {
		var path: String
		var token: String
		var allowedOrigins: Set<String>
		var serverName: String
		var serverVersion: String
		var instructions: String?
	}

	let settings: Settings
	let registry: ToolRegistry

	/// The endpoint checks alone, for a request whose body has not all arrived yet.
	func screen(_ head: HTTPRequest) -> HTTPResponse? {
		RequestGate.refusal(for: head, settings: settings)
	}

	func respond(to request: HTTPRequest) async -> HTTPResponse {
		if let refusal = RequestGate.refusal(for: request, settings: settings) { return refusal }
		let message: IncomingMessage
		do {
			message = try IncomingMessage(body: request.body)
		} catch {
			return RPCReply.error(error, id: error.requestID)
		}
		guard case .request(let id, let method, let params) = message else { return HTTPResponse(status: 202) }
		do {
			return RPCReply.result(try await result(method: method, params: params, headers: request.headers), id: id)
		} catch {
			return RPCReply.error(error, id: id)
		}
	}

	private func result(method: String, params: [String: JSONValue], headers: HTTPHeaders) async throws(RPCError) -> JSONValue {
		if method == "initialize" { return initializeResult(params) }
		let era = try EraDetection.era(method: method, params: params, headers: headers)
		let methods = MCPMethods(settings: settings, registry: registry, era: era)
		switch method {
		case "server/discover": return methods.decorate(methods.discover())
		case "tools/list": return methods.decorate(methods.listTools())
		case "tools/call": return methods.decorate(try await methods.callTool(params))
		case "ping" where !era.isModern: return [:]
		default: throw .methodNotFound(method, status: era.isModern ? 404 : 200)
		}
	}

	/// The legacy handshake: answers with the client's version when it is one this server speaks, otherwise the
	/// latest legacy version, as the 2025-11-25 lifecycle rules say.
	private func initializeResult(_ params: [String: JSONValue]) -> JSONValue {
		let requested = params["protocolVersion"]?.stringValue ?? ""
		let version = ProtocolVersion.legacy.contains(requested) ? requested : ProtocolVersion.latestLegacy
		var result: [String: JSONValue] = [
			"protocolVersion": .string(version),
			"capabilities": ["tools": ["listChanged": false]],
			"serverInfo": ["name": .string(settings.serverName), "version": .string(settings.serverVersion)],
		]
		if let instructions = settings.instructions { result["instructions"] = .string(instructions) }
		return .object(result)
	}
}
