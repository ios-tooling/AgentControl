#if os(iOS)
	import UIKit

	/// One window drawn on its own into a transparent image, placed in the key window's coordinates.
	struct WindowSnapshot {
		let image: UIImage
		/// Where the image goes in the picture, in points.
		let frame: CGRect
		let alpha: CGFloat
		/// What `drawHierarchy` reported.
		let drew: Bool

		@MainActor
		init(_ window: UIWindow, origin: CGPoint, scale: Double) {
			let format = UIGraphicsImageRendererFormat()
			format.scale = scale
			format.opaque = false
			var drew = false
			image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
				drew = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
			}
			self.drew = drew
			frame = window.frame.offsetBy(dx: -origin.x, dy: -origin.y)
			alpha = window.alpha
		}

		/// The snapshots laid over a black backdrop (what shows where no window draws), back to front, with each
		/// window's alpha.
		static func composite(_ snapshots: [WindowSnapshot], bounds: CGRect, scale: Double) -> UIImage {
			let format = UIGraphicsImageRendererFormat()
			format.scale = scale
			format.opaque = true
			return UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
				UIColor.black.setFill()
				context.fill(bounds)
				for snapshot in snapshots {
					snapshot.image.draw(in: snapshot.frame, blendMode: .normal, alpha: snapshot.alpha)
				}
			}
		}
	}
#endif
