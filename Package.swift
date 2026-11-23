// swift-tools-version: 6.2

import PackageDescription

let package = Package(
	name: "AgentControl",
	platforms: [
		.iOS(.v26),
		.macOS(.v26),
	],
	products: [
		.library(name: "AgentControl", targets: ["AgentControl"]),
	],
	dependencies: [
		// Used only by AgentControlTests, as the HTTP client.
		.package(url: "https://github.com/ios-tooling/Convey.git", from: "3.4.6"),
	],
	targets: [
		// An in-app MCP server (Streamable HTTP) that lets an agent or a test drive a debug build; nothing app-specific.
		.target(name: "AgentControl"),
		// A command-line host for AgentControl with example tools, for exercising it with curl on a Mac.
		.executableTarget(name: "AgentControlDemo", dependencies: ["AgentControl"]),
		.testTarget(name: "AgentControlTests", dependencies: ["AgentControl", .product(name: "Convey", package: "Convey")]),
	],
	swiftLanguageModes: [.v6]
)
