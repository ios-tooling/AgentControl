import Foundation

/// The names of the tools AgentControl provides itself.
public enum BuiltInTool {
	/// The app, build, device, system and window: always registered unless the server is made without built-ins.
	public static let appInfo = "app_info"
	/// A picture of the app's windows, rendered by the app: always registered unless the server is made without built-ins.
	public static let screenshot = "screenshot"
	/// The places the host's navigator can go; present while a navigator is set.
	public static let listDestinations = "list_destinations"
	/// Goes to one of those places; present while a navigator is set.
	public static let navigate = "navigate"
}

enum BuiltInTools {
	static func register(in registry: ToolRegistry) {
		try? registry.register(appInfo)
		try? registry.register(screenshot)
	}

	static let appInfo = AgentTool(name: BuiltInTool.appInfo, title: "App and device information", description: "Describes the running app (name, bundle id, version, build, debug or release), the device and system (model, OS, Simulator or not, locale, time zone), and, on iOS, the key window (size, scale, appearance, text size).", inputSchema: .objectSchema()) { _ in
		.json(await AppInfo.collect())
	}

	static let screenshot = AgentTool(name: BuiltInTool.screenshot, title: "Screenshot", description: "Returns a picture of the app as it is now, rendered by the app itself from its windows (system UI such as the status bar and the keyboard is not included). The caption says which windows were drawn and which were left out, and starts with BLANK PICTURE when the picture is one colour throughout. By default the longest side is at most 1568 pixels.", inputSchema: screenshotSchema) { arguments in
		let format = AgentScreenshot.Format(rawValue: arguments.string("format") ?? "png") ?? .png
		let capture = try await AgentScreenshot.capture(scale: arguments.double("scale"), format: format)
		return .image(capture.data, mimeType: format.mimeType, caption: capture.caption)
	}

	private static let screenshotSchema = JSONValue.objectSchema([
		"scale": .numberSchema("Pixels per point. Omit to use the screen's scale, reduced so the longest side is at most 1568 pixels.", minimum: 0.25, maximum: 4),
		"format": .stringSchema("Image format; jpeg is smaller.", choices: ["png", "jpeg"]),
	])
}
