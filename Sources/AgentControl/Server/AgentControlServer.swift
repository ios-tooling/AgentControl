import Foundation

/// An MCP server inside the app, so that an agent (Claude Code, say) or a test can drive it over HTTP.
///
/// It speaks MCP's Streamable HTTP transport at one path, answering every POST with a single JSON response (no
/// server-sent events, no sessions), for clients of revision 2026-07-28 and of the earlier `initialize`-based
/// revisions alike. Every request must carry `Authorization: Bearer <token>`. It starts only in builds compiled with
/// `DEBUG` unless the configuration opts in.
///
/// ```swift
/// let server = AgentControlServer()
/// try server.register(name: "reset", description: "Clears the document.") { _ in
/// 	await MainActor.run { document.reset() }
/// 	return .text("Cleared.")
/// }
/// let endpoint = try await server.start()
/// print(endpoint.summary)
/// ```
///
/// Tools can be registered and removed at any time, including while requests are being served.
public actor AgentControlServer {
	public nonisolated let configuration: AgentControlConfiguration
	nonisolated let registry = ToolRegistry()
	private var running: HTTPListener.Running?
	private var startup: Task<AgentControlEndpoint, any Error>?
	/// Bumped by every `stop()`, so a start still in progress knows it was stopped and closes its listener.
	private var generation = 0
	/// Where the server can be reached while it runs; nil when stopped.
	public private(set) var endpoint: AgentControlEndpoint?
	/// Whether a `start()` is waiting for its listener (for tests).
	var isStarting: Bool { startup != nil && endpoint == nil }

	/// - Parameter includeBuiltInTools: Registers `app_info` and `screenshot` (see `BuiltInTool`).
	public init(configuration: AgentControlConfiguration = AgentControlConfiguration(), includeBuiltInTools: Bool = true) {
		self.configuration = configuration
		if includeBuiltInTools { BuiltInTools.register(in: registry) }
	}

	/// A server the host lets go stops listening, so its port does not stay open with nothing able to close it.
	/// (A start in progress keeps the server alive until it finishes, so only the running listener is left here.)
	deinit {
		running?.task.cancel()
	}

	/// Starts listening, or returns the endpoint if already running.
	///
	/// - Throws: `AgentControlError.releaseBuild` in a build without `DEBUG` unless `allowInReleaseBuilds` is set;
	///   `.listenerFailed` when the port cannot be opened.
	@discardableResult
	public func start() async throws(AgentControlError) -> AgentControlEndpoint {
		try await start(isDebugBuild: BuildPolicy.isDebugBuild)
	}

	func start(isDebugBuild: Bool) async throws(AgentControlError) -> AgentControlEndpoint {
		guard BuildPolicy.allowsStart(isDebugBuild: isDebugBuild, allowInReleaseBuilds: configuration.allowInReleaseBuilds) else {
			throw .releaseBuild
		}
		if let endpoint { return endpoint }
		let task = startup ?? Task { [generation] in try await launch(generation: generation) }
		startup = task
		do {
			return try await task.value
		} catch {
			if startup == task { startup = nil }
			throw error as? AgentControlError ?? .listenerFailed(error.localizedDescription)
		}
	}

	/// Stops listening and closes every open connection; returns once the listener has shut down.
	///
	/// A `stop()` during a `start()` wins: it waits for the start to finish, which then closes its listener and
	/// throws `.listenerFailed`, so the server is never left running after `stop()` returns.
	public func stop() async {
		generation += 1
		let pending = startup
		startup = nil
		endpoint = nil
		if let pending { _ = try? await pending.value }
		guard let running else { return }
		self.running = nil
		running.task.cancel()
		await running.task.value
	}

	private func launch(generation started: Int) async throws(AgentControlError) -> AgentControlEndpoint {
		let token = configuration.token ?? BuildPolicy.makeToken()
		let settings = MCPRouter.Settings(path: configuration.path, token: token, allowedOrigins: configuration.allowedOrigins, serverName: configuration.serverName, serverVersion: configuration.serverVersion, instructions: configuration.instructions)
		let router = MCPRouter(settings: settings, registry: registry)
		let handler = HTTPConnectionHandler(screen: { head in router.screen(head) }, respond: { request in await router.respond(to: request) })
		let loopbackOnly = configuration.reachability.isLoopbackOnly
		let listener = try await HTTPListener.start(port: configuration.port, loopbackOnly: loopbackOnly, handler: handler)
		guard generation == started else {
			listener.task.cancel()
			await listener.task.value
			throw .listenerFailed("The server was stopped while it was starting.")
		}
		let endpoint = AgentControlEndpoint(port: listener.port, path: configuration.path, token: token, isLoopbackOnly: loopbackOnly, serverName: configuration.serverName)
		running = listener
		self.endpoint = endpoint
		return endpoint
	}
}
