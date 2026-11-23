import Foundation

/// One JSON-RPC message posted by a client.
enum IncomingMessage: Sendable {
	case request(id: RPCID, method: String, params: [String: JSONValue])
	/// A notification or a client response; both are acknowledged with 202 and otherwise ignored.
	case acknowledgement

	/// Reads a POST body; batches (JSON arrays) are refused, as MCP has not allowed them since 2025-06-18.
	init(body: Data) throws(RPCError) {
		let json: JSONValue
		do {
			json = try JSONValue(data: body)
		} catch {
			throw .parse("Parse error: the body is not valid JSON.")
		}
		guard case .object(let message) = json else {
			throw .invalidRequest("The body must be a single JSON-RPC object; batches are not supported.")
		}
		let id = message["id"].flatMap(RPCID.init)
		guard message["jsonrpc"] == "2.0" else { throw Self.invalid("\"jsonrpc\" must be \"2.0\".", id: id) }
		guard let methodValue = message["method"] else {
			if message["id"] != nil, message["result"] != nil || message["error"] != nil {
				self = .acknowledgement
				return
			}
			throw Self.invalid("A request needs a \"method\".", id: id)
		}
		guard let method = methodValue.stringValue else { throw Self.invalid("\"method\" must be a string.", id: id) }
		let params: [String: JSONValue]
		switch message["params"] {
		case nil: params = [:]
		case .object(let members)?: params = members
		default: throw Self.invalid("\"params\" must be an object.", id: id)
		}
		guard let rawID = message["id"] else {
			self = .acknowledgement
			return
		}
		guard let id = RPCID(rawID) else { throw .invalidRequest("\"id\" must be a string or an integer.") }
		self = .request(id: id, method: method, params: params)
	}

	private static func invalid(_ message: String, id: RPCID?) -> RPCError {
		var error = RPCError.invalidRequest(message)
		error.requestID = id
		return error
	}
}
