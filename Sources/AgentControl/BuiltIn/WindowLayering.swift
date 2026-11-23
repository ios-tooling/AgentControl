/// What the screenshot needs to know about one window to decide whether and when to draw it.
struct WindowFacts: Equatable {
	/// The window's class, for the caption.
	var name: String
	var level: Double
	var isHidden: Bool
	var alpha: Double
	var width: Double
	var height: Double
}

/// What happened to one window when the picture was made.
enum WindowOutcome: Equatable {
	/// Drawn into the picture.
	case drawn
	/// Drawn alone, it left every pixel transparent: nothing of it can be drawn in-process (the system's text-input
	/// window, or a window whose content lives in another process, such as the keyboard), so it is left out.
	case drewNothing
	/// `drawHierarchy` reported failure.
	case failed
}

enum WindowLayering {
	/// The indices of the windows to draw, back to front: by window level, and in the scene's order within a level.
	/// Hidden, fully transparent and empty windows are left out.
	static func drawingOrder(_ windows: [WindowFacts]) -> [Int] {
		windows.indices
			.filter { !windows[$0].isHidden && windows[$0].alpha > 0 && windows[$0].width > 0 && windows[$0].height > 0 }
			.sorted { windows[$0].level != windows[$1].level ? windows[$0].level < windows[$1].level : $0 < $1 }
	}

	/// The outcome for a window whose snapshot was taken: failed, drew nothing (no visible pixel), or drawn.
	static func outcome(drew: Bool, summary: PixelSummary?) -> WindowOutcome {
		guard drew else { return .failed }
		if let summary, !summary.hasVisiblePixels { return .drewNothing }
		return .drawn
	}
}
