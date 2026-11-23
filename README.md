# AgentControl

An MCP server that runs inside your app, so an agent (Claude Code, say) or a test can drive a debug build over HTTP. The app registers tools: an async handler for each action it offers, plus a navigator if it wants agents to move between screens. AgentControl serves them over MCP's Streamable HTTP transport, guarded by a bearer token. It also provides two built-in tools: `app_info` (app, device and window facts) and `screenshot` (a picture the app draws of its own windows).

It is meant for development: an agent can set up state, perform actions, read results and look at the screen without anyone tapping. By default it refuses to start in a release build.

## Requirements

- iOS 26 or macOS 26. The floor comes from Network framework's structured-concurrency API (`NetworkListener<TCP>`, `NetworkConnection<TCP>`, `NWParametersBuilder`), used in `HTTP/HTTPListener.swift` and `HTTP/HTTPConnectionHandler.swift`. `Mutex` (Synchronization) needs iOS 18 / macOS 15, which is lower.
- As the package stands, a host target with a lower deployment target cannot depend on it at all: SwiftPM refuses the `AgentControl` product for a target that supports an older OS. An app must target iOS 26 / macOS 26 or later to adopt it for now.
- Swift tools 6.2, Swift 6 language mode.
- The `AgentControl` library has no dependencies. Convey is used only by the package's own tests, as the HTTP client.
- `screenshot` draws pictures on iOS (UIKit) and macOS (AppKit). On other platforms it fails with an error.

## Adding the dependency

The package has no repository or tag yet, so add it by local path:

```swift
dependencies: [
	.package(path: "../AgentControl"),
],
targets: [
	.target(name: "MyAppControl", dependencies: [
		.product(name: "AgentControl", package: "AgentControl"),
	]),
]
```

When the package has a repository and a tagged release, replace the path with `.package(url: <repository URL>, from: <version>)`.

## Starting the server, in debug builds only

```swift
import AgentControl

let server = AgentControlServer()   // keep a strong reference: a server that is released closes its port
try server.register(name: "reset", description: "Clears the document.") { _ in
	await MainActor.run { document.reset() }
	return .text("Cleared.")
}
let endpoint = try await server.start()
print(endpoint.summary)
```

There are two layers of protection against shipping the server:

1. **The host's `#if DEBUG`.** Put the code that makes and starts the server (and ideally the tool definitions) inside `#if DEBUG`, so a release build contains none of it. This is the convention, and it is the one that counts.
2. **The library's own check.** `start()` throws `AgentControlError.releaseBuild` unless the **AgentControl module itself** was compiled with `DEBUG`, or the configuration sets `allowInReleaseBuilds: true`. The flag checked is the one AgentControl's own target was built with, not your app's. Xcode's Debug configuration and `swift build` (debug) set `DEBUG` for package targets; a Release build does not.

`start()` returns the running endpoint, and calling it again while the server runs returns the same endpoint. `stop()` closes the listener and every open connection. A `stop()` made while a `start()` is still in progress wins: the start closes its listener and throws `.listenerFailed`. `server.endpoint` is non-nil while the server runs.

Errors (`AgentControlError`):

- `.releaseBuild`: see above.
- `.listenerFailed(reason)`: the port could not be opened (for example because it is in use), or the server was stopped while it was starting.
- `.invalidToolName(name)`: thrown by `register` for a name that breaks the MCP rules (1 to 128 characters from `A–Z a–z 0–9 _ - .`).

## Configuration

`AgentControlConfiguration(port:path:token:reachability:allowedOrigins:serverName:serverVersion:instructions:allowInReleaseBuilds:)`. Every argument has a default:

| Option | Default | Meaning |
| --- | --- | --- |
| `port` | 7420 | TCP port. 0 lets the system choose one; read it from the returned endpoint. |
| `path` | `/mcp` | The one path that answers MCP requests. A leading `/` is added if missing. |
| `token` | nil | The bearer token every request must carry. With nil, `start()` makes a new random token (48 hex digits) **at every start**, so pass a stored token if clients should keep working across launches (see the conventions below). |
| `reachability` | `.automatic` | `.loopback`, `.localNetwork` (every interface), or `.automatic`: every interface on a physical iPhone or iPad, and loopback on a Mac and in the Simulator. |
| `allowedOrigins` | empty | Browser origins allowed to call. A request carrying any other `Origin` header gets 403, which blocks DNS-rebinding attacks from web pages. Agents and `curl` send no `Origin` header. |
| `serverName` | the app's display name | Reported to clients. The endpoint's `clientName` (used in the `claude mcp add` command) is this name lowercased, with every run of other characters turned into one `-`. |
| `serverVersion` | the app's `CFBundleShortVersionString` | Reported to clients. |
| `instructions` | nil | Guidance for the agent's model on how to use the app's tools. Sent in `initialize` and `server/discover`. Worth writing: say what the app is, how tools are named, the coordinate system, and anything that has to be waited for. |
| `allowInReleaseBuilds` | false | Lets `start()` run in a build compiled without `DEBUG`. Only for builds made for testing. |

