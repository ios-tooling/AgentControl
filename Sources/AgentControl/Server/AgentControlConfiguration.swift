import Foundation

/// How an `AgentControlServer` listens and identifies itself.
public struct AgentControlConfiguration: Sendable {
	/// Where the server accepts connections.
	public enum Reachability: Sendable, Hashable {
		/// Loopback only: this Mac, or a Simulator reached from its Mac as `localhost`.
		case loopback
		/// Every interface, so that a Mac on the same network can reach a phone. The token is the only guard.
		case localNetwork
		/// `.localNetwork` on a physical device, `.loopback` on a Mac and in the Simulator.
		case automatic

		var isLoopbackOnly: Bool {
			switch self {
			case .loopback: true
			case .localNetwork: false
			case .automatic: !BuildPolicy.isPhysicalDevice
			}
		}
	}

	/// The TCP port; 0 lets the system pick a free one (read it from the endpoint `start()` returns).
	public var port: UInt16
	/// The single path that answers MCP requests.
	public var path: String
	/// The bearer token every request must carry; nil generates a fresh random one at each start.
	public var token: String?
	public var reachability: Reachability
	/// Browser origins allowed to call the server. Requests with any other `Origin` header are refused (403), which
	/// blocks DNS-rebinding attacks from web pages; agents and `curl` send no `Origin` header.
	public var allowedOrigins: Set<String>
	/// The name reported to clients; defaults to the app's display name.
	public var serverName: String
	/// The version reported to clients; defaults to the app's version.
	public var serverVersion: String
	/// Guidance shown to the agent's model on how to use this app's tools.
	public var instructions: String?
	/// Lets `start()` run in a build compiled without `DEBUG`. Leave this off unless the build is for testing only.
	public var allowInReleaseBuilds: Bool

	public init(port: UInt16 = 7420, path: String = "/mcp", token: String? = nil, reachability: Reachability = .automatic, allowedOrigins: Set<String> = [], serverName: String? = nil, serverVersion: String? = nil, instructions: String? = nil, allowInReleaseBuilds: Bool = false) {
		self.port = port
		self.path = path.hasPrefix("/") ? path : "/" + path
		self.token = token
		self.reachability = reachability
		self.allowedOrigins = allowedOrigins
		self.serverName = serverName ?? AppIdentity.name
		self.serverVersion = serverVersion ?? AppIdentity.version
		self.instructions = instructions
		self.allowInReleaseBuilds = allowInReleaseBuilds
	}
}

/// The host app's name and version, read from its bundle.
enum AppIdentity {
	static var name: String {
		let info = Bundle.main.infoDictionary
		return info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? ProcessInfo.processInfo.processName
	}

	static var version: String {
		Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
	}

	static var build: String? {
		Bundle.main.infoDictionary?["CFBundleVersion"] as? String
	}
}
