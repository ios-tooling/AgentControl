import Foundation
import Synchronization

/// The tools a server offers, safe to change from any task while requests are being served.
final class ToolRegistry: Sendable {
	private let tools = Mutex<[String: AgentTool]>([:])

	/// Adds `tool`, replacing any tool with the same name.
	func register(_ tool: AgentTool) throws(AgentControlError) {
		guard AgentTool.isValidName(tool.name) else { throw .invalidToolName(tool.name) }
		tools.withLock { $0[tool.name] = tool }
	}

	/// Removes the tool named `name`; returns whether there was one.
	@discardableResult
	func remove(named name: String) -> Bool {
		tools.withLock { $0.removeValue(forKey: name) != nil }
	}

	func tool(named name: String) -> AgentTool? {
		tools.withLock { $0[name] }
	}

	/// Every tool, sorted by name so that `tools/list` is deterministic.
	var all: [AgentTool] {
		tools.withLock { $0.values.sorted { $0.name < $1.name } }
	}
}