`AgentControlServer(configuration:includeBuiltInTools:)`: pass `includeBuiltInTools: false` to leave out `app_info` and `screenshot`.

`AgentControlEndpoint` gives `port`, `path`, `token`, `isLoopbackOnly`, `clientName`, `urls` (best first: each local-network IPv4 address and then `localhost`, or `localhost` alone when loopback-only), `url` (the first), `authorizationHeader`, `claudeCommand(url:)`, `curlListTools(url:)` and `summary` (several lines with the URLs, the token and the Claude Code command, for the console or a debug screen).

## Declaring tools

A tool is an `AgentTool`: a name, an optional `title`, a `description` written for the model that will choose it, a JSON Schema for its arguments, and an async handler `@Sendable (ToolArguments) async throws -> ToolResult`.

```swift
let tool = AgentTool(
	name: "document_rename",
	description: "Renames the open document.",
	inputSchema: .objectSchema(["title": .stringSchema("The new title.")], required: ["title"])
) { arguments in
	try await MainActor.run {
		guard let document = model.openDocument else { throw ToolError("No document is open.") }
		document.title = arguments.string("title") ?? ""
		return .json(["title": .string(document.title)])
	}
}
try server.register(tool)
```

- **Registering.** `register(_:)`, or `register(name:title:description:inputSchema:handler:)`, adds a tool and replaces any tool with the same name. `removeTool(named:)` removes one, and `toolNames` lists them. All of these are `nonisolated` and can be called at any time, while the server runs too. A change takes effect from the next request. `tools/list` is sorted by name.
- **Schema helpers** (extensions on `JSONValue`): `.objectSchema(_ properties:, required:, allowsOtherProperties: false)`, `.stringSchema(_ description:, choices:)` (an `enum` when choices are given), `.integerSchema(_:minimum:maximum:)`, `.numberSchema(_:minimum:maximum:)`, `.booleanSchema(_:)`. `objectSchema` sets `additionalProperties: false` by default, so a misspelt argument is reported to the agent instead of being silently ignored. `JSONValue` is also expressible by literals (`["a": 1, "b": "two"]`), so any other schema can be written out by hand.
- **Validation before the handler.** Arguments are checked against `inputSchema` before the handler runs. The checks cover `type` (a name or a list; `integer` accepts a whole-number double), `enum`, `const`, `properties`, `required`, `additionalProperties` (`false`, or a schema), `items`, `minimum`, `maximum`, `minLength` and `maxLength`. Other keywords are not enforced. If the check fails, the agent gets an error result that lists every problem with its path (`arguments.b is required`), and the handler is not called.
- **Reading arguments.** `ToolArguments` offers `string(_:)`, `int(_:)`, `double(_:)` (also reads integers), `bool(_:)`, a subscript returning `JSONValue?`, `values`, and `decode(_:)`, which decodes the arguments into a `Decodable` type that mirrors the schema.
- **Results.** `ToolResult.text(_:)`; `.json(_ value: JSONValue)`, which sets `structuredContent` and also puts the pretty-printed JSON in the text content; `.json(encoding:)` for any `Encodable`; `.image(_ data:, mimeType: "image/png", caption:)`, where the caption becomes a second, text item; and `.failure(_:)`, an error result the agent sees and can act on. `ToolResult(content:structuredContent:isError:)` builds anything else from `ToolContent.text` and `.image`.
- **Errors.** Throw `ToolError("plain words")` (or any `Error`) from a handler. The agent receives an error result reading `<tool> failed: <description>`. An unknown tool name, or `params` that are not well-formed, is a JSON-RPC protocol error instead.
- **The main actor.** Handlers run off the main actor, on the server's tasks. Wrap UI and model work in `await MainActor.run { … }`, or give your tool builder a `@MainActor` handler type and call it with `await`, as Handwriting's `LabTool.make` does.

