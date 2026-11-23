import Foundation

/// The `list_destinations` and `navigate` tools over a host's `AgentNavigator`.
enum NavigationTools {
	/// Registers both tools for `navigator`, or removes them when it is nil.
	static func install(_ navigator: (any AgentNavigator)?, in registry: ToolRegistry) {
		guard let navigator else {
			registry.remove(named: BuiltInTool.listDestinations)
			registry.remove(named: BuiltInTool.navigate)
			return
		}
		try? registry.register(listTool(navigator))
		try? registry.register(navigateTool(navigator))
	}

	private static func listTool(_ navigator: any AgentNavigator) -> AgentTool {
		AgentTool(name: BuiltInTool.listDestinations, title: "List destinations", description: "Lists the places in the app that `navigate` can go to, with their ids; the one showing now has isCurrent true.") { _ in
			try .json(encoding: ["destinations": await navigator.destinations()])
		}
	}

	private static func navigateTool(_ navigator: any AgentNavigator) -> AgentTool {
		let schema = JSONValue.objectSchema(["destination": .stringSchema("The id of a destination from list_destinations.")], required: ["destination"])
		return AgentTool(name: BuiltInTool.navigate, title: "Navigate", description: "Goes to a place in the app, named by an id from list_destinations.", inputSchema: schema) { arguments in
			let id = arguments.string("destination") ?? ""
			let destinations = await navigator.destinations()
			guard let destination = destinations.first(where: { $0.id == id }) else {
				return .failure("Unknown destination \"\(id)\". Known destinations: \(destinations.map(\.id).joined(separator: ", ")).")
			}
			try await navigator.navigate(to: id)
			return .text("Navigated to \(destination.title) (\(destination.id)).")
		}
	}
}
