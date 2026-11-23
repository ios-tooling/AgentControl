import AgentControl
import Foundation

// Starts an AgentControl server with two example tools and a toy navigator, then runs until interrupted.
//
//   swift run AgentControlDemo [port]
//
// The token comes from AGENT_CONTROL_TOKEN when set, otherwise a fresh one is generated and printed. It listens on
// loopback only unless AGENT_CONTROL_NETWORK=1, which opens it to the local network.

setvbuf(stdout, nil, _IOLBF, 0)
let environment = ProcessInfo.processInfo.environment
let port = CommandLine.arguments.dropFirst().first.flatMap { UInt16($0) } ?? 7420
let reachability: AgentControlConfiguration.Reachability = environment["AGENT_CONTROL_NETWORK"] == "1" ? .localNetwork : .loopback
let configuration = AgentControlConfiguration(port: port, token: environment["AGENT_CONTROL_TOKEN"], reachability: reachability, serverName: "AgentControl Demo", serverVersion: "1.0", instructions: "A demonstration server: echo text, add numbers, and move between three pretend screens.")
let server = AgentControlServer(configuration: configuration)

try server.register(name: "echo", description: "Returns the text it is given, optionally in capitals.", inputSchema: .objectSchema(["text": .stringSchema("The text to return."), "shout": .booleanSchema("Return the text in capitals.")], required: ["text"])) { arguments in
	let text = arguments.string("text") ?? ""
	return .text(arguments.bool("shout") == true ? text.uppercased() : text)
}

try server.register(name: "add", description: "Adds two numbers and returns the sum as structured JSON.", inputSchema: .objectSchema(["a": .numberSchema("The first number."), "b": .numberSchema("The second number.")], required: ["a", "b"])) { arguments in
	.json(["sum": .double((arguments.double("a") ?? 0) + (arguments.double("b") ?? 0))])
}

server.setNavigator(DemoNavigator())

let endpoint = try await server.start()
print(endpoint.summary)
print("  \(endpoint.curlListTools())")
print("Press Control-C to stop.")
while true {
	try await Task.sleep(for: .seconds(3600))
}
