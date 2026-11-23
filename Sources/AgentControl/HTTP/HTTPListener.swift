import Foundation
import Network

/// Accepts TCP connections with Network framework's structured-concurrency listener and serves each one.
enum HTTPListener {
	/// A running listener: the port it was given and the task that owns it (cancel the task to stop it).
	struct Running: Sendable {
		let port: UInt16
		let task: Task<Void, Never>
	}

	/// Starts listening and returns once the listener is ready.
	///
	/// - Parameters:
	///   - port: The port to listen on; 0 lets the system choose a free one.
	///   - loopbackOnly: Accept connections only on the loopback interface (this device or Mac, and the Simulator).
	static func start(port: UInt16, loopbackOnly: Bool, handler: HTTPConnectionHandler) async throws(AgentControlError) -> Running {
		let listener: NetworkListener<TCP>
		do {
			listener = try NetworkListener(using: parameters(port: port, loopbackOnly: loopbackOnly))
		} catch {
			throw .listenerFailed("\(error)")
		}
		let (states, stateContinuation) = AsyncStream.makeStream(of: NetworkListener<TCP>.State.self)
		listener.onStateUpdate { _, state in stateContinuation.yield(state) }
		let task = Task {
			try? await listener.run { connection in await handler.serve(connection) }
			stateContinuation.finish()
		}
		for await state in states {
			switch state {
			case .ready:
				guard let assigned = listener.port?.rawValue else { continue }
				return Running(port: assigned, task: task)
			case .failed(let error), .waiting(let error):
				task.cancel()
				throw .listenerFailed(error.localizedDescription)
			case .cancelled:
				throw .listenerFailed("The listener was cancelled before it was ready.")
			case .setup:
				continue
			@unknown default:
				continue
			}
		}
		throw .listenerFailed("The listener stopped before it was ready.")
	}

	private static func parameters(port: UInt16, loopbackOnly: Bool) -> NWParametersBuilder<TCP> {
		let localPort = port == 0 ? NWEndpoint.Port.any : NWEndpoint.Port(rawValue: port) ?? .any
		let builder = NWParametersBuilder<TCP>.parameters { TCP().noDelay(true) }
			.localPort(localPort)
			.localEndpointReuseAllowed(true)
		return loopbackOnly ? builder.requiredInterfaceType(.loopback) : builder
	}
}
