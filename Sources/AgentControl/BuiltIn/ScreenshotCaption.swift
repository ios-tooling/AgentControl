import Foundation

/// The caption of a screenshot: what was drawn, what was left out and why, the size, and a plain warning when the
/// picture came out a single colour.
enum ScreenshotCaption {
	/// Starts the caption of a picture that is one colour throughout; scripts look for it.
	static let blankMarker = "BLANK PICTURE"

	/// The warning that starts the caption when `summary` shows a single colour, else nil.
	static func blankWarning(_ summary: PixelSummary?) -> String? {
		guard let summary, summary.isSingleColour else { return nil }
		return "\(blankMarker): the picture is one colour throughout (\(summary.firstPixel)), so it does not show the app's content."
	}

	/// - Parameters:
	///   - windows: Each window given a snapshot, back to front, with what happened to it.
	///   - skipped: Windows not tried because they were hidden, fully transparent or empty.
	static func text(windows: [(facts: WindowFacts, outcome: WindowOutcome)], skipped: Int, pixelWidth: Int, pixelHeight: Int, scale: Double, summary: PixelSummary?) -> String {
		var parts = [group(windows, .drawn, "drew")]
		if windows.contains(where: { $0.outcome == .drewNothing }) {
			parts.append(group(windows, .drewNothing, "left out") + " that drew nothing in-process (system UI such as text input or the keyboard)")
		}
		if windows.contains(where: { $0.outcome == .failed }) {
			parts.append(group(windows, .failed, "left out") + " that could not be drawn")
		}
		if skipped > 0 {
			parts.append("skipped \(skipped) hidden or transparent window\(skipped == 1 ? "" : "s")")
		}
		parts.append("\(pixelWidth)×\(pixelHeight) px at \(scale.formatted())x")
		let line = "Rendered by the app from the key window's scene: " + parts.joined(separator: "; ") + "."
		return blankWarning(summary).map { "\($0) \(line)" } ?? line
	}

	/// "drew 2 windows (UIWindow, level 0; Overlay, level 1)", or "drew no window".
	private static func group(_ windows: [(facts: WindowFacts, outcome: WindowOutcome)], _ outcome: WindowOutcome, _ verb: String) -> String {
		let matching = windows.filter { $0.outcome == outcome }.map(\.facts)
		guard !matching.isEmpty else { return "\(verb) no window" }
		let names = matching.map { "\($0.name), level \($0.level.formatted())" }.joined(separator: "; ")
		return "\(verb) \(count(matching.count)) (\(names))"
	}

	private static func count(_ number: Int) -> String {
		number == 1 ? "1 window" : "\(number) windows"
	}
}
