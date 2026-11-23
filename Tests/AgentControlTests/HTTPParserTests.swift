@testable import AgentControl
import Foundation
import Testing

@Suite("HTTP request parsing")
struct HTTPParserTests {
	private func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

	@Test("A request with Content-Length is read whole, and bytes after it are left")
	func contentLength() throws {
		let raw = bytes("POST /mcp?x=1 HTTP/1.1\r\nHost: a\r\ncontent-length: 4\r\n\r\nabcdGET")
		guard case .complete(let request, let consumed) = try HTTPRequestParser.parse(raw) else { Issue.record("incomplete"); return }
		#expect(request.method == "POST")
		#expect(request.path == "/mcp")
		#expect(request.headers["Content-Length"] == "4")
		#expect(request.body == Data("abcd".utf8))
		#expect(consumed == raw.count - 3)
	}

	@Test("A request is incomplete until its head and body have arrived")
	func incomplete() throws {
		let raw = bytes("POST /mcp HTTP/1.1\r\nContent-Length: 10\r\nExpect: 100-continue\r\n\r\nabc")
		guard case .incomplete(let expectsContinue) = try HTTPRequestParser.parse(raw) else { Issue.record("complete"); return }
		#expect(expectsContinue)
		guard case .incomplete(false) = try HTTPRequestParser.parse(bytes("POST /mcp HTTP/1.1\r\nHost")) else { Issue.record("complete"); return }
	}

	@Test("A chunked body is joined and trailers are skipped")
	func chunked() throws {
		let raw = bytes("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n4\r\nWiki\r\n6;ext=1\r\npedia \r\n0\r\nX-Trailer: 1\r\n\r\n")
		guard case .complete(let request, let consumed) = try HTTPRequestParser.parse(raw) else { Issue.record("incomplete"); return }
		#expect(request.body == Data("Wikipedia ".utf8))
		#expect(consumed == raw.count)
		guard case .incomplete = try HTTPRequestParser.parse(Array(raw.dropLast(3))) else { Issue.record("complete"); return }
	}

	@Test("Bad requests are refused with the right status", arguments: [
		("NONSENSE\r\n\r\n", 400),
		("POST /mcp HTTP/1.1\r\nContent-Length: -1\r\n\r\n", 400),
		("POST /mcp HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\n", 413),
		("POST /mcp HTTP/1.1\r\nBadHeader\r\n\r\n", 400),
		("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n", 400),
	])
	func failures(text: String, status: Int) {
		#expect(throws: HTTPRequestParser.Failure.self) { try HTTPRequestParser.parse(bytes(text)) }
		do {
			_ = try HTTPRequestParser.parse(bytes(text))
		} catch {
			#expect(error.status == status)
		}
	}

	@Test("Connection handling follows HTTP/1.1 and HTTP/1.0 defaults")
	func connectionClose() throws {
		func request(_ text: String) throws -> HTTPRequest {
			guard case .complete(let request, _) = try HTTPRequestParser.parse(bytes(text)) else { throw ToolError("incomplete") }
			return request
		}
		#expect(try !request("GET / HTTP/1.1\r\n\r\n").closesConnection)
		#expect(try request("GET / HTTP/1.1\r\nConnection: close\r\n\r\n").closesConnection)
		#expect(try request("GET / HTTP/1.0\r\n\r\n").closesConnection)
		#expect(try !request("GET / HTTP/1.0\r\nConnection: keep-alive\r\n\r\n").closesConnection)
	}

	@Test("A response is serialized with its length and connection header")
	func response() {
		let text = String(decoding: HTTPResponse.text("hi", status: 404).serialized(keepAlive: false), as: UTF8.self)
		#expect(text.hasPrefix("HTTP/1.1 404 Not Found\r\n"))
		#expect(text.contains("Content-Length: 2\r\n"))
		#expect(text.contains("Connection: close\r\n"))
		#expect(text.hasSuffix("\r\n\r\nhi"))
	}
}
