#if os(iOS)
	import UIKit

	extension AgentScreenshot {
		/// The scene holding the key window, preferring a scene in the foreground.
		@MainActor
		static func keyWindowScene() -> UIWindowScene? {
			let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
			let ordered = scenes.sorted { rank($0.activationState) < rank($1.activationState) }
			return ordered.first { $0.keyWindow != nil } ?? ordered.first
		}

		/// Draws every visible window of the key window's scene on its own, back to front, and lays the ones that drew
		/// something over each other with their alpha.
		///
		/// Each window gets its own transparent image because `drawHierarchy` of a window with nothing to draw
		/// in-process (UIKit's text-effects window, which joins the scene once a text field has had focus and stays)
		/// leaves a transparent image, but drawn straight into an opaque context it paints its whole frame black over
		/// the windows beneath.
		@MainActor
		static func render(scale: Double?, format: Format) throws -> Capture {
			guard let scene = keyWindowScene(), let key = scene.keyWindow ?? scene.windows.first else {
				throw ToolError("The app has no window to capture.")
			}
			let bounds = key.bounds
			let pixelsPerPoint = scale ?? fittingScale(width: bounds.width, height: bounds.height, displayScale: key.traitCollection.displayScale)
			let windows = scene.windows
			let facts = windows.map(\.screenshotFacts)
			let order = WindowLayering.drawingOrder(facts)
			var layers: [WindowSnapshot] = []
			var report: [(facts: WindowFacts, outcome: WindowOutcome)] = []
			for index in order {
				let snapshot = WindowSnapshot(windows[index], origin: key.frame.origin, scale: pixelsPerPoint)
				let outcome = WindowLayering.outcome(drew: snapshot.drew, summary: snapshot.image.cgImage.flatMap { PixelSummary($0) })
				report.append((facts[index], outcome))
				if outcome == .drawn { layers.append(snapshot) }
			}
			let image = WindowSnapshot.composite(layers, bounds: bounds, scale: pixelsPerPoint)
			let encoded = format == .png ? image.pngData() : image.jpegData(compressionQuality: 0.8)
			guard let data = encoded else { throw ToolError("The window could not be encoded as \(format.rawValue).") }
			let width = Int((bounds.width * pixelsPerPoint).rounded())
			let height = Int((bounds.height * pixelsPerPoint).rounded())
			let summary = image.cgImage.flatMap { PixelSummary($0) }
			let caption = ScreenshotCaption.text(windows: report, skipped: windows.count - order.count, pixelWidth: width, pixelHeight: height, scale: pixelsPerPoint, summary: summary)
			return Capture(data: data, pixelWidth: width, pixelHeight: height, caption: caption, isBlank: summary?.isSingleColour ?? false)
		}

		private static func rank(_ state: UIScene.ActivationState) -> Int {
			switch state {
			case .foregroundActive: 0
			case .foregroundInactive: 1
			case .background: 2
			default: 3
			}
		}
	}

	extension UIWindow {
		fileprivate var screenshotFacts: WindowFacts {
			WindowFacts(name: String(describing: type(of: self)), level: windowLevel.rawValue, isHidden: isHidden, alpha: alpha, width: bounds.width, height: bounds.height)
		}
	}
#endif
