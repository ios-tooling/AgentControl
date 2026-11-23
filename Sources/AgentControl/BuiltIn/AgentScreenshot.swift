import Foundation

/// Pictures of the app rendered by the app itself, for the `screenshot` tool or the host's own tools.
///
/// iOS cannot hand an app a system screenshot without a recording prompt, so the app draws its own windows: what it
/// shows, without the status bar, the keyboard or other system UI. On macOS the key window's content is drawn.
public enum AgentScreenshot {
	public enum Format: String, Sendable, CaseIterable {
		case png
		case jpeg

		public var mimeType: String {
			switch self {
			case .png: "image/png"
			case .jpeg: "image/jpeg"
			}
		}
	}

	/// An encoded image and what it shows.
	public struct Capture: Sendable {
		public let data: Data
		public let pixelWidth: Int
		public let pixelHeight: Int
		/// One line describing the capture: which windows were drawn and which were left out, and at what scale. It
		/// starts with "BLANK PICTURE" when `isBlank`.
		public let caption: String
		/// The picture is one colour throughout, so it does not show the app's content.
		public let isBlank: Bool
	}

	/// The default cap on the longest side, matching the largest image Claude reads without downscaling.
	public static let defaultMaximumSide = 1568.0

	/// Renders the app's key window (with the other visible windows of its scene on iOS).
	///
	/// - Parameters:
	///   - scale: Pixels per point; nil uses the screen's scale, reduced so the longest side is at most
	///     `defaultMaximumSide` pixels.
	///   - format: PNG, or JPEG at 80% quality.
	/// - Throws: `ToolError` when there is no window to draw, or on a platform without support.
	public static func capture(scale: Double? = nil, format: Format = .png) async throws -> Capture {
		#if os(iOS) || os(macOS)
			try await MainActor.run { try render(scale: scale, format: format) }
		#else
			throw ToolError("Screenshots are not supported on this platform.")
		#endif
	}

	/// The scale that keeps the longest side of a `size`-point image within `defaultMaximumSide` pixels.
	static func fittingScale(width: Double, height: Double, displayScale: Double) -> Double {
		let longest = max(width, height)
		guard longest > 0 else { return displayScale }
		return min(displayScale, defaultMaximumSide / longest)
	}
}
