import Foundation

/// The checks every request passes: path, `Origin`, bearer token, then method. None of them needs the body, so the
/// connection runs them as soon as a request's head has arrived (`MCPRouter.screen`): a refused request's body is
/// never waited for, and no more of it is buffered than arrived with the head. A request whose body came with its
/// head is checked once, by `MCPRouter.respond`.
enum RequestGate {
	static func refusal(for request: HTTPRequest, settings: MCPRouter.Settings) -> HTTPResponse? {
		guard request.path == settings.path else {
			return .text("Not found. The MCP endpoint is \(settings.path).", status: 404)
		}
		if let origin = request.headers["Origin"], !settings.allowedOrigins.contains(origin) {
			return RPCReply.error(.invalidRequest("Forbidden: origin \(origin) is not allowed.", status: 403), id: nil)
		}
		guard isAuthorized(request.headers["Authorization"], token: settings.token) else {
			var response = RPCReply.error(.invalidRequest("Unauthorized: send the server's token as \"Authorization: Bearer <token>\".", status: 401), id: nil)
			response.headers.add("WWW-Authenticate", "Bearer realm=\"AgentControl\"")
			return response
		}
		guard request.method == "POST" else {
			var response = RPCReply.error(.invalidRequest("Method not allowed: this endpoint accepts POST only, without SSE streams or sessions.", status: 405), id: nil)
			response.headers.add("Allow", "POST")
			return response
		}
		return nil
	}

	/// Compares the bearer token in constant time.
	static func isAuthorized(_ authorization: String?, token: String) -> Bool {
		guard let authorization else { return false }
		let parts = authorization.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
		guard parts.count == 2, parts[0].caseInsensitiveCompare("Bearer") == .orderedSame else { return false }
		let offered = Array(parts[1].trimmingCharacters(in: .whitespaces).utf8)
		let expected = Array(token.utf8)
		guard offered.count == expected.count else { return false }
		return zip(offered, expected).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
	}
}
