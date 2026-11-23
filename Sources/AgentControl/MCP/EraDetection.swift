import Foundation

/// Works out which MCP revision a request was made under, and checks what that revision requires of it.
enum EraDetection {
	/// Methods whose target is mirrored into the `Mcp-Name` header in the 2026-07-28 revision.
	private static let namedMethods: [String: String] = ["tools/call": "name", "resources/read": "uri", "prompts/get": "name"]

	/// A request whose `_meta` names a protocol version is modern; anything else is legacy, with the version taken
	/// from the `MCP-Protocol-Version` header (2025-03-26 when absent).
	static func era(method: String, params: [String: JSONValue], headers: HTTPHeaders) throws(RPCError) -> ProtocolEra {
		let meta = params["_meta"]?.objectValue ?? [:]
		guard let versionValue = meta[ProtocolVersion.MetaKey.protocolVersion] else {
			return try legacyEra(headers: headers)
		}
		guard let version = versionValue.stringValue else {
			throw .invalidParams("_meta[\"\(ProtocolVersion.MetaKey.protocolVersion)\"] must be a string.", status: 400)
		}
		try checkHeaders(version: version, method: method, params: params, headers: headers)
		guard ProtocolVersion.modern.contains(version) else { throw .unsupportedVersion(version) }
		guard meta[ProtocolVersion.MetaKey.clientCapabilities]?.objectValue != nil else {
			throw .invalidParams("_meta[\"\(ProtocolVersion.MetaKey.clientCapabilities)\"] is required.", status: 400)
		}
		return .modern(version)
	}

	private static func legacyEra(headers: HTTPHeaders) throws(RPCError) -> ProtocolEra {
		let version = headers["MCP-Protocol-Version"] ?? ProtocolVersion.assumedWithoutHeader
		if ProtocolVersion.legacy.contains(version) { return .legacy(version) }
		if ProtocolVersion.modern.contains(version) {
			throw .invalidParams("A \(version) request must carry _meta[\"\(ProtocolVersion.MetaKey.protocolVersion)\"].", status: 400)
		}
		throw .unsupportedVersion(version)
	}

	/// The 2026-07-28 rule: `MCP-Protocol-Version`, `Mcp-Method` and, where it applies, `Mcp-Name` must be present
	/// and match the body.
	private static func checkHeaders(version: String, method: String, params: [String: JSONValue], headers: HTTPHeaders) throws(RPCError) {
		guard let headerVersion = headers["MCP-Protocol-Version"] else { throw .headerMismatch("MCP-Protocol-Version header is missing.") }
		guard headerVersion == version else {
			throw .headerMismatch("MCP-Protocol-Version header value '\(headerVersion)' does not match body value '\(version)'.")
		}
		guard let headerMethod = headers["Mcp-Method"] else { throw .headerMismatch("Mcp-Method header is missing.") }
		guard headerMethod == method else {
			throw .headerMismatch("Mcp-Method header value '\(headerMethod)' does not match body value '\(method)'.")
		}
		guard let key = namedMethods[method], let bodyName = params[key]?.stringValue else { return }
		guard let rawName = headers["Mcp-Name"] else { throw .headerMismatch("Mcp-Name header is missing.") }
		guard let headerName = decodedHeaderValue(rawName) else { throw .headerMismatch("Mcp-Name header is not valid.") }
		guard headerName == bodyName else {
			throw .headerMismatch("Mcp-Name header value '\(headerName)' does not match body value '\(bodyName)'.")
		}
	}

	/// A header value, decoded from the `=?base64?…?=` form when it uses it.
	static func decodedHeaderValue(_ value: String) -> String? {
		guard value.hasPrefix("=?base64?"), value.hasSuffix("?="), value.count >= 11 else { return value }
		let encoded = value.dropFirst(9).dropLast(2)
		guard let data = Data(base64Encoded: String(encoded)) else { return nil }
		return String(data: data, encoding: .utf8)
	}
}
