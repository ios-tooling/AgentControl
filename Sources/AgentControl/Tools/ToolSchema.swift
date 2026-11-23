import Foundation

public extension JSONValue {
	/// A JSON Schema for an arguments object.
	///
	/// - Parameters:
	///   - properties: Each argument's own schema, such as `.stringSchema("The destination's id")`.
	///   - required: The arguments that must be present.
	///   - allowsOtherProperties: Whether arguments not listed in `properties` are accepted; off by default so that a
	///     misspelt argument is reported to the agent instead of being ignored.
	static func objectSchema(_ properties: [String: JSONValue] = [:], required: [String] = [], allowsOtherProperties: Bool = false) -> JSONValue {
		var schema: [String: JSONValue] = ["type": "object", "properties": .object(properties)]
		if !required.isEmpty { schema["required"] = .array(required.map { .string($0) }) }
		if !allowsOtherProperties { schema["additionalProperties"] = false }
		return .object(schema)
	}

	/// A string argument, optionally limited to `choices`.
	static func stringSchema(_ description: String, choices: [String]? = nil) -> JSONValue {
		var schema: [String: JSONValue] = ["type": "string", "description": .string(description)]
		if let choices { schema["enum"] = .array(choices.map { .string($0) }) }
		return .object(schema)
	}

	/// An integer argument, optionally bounded.
	static func integerSchema(_ description: String, minimum: Int? = nil, maximum: Int? = nil) -> JSONValue {
		var schema: [String: JSONValue] = ["type": "integer", "description": .string(description)]
		if let minimum { schema["minimum"] = .int(minimum) }
		if let maximum { schema["maximum"] = .int(maximum) }
		return .object(schema)
	}

	/// A number argument, optionally bounded.
	static func numberSchema(_ description: String, minimum: Double? = nil, maximum: Double? = nil) -> JSONValue {
		var schema: [String: JSONValue] = ["type": "number", "description": .string(description)]
		if let minimum { schema["minimum"] = .double(minimum) }
		if let maximum { schema["maximum"] = .double(maximum) }
		return .object(schema)
	}

	/// A boolean argument.
	static func booleanSchema(_ description: String) -> JSONValue {
		["type": "boolean", "description": .string(description)]
	}
}
