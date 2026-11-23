import CoreGraphics

/// A cheap look at an image's pixels: whether anything shows, and whether it is one colour throughout.
///
/// The image, less its outermost `edge` pixels, is drawn into a small sRGB bitmap (longest side at most
/// `maximumSide` pixels) and every pixel of that bitmap is read, so a mark a few pixels wide in the full image still
/// changes the summary. The edge is left out because at a fractional scale the last row and column of pixels are only
/// partly covered, so a picture that is black throughout can still end in a grey line.
struct PixelSummary: Equatable {
	/// Some pixel is not fully transparent.
	let hasVisiblePixels: Bool
	/// Every sampled pixel has the same colour and alpha.
	let isSingleColour: Bool
	/// The first sampled pixel as `#RRGGBBAA` (premultiplied).
	let firstPixel: String

	static let maximumSide = 512
	static let edge = 2

	/// Nil only when the bitmap to sample into cannot be made.
	init?(_ whole: CGImage, maximumSide: Int = PixelSummary.maximumSide) {
		let edge = min(whole.width, whole.height) > 8 * Self.edge ? Self.edge : 0
		let inner = CGRect(x: edge, y: edge, width: whole.width - 2 * edge, height: whole.height - 2 * edge)
		let image = whole.cropping(to: inner) ?? whole
		let longest = max(image.width, image.height, 1)
		let shrink = min(1, Double(maximumSide) / Double(longest))
		let width = max(1, Int((Double(image.width) * shrink).rounded()))
		let height = max(1, Int((Double(image.height) * shrink).rounded()))
		var bytes = [UInt8](repeating: 0, count: width * height * 4)
		let drawn = bytes.withUnsafeMutableBytes { buffer in
			guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
			context.interpolationQuality = .medium
			context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
			return true
		}
		guard drawn else { return nil }
		self.init(rgba: bytes)
	}

	/// Summarizes premultiplied RGBA bytes, four per pixel.
	init(rgba bytes: [UInt8]) {
		let first = Array(bytes.prefix(4))
		var visible = false
		var single = true
		var index = 0
		while index + 3 < bytes.count {
			if bytes[index + 3] != 0 { visible = true }
			if single, bytes[index] != first[0] || bytes[index + 1] != first[1] || bytes[index + 2] != first[2] || bytes[index + 3] != first[3] { single = false }
			if visible, !single { break }
			index += 4
		}
		hasVisiblePixels = visible
		isSingleColour = single
		firstPixel = "#" + first.map { byte in (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: true) }.joined()
	}
}