## Navigation: `AgentNavigator`

If every screen in your app is backed by a value that can be built in code, agents can reach any screen without tapping. To offer that, implement:

```swift
public protocol AgentNavigator: Sendable {
	func destinations() async -> [AgentDestination]
	func navigate(to id: String) async throws
}
```

`AgentDestination(id:title:detail:isCurrent:)` takes a stable `id` that the agent passes back (such as `tab.settings` or `page.<uuid>`), a short `title`, an optional `detail` for the model, and `isCurrent` for the destination showing now. `server.setNavigator(navigator)` registers two tools: `list_destinations`, which returns `{"destinations": [...]}`, and `navigate`, which takes a required `destination` and refuses an id that `destinations()` does not list, naming the ids it knows. Passing nil removes both tools. In Ben's apps the navigator sets the value that a HarmonyFlow coordinator's navigation state is built from.

## Built-in tools

- **`app_info`** gives the app's name, bundle ID, version, build, process, and whether AgentControl was compiled with `DEBUG`; the system's OS and version, model identifier (in the Simulator, the simulated model), whether it is a Simulator, processor count, memory, low-power mode, thermal state, locale, languages and time zone. On iOS it adds the device (system, idiom, model) and the key window (size, scale, appearance, content size category, horizontal size class, orientation).
- **`screenshot`** takes optional `scale` (pixels per point, 0.25 to 4) and `format` (`png`, or `jpeg` at 80% quality). It returns an image with a one-line caption.
  - On iOS, iOS will not give an app a system screenshot without a recording prompt, so the app draws its own windows. It takes the scene that holds the key window, preferring a scene in the foreground, and draws each visible window on its own into a transparent image with `drawHierarchy(in:afterScreenUpdates: true)`, back to front by window level. It then lays the windows that drew something over a black backdrop, each with its alpha. Sheets, full-screen covers and popovers live in the app's windows, so they are included. The status bar, the keyboard and other system UI are not. A window that draws nothing in-process (UIKit's text-effects window, which joins the scene once a text field has had focus) is left out rather than painting the picture black. No class names decide what is drawn. The caption lists the windows drawn, left out and skipped, and the size in pixels and the scale.
  - On macOS it draws the content view of the key (or main) window at its backing scale. `scale` is ignored there. A process with no window, such as a command-line host, gets an error result: "No window to capture".
  - Without `scale`, the screen's scale is used, lowered if needed so that the longest side is at most 1568 pixels (`AgentScreenshot.defaultMaximumSide`, the largest image Claude reads without downscaling).
  - If the picture is one colour throughout, the caption starts with `BLANK PICTURE`, and `Scripts/agentctl screenshot` exits 1. Your own tools can call `AgentScreenshot.capture(scale:format:)`, which returns a `Capture` with `data`, the pixel sizes, `caption` and `isBlank`.

The tool names are `BuiltInTool.appInfo`, `.screenshot`, `.listDestinations` and `.navigate`.

## Token and port: the recommended convention

The library generates a token only when given none, and listens on whatever port it is told. What follows is the convention Ben's apps (Handwriting's Lab and Notepad) use on top of that. Adopt it so that clients and `Scripts/agentctl` work the same way with every app:

- **Keep the token in the app's user defaults as `agentControl.token`.** Generate it once and reuse it, so a client registered once (`claude mcp add …`) keeps working across launches. If `AGENT_CONTROL_TOKEN` is set in the launch environment, use it instead of the stored token.
- **Record the port actually listened on as `agentControl.port`**, so a client can find the server after a fallback.
- **Give each app its own preferred port** (the Lab uses 7420, the Notepad 7421). If `start()` throws `.listenerFailed`, start again with port 0. Every Simulator shares the Mac's loopback, so two apps, or two copies of one app, compete for the same port.
- **Never put a token in a tracked file.**
- **Print `endpoint.summary` at launch**, and show the endpoint (URLs, token, a "copy Claude Code command" button) on a debug screen.
- **Start it once per process, from the app's root model, inside `#if DEBUG`.** SwiftUI may build a root model more than once, so guard the start with a flag.

Ben's apps store these values with SharedSettings. Plain `UserDefaults` works the same way, since `agentctl` reads the app's defaults domain.

## A complete host example

