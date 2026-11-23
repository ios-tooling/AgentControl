import Foundation

/// Checks tool arguments against the common subset of JSON Schema that tool schemas use.
///
/// Checked: `type` (a name or a list), `enum`, `const`, `properties`, `required`, `additionalProperties` (`false` or a
/// schema), `items`, `minimum`, `maximum`, `minLength`, `maxLength`. Other keywords are not enforced, so a schema that
/// relies on them still accepts the call and leaves the rest to the handler.
enum SchemaValidator {
	/// Every way `value` breaks `schema`, each naming the path of the offending value; empty when it conforms.
	static func issues(in value: JSONValue, against schema: JSONValue, at path: String = "arguments") -> [String] {
		guard case .object(let rules) = schema else { return [] }
		if let types = rules["type"], !matches(value, types: types) {
			return ["\(path) must be \(describe(types)), not \(kind(of: value))"]
		}
		var found: [String] = []
		if let choices = rules["enum"]?.arrayValue, !choices.contains(where: { same($0, value) }) {
			found.append("\(path) must be one of \(choices.map { $0.jsonString() }.joined(separator: ", "))")
		}
		if let constant = rules["const"], !same(constant, value) {
			found.append("\(path) must be \(constant.jsonString())")
		}
		found += boundIssues(in: value, rules: rules, at: path)
		if case .object(let members) = value { found += memberIssues(in: members, rules: rules, at: path) }
		if case .array(let elements) = value, let itemSchema = rules["items"] {
			for (index, element) in elements.enumerated() {
				found += issues(in: element, against: itemSchema, at: "\(path)[\(index)]")
			}
		}
		return found
	}

	private static func memberIssues(in members: [String: JSONValue], rules: [String: JSONValue], at path: String) -> [String] {
		var found: [String] = []
		let properties = rules["properties"]?.objectValue ?? [:]
		for name in rules["required"]?.arrayValue?.compactMap(\.stringValue) ?? [] where members[name] == nil {
			found.append("\(path).\(name) is required")
		}
		for (name, member) in members.sorted(by: { $0.key < $1.key }) {
			if let memberSchema = properties[name] {
				found += issues(in: member, against: memberSchema, at: "\(path).\(name)")
			} else if rules["additionalProperties"] == .bool(false) {
				found.append("\(path).\(name) is not an accepted argument (accepted: \(properties.keys.sorted().joined(separator: ", ")))")
			} else if let extra = rules["additionalProperties"], case .object = extra {
				found += issues(in: member, against: extra, at: "\(path).\(name)")
			}
		}
		return found
	}

	private static func boundIssues(in value: JSONValue, rules: [String: JSONValue], at path: String) -> [String] {
		var found: [String] = []
		if let number = value.doubleValue {
			if let minimum = rules["minimum"], let bound = minimum.doubleValue, number < bound { found.append("\(path) must be at least \(minimum.jsonString())") }
			if let maximum = rules["maximum"], let bound = maximum.doubleValue, number > bound { found.append("\(path) must be at most \(maximum.jsonString())") }
		}
		if let text = value.stringValue {
			if let minimum = rules["minLength"]?.intValue, text.count < minimum { found.append("\(path) must have at least \(minimum) characters") }
			if let maximum = rules["maxLength"]?.intValue, text.count > maximum { found.append("\(path) must have at most \(maximum) characters") }
		}
		return found
	}

	private static func matches(_ value: JSONValue, types: JSONValue) -> Bool {
		let names = types.arrayValue?.compactMap(\.stringValue) ?? [types.stringValue].compactMap { $0 }
		return names.isEmpty || names.contains { matches(value, type: $0) }
	}

	private static func matches(_ value: JSONValue, type: String) -> Bool {
		switch type {
		case "integer": value.intValue != nil
		case "number": value.doubleValue != nil
		default: kind(of: value) == type
		}
	}

	private static func kind(of value: JSONValue) -> String {
		switch value {
		case .null: "null"
		case .bool: "boolean"
		case .int, .double: "number"
		case .string: "string"
		case .array: "array"
		case .object: "object"
		}
	}

	/// Equality that treats `1` and `1.0` as the same number.
	private static func same(_ lhs: JSONValue, _ rhs: JSONValue) -> Bool {
		if let left = lhs.doubleValue, let right = rhs.doubleValue { return left == right }
		return lhs == rhs
	}

	private static func describe(_ types: JSONValue) -> String {
		let names = types.arrayValue?.compactMap(\.stringValue) ?? [types.stringValue ?? "valid"]
		return names.map { ["array", "integer", "object"].contains($0) ? "an \($0)" : "a \($0)" }.joined(separator: " or ")
	}
}
