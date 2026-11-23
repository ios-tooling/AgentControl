import Foundation

public extension AgentControlServer {
	/// Adds a tool, replacing any tool with the same name; takes effect for the next request.
	nonisolated func register(_ tool: AgentTool) throws(AgentControlError) {
		try registry.register(tool)
	}

	/// Adds a tool built from its parts; see `AgentTool`.
	nonisolated func register(name: String, title: String? = nil, description: String, inputSchema: JSONValue = .objectSchema(), handler: @escaping AgentTool.Handler) throws(AgentControlError) {
		try registry.register(AgentTool(name: name, title: title, description: description, inputSchema: inputSchema, handler: handler))
	}

	/// Removes the tool named `name`; returns whether there was one.
	@discardableResult
	nonisolated func removeTool(named name: String) -> Bool {
		registry.remove(named: name)
	}

	/// The registered tools' names, sorted.
	nonisolated var toolNames: [String] {
		registry.all.map(\.name)
	}

	/// Offers the host's navigation as the `list_destinations` and `navigate` tools; nil removes them.
	nonisolated func setNavigator(_ navigator: (any AgentNavigator)?) {
		NavigationTools.install(navigator, in: registry)
	}
}
