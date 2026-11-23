@testable import AgentControl
import CoreGraphics
import Testing

@Suite("Screenshot checks")
struct ScreenshotCheckTests {
	/// A `width` × `height` image filled with `fill` (RGBA 0–1, or nil for transparent), with optional opaque black
	/// squares of `size` pixels at `marks`.
	static func image(width: Int, height: Int, fill: [CGFloat]?, marks: [CGPoint] = [], size: CGFloat = 1) throws -> CGImage {
		let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
		let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
		if let fill {
			context.setFillColor(CGColor(colorSpace: space, components: fill)!)
			context.fill(CGRect(x: 0, y: 0, width: width, height: height))
		}
		context.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
		for mark in marks { context.fill(CGRect(origin: mark, size: CGSize(width: size, height: size))) }
		return try #require(context.makeImage())
	}

	@Test("A picture of one colour is blank, and says which colour")
	func singleColour() throws {
		let black = try #require(PixelSummary(Self.image(width: 1078, height: 1568, fill: [0, 0, 0, 1])))
		#expect(black.isSingleColour && black.hasVisiblePixels)
		#expect(black.firstPixel == "#000000FF")
		let white = try #require(PixelSummary(Self.image(width: 300, height: 200, fill: [1, 1, 1, 1])))
		#expect(white.isSingleColour && white.firstPixel == "#FFFFFFFF")
	}

	@Test("A black picture whose last column and row are grey (a fractional scale's partial pixels) is still blank")
	func partialEdge() throws {
		let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
		let context = try #require(CGContext(data: nil, width: 1078, height: 1568, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
		context.setFillColor(CGColor(colorSpace: space, components: [0.6, 0.6, 0.6, 1])!)
		context.fill(CGRect(x: 0, y: 0, width: 1078, height: 1568))
		context.setFillColor(CGColor(colorSpace: space, components: [0, 0, 0, 1])!)
		context.fill(CGRect(x: 0, y: 1, width: 1077, height: 1567))
		let image = try #require(context.makeImage())
		let summary = try #require(PixelSummary(image))
		#expect(summary.isSingleColour && summary.firstPixel == "#000000FF")
	}

	@Test("A two-pixel mark in a large picture is enough to make it not blank")
	func smallMark() throws {
		let marked = try #require(PixelSummary(Self.image(width: 1078, height: 1568, fill: [1, 1, 1, 1], marks: [CGPoint(x: 700, y: 900)], size: 2)))
		#expect(!marked.isSingleColour)
	}

	@Test("A transparent image has no visible pixels; one mark gives it some")
	func transparency() throws {
		let clear = try #require(PixelSummary(Self.image(width: 1078, height: 1568, fill: nil)))
		#expect(!clear.hasVisiblePixels && clear.isSingleColour)
		let caret = try #require(PixelSummary(Self.image(width: 1078, height: 1568, fill: nil, marks: [CGPoint(x: 10, y: 1500)], size: 3)))
		#expect(caret.hasVisiblePixels)
	}

	@Test("Raw bytes: any differing pixel breaks a single colour, any alpha makes it visible")
	func rawBytes() {
		#expect(PixelSummary(rgba: [0, 0, 0, 0, 0, 0, 0, 0]) == PixelSummary(rgba: [0, 0, 0, 0, 0, 0, 0, 0]))
		let summary = PixelSummary(rgba: [0, 0, 0, 0, 0, 0, 0, 1])
		#expect(summary.hasVisiblePixels && !summary.isSingleColour)
		#expect(PixelSummary(rgba: [255, 0, 0, 255, 255, 0, 0, 255]).isSingleColour)
	}
}
