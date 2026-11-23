import Foundation

/// A JSON-RPC error, with the HTTP status it is sent under.
struct RPCError: Error, Sendable {
	let code: Int
	let message: String
	var data: JSONValue?
	var status: Int
	/// The id of the request that failed, when it could be read before the failure.
	var requestID: RPCID?

	static func parse(_ message: String) -> RPCError {
		RPCError(code: -32700, message: message, status: 400)
	}

	static func invalidRequest(_ message: String, status: Int = 400) -> RPCError {
		RPCError(code: -32600, message: message, status: status)
	}

	static func methodNotFound(_ method: String, status: Int) -> RPCError {
		RPCError(code: -32601, message: "Method not found: \(method)", status: status)
	}

	/// Invalid params; sent as 200 unless the request itself is malformed (such as missing `_meta` fields).
	static func invalidParams(_ message: String, status: Int = 200) -> RPCError {
		RPCError(code: -32602, message: message, status: status)
	}

	static func internalError(_ message: String) -> RPCError {
		RPCError(code: -32603, message: message, status: 500)
	}

	/// The HTTP headers disagree with the body, or a required header is missing (2026-07-28).
	static func headerMismatch(_ message: String) -> RPCError {
		RPCError(code: -32020, message: "Header mismatch: \(message)", status: 400)
	}

	/// The requested protocol version is not one this server speaks (2026-07-28).
	static func unsupportedVersion(_ requested: String) -> RPCError {
		let supported = JSONValue.array(ProtocolVersion.supported.map { .string($0) })
		return RPCError(code: -32022, message: "Unsupported protocol version", data: ["supported": supported, "requested": .string(requested)], status: 400)
	}

	var payload: JSONValue {
		var members: [String: JSONValue] = ["code": .int(code), "message": .string(message)]
		if let data { members["data"] = data }
		return .object(members)
	}
}

/// A JSON-RPC request id: a string or an integer, never null.
enum RPCID: Sendable, Hashable {
	case int(Int)
	case string(String)

	init?(_ value: JSONValue) {
		switch value {
		case .string(let text): self = .string(text)
		case .int(let number): self = .int(number)
		default: return nil
		}
	}

	var json: JSONValue {
		switch self {
		case .int(let number): .int(number)
		case .string(let text): .string(text)
		}
	}
}

/// JSON-RPC response bodies.
enum RPCReply {
	static func result(_ result: JSONValue, id: RPCID) -> HTTPResponse {
		.json(["jsonrpc": "2.0", "id": id.json, "result": result])
	}

	/// An error response; it has no `id` when the request's id could not be read.
	static func error(_ error: RPCError, id: RPCID?) -> HTTPResponse {
		var members: [String: JSONValue] = ["jsonrpc": "2.0", "error": error.payload]
		if let id { members["id"] = id.json }
		return .json(.object(members), status: error.status)
	}
}
