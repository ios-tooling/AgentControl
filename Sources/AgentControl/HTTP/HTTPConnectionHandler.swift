import Foundation
import Network

/// Serves HTTP/1.1 requests on one connection, one after another, until either side closes it.
struct HTTPConnectionHandler: Sendable {
	/// Checks a request's head as soon as it has arrived, before its body is waited for; a response refuses it.
	var screen: @Sendable (HTTPRequest) -> HTTPResponse? = { _ in nil }
	let respond: @Sendable (HTTPRequest) async -> HTTPResponse

	func serve(_ connection: NetworkConnection<TCP>) async {
		var buffer: [UInt8] = []
		var sentContinue = false
		var screened = false
		var peerFinished = false
		do {
			while !Task.isCancelled {
				switch try HTTPRequestParser.parse(buffer) {
				case .complete(let request, let consumed):
					buffer.removeFirst(consumed)
					sentContinue = false
					screened = false
					let response = await respond(request)
					let keepAlive = !request.closesConnection && !peerFinished
					try await connection.send(response.serialized(keepAlive: keepAlive))
					if !keepAlive { return }
				case .incomplete(let expectsContinue):
					if peerFinished { return }
					if !screened, let head = try HTTPRequestParser.head(of: buffer) {
						screened = true
						// Refused before its body is read: answer, then close, since the unread body would follow.
						if let refusal = screen(head) {
							try await connection.send(refusal.serialized(keepAlive: false))
							return
						}
					}
					if expectsContinue && !sentContinue {
						try await connection.send(HTTPResponse.continueLine)
						sentContinue = true
					}
					let (content, metadata) = try await connection.receive(atLeast: 1, atMost: 65_536)
					buffer.append(contentsOf: content)
					peerFinished = metadata.endOfStream
				}
			}
		} catch let failure as HTTPRequestParser.Failure {
			try? await connection.send(HTTPResponse.text(failure.message, status: failure.status).serialized(keepAlive: false))
		} catch {
			// The peer closed or reset the connection; there is no one left to answer.
		}
	}
}
