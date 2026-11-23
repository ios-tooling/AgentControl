@testable import AgentControl
import Foundation
import Testing

@Suite("Handshake over HTTP")
struct HandshakeTests {
	@Test("initialize answers with the client's version, the tools capability and the server's identity")
	func initialize() async throws {
		try await withTestServer { _, client in
			let params: JSONValue = ["protocolVersion": "2025-11-25", "capabilities": [:], "clientInfo": ["name": "test", "version": "1"]]
			let reply = try await client.post(["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": params])
			#expect(reply.status == 200)
			#expect(reply.header("Content-Type") == "application/json")
			#expect(reply.header("Mcp-Session-Id") == nil)
			#expect(reply.json["id"] == 1)
			#expect(reply.result?["protocolVersion"] == "2025-11-25")
			#expect(reply.result?["capabilities"]?["tools"] != nil)
			#expect(reply.result?["serverInfo"]?["name"] == "Test Server")
			#expect(reply.result?["serverInfo"]?["version"] == "9.9")
			#expect(reply.result?["instructions"] == "Test instructions.")
		}
	}

	@Test("initialize with an unknown version is offered the latest legacy version")
	func negotiation() async throws {
		try await withTestServer { _, client in
			let older = try await client.post(["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2025-06-18"]])
			#expect(older.result?["protocolVersion"] == "2025-06-18")
			let unknown = try await client.post(["jsonrpc": "2.0", "id": 2, "method": "initialize", "params": ["protocolVersion": "1999-01-01"]])
			#expect(unknown.result?["protocolVersion"] == "2025-11-25")
		}
	}

	@Test("notifications/initialized is accepted with 202 and no body")
	func initializedNotification() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(["jsonrpc": "2.0", "method": "notifications/initialized"], headers: ["MCP-Protocol-Version": "2025-11-25"])
			#expect(reply.status == 202)
			#expect(reply.data.isEmpty)
		}
	}

	@Test("A client response is acknowledged with 202")
	func clientResponse() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(["jsonrpc": "2.0", "id": 7, "result": [:]])
			#expect(reply.status == 202)
		}
	}

	@Test("ping answers an empty result for legacy clients")
	func ping() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("ping")
			#expect(reply.status == 200)
			#expect(reply.result == [:])
		}
	}

	@Test("server/discover (2026-07-28) lists versions, capabilities, identity and caching hints")
	func discover() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(TestServer.modernRequest("server/discover"), headers: TestServer.modernHeaders("server/discover"))
			#expect(reply.status == 200)
			let result = try #require(reply.result)
			#expect(result["resultType"] == "complete")
			#expect(result["supportedVersions"]?.arrayValue?.contains("2026-07-28") == true)
			#expect(result["supportedVersions"]?.arrayValue?.contains("2025-11-25") == true)
			#expect(result["capabilities"]?["tools"] != nil)
			#expect(result["_meta"]?["io.modelcontextprotocol/serverInfo"]?["name"] == "Test Server")
			#expect(result["ttlMs"] == 0)
			#expect(result["cacheScope"] == "private")
		}
	}

	@Test("A legacy request without a version header is served as 2025-03-26")
	func legacyWithoutHeader() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(["jsonrpc": "2.0", "id": 3, "method": "tools/list"])
			#expect(reply.status == 200)
			#expect(reply.result?["tools"]?.arrayValue?.isEmpty == false)
			#expect(reply.result?["resultType"] == nil)
		}
	}
}
