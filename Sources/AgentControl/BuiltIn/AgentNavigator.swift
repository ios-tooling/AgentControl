import Foundation

/// The host's navigation, offered to agents as the `list_destinations` and `navigate` tools.
///
/// The host decides what a destination is (a tab, a screen, a document) and how to reach it, typically by setting
/// the value its navigation state is built from; AgentControl only lists and requests destinations by id.
public protocol AgentNavigator: Sendable {
	/// Every destination that can be reached now, with the current one marked.
	func destinations() async -> [AgentDestination]

	/// Goes to the destination with `id`, one of those `destinations()` returned. Throw to report a failure.
	func navigate(to id: String) async throws
}

/// One place the host can navigate to.
public struct AgentDestination: Sendable, Hashable, Codable {
	/// A stable identifier the agent passes back to `navigate`, such as `tab.canvas`.
	public let id: String
	/// A short human-readable name.
	public let title: String
	/// What is there, for the agent's model.
	public let detail: String?
	/// Whether the app is showing this destination now.
	public let isCurrent: Bool

	public init(id: String, title: String, detail: String? = nil, isCurrent: Bool = false) {
		self.id = id
		self.title = title
		self.detail = detail
		self.isCurrent = isCurrent
	}
}
