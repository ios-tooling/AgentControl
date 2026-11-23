import Foundation

/// Decodes a `Transfer-Encoding: chunked` body.
enum ChunkedBody {
	private static let lineEnd: [UInt8] = [13, 10]

	/// The body and the index just past it (after any trailers), or nil when more bytes are needed.
	static func decode(_ buffer: [UInt8], from start: Int, limit: Int) throws(HTTPRequestParser.Failure) -> (Data, Int)? {
		var body = Data()
		var index = start
		while true {
			guard let sizeEnd = HTTPRequestParser.range(of: lineEnd, in: buffer, from: index) else { return nil }
			let sizeText = String(decoding: buffer[index..<sizeEnd], as: UTF8.self).prefix { $0 != ";" }
			guard let size = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16), size >= 0 else {
				throw .init(status: 400, message: "Invalid chunk size.")
			}
			index = sizeEnd + 2
			if size == 0 { return trailers(buffer, from: index).map { (body, $0) } }
			// Compared without adding, so a chunk size near Int.max cannot overflow.
			guard size <= limit - body.count else { throw .init(status: 413, message: "Request body is too large.") }
			guard buffer.count >= index + size + 2 else { return nil }
			body.append(contentsOf: buffer[index..<(index + size)])
			guard buffer[index + size] == 13, buffer[index + size + 1] == 10 else {
				throw .init(status: 400, message: "Chunk is not followed by CRLF.")
			}
			index += size + 2
		}
	}

	/// Skips trailer fields up to the empty line; returns the index after it, or nil when more bytes are needed.
	private static func trailers(_ buffer: [UInt8], from start: Int) -> Int? {
		var index = start
		while true {
			guard let end = HTTPRequestParser.range(of: lineEnd, in: buffer, from: index) else { return nil }
			if end == index { return end + 2 }
			index = end + 2
		}
	}
}
