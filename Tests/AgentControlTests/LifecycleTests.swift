@testable import AgentControl
import Foundation
import Testing

@Suite("Starting, stopping and safety")
struct LifecycleTests {
	@Test("start reports a loopback endpoint on the assigned port, and is idempotent")
	func startReportsEndpoint() async throws {
		let server = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .loopback, serverName: "My App!"))
		let endpoint = try await server.start()
		#expect(endpoint.port > 0)
		#expect(endpoint.isLoopbackOnly)
		#expect(endpoint.url.absoluteString == "http://localhost:\(endpoint.port)/mcp")
		#expect(endpoint.authorizationHeader == "Bearer abc")
		#expect(endpoint.clientName == "my-app")
		#expect(endpoint.claudeCommand() == "claude mcp add --transport http my-app http://localhost:\(endpoint.port)/mcp --header \"Authorization: Bearer abc\"")
		#expect(endpoint.summary.contains("token: abc"))
		#expect(try await server.start() == endpoint)
		#expect(await server.endpoint == endpoint)
		await server.stop()
		#expect(await server.endpoint == nil)
	}

	@Test("After stop the port no longer answers, and the server can start again")
	func stopCloses() async throws {
		let server = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .loopback))
		let endpoint = try await server.start()
		let client = MCPClient(url: endpoint.url, token: "abc")
		#expect(try await client.call("ping").status == 200)
		await server.stop()
		await #expect(throws: (any Error).self) { try await client.call("ping") }
		let again = try await server.start()
		#expect(try await MCPClient(url: again.url, token: "abc").call("ping").status == 200)
		await server.stop()
	}

	@Test("A port already in use is reported as a listener failure")
	func portInUse() async throws {
		let first = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .loopback))
		let endpoint = try await first.start()
		let second = AgentControlServer(configuration: AgentControlConfiguration(port: endpoint.port, token: "abc", reachability: .loopback))
		await #expect(throws: AgentControlError.self) { try await second.start() }
		await first.stop()
	}

	@Test("A release build refuses to start unless the host opts in")
	func releaseGuard() async throws {
		let server = AgentControlServer(configuration: AgentControlConfiguration(port: 0, reachability: .loopback))
		await #expect(throws: AgentControlError.releaseBuild) { try await server.start(isDebugBuild: false) }
		#expect(await server.endpoint == nil)
		let optedIn = AgentControlServer(configuration: AgentControlConfiguration(port: 0, reachability: .loopback, allowInReleaseBuilds: true))
		#expect(try await optedIn.start(isDebugBuild: false).port > 0)
		await optedIn.stop()
	}

	@Test("These tests run in a debug build")
	func debugBuild() {
		#expect(BuildPolicy.isDebugBuild)
	}

	@Test("Without a configured token, each start generates a fresh random one")
	func generatedToken() async throws {
		let server = AgentControlServer(configuration: AgentControlConfiguration(port: 0, reachability: .loopback))
		let first = try await server.start()
		await server.stop()
		let second = try await server.start()
		await server.stop()
		#expect(first.token.count == 48)
		#expect(first.token.allSatisfy { $0.isHexDigit })
		#expect(first.token != second.token)
	}

	@Test("A local-network server lists this Mac's addresses before localhost")
	func localNetworkEndpoint() async throws {
		let server = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .localNetwork))
		let endpoint = try await server.start()
		#expect(!endpoint.isLoopbackOnly)
		#expect(endpoint.urls.last?.host() == "localhost")
		#expect(endpoint.urls.count == LocalAddresses.ipv4().count + 1)
		#expect(try await MCPClient(url: endpoint.urls.last!, token: "abc").call("ping").status == 200)
		await server.stop()
	}
}
