@testable import AgentControl
import Foundation
import Synchronization
import Testing

#if os(macOS)
	import AppKit
#endif

@Suite("Built-in tools")
struct BuiltInToolTests {
	@Test("app_info describes the app and the system as structured JSON")
	func appInfo() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "app_info"])
			let info = try #require(reply.result?["structuredContent"])
			#expect(info["app"]?["debugBuild"] == true)
			#expect(info["app"]?["processIdentifier"]?.intValue == Int(ProcessInfo.processInfo.processIdentifier))
			#expect(info["system"]?["os"] == "macOS")
			#expect(info["system"]?["model"]?.stringValue?.isEmpty == false)
		}
	}

	@Test("screenshot in a process with no window is a clear tool error")
	func screenshotWithoutWindow() async throws {
		try await withTestServer { _, client in
			let reply = try await client.call("tools/call", params: ["name": "screenshot"])
			#expect(reply.isToolError)
			#expect(reply.resultText.contains("No window to capture"))
		}
	}

	@Test("screenshot refuses a scale outside 0.25 to 4 and an unknown format")
	func screenshotArguments() async throws {
		try await withTestServer { _, client in
			let tooBig = try await client.call("tools/call", params: ["name": "screenshot", "arguments": ["scale": 10]])
			#expect(tooBig.resultText.contains("arguments.scale must be at most 4"))
			let gif = try await client.call("tools/call", params: ["name": "screenshot", "arguments": ["format": "gif"]])
			#expect(gif.resultText.contains("arguments.format must be one of"))
		}
	}

	#if os(macOS)
		@Test("A view is drawn into a PNG of its backing size")
		@MainActor
		func renderView() throws {
			let view = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
			view.wantsLayer = true
			view.layer?.backgroundColor = NSColor.systemTeal.cgColor
			let capture = try AgentScreenshot.render(view, format: .png, caption: "Test")
			#expect(capture.pixelWidth >= 120 && capture.pixelHeight >= 80)
			#expect(capture.data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
			let jpeg = try AgentScreenshot.render(view, format: .jpeg, caption: "Test")
			#expect(jpeg.data.starts(with: [0xFF, 0xD8]))
		}
	#endif

	@Test("The default scale keeps the longest side within 1568 pixels")
	func fittingScale() {
		#expect(AgentScreenshot.fittingScale(width: 402, height: 874, displayScale: 3) == 1568.0 / 874)
		#expect(AgentScreenshot.fittingScale(width: 300, height: 200, displayScale: 2) == 2)
	}

	@Test("A navigator adds list_destinations and navigate; navigate moves and rejects unknown ids")
	func navigation() async throws {
		try await withTestServer { server, client in
			let navigator = FakeNavigator()
			server.setNavigator(navigator)
			let list = try await client.call("tools/call", params: ["name": "list_destinations"])
			let destinations = try #require(list.result?["structuredContent"]?["destinations"]?.arrayValue)
			#expect(destinations.compactMap { $0["id"]?.stringValue } == ["tab.one", "tab.two"])
			#expect(destinations.first?["isCurrent"] == true)
			let moved = try await client.call("tools/call", params: ["name": "navigate", "arguments": ["destination": "tab.two"]])
			#expect(moved.resultText == "Navigated to Two (tab.two).")
			#expect(navigator.current == "tab.two")
			let unknown = try await client.call("tools/call", params: ["name": "navigate", "arguments": ["destination": "nowhere"]])
			#expect(unknown.isToolError)
			#expect(unknown.resultText.contains("tab.one, tab.two"))
			server.setNavigator(nil)
			#expect(!server.toolNames.contains("navigate"))
			#expect(!server.toolNames.contains("list_destinations"))
		}
	}
}

private final class FakeNavigator: AgentNavigator {
	private let state = Mutex("tab.one")
	var current: String { state.withLock { $0 } }

	func destinations() async -> [AgentDestination] {
		[AgentDestination(id: "tab.one", title: "One", isCurrent: current == "tab.one"), AgentDestination(id: "tab.two", title: "Two", detail: "The second tab", isCurrent: current == "tab.two")]
	}

	func navigate(to id: String) async throws {
		state.withLock { $0 = id }
	}
}
