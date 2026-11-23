@testable import AgentControl
import Foundation
import Testing

@Suite("JSON values, schemas and header values")
struct JSONAndSchemaTests {
	@Test("JSON round-trips with integers, fractions, booleans and null kept apart")
	func roundTrip() throws {
		let text = #"{"a":[true,1,1.5,"s",null],"b":{"c":-7}}"#
		let value = try JSONValue(data: Data(text.utf8))
		#expect(value["a"] == [true, 1, 1.5, "s", nil])
		#expect(value["b"]?["c"]?.intValue == -7)
		#expect(value.jsonString() == text)
	}

	@Test("Codable host types convert both ways")
	func codable() throws {
		struct Point: Codable, Equatable { let x: Int; let label: String }
		let value = try JSONValue(encoding: Point(x: 3, label: "p"))
		#expect(value == ["x": 3, "label": "p"])
		#expect(try ToolArguments(["x": 3, "label": "p"]).decode(Point.self) == Point(x: 3, label: "p"))
	}

	@Test("A number with no fractional part counts as an integer")
	func integralDouble() {
		#expect(JSONValue.double(4).intValue == 4)
		#expect(JSONValue.double(4.5).intValue == nil)
		#expect(SchemaValidator.issues(in: ["n": 4.0], against: .objectSchema(["n": .integerSchema("n")])).isEmpty)
	}

	@Test("The validator reports nested and listed problems with their paths")
	func nested() {
		let schema: JSONValue = ["type": "object", "properties": ["points": ["type": "array", "items": ["type": "object", "properties": ["x": ["type": "number"]], "required": ["x"]]]]]
		let issues = SchemaValidator.issues(in: ["points": [["x": 1], ["y": 2], ["x": "no"]]], against: schema)
		#expect(issues == ["arguments.points[1].x is required", "arguments.points[2].x must be a number, not string"])
	}

	@Test("The validator checks enum, const, lengths and type lists")
	func keywords() {
		let schema: JSONValue = ["type": "object", "properties": [
			"mode": ["enum": ["a", "b"]],
			"fixed": ["const": 1],
			"name": ["type": "string", "minLength": 2, "maxLength": 3],
			"maybe": ["type": ["string", "null"]],
		]]
		#expect(SchemaValidator.issues(in: ["mode": "a", "fixed": 1.0, "name": "ab", "maybe": nil], against: schema).isEmpty)
		let issues = SchemaValidator.issues(in: ["mode": "c", "fixed": 2, "name": "abcd", "maybe": 3], against: schema)
		#expect(issues.count == 4)
	}

	@Test("Header values in the base64 form are decoded; plain values are kept")
	func headerValues() {
		#expect(EraDetection.decodedHeaderValue("=?base64?SGVsbG8sIOS4lueVjA==?=") == "Hello, 世界")
		#expect(EraDetection.decodedHeaderValue("us-west1") == "us-west1")
		#expect(EraDetection.decodedHeaderValue("=?base64?***?=") == nil)
	}

	@Test("Bearer tokens are compared exactly")
	func bearer() {
		#expect(RequestGate.isAuthorized("Bearer secret", token: "secret"))
		#expect(RequestGate.isAuthorized("bearer secret", token: "secret"))
		#expect(!RequestGate.isAuthorized("Bearer secreT", token: "secret"))
		#expect(!RequestGate.isAuthorized("Bearer", token: "secret"))
		#expect(!RequestGate.isAuthorized(nil, token: "secret"))
	}

	@Test("Server names become Claude Code client names")
	func clientNames() {
		#expect(AgentControlEndpoint.clientName(from: "Handwriting Lab") == "handwriting-lab")
		#expect(AgentControlEndpoint.clientName(from: "  ") == "app")
	}
}
