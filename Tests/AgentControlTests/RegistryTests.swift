@testable import AgentControl
import Foundation
import Testing

@Suite("Registering and removing tools")
struct RegistryTests {
	@Test("A tool registered while the server runs is listed and callable at once")
	func registerWhileRunning() async throws {
		try await withTestServer { server, client in
			try server.register(name: "late", description: "Registered after start.") { _ in .text("late answer") }
			let names = try await client.call("tools/list").result?["tools"]?.arrayValue?.compactMap { $0["name"]?.stringValue }
			#expect(names?.contains("late") == true)
			#expect(try await client.call("tools/call", params: ["name": "late"]).resultText == "late answer")
		}
	}

	@Test("A tool removed while the server runs disappears from the list and becomes unknown")
	func removeWhileRunning() async throws {
		try await withTestServer { server, client in
			#expect(server.removeTool(named: "echo"))
			#expect(!server.removeTool(named: "echo"))
			let names = try await client.call("tools/list").result?["tools"]?.arrayValue?.compactMap { $0["name"]?.stringValue }
			#expect(names == ["add", "app_info", "screenshot"])
			let reply = try await client.call("tools/call", params: ["name": "echo", "arguments": ["text": "x"]])
			#expect(reply.errorCode == -32602)
		}
	}

	@Test("Registering a name again replaces the tool")
	func replace() async throws {
		try await withTestServer { server, client in
			try server.register(name: "echo", description: "Replaced.") { _ in .text("replaced") }
			#expect(try await client.call("tools/call", params: ["name": "echo"]).resultText == "replaced")
		}
	}

	@Test("Invalid tool names are refused", arguments: ["", "has space", "comma,name", "émoji", String(repeating: "a", count: 129)])
	func invalidNames(name: String) {
		let server = AgentControlServer(includeBuiltInTools: false)
		#expect(throws: AgentControlError.invalidToolName(name)) {
			try server.register(name: name, description: "") { _ in .text("") }
		}
	}

	@Test("Valid tool names follow the MCP examples", arguments: ["getUser", "DATA_EXPORT_v2", "admin.tools.list", "a-b"])
	func validNames(name: String) {
		#expect(AgentTool.isValidName(name))
	}

	@Test("Registering and removing from many tasks at once keeps the registry consistent")
	func concurrentChanges() async throws {
		let server = AgentControlServer(includeBuiltInTools: false)
		await withTaskGroup(of: Void.self) { group in
			for index in 0..<200 {
				group.addTask {
					try? server.register(name: "tool\(index)", description: "") { _ in .text("") }
					if index.isMultiple(of: 2) { server.removeTool(named: "tool\(index)") }
				}
			}
		}
		#expect(server.toolNames.count == 100)
		#expect(server.toolNames.allSatisfy { Int($0.dropFirst(4))?.isMultiple(of: 2) == false })
	}
}
