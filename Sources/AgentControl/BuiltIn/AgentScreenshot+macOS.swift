#if os(macOS)
	import AppKit

	extension AgentScreenshot {
		@MainActor
		static func render(scale: Double?, format: Format) throws -> Capture {
			guard let window = NSApp?.keyWindow ?? NSApp?.mainWindow, let view = window.contentView else {
				throw ToolError("No window to capture: this process shows no window (a command-line process has none).")
			}
			return try render(view, format: format, caption: "Rendered by the app: the content of window \"\(window.title)\"")
		}

		/// Draws `view` at its backing scale; `scale` is not applied on macOS.
		@MainActor
		static func render(_ view: NSView, format: Format, caption: String) throws -> Capture {
			guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
				throw ToolError("The window could not be drawn.")
			}
			view.cacheDisplay(in: view.bounds, to: bitmap)
			let type: NSBitmapImageRep.FileType = format == .png ? .png : .jpeg
			let properties: [NSBitmapImageRep.PropertyKey: Any] = format == .jpeg ? [.compressionFactor: 0.8] : [:]
			guard let data = bitmap.representation(using: type, properties: properties) else {
				throw ToolError("The window could not be encoded as \(format.rawValue).")
			}
			let summary = bitmap.cgImage.flatMap { PixelSummary($0) }
			let line = "\(caption), \(bitmap.pixelsWide)×\(bitmap.pixelsHigh) px."
			let full = ScreenshotCaption.blankWarning(summary).map { "\($0) \(line)" } ?? line
			return Capture(data: data, pixelWidth: bitmap.pixelsWide, pixelHeight: bitmap.pixelsHigh, caption: full, isBlank: summary?.isSingleColour ?? false)
		}
	}
#endif
