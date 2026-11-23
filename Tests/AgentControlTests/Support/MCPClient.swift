@testable import AgentControl
import Convey
import Foundation

/// Talks to a test server over real HTTP through Convey.
struct MCPClient: Sendable {
	struct Reply: Sendable {
		let status: Int
		let headers: [String: String]
		let data: Data

		/// The body as JSON; `.null` when it is empty or not JSON.
		var json: JSONValue { (try? JSONValue(data: data)) ?? .null }
		var result: JSONValue? { json["result"] }
		var errorCode: Int? { json["error"]?["code"]?.intValue }

		func header(_ name: String) -> String? {
			headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
		}
	}

	let url: URL
	let token: String?

	/// Posts raw bytes with the bearer token (when set) and any extra headers.
	func post(_ body: Data, headers: [String: String] = [:]) async throws -> Reply {
		var all = ["Accept": "application/json, text/event-stream"]
		if let token { all["Authorization"] = "Bearer \(token)" }
		all.merge(headers) { _, new in new }
		let task = await RawTask(baseURL: url, method: .post, body: body, extraHeaders: all)
		return try await reply(from: task.downloadData())
	}

	/// Posts a JSON-RPC message.
	func post(_ message: JSONValue, headers: [String: String] = [:]) async throws -> Reply {
		try await post(message.jsonData(), headers: headers)
	}

	/// A legacy (2025-11-25) request, as Claude Code and the curl examples send it.
	func call(_ method: String, params: JSONValue = [:], id: Int = 1, version: String = "2025-11-25") async throws -> Reply {
		try await post(["jsonrpc": "2.0", "id": .int(id), "method": .string(method), "params": params], headers: ["MCP-Protocol-Version": version])
	}

	func get() async throws -> Reply {
		var headers: [String: String] = [:]
		if let token { headers["Authorization"] = "Bearer \(token)" }
		return try await reply(from: RawTask(baseURL: url, method: .get, body: nil, extraHeaders: headers).downloadData())
	}

	private func reply(from response: ServerResponse<Data>) -> Reply {
		let fields = response.httpResponse?.allHeaderFields ?? [:]
		let headers = Dictionary(fields.map { ("\($0.key)", "\($0.value)") }, uniquingKeysWith: { first, _ in first })
		return Reply(status: response.statusCode, headers: headers, data: response.data)
	}
}

/// One request to a fixed URL that never throws on an HTTP status, so tests can check 4xx answers.
private struct RawTask: DataUploadingTask, NonEchoingTask {
	let baseURL: URL
	let method: HTTPMethod
	let body: Data?
	let extraHeaders: [String: String]
	var configuration: TaskConfiguration?

	init(baseURL: URL, method: HTTPMethod, body: Data?, extraHeaders: [String: String]) {
		self.baseURL = baseURL
		self.method = method
		self.body = body
		self.extraHeaders = extraHeaders
	}

	var server: ConveyServerable { LocalServer(url: baseURL) }
	var url: URL { get async { baseURL } }
	var uploadPayload: Data? { body }
	var headers: Headers { get async throws { extraHeaders } }
	var throwingStatusCategories: [Int] { [] }
}

/// A Convey server for one local URL: no gzip, no waiting for connectivity, no user agent.
@ConveyActor private final class LocalServer: ConveyServerable {
	var remote: Remote
	var configuration = ServerConfiguration()

	init(url: URL) {
		remote = Remote(url, name: "AgentControl test server")
		configuration.waitsForConnectivity = false
		configuration.enableGZipDownloads = false
		configuration.userAgent = nil
		configuration.defaultTimeout = 10
		configuration.throwingStatusCategories = []
	}
}
