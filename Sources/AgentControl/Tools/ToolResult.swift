import Foundation

/// What a tool hands back: text, an image, structured JSON, or a mix.
public struct ToolResult: Sendable, Hashable {
	public var content: [ToolContent]
	/// JSON for programs to read; `json(_:)` also puts its text in `content`, as MCP recommends.
	public var structuredContent: JSONValue?
	/// Marks a failure the agent should see and may correct, such as a bad argument or a missing item.
	public var isError: Bool

	public init(content: [ToolContent], structuredContent: JSONValue? = nil, isError: Bool = false) {
		self.content = content
		self.structuredContent = structuredContent
		self.isError = isError
	}

	public static func text(_ text: String) -> ToolResult {
		ToolResult(content: [.text(text)])
	}

	/// Structured JSON, with the same JSON as text for clients that read only text.
	public static func json(_ value: JSONValue) -> ToolResult {
		ToolResult(content: [.text(value.jsonString(pretty: true))], structuredContent: value)
	}

	/// Structured JSON from any `Encodable` value.
	public static func json(encoding value: some Encodable) throws -> ToolResult {
		json(try JSONValue(encoding: value))
	}

	/// An image (base64 on the wire), with an optional caption as a second content item.
	public static func image(_ data: Data, mimeType: String = "image/png", caption: String? = nil) -> ToolResult {
		var content: [ToolContent] = [.image(data, mimeType: mimeType)]
		if let caption { content.append(.text(caption)) }
		return ToolResult(content: content)
	}

	/// A failure the agent sees as the tool's answer.
	public static func failure(_ message: String) -> ToolResult {
		ToolResult(content: [.text(message)], isError: true)
	}

	/// The `CallToolResult` members.
	var payload: JSONValue {
		var members: [String: JSONValue] = ["content": .array(content.map(\.payload)), "isError": .bool(isError)]
		if let structuredContent { members["structuredContent"] = structuredContent }
		return .object(members)
	}
}

/// One item of a tool result's content.
public enum ToolContent: Sendable, Hashable {
	case text(String)
	case image(Data, mimeType: String)

	var payload: JSONValue {
		switch self {
		case .text(let text): ["type": "text", "text": .string(text)]
		case .image(let data, let mimeType): ["type": "image", "data": .string(data.base64EncodedString()), "mimeType": .string(mimeType)]
		}
	}
}
