import Foundation

/// Reads HTTP/1.1 requests from the bytes received so far on a connection.
enum HTTPRequestParser {
	static let maximumHeadBytes = 64 * 1024
	static let maximumBodyBytes = 16 * 1024 * 1024

	enum Outcome: Sendable {
		/// More bytes are needed; `expectsContinue` when the client waits for `100 Continue` before sending its body.
		case incomplete(expectsContinue: Bool)
		/// A whole request, and how many bytes of the buffer it used.
		case complete(HTTPRequest, consumed: Int)
	}

	/// A request that cannot be read; answered with `status`, then the connection is closed.
	struct Failure: Error, Sendable {
		let status: Int
		let message: String
	}

	static func parse(_ buffer: [UInt8]) throws(Failure) -> Outcome {
		guard let headEnd = range(of: [13, 10, 13, 10], in: buffer, from: 0) else {
			if buffer.count > maximumHeadBytes { throw Failure(status: 431, message: "Request header is too large.") }
			return .incomplete(expectsContinue: false)
		}
		var request = try head(String(decoding: buffer[0..<headEnd], as: UTF8.self))
		let bodyStart = headEnd + 4
		let expectsContinue = request.headers["Expect"]?.lowercased() == "100-continue"
		if request.headers["Transfer-Encoding"]?.lowercased().contains("chunked") == true {
			guard let (body, end) = try ChunkedBody.decode(buffer, from: bodyStart, limit: maximumBodyBytes) else {
				return .incomplete(expectsContinue: expectsContinue)
			}
			request.body = body
			return .complete(request, consumed: end)
		}
		let length = try contentLength(request.headers)
		guard buffer.count - bodyStart >= length else { return .incomplete(expectsContinue: expectsContinue) }
		request.body = Data(buffer[bodyStart..<(bodyStart + length)])
		return .complete(request, consumed: bodyStart + length)
	}

	/// The request's head (with an empty body) once all of it has arrived, whether or not the body has; nil before.
	static func head(of buffer: [UInt8]) throws(Failure) -> HTTPRequest? {
		guard let headEnd = range(of: [13, 10, 13, 10], in: buffer, from: 0) else { return nil }
		return try head(String(decoding: buffer[0..<headEnd], as: UTF8.self))
	}

	private static func head(_ text: String) throws(Failure) -> HTTPRequest {
		let lines = text.components(separatedBy: "\r\n")
		let parts = lines[0].split(separator: " ", omittingEmptySubsequences: true).map(String.init)
		guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else { throw Failure(status: 400, message: "Malformed request line.") }
		var headers = HTTPHeaders()
		for line in lines.dropFirst() where !line.isEmpty {
			guard let colon = line.firstIndex(of: ":") else { throw Failure(status: 400, message: "Malformed header line.") }
			let name = line[..<colon].trimmingCharacters(in: .whitespaces)
			let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
			headers.add(name, value)
		}
		return HTTPRequest(method: parts[0], target: parts[1], version: parts[2], headers: headers, body: Data())
	}

	private static func contentLength(_ headers: HTTPHeaders) throws(Failure) -> Int {
		guard let text = headers["Content-Length"] else { return 0 }
		guard let length = Int(text), length >= 0 else { throw Failure(status: 400, message: "Invalid Content-Length.") }
		guard length <= maximumBodyBytes else { throw Failure(status: 413, message: "Request body is too large.") }
		return length
	}

	/// The index where `pattern` first occurs in `buffer` at or after `start`.
	static func range(of pattern: [UInt8], in buffer: [UInt8], from start: Int) -> Int? {
		guard buffer.count >= pattern.count, start <= buffer.count - pattern.count else { return nil }
		for index in start...(buffer.count - pattern.count) where buffer[index] == pattern[0] {
			if buffer[index..<(index + pattern.count)].elementsEqual(pattern) { return index }
		}
		return nil
	}
}
