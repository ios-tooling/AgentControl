import Foundation

/// Any JSON value: tool arguments, tool schemas and structured tool results.
///
/// Integers and fractional numbers are kept apart so that ids and counts round-trip unchanged. Build values with
/// literals: `["type": "object", "properties": ["name": ["type": "string"]], "required": ["name"]]`.
public enum JSONValue: Sendable, Hashable {
	case null
	case bool(Bool)
	case int(Int)
	case double(Double)
	case string(String)
	case array([JSONValue])
	case object([String: JSONValue])
}

public extension JSONValue {
	/// The member named `key` when this is an object.
	subscript(key: String) -> JSONValue? {
		if case .object(let members) = self { return members[key] }
		return nil
	}

	var stringValue: String? {
		if case .string(let value) = self { return value }
		return nil
	}

	/// An integer, or a fractional number with no fractional part.
	var intValue: Int? {
		switch self {
		case .int(let value): value
		case .double(let value): value.rounded() == value && abs(value) < 9.0e15 ? Int(value) : nil
		default: nil
		}
	}

	/// Any number.
	var doubleValue: Double? {
		switch self {
		case .int(let value): Double(value)
		case .double(let value): value
		default: nil
		}
	}

	var boolValue: Bool? {
		if case .bool(let value) = self { return value }
		return nil
	}

	var arrayValue: [JSONValue]? {
		if case .array(let value) = self { return value }
		return nil
	}

	var objectValue: [String: JSONValue]? {
		if case .object(let value) = self { return value }
		return nil
	}

	var isNull: Bool { self == .null }
}

extension JSONValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, ExpressibleByStringLiteral {
	public init(nilLiteral: ()) { self = .null }
	public init(booleanLiteral value: Bool) { self = .bool(value) }
	public init(integerLiteral value: Int) { self = .int(value) }
	public init(floatLiteral value: Double) { self = .double(value) }
	public init(stringLiteral value: String) { self = .string(value) }
}

extension JSONValue: ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
	public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }

	public init(dictionaryLiteral elements: (String, JSONValue)...) {
		self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
	}
}
