@testable import AgentControl
import Foundation
import Testing

@Suite("Hostile peers and lifetime")
struct HardeningTests {
	@Test("A chunk size near Int.max after a non-empty chunk is refused with 413, not an overflow")
	func hugeChunkAfterData() throws {
		let raw = Array("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n1\r\na\r\n7fffffffffffffff\r\n".utf8)
		let failure = #expect(throws: HTTPRequestParser.Failure.self) { try HTTPRequestParser.parse(raw) }
		#expect(failure?.status == 413)
	}

	@Test("A request's head can be read before its body has arrived")
	func headBeforeBody() throws {
		let raw = Array("POST /mcp HTTP/1.1\r\nContent-Length: 100\r\nAuthorization: Bearer x\r\n\r\nab".utf8)
		let head = try #require(try HTTPRequestParser.head(of: raw))
		#expect(head.path == "/mcp")
		#expect(head.headers["Authorization"] == "Bearer x")
		#expect(try HTTPRequestParser.head(of: Array("POST /mcp HTTP/1.1\r\nHost".utf8)) == nil)
	}

	@Test("A request with the wrong token is refused as soon as its head arrives, without waiting for its body")
	func refusedBeforeBody() async throws {
		try await withTestServer { _, client in
			let port = try #require(client.url.port)
			let head = "POST /mcp HTTP/1.1\r\nHost: localhost\r\nContent-Length: 1000000\r\nAuthorization: Bearer wrong\r\n\r\n{"
			let answer = try await RawSocket.exchange(head, port: UInt16(port))
			#expect(answer.hasPrefix("HTTP/1.1 401"))
			#expect(answer.contains("Connection: close"))
		}
	}

	@Test("A server the host lets go closes its port")
	func deinitStopsListening() async throws {
		var server: AgentControlServer? = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .loopback))
		let endpoint = try await server!.start()
		let client = MCPClient(url: endpoint.url, token: "abc")
		#expect(try await client.call("ping").status == 200)
		server = nil
		var closed = false
		for _ in 0..<40 where !closed {
			closed = (try? await client.call("ping")) == nil
			if !closed { try await Task.sleep(for: .milliseconds(50)) }
		}
		#expect(closed)
	}

	@Test("stop() during start() wins: once stop returns, nothing listens")
	func stopDuringStart() async throws {
		let probe = AgentControlServer(configuration: AgentControlConfiguration(port: 0, token: "abc", reachability: .loopback))
		let port = try await probe.start().port
		await probe.stop()
		let url = try #require(URL(string: "http://localhost:\(port)/mcp"))
		// A start can finish before the stop gets in, so repeat until stops have landed inside starts.
		var landedDuringStart = 0
		for _ in 0..<40 where landedDuringStart < 5 {
			let server = AgentControlServer(configuration: AgentControlConfiguration(port: port, token: "abc", reachability: .loopback))
			let starting = Task { try await server.start() }
			var during = false
			while !during, await server.endpoint == nil { during = await server.isStarting }
			await server.stop()
			_ = try? await starting.value
			#expect(await server.endpoint == nil)
			#expect((try? await MCPClient(url: url, token: "abc").call("ping")) == nil)
			if during { landedDuringStart += 1 }
		}
		#expect(landedDuringStart > 0)
	}
}
