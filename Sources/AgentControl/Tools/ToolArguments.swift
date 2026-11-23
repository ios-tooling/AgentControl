import Foundation

/// The arguments of one tool call, already checked against the tool's input schema.
public struct ToolArguments: Sendable, Hashable {
	public let values: [String: JSONValue]

	public init(_ values: [String: JSONValue] = [:]) {
		self.values = values
	}

	public subscript(key: String) -> JSONValue? { values[key] }

	public func string(_ key: String) -> String? { values[key]?.stringValue }
	public func int(_ key: String) -> Int? { values[key]?.intValue }
	public func double(_ key: String) -> Double? { values[key]?.doubleValue }
	public func bool(_ key: String) -> Bool? { values[key]?.boolValue }

	/// The arguments decoded into a host type, such as a `Codable` struct mirroring the schema.
	public func decode<T: Decodable>(_ type: T.Type) throws -> T {
		try JSONValue.object(values).decode(type)
	}
}