```swift
#if DEBUG
	import AgentControl
	import Foundation
	import Observation

	/// The app's agent control surface: one per process, attached by the root model.
	@Observable @MainActor final class AppControl {
		enum State { case off, starting, running(AgentControlEndpoint), failed(String) }

		static let shared = AppControl()
		static let preferredPort: UInt16 = 7430   // choose one per app

		private(set) var state = State.off
		@ObservationIgnored private var server: AgentControlServer?
		@ObservationIgnored private var attached = false

		func attach(_ model: AppModel) {
			guard !attached else { return }
			attached = true
			state = .starting
			let tools = Self.tools(for: model)
			let navigator = AppNavigator(model: model)
			Task {
				do {
					finish(try await start(port: Self.preferredPort, tools: tools, navigator: navigator))
				} catch AgentControlError.listenerFailed {
					do { finish(try await start(port: 0, tools: tools, navigator: navigator)) } catch { fail(error) }
				} catch {
					fail(error)
				}
			}
		}

		private func start(port: UInt16, tools: [AgentTool], navigator: AppNavigator) async throws -> AgentControlEndpoint {
			let configuration = AgentControlConfiguration(port: port, token: Self.token(), instructions: "Describe the app, its tool names and its coordinates here.")
			let server = AgentControlServer(configuration: configuration)
			for tool in tools { try server.register(tool) }
			server.setNavigator(navigator)
			let endpoint = try await server.start()
			self.server = server   // keep it alive
			return endpoint
		}

		private func finish(_ endpoint: AgentControlEndpoint) {
			state = .running(endpoint)
			UserDefaults.standard.set(String(endpoint.port), forKey: "agentControl.port")
			print(endpoint.summary)
		}

		private func fail(_ error: any Error) {
			state = .failed(error.localizedDescription)
			print("AgentControl did not start: \(error.localizedDescription)")
		}

		/// AGENT_CONTROL_TOKEN when set, otherwise the stored token, made on first use.
		private static func token() -> String {
			if let override = ProcessInfo.processInfo.environment["AGENT_CONTROL_TOKEN"], !override.isEmpty { return override }
			if let stored = UserDefaults.standard.string(forKey: "agentControl.token"), !stored.isEmpty { return stored }
			var generator = SystemRandomNumberGenerator()
			let fresh = (0..<24).map { _ in String(format: "%02x", UInt8.random(in: 0...255, using: &generator)) }.joined()
			UserDefaults.standard.set(fresh, forKey: "agentControl.token")
			return fresh
		}

		private static func tools(for model: AppModel) -> [AgentTool] {
			[
				AgentTool(name: "app_state", description: "Says what the app is showing.") { _ in
					await MainActor.run { .json(["screen": .string(model.screenName)]) }
				},
			]
		}
	}

	struct AppNavigator: AgentNavigator {
		let model: AppModel

		func destinations() async -> [AgentDestination] {
			await MainActor.run {
				model.allScreens.map { AgentDestination(id: $0.id, title: $0.title, isCurrent: $0 == model.screen) }
			}
		}

		func navigate(to id: String) async throws {
			try await MainActor.run {
				guard let screen = model.allScreens.first(where: { $0.id == id }) else { throw ToolError("Unknown destination \(id).") }
				model.screen = screen
			}
		}
	}
#endif

// In the root model's init:
//	#if DEBUG
//		AppControl.shared.attach(self)
//	#endif
```

Real-world hosts, in the Handwriting repository (`../Handwriting`): `Sources/HandwritingLabUI/Control/LabControl.swift` (the control object), `ControlSettings.swift` (token and port in SharedSettings), `LabAgentNavigator.swift` (HarmonyFlow destinations), `LabStateTools.swift` and `ControlSupport.swift` (tool builders with `@MainActor` handlers and a wait-until-settled helper), `Sources/HandwritingLabUI/Info/AgentControlSection.swift` (the debug screen), and the Notepad's `Sources/NotepadUI/Control/NotepadControl.swift` with `NotepadAgentNavigator.swift`.

## Connecting an agent

**The transport.** Streamable HTTP at one path (`http://<host>:<port>/mcp` by default). Every POST gets a single JSON response: there are no server-sent events and no sessions. GET and DELETE get 405 (`Allow: POST`). Notifications and client responses are acknowledged with 202. JSON-RPC batches are refused. Request bodies are limited to 16 MB.

**Protocol revisions.** The same endpoint serves two kinds of client:

