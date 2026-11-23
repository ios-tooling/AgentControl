@testable import AgentControl
import Testing

@Suite("Screenshot window layering and caption")
struct WindowLayeringTests {
	static func window(_ name: String, level: Double, hidden: Bool = false, alpha: Double = 1, width: Double = 466) -> WindowFacts {
		WindowFacts(name: name, level: level, isHidden: hidden, alpha: alpha, width: width, height: 678)
	}

	@Test("Windows are drawn back to front by level, in scene order within a level")
	func order() {
		let windows = [Self.window("TextEffects", level: 10), Self.window("Main", level: 0), Self.window("Overlay", level: 0), Self.window("Alert", level: 2000)]
		#expect(WindowLayering.drawingOrder(windows) == [1, 2, 0, 3])
	}

	@Test("Hidden, fully transparent and empty windows are not drawn")
	func skipped() {
		let windows = [Self.window("Main", level: 0), Self.window("Hidden", level: 1, hidden: true), Self.window("Clear", level: 2, alpha: 0), Self.window("Empty", level: 3, width: 0)]
		#expect(WindowLayering.drawingOrder(windows) == [0])
	}

	@Test("A window that drew no visible pixel is left out; one that failed is reported as failed")
	func outcomes() {
		let clear = PixelSummary(rgba: [0, 0, 0, 0, 0, 0, 0, 0])
		let content = PixelSummary(rgba: [0, 0, 0, 0, 9, 9, 9, 255])
		#expect(WindowLayering.outcome(drew: true, summary: clear) == .drewNothing)
		#expect(WindowLayering.outcome(drew: true, summary: content) == .drawn)
		#expect(WindowLayering.outcome(drew: true, summary: nil) == .drawn)
		#expect(WindowLayering.outcome(drew: false, summary: content) == .failed)
	}

	@Test("The caption says what was drawn and what was left out")
	func caption() {
		let report: [(facts: WindowFacts, outcome: WindowOutcome)] = [(Self.window("UIWindow", level: 0), .drawn), (Self.window("UITextEffectsWindow", level: 10), .drewNothing)]
		let picture = PixelSummary(rgba: [1, 2, 3, 255, 4, 5, 6, 255])
		let text = ScreenshotCaption.text(windows: report, skipped: 1, pixelWidth: 1078, pixelHeight: 1568, scale: 2, summary: picture)
		#expect(text == "Rendered by the app from the key window's scene: drew 1 window (UIWindow, level 0); left out 1 window (UITextEffectsWindow, level 10) that drew nothing in-process (system UI such as text input or the keyboard); skipped 1 hidden or transparent window; 1078×1568 px at 2x.")
	}

	@Test("A single-colour picture's caption starts with the blank warning")
	func blankCaption() {
		let report: [(facts: WindowFacts, outcome: WindowOutcome)] = [(Self.window("UIWindow", level: 0), .failed)]
		let black = PixelSummary(rgba: [0, 0, 0, 255, 0, 0, 0, 255])
		let text = ScreenshotCaption.text(windows: report, skipped: 0, pixelWidth: 10, pixelHeight: 10, scale: 1, summary: black)
		#expect(text.hasPrefix("BLANK PICTURE: the picture is one colour throughout (#000000FF)"))
		#expect(text.contains("drew no window; left out 1 window (UIWindow, level 0) that could not be drawn"))
		#expect(ScreenshotCaption.blankWarning(PixelSummary(rgba: [0, 0, 0, 255, 1, 0, 0, 255])) == nil)
	}
}
