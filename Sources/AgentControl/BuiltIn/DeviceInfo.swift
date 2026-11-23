#if os(iOS)
	import UIKit

	/// The UIKit facts in `app_info`: the device and the key window.
	@MainActor
	enum DeviceInfo {
		static var device: JSONValue {
			let device = UIDevice.current
			return [
				"systemName": .string(device.systemName),
				"systemVersion": .string(device.systemVersion),
				"idiom": .string(idiom(device.userInterfaceIdiom)),
				"model": .string(device.model),
			]
		}

		static var keyWindow: JSONValue? {
			guard let window = AgentScreenshot.keyWindowScene()?.keyWindow else { return nil }
			let traits = window.traitCollection
			return [
				"width": .double(window.bounds.width),
				"height": .double(window.bounds.height),
				"scale": .double(traits.displayScale),
				"appearance": .string(traits.userInterfaceStyle == .dark ? "dark" : "light"),
				"contentSizeCategory": .string(traits.preferredContentSizeCategory.rawValue),
				"horizontalSizeClass": .string(traits.horizontalSizeClass == .regular ? "regular" : "compact"),
				"orientation": .string(window.windowScene?.effectiveGeometry.interfaceOrientation.isLandscape == true ? "landscape" : "portrait"),
			]
		}

		private static func idiom(_ idiom: UIUserInterfaceIdiom) -> String {
			switch idiom {
			case .phone: "phone"
			case .pad: "pad"
			case .mac: "mac"
			case .vision: "vision"
			default: "other"
			}
		}
	}
#endif