- Revision 2026-07-28, which is stateless. There is no `initialize`. Each request carries its version and client capabilities in `params._meta`, mirrored into the `MCP-Protocol-Version`, `Mcp-Method` and (for `tools/call`) `Mcp-Name` headers, and the headers must match the body. The server answers `server/discover`, `tools/list` and `tools/call`.
- Revisions 2025-03-26, 2025-06-18 and 2025-11-25, which begin with `initialize`. If a client asks for a version the server does not speak, it is offered 2025-11-25. These clients can also call `ping`, `tools/list` and `tools/call`, and `server/discover` is answered for them too. A request without an `MCP-Protocol-Version` header is taken as 2025-03-26.

**The request gate**, checked in this order as soon as a request's head arrives, before its body is read:

1. The path: anything other than the configured path gets 404.
2. `Origin`: a request carrying an origin not in `allowedOrigins` gets 403.
3. `Authorization: Bearer <token>`: if it is missing or wrong, the request gets 401. The token is compared in constant time.
4. The method: anything but POST gets 405.

**Claude Code.** `endpoint.claudeCommand()` gives the command, for example:

```
claude mcp add --transport http my-app http://localhost:7430/mcp --header "Authorization: Bearer <token>"
```

**curl.** `endpoint.curlListTools()` prints a ready-made command:

```
curl -s http://localhost:7430/mcp -H "Authorization: Bearer <token>" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
```

**`Scripts/agentctl`** (Python 3, nothing to install) is a terminal client:

```bash
Scripts/agentctl --url http://localhost:7430/mcp --token <token> tools
Scripts/agentctl call echo text=hello shout=true        # values are JSON when they parse, otherwise text
Scripts/agentctl call add --json '{"a": 1, "b": 2}'
Scripts/agentctl screenshot shot.png [scale=1] [format=jpeg]
Scripts/agentctl save state.json app_info               # a tool's text answer to a file
```

The URL comes from `--url`, then `AGENT_CONTROL_URL`. The token comes from `--token`, then `AGENT_CONTROL_TOKEN`. If either is still missing, and the app is named by `--bundle` or `AGENT_CONTROL_BUNDLE`, `agentctl` reads `agentControl.port` and `agentControl.token` from that app's defaults in a Simulator (`--device` or `AGENT_CONTROL_DEVICE`, default `booted`; pass the UDID when several Simulators are booted). The port falls back to `AGENT_CONTROL_PORT`, then 7420. `--raw` prints the whole JSON-RPC result. It exits 1 when a tool answers with an error, or when `screenshot` saves a blank picture, and 2 on a usage or connection problem.

## Reaching an app on a physical device

With `.automatic` reachability, a physical iPhone or iPad listens on every interface, over plain HTTP. **The token is the only guard**, so treat it like a password. `endpoint.urls` lists the device's local IPv4 addresses (Wi-Fi, Ethernet, Personal Hotspot). Show them, with the token, on a debug screen. Handwriting's notes record what was seen with its Lab on 2026-11-13:

- Calls worked at the phone's Bonjour name, `http://<Device-Name>.local:7420/mcp`. The CoreDevice tunnel address and the `.coredevice.local` name did not work.
- Calls hang while the app is in the background, because iOS suspends it. Bring the app to the front first.
- Accepting incoming TCP connections needs no local network permission (Apple's TN3179), so no prompt is expected. The Lab sets `NSLocalNetworkUsageDescription` in its Info.plist anyway.

The token can be read without relaunching the app by copying its preferences plist off the device (`xcrun devicectl device copy from … --domain-type appDataContainer --domain-identifier <bundle id> --source Library/Preferences/<bundle id>.plist --destination <file>`). Never print or store the token.

## The demo

`AgentControlDemo` is a command-line host with two example tools, `echo` and `add`, and a navigator over three pretend screens (`home`, `settings`, `about`):

```bash
swift run AgentControlDemo [port]              # default port 7420, loopback only
AGENT_CONTROL_TOKEN=<token> swift run AgentControlDemo 7497
AGENT_CONTROL_NETWORK=1 swift run AgentControlDemo   # open it to the local network
```

The demo prints its endpoint summary and a `curl` command, then runs until interrupted. Without `AGENT_CONTROL_TOKEN` it generates a fresh token at each start. `screenshot` answers with an error, because a command-line process has no window.

## Tests

```bash
swift test
```

`AgentControlTests` (Swift Testing) start real servers on free loopback ports and talk to them over HTTP, with Convey as the client. They cover the request gate, both protocol eras, tool calls and schema validation, the HTTP parser, the lifecycle, hardening, the built-in tools, and the screenshot's window layering and blank check.
