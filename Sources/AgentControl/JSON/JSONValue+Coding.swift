import Foundation

extension JSONValue: Codable {
	public init(from decoder: any Decoder) throws {
		let container = try decoder.singleValueContainer()
		if container.decodeNil() {
			self = .null
		} else if let value = try? container.decode(Bool.self) {
			self = .bool(value)
		} else if let value = try? container.decode(Int.self) {
			self = .int(value)
		} else if let value = try? container.decode(Double.self) {
			self = .double(value)
		} else if let value = try? container.decode(String.self) {
			self = .string(value)
		} else if let value = try? container.decode([JSONValue].self) {
			self = .array(value)
		} else {
			self = .object(try container.decode([String: JSONValue].self))
		}
	}

	public func encode(to encoder: any Encoder) throws {
		var container = encoder.singleValueContainer()
		switch self {
		case .null: try container.encodeNil()
		case .bool(let value): try container.encode(value)
		case .int(let value): try container.encode(value)
		case .double(let value): try container.encode(value)
		case .string(let value): try container.encode(value)
		case .array(let value): try container.encode(value)
		case .object(let value): try container.encode(value)
		}
	}
}

public extension JSONValue {
	/// Parses JSON text.
	init(data: Data) throws {
		self = try JSONDecoder().decode(JSONValue.self, from: data)
	}

	/// Converts any `Encodable` value, such as a host's own `Codable` struct.
	init(encoding value: some Encodable) throws {
		self = try JSONValue(data: JSONEncoder().encode(value))
	}

	/// Converts this value into a `Decodable` type.
	func decode<T: Decodable>(_ type: T.Type) throws -> T {
		try JSONDecoder().decode(type, from: jsonData())
	}

	/// JSON text with sorted keys and unescaped slashes.
	func jsonData(pretty: Bool = false) throws -> Data {
		let encoder = JSONEncoder()
		encoder.outputFormatting = pretty ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted] : [.sortedKeys, .withoutEscapingSlashes]
		return try encoder.encode(self)
	}

	/// JSON text as a string; `"null"` if it cannot be encoded (only non-finite numbers cannot).
	func jsonString(pretty: Bool = false) -> String {
		guard let data = try? jsonData(pretty: pretty) else { return "null" }
		return String(decoding: data, as: UTF8.self)
	}
}
