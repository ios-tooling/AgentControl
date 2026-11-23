@testable import AgentControl
import Foundation
import Testing

@Suite("Listing and calling tools over HTTP")
struct ToolCallTests {
	@Test("tools/list returns the built-in and registered tools, sorted, with their schemas")
	func listTools() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/list")
			let tools = try #require(reply.result?["tools"]?.arrayValue)
			#expect(tools.compactMap { $0["name"]?.stringValue } == ["add", "app_info", "echo", "screenshot"])
			let echo = try #require(tools.first { $0["name"] == "echo" })
			#expect(echo["description"] == "Returns its text.")
			#expect(echo["inputSchema"]?["required"] == ["text"])
			#expect(echo["inputSchema"]?["properties"]?["text"]?["type"] == "string")
		}
	}

	@Test("A valid call returns the tool's text")
	func validCall() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "echo", "arguments": ["text": "hello"]])
			#expect(reply.status == 200)
			#expect(reply.resultText == "hello")
			#expect(!reply.isToolError)
		}
	}

	@Test("Structured results carry structuredContent and the same JSON as text")
	func structuredResult() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "add", "arguments": ["a": 2, "b": 40]])
			#expect(reply.result?["structuredContent"] == ["sum": 42])
			#expect(try JSONValue(data: Data(reply.resultText.utf8)) == ["sum": 42])
		}
	}

	@Test("Arguments that break the schema come back as a tool error naming each problem", arguments: [
		(JSONValue.object([:]), "arguments.a is required"),
		(["a": "two", "b": 1] as JSONValue, "arguments.a must be an integer, not string"),
		(["a": 1, "b": 5000] as JSONValue, "arguments.b must be at most 1000"),
		(["a": 1, "b": 2, "c": 3] as JSONValue, "arguments.c is not an accepted argument"),
	])
	func invalidArguments(arguments: JSONValue, expected: String) async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "add", "arguments": arguments])
			#expect(reply.status == 200)
			#expect(reply.isToolError)
			#expect(reply.resultText.contains(expected))
		}
	}

	@Test("Arguments that are not an object are a protocol error")
	func argumentsNotObject() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "echo", "arguments": ["text"]])
			#expect(reply.errorCode == -32602)
		}
	}

	@Test("An unknown tool is a JSON-RPC invalid-params error")
	func unknownTool() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "teleport"], id: 9)
			#expect(reply.status == 200)
			#expect(reply.json["id"] == 9)
			#expect(reply.errorCode == -32602)
			#expect(reply.json["error"]?["message"] == "Unknown tool: teleport")
		}
	}

	@Test("A handler that throws produces a tool error with the error's description")
	func throwingHandler() async throws {
		try await withTestServer { server, client in
			try server.register(name: "fail", description: "Always fails.") { _ in throw ToolError("Nothing to do.") }
			let reply = try await client.call("tools/call", params: ["name": "fail"])
			#expect(reply.isToolError)
			#expect(reply.resultText == "fail failed: Nothing to do.")
		}
	}

	@Test("An image result is sent as base64 with its MIME type")
	func imageResult() async throws {
		try await withTestServer { server, client in
			let bytes = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
			try server.register(name: "picture", description: "Returns bytes as an image.") { _ in .image(bytes, caption: "A picture.") }
			let reply = try await client.call("tools/call", params: ["name": "picture"])
			let content = try #require(reply.result?["content"]?.arrayValue)
			#expect(content.first?["type"] == "image")
			#expect(content.first?["mimeType"] == "image/png")
			#expect(content.first?["data"]?.stringValue.flatMap { Data(base64Encoded: $0) } == bytes)
			#expect(content.last?["text"] == "A picture.")
		}
	}

	@Test("Slow tool calls on separate connections run at the same time")
	func concurrentCalls() async throws {
		try await withTestServer { server, client in
			try server.register(name: "wait", description: "Sleeps briefly.") { _ in
				try await Task.sleep(for: .milliseconds(400))
				return .text("done")
			}
			let start = ContinuousClock.now
			async let first = client.call("tools/call", params: ["name": "wait"], id: 1)
			async let second = client.call("tools/call", params: ["name": "wait"], id: 2)
			let replies = try await [first, second]
			#expect(replies.allSatisfy { $0.resultText == "done" })
			#expect(ContinuousClock.now - start < .milliseconds(780))
		}
	}
}
