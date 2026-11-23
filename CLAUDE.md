# AgentControl

This file guides coding agents working in this package. `AGENTS.md` and `CLAUDE.md` are kept identical: change both together.

AgentControl is an in-app MCP server for agents and tests. A host app registers tools (and optionally a navigator), and AgentControl serves them over Streamable HTTP with a bearer token, in debug builds. It holds nothing app-specific. `README.md` is the adopter's guide (setup, the API, the conventions, connecting); keep it accurate when the behaviour changes.

It moved out of the Handwriting package (`../Handwriting`) on 2026-11-22. Its repository is `https://github.com/ios-tooling/AgentControl`; hosts depend on a tagged release (`.package(url: "https://github.com/ios-tooling/AgentControl", from: "0.1.0")`), or on a local checkout by path while it is being changed alongside a host.

## Who uses it

- Handwriting's two apps: the Handwriting Lab (`HandwritingLabUI/Control/`, port 7420) and the Handwriting Notepad (`NotepadUI/Control/`, port 7421). Their `LabControl.swift` and `NotepadControl.swift` are the worked examples of a host.

A change to the public API breaks those hosts. Check them before renaming or removing anything public.

## Layout

- `Sources/AgentControl/`: the library. Its host-facing API is `public`.
	- `Server/`:
		- `AgentControlServer` (an actor). `start()` returns an `AgentControlEndpoint` and returns the same one while running. `stop()` wins over a start still in progress (a `generation` counter makes that start close its listener and throw `.listenerFailed`). A server the host releases closes its port in `deinit`. `register`, `removeTool(named:)`, `toolNames` and `setNavigator` are `nonisolated` (in `AgentControlServer+Tools`) and work while the server runs.
		- `AgentControlConfiguration`: port 7420, path `/mcp`, token (nil means a new random token at every start), `Reachability`, allowed origins, server name and version (defaulting to the app's bundle), instructions, and `allowInReleaseBuilds`. With `.automatic` reachability the server listens on loopback on a Mac and in the Simulator, and on every interface on a device.
		- `AgentControlEndpoint`: URLs (best first), token, `clientName`, `claudeCommand()`, `curlListTools()` and `summary`.
		- `BuildPolicy`: `isDebugBuild` is this module's own `#if DEBUG`, and `start()` throws `.releaseBuild` without it unless `allowInReleaseBuilds` is set. Also `isPhysicalDevice`, and `makeToken()` (192 bits from `SystemRandomNumberGenerator`).
		- `AgentControlError`: `.releaseBuild`, `.listenerFailed`, `.invalidToolName`.
		- `LocalAddresses`: the IPv4 addresses on `en*` and `bridge*` interfaces, without link-local ones.
	- `HTTP/`: an HTTP/1.1 server on Network framework's structured-concurrency API (`HTTPListener`: `NetworkListener<TCP>` built with `NWParametersBuilder`; `HTTPConnectionHandler`: `NetworkConnection<TCP>`). It supports keep-alive, `Expect: 100-continue` and chunked bodies (`ChunkedBody`), with a 64 KB head limit and a 16 MB body limit (`HTTPRequestParser`). A request's head is screened as soon as it arrives, so a refused request's body is never waited for, and the connection closes after the refusal.
	- `MCP/`:
		- `RequestGate` runs its checks in this order: path (404), then `Origin` (403), then `Authorization: Bearer <token>` (401, compared in constant time), then POST only (405 with `Allow: POST`).
		- `MCPRouter` handles `initialize` and dispatches the other methods.
		- `EraDetection` and `ProtocolVersion` serve two kinds of client. Modern clients use 2026-07-28: stateless, `server/discover`, `_meta` plus the `MCP-Protocol-Version`, `Mcp-Method` and `Mcp-Name` headers, which must match the body. Legacy clients use 2025-03-26, 2025-06-18 or 2025-11-25 and begin with `initialize`.
		- `MCPMethods` implements `server/discover`, `tools/list` and `tools/call`, plus the modern `resultType`, `_meta`, `ttlMs` and `cacheScope` decoration.
		- `IncomingMessage` refuses batches and acknowledges notifications and responses with 202. `RPCError` holds the JSON-RPC errors with their HTTP statuses.
		- Each POST gets one JSON response. There is no SSE and there are no sessions; GET and DELETE get 405.
	- `Tools/`:
		- `AgentTool` and `ToolError`.
		- `ToolArguments`: typed accessors and `decode`.
		- `ToolResult` and `ToolContent`: text, json, image and failure.
		- `ToolRegistry`: a `Mutex` around a dictionary, listed sorted by name.
		- `ToolSchema`: the `JSONValue` schema helpers.
		- `SchemaValidator`: checks `type`, `enum`, `const`, `properties`, `required`, `additionalProperties`, `items`, `minimum`, `maximum`, `minLength` and `maxLength`; other keywords are not enforced. Invalid arguments come back as an `isError` result that lists every problem, and the handler is not called. A thrown error becomes `<tool> failed: <description>`.
	- `JSON/`: `JSONValue` (literals, typed accessors, `Codable`, `init(data:)`, `init(encoding:)`, `decode`, `jsonString`).
	- `BuiltIn/`:
		- `BuiltInTool` holds the tool names.
		- `app_info` comes from `AppInfo` (plus `DeviceInfo` on iOS).
		- `screenshot` comes from `AgentScreenshot` (public `capture(scale:format:)`; the longest side is at most 1568 px by default; PNG, or JPEG at 0.8).
		- `list_destinations` and `navigate` come from `NavigationTools`, over the host's `AgentNavigator` and `AgentDestination`.
		- Screenshot on iOS: the app draws its own windows, without the status bar or the keyboard. Each window of the key window's scene is drawn alone into a transparent image (`WindowSnapshot`), and those that drew something are laid over each other, back to front by level, on a black backdrop (`WindowLayering`). UIKit's text-effects window joins the scene for good once a text field has had focus or a popover has opened. It draws nothing in-process, and drawn straight into an opaque context it painted the whole picture black, so it is left out as "drew nothing". No class names decide what is drawn. Sheets, full-screen covers and popovers live in the main window and are captured.
		- `PixelSummary` flags a one-colour picture (`Capture.isBlank`), and the caption then starts with "BLANK PICTURE" (`ScreenshotCaption`).
		- Screenshot on macOS: the key window's content view is drawn at its backing scale.
- `Sources/AgentControlDemo/`: a macOS command-line host (`main.swift`, `DemoNavigator.swift`) with `echo`, `add` and three pretend screens (`home`, `settings`, `about`).
- `Tests/AgentControlTests/`: Swift Testing, over real HTTP on loopback with Convey as the client. `Support/` holds `TestServer` (`withTestServer`, a fixed token, modern-request builders), `MCPClient` and `RawSocket` (for malformed and partial requests).
- `Scripts/agentctl`: a generic Python 3 client: `tools`, `call`, `screenshot` and `save`, with `--url`, `--token`, `--device`, `--bundle` and `--raw`, and `AGENT_CONTROL_URL`, `AGENT_CONTROL_TOKEN`, `AGENT_CONTROL_DEVICE`, `AGENT_CONTROL_PORT` and `AGENT_CONTROL_BUNDLE`. It exits 1 on a tool error or a blank screenshot, and 2 on a usage or connection problem. Handwriting keeps its own `labctl` and `notectl`, which carry its bundle IDs and ports; do not make them depend on this folder.

## Platform floor

iOS 26 and macOS 26 (`Package.swift`), set by Network framework's structured-concurrency API in `HTTP/`. `Mutex` (Synchronization) needs only iOS 18 / macOS 15. Swift tools 6.2, Swift 6 language mode. Do not raise the floor without a reason that a host needs.

A host target with a lower deployment target cannot depend on the package at all: SwiftPM refuses the product (a scratch host at iOS 18 / macOS 15 failed with "The package product 'AgentControl-product' requires minimum platform version 26.0 for the macOS platform, but this target supports 15.0"). Hosts must target iOS 26 / macOS 26 or later for now.

Known option, not applied, to be done only if Ben asks: tried on a scratch copy, declaring `platforms` as iOS 18 / macOS 15 (the `Mutex` floor) compiles once six methods carry `@available(iOS 26, macOS 26, *)`. They are `HTTPListener.start(port:loopbackOnly:handler:)`, `HTTPListener.parameters(port:loopbackOnly:)`, `HTTPConnectionHandler.serve(_:)`, `AgentControlServer.start()`, `AgentControlServer.start(isDebugBuild:)` and `AgentControlServer.launch(generation:)`. The demo then needs an `if #available` around its `start()` call, and the tests need 49 `@available` lines, because Swift Testing refuses `@available` on a suite. Older hosts could then link the package, but the server would run only on OS 26 and later.

## Rules

- Swift 6, async/await only (no Combine, GCD or queues), Swift Testing. Use `@Observable`, not `ObservableObject`, if observation is ever needed.
- Keep files around 100 lines, and use tabs. Code inside `#if` / `#elseif` / `#else` / `#endif` goes one extra tab in; the directive lines stay at the surrounding indentation (imports too).
- The host-facing API is `public`. Everything else stays internal; tests use `@testable import`.
- The `AgentControl` library target takes no dependencies. Convey is for the tests only.
- Nothing app-specific belongs here: no bundle IDs, no app tools, no settings libraries. Token storage and preferred ports are host conventions (below), not library behaviour.
- Nothing in the library may be able to trip a release build. The server refuses to start without `DEBUG` unless `allowInReleaseBuilds` is set, and hosts wrap their control code in `#if DEBUG`.
- Never put a real token in a tracked file.

## Build and test

```bash
swift build
swift test                                   # AgentControlTests: real servers on free loopback ports
swift test --filter RequestGateTests         # while iterating
xcodebuild -scheme AgentControl -destination 'generic/platform=iOS Simulator' build   # the iOS-only code (UIKit screenshot, DeviceInfo)
swift run AgentControlDemo [port]            # default 7420, loopback only; prints the endpoint and a curl command
AGENT_CONTROL_TOKEN=<token> swift run AgentControlDemo 7497      # a fixed token
AGENT_CONTROL_NETWORK=1 swift run AgentControlDemo               # every interface
Scripts/agentctl --url http://localhost:7497/mcp --token <token> tools
```

When another process may be building in this folder, use your own `--scratch-path` (for `swift`) or `-derivedDataPath` (for `xcodebuild`). The demo's `screenshot` answers with an error ("No window to capture"), because a command-line process has no window.

## Host conventions (recommended, not enforced)

- Keep the token in the app's user defaults as `agentControl.token`, generated once, so a client registered once keeps working. `AGENT_CONTROL_TOKEN` in the launch environment overrides it.
- Record the port actually listened on as `agentControl.port`. `agentctl` reads both keys from a Simulator's app container.
- Give each app its own preferred port (Lab 7420, Notepad 7421). Fall back to port 0 when `start()` throws `.listenerFailed`, since Simulators share the Mac's loopback.
- Print `endpoint.summary` at launch, and show the endpoint on a debug screen.
- Start the server once per process, from the app's root model, inside `#if DEBUG`.
- Ben's standing policy: every app carries a control surface an agent can drive, in debug builds at least, with screenshots. All navigation is backed by a value that can be built in code (HarmonyFlow in his apps), so an `AgentNavigator` can reach any screen.
