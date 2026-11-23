import Foundation

/// The MCP revisions this server speaks.
///
/// Revision 2026-07-28 ("modern") is stateless: every request carries its version and client capabilities in
/// `params._meta`, mirrored into HTTP headers, and there is no `initialize`. Revisions up to 2025-11-25 ("legacy")
/// begin with `initialize`. Clients of both kinds are served on the same endpoint, as the 2026-07-28 versioning
/// rules allow for a "dual-era" server. Legacy clients get no session id, since none of the tools need one.
enum ProtocolVersion {
	static let modern = ["2026-07-28"]
	static let legacy = ["2025-11-25", "2025-06-18", "2025-03-26"]
	static var supported: [String] { modern + legacy }

	/// Assumed for a legacy request with no `MCP-Protocol-Version` header, as the legacy transport rules say.
	static let assumedWithoutHeader = "2025-03-26"
	/// Offered to a legacy client whose `initialize` names a version this server does not speak.
	static let latestLegacy = "2025-11-25"

	/// The `_meta` keys of the modern revision.
	enum MetaKey {
		static let protocolVersion = "io.modelcontextprotocol/protocolVersion"
		static let clientCapabilities = "io.modelcontextprotocol/clientCapabilities"
		static let serverInfo = "io.modelcontextprotocol/serverInfo"
	}
}

/// Which revision a request was made under.
enum ProtocolEra: Equatable {
	case legacy(String)
	case modern(String)

	var isModern: Bool {
		if case .modern = self { return true }
		return false
	}
}
