@testable import AgentControl
import Foundation
import Testing

@Suite("Requests refused before dispatch")
struct RequestGateTests {
	private let listTools: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": "tools/list"]

	@Test("A request without a token is refused with 401 and a Bearer challenge")
	func missingToken() async throws {
		try await withTestServer { _, client in
			let anonymous = MCPClient(url: client.url, token: nil)
			let reply = try await anonymous.post(listTools)
			#expect(reply.status == 401)
			#expect(reply.header("WWW-Authenticate")?.hasPrefix("Bearer") == true)
			#expect(reply.result == nil)
		}
	}

	@Test("A request with the wrong token is refused with 401")
	func wrongToken() async throws {
		try await withTestServer { _, client in
			let reply = try await MCPClient(url: client.url, token: "not-the-token").post(listTools)
			#expect(reply.status == 401)
			let truncated = try await MCPClient(url: client.url, token: String(TestServer.token.dropLast())).post(listTools)
			#expect(truncated.status == 401)
		}
	}

	@Test("A token sent with another scheme is refused")
	func wrongScheme() async throws {
		try await withTestServer { _, client in
			let reply = try await MCPClient(url: client.url, token: nil).post(listTools, headers: ["Authorization": "Basic \(TestServer.token)"])
			#expect(reply.status == 401)
		}
	}

	@Test("A browser origin that was not allowed is refused with 403")
	func foreignOrigin() async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(listTools, headers: ["Origin": "https://evil.example"])
			#expect(reply.status == 403)
		}
	}

	@Test("GET is refused with 405, as there is no SSE stream")
	func getRefused() async throws {
		try await withTestServer { _, client in
			let reply = try await client.get()
			#expect(reply.status == 405)
			#expect(reply.header("Allow") == "POST")
		}
	}

	@Test("Another path answers 404")
	func wrongPath() async throws {
		try await withTestServer { _, client in
			let other = MCPClient(url: client.url.deletingLastPathComponent().appending(path: "other"), token: TestServer.token)
			let reply = try await other.post(listTools)
			#expect(reply.status == 404)
		}
	}

	@Test("Malformed bodies are refused with 400 and the matching JSON-RPC error", arguments: [
		("{not json", -32700),
		("[{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}]", -32600),
		("{\"id\":1,\"method\":\"tools/list\"}", -32600),
		("{\"jsonrpc\":\"2.0\",\"id\":1}", -32600),
		("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":7}", -32600),
		("{\"jsonrpc\":\"2.0\",\"id\":null,\"method\":\"tools/list\"}", -32600),
		("", -32700),
	])
	func malformed(body: String, code: Int) async throws {
		try await withTestServer { _, client in
			let reply = try await client.post(Data(body.utf8))
			#expect(reply.status == 400)
			#expect(reply.errorCode == code)
		}
	}

	@Test("An unknown method from a legacy client is a JSON-RPC method-not-found error")
	func unknownLegacyMethod() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("resources/list")
			#expect(reply.status == 200)
			#expect(reply.errorCode == -32601)
		}
	}

	@Test("An unsupported legacy version header is refused with 400")
	func unsupportedLegacyVersion() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/list", version: "2024-01-01")
			#expect(reply.status == 400)
			#expect(reply.errorCode == -32022)
		}
	}
}
