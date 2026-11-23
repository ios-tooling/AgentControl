import Foundation

/// One action the host app offers to agents: a name, a description for the model, a JSON Schema for its arguments
/// and an async handler.
///
/// Arguments are checked against `inputSchema` before the handler runs (see `SchemaValidator` for the keywords
/// checked), so a handler can rely on required members being present and of the declared type. A handler that throws
/// produces an error result carrying the error's description, which the agent sees and can act on.
public struct AgentTool: Sendable {
	public typealias Handler = @Sendable (ToolArguments) async throws -> ToolResult

	/// 1 to 128 characters from A–Z, a–z, 0–9, `_`, `-` and `.`; unique within a server.
	public let name: String
	/// A display name, if different from `name`.
	public let title: String?
	/// What the tool does, written for the model that will choose it.
	public let description: String
	/// A JSON Schema object describing the arguments (JSON Schema 2020-12).
	public let inputSchema: JSONValue
	public let handler: Handler

	public init(name: String, title: String? = nil, description: String, inputSchema: JSONValue = .objectSchema(), handler: @escaping Handler) {
		self.name = name
		self.title = title
		self.description = description
		self.inputSchema = inputSchema
		self.handler = handler
	}

	/// Whether `name` follows the MCP tool-name rules.
	public static func isValidName(_ name: String) -> Bool {
		guard (1...128).contains(name.count) else { return false }
		return name.unicodeScalars.allSatisfy { scalar in
			scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || "_-.".unicodeScalars.contains(scalar))
		}
	}

	/// The definition sent in `tools/list`.
	var definition: JSONValue {
		var members: [String: JSONValue] = ["name": .string(name), "description": .string(description), "inputSchema": inputSchema]
		if let title { members["title"] = .string(title) }
		return .object(members)
	}
}

/// An error a handler can throw to report a failure to the agent in plain words.
public struct ToolError: LocalizedError, Sendable {
	public let message: String

	public init(_ message: String) {
		self.message = message
	}

	public var errorDescription: String? { message }
}
