import AgentControl
import Synchronization

/// Three pretend screens, to show the navigation tools working without an app.
final class DemoNavigator: AgentNavigator {
	private static let screens = [("home", "Home"), ("settings", "Settings"), ("about", "About")]
	private let current = Mutex("home")

	func destinations() async -> [AgentDestination] {
		let here = current.withLock { $0 }
		return Self.screens.map { AgentDestination(id: $0.0, title: $0.1, isCurrent: $0.0 == here) }
	}

	func navigate(to id: String) async throws {
		current.withLock { $0 = id }
	}
}
