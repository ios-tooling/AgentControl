import Foundation

/// The facts `app_info` reports.
enum AppInfo {
	static func collect() async -> JSONValue {
		var info: [String: JSONValue] = ["app": app, "system": system]
		#if os(iOS)
			info["device"] = await MainActor.run { DeviceInfo.device }
			info["window"] = await MainActor.run { DeviceInfo.keyWindow } ?? .null
		#endif
		return .object(info)
	}

	static var app: JSONValue {
		let process = ProcessInfo.processInfo
		return [
			"name": .string(AppIdentity.name),
			"bundleIdentifier": Bundle.main.bundleIdentifier.map(JSONValue.string) ?? .null,
			"version": .string(AppIdentity.version),
			"build": AppIdentity.build.map(JSONValue.string) ?? .null,
			"processName": .string(process.processName),
			"processIdentifier": .int(Int(process.processIdentifier)),
			"debugBuild": .bool(BuildPolicy.isDebugBuild),
		]
	}

	static var system: JSONValue {
		let process = ProcessInfo.processInfo
		return [
			"os": .string(osName),
			"osVersion": .string(process.operatingSystemVersionString),
			"model": .string(modelIdentifier),
			"simulator": .bool(isSimulator),
			"processorCount": .int(process.processorCount),
			"physicalMemoryMB": .int(Int(process.physicalMemory / 1_048_576)),
			"lowPowerMode": .bool(process.isLowPowerModeEnabled),
			"thermalState": .string(thermalState(process.thermalState)),
			"locale": .string(Locale.current.identifier),
			"preferredLanguages": .array(Locale.preferredLanguages.map(JSONValue.string)),
			"timeZone": .string(TimeZone.current.identifier),
		]
	}

	private static var osName: String {
		#if os(iOS)
			"iOS"
		#elseif os(macOS)
			"macOS"
		#elseif os(visionOS)
			"visionOS"
		#else
			"other"
		#endif
	}

	private static var isSimulator: Bool {
		#if targetEnvironment(simulator)
			true
		#else
			false
		#endif
	}

	/// Such as `iPhone18,3` or `Mac16,1`; in the Simulator, the model it simulates.
	private static var modelIdentifier: String {
		if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
		#if os(macOS)
			return sysctlString("hw.model") ?? "unknown"
		#else
			return sysctlString("hw.machine") ?? "unknown"
		#endif
	}

	private static func sysctlString(_ name: String) -> String? {
		var size = 0
		guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
		var bytes = [CChar](repeating: 0, count: size)
		guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
		return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
	}

	private static func thermalState(_ state: ProcessInfo.ThermalState) -> String {
		switch state {
		case .nominal: "nominal"
		case .fair: "fair"
		case .serious: "serious"
		case .critical: "critical"
		@unknown default: "unknown"
		}
	}
}
