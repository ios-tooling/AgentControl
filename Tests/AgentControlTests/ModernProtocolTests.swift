@testable import AgentControl
import Foundation
import Testing

@Suite("2026-07-28 requests over HTTP")
struct ModernProtocolTests {
	@Test("tools/list carries resultType, serverInfo and caching hints")
	func listTools() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(TestServer.modernRequest("tools/list"), headers: TestServer.modernHeaders("tools/list"))
			#expect(reply.status == 200)
			#expect(reply.result?["resultType"] == "complete")
			#expect(reply.result?["ttlMs"] == 0)
			#expect(reply.result?["cacheScope"] == "private")
			#expect(reply.result?["_meta"]?["io.modelcontextprotocol/serverInfo"]?["version"] == "9.9")
			#expect(reply.result?["tools"]?.arrayValue?.count == 4)
		}
	}

	@Test("tools/call works with matching Mcp-Name, including the base64 form")
	func callTool() async throws {
		try await withTestServer { _, client in
			let request = TestServer.modernRequest("tools/call", params: ["name": "echo", "arguments": ["text": "hi"]])
			let plain = try await client.post(request, headers: TestServer.modernHeaders("tools/call", name: "echo"))
			#expect(plain.resultText == "hi")
			#expect(plain.result?["resultType"] == "complete")
			let encoded = "=?base64?\(Data("echo".utf8).base64EncodedString())?="
			let based = try await client.post(request, headers: TestServer.modernHeaders("tools/call", name: encoded))
			#expect(based.resultText == "hi")
		}
	}

	@Test("Headers that are missing or disagree with the body are refused with HeaderMismatch", arguments: [
		["MCP-Protocol-Version": "2026-07-28", "Mcp-Method": "tools/call"],
		["MCP-Protocol-Version": "2026-07-28", "Mcp-Method": "tools/call", "Mcp-Name": "add"],
		["MCP-Protocol-Version": "2026-07-28", "Mcp-Method": "tools/list", "Mcp-Name": "echo"],
		["Mcp-Method": "tools/call", "Mcp-Name": "echo"],
		["MCP-Protocol-Version": "2025-11-25", "Mcp-Method": "tools/call", "Mcp-Name": "echo"],
	])
	func headerMismatch(headers: [String: String]) async throws {
		try await withTestServer { _, client in
			let request = TestServer.modernRequest("tools/call", params: ["name": "echo", "arguments": ["text": "hi"]])
			let reply = try await client.post(request, headers: headers)
			#expect(reply.status == 400)
			#expect(reply.errorCode == -32020)
			#expect(reply.json["id"] == 1)
		}
	}

	@Test("An unsupported version is refused with the list of supported versions")
	func unsupportedVersion() async throws {
		try await withTestServer { _, client in
			let request = TestServer.modernRequest("tools/list", version: "2099-01-01")
			let reply = try await client.post(request, headers: TestServer.modernHeaders("tools/list", version: "2099-01-01"))
			#expect(reply.status == 400)
			#expect(reply.errorCode == -32022)
			#expect(reply.json["error"]?["data"]?["requested"] == "2099-01-01")
			#expect(reply.json["error"]?["data"]?["supported"]?.arrayValue?.contains("2026-07-28") == true)
		}
	}

	@Test("A request without clientCapabilities is malformed: 400 with invalid params")
	func missingCapabilities() async throws {
		try await withTestServer { _, client in
			let request: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": ["_meta": ["io.modelcontextprotocol/protocolVersion": "2026-07-28"]]]
			let reply = try await client.post(request, headers: TestServer.modernHeaders("tools/list"))
			#expect(reply.status == 400)
			#expect(reply.errorCode == -32602)
		}
	}

	@Test("A 2026-07-28 header on a request without _meta is malformed")
	func headerWithoutMeta() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/list", version: "2026-07-28")
			#expect(reply.status == 400)
			#expect(reply.errorCode == -32602)
		}
	}

	@Test("An unknown method answers 404 with method not found; ping no longer exists")
	func unknownMethod() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(TestServer.modernRequest("ping"), headers: TestServer.modernHeaders("ping"))
			#expect(reply.status == 404)
			#expect(reply.errorCode == -32601)
		}
	}
}
