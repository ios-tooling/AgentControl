import Foundation

/// Facts about the build and device that decide whether, and where, the server may run.
enum BuildPolicy {
	/// Whether this module was compiled with `DEBUG` (SwiftPM and Xcode's Debug configuration set it).
	static var isDebugBuild: Bool {
		#if DEBUG
			true
		#else
			false
		#endif
	}

	/// Whether this is an iPhone or iPad rather than a Mac or a Simulator.
	static var isPhysicalDevice: Bool {
		#if os(iOS) && !targetEnvironment(simulator)
			true
		#else
			false
		#endif
	}

	/// Whether `start()` may proceed: always in a debug build, otherwise only when the host opted in.
	static func allowsStart(isDebugBuild: Bool, allowInReleaseBuilds: Bool) -> Bool {
		isDebugBuild || allowInReleaseBuilds
	}

	/// A fresh 192-bit token, as 48 lowercase hex digits, from the system's cryptographically secure generator.
	static func makeToken() -> String {
		var generator = SystemRandomNumberGenerator()
		return (0..<24).map { _ in String(format: "%02x", UInt8.random(in: 0...255, using: &generator)) }.joined()
	}
}
