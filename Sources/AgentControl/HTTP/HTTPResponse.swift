import Foundation

/// One HTTP/1.1 response, always sent with a `Content-Length`.
struct HTTPResponse: Sendable {
	var status: Int
	var headers: HTTPHeaders
	var body: Data

	init(status: Int, headers: HTTPHeaders = HTTPHeaders(), body: Data = Data()) {
		self.status = status
		self.headers = headers
		self.body = body
	}

	/// A JSON body.
	static func json(_ value: JSONValue, status: Int = 200) -> HTTPResponse {
		var headers = HTTPHeaders()
		headers.add("Content-Type", "application/json")
		return HTTPResponse(status: status, headers: headers, body: (try? value.jsonData()) ?? Data("null".utf8))
	}

	/// A plain-text body, for answers outside MCP such as an unknown path.
	static func text(_ text: String, status: Int) -> HTTPResponse {
		var headers = HTTPHeaders()
		headers.add("Content-Type", "text/plain; charset=utf-8")
		return HTTPResponse(status: status, headers: headers, body: Data(text.utf8))
	}

	/// The bytes on the wire.
	func serialized(keepAlive: Bool) -> Data {
		var head = "HTTP/1.1 \(status) \(Self.reason(for: status))\r\n"
		for field in headers.fields { head += "\(field.name): \(field.value)\r\n" }
		head += "Content-Length: \(body.count)\r\n"
		head += "Cache-Control: no-store\r\n"
		head += "Connection: \(keepAlive ? "keep-alive" : "close")\r\n\r\n"
		return Data(head.utf8) + body
	}

	static let continueLine = Data("HTTP/1.1 100 Continue\r\n\r\n".utf8)

	static func reason(for status: Int) -> String {
		switch status {
		case 200: "OK"
		case 202: "Accepted"
		case 400: "Bad Request"
		case 401: "Unauthorized"
		case 403: "Forbidden"
		case 404: "Not Found"
		case 405: "Method Not Allowed"
		case 413: "Content Too Large"
		case 415: "Unsupported Media Type"
		case 431: "Request Header Fields Too Large"
		case 500: "Internal Server Error"
		case 501: "Not Implemented"
		default: "Status"
		}
	}
}
