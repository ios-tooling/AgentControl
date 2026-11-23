import Foundation

/// Why the server could not start or a tool could not be registered.
public enum AgentControlError: LocalizedError, Sendable, Equatable {
	/// `start()` was called in a build without `DEBUG` and the configuration did not opt in.
	case releaseBuild
	/// The listener could not open, for example because the port is in use.
	case listenerFailed(String)
	/// A tool name breaks the MCP rules (1–128 characters from A–Z, a–z, 0–9, `_`, `-`, `.`).
	case invalidToolName(String)

	public var errorDescription: String? {
		switch self {
		case .releaseBuild:
			"AgentControl does not run in release builds unless AgentControlConfiguration.allowInReleaseBuilds is set."
		case .listenerFailed(let reason):
			"AgentControl could not listen: \(reason)"
		case .invalidToolName(let name):
			"\"\(name)\" is not a valid tool name: use 1–128 characters from A–Z, a–z, 0–9, _, - and ."
		}
	}
}
