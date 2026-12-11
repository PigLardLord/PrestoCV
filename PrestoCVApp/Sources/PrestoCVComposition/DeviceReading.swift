import DiagnosticEvents
import Foundation

extension DeviceFacts {
    /// This build, on this device: the version and build from the bundle, the system's version, and the model, from
    /// which the family follows. A Mac names its own model and macOS, an iPad iPadOS, and a simulator the model it
    /// simulates.
    static var current: DeviceFacts {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        let (model, family) = hardware()
        return DeviceFacts(
            appVersion: info["CFBundleShortVersionString"] as? String ?? "unknown",
            build: info["CFBundleVersion"] as? String ?? "unknown",
            systemVersion: "\(version.majorVersion).\(version.minorVersion)\(patch)",
            family: family,
            model: model
        )
    }

    /// The model identifier and the family it names. An iPhone or iPad app that runs on a Mac is on a Mac.
    private static func hardware() -> (model: String, family: DeviceFamily) {
        #if os(macOS)
        let model = sysctlText("hw.model") ?? "unknown"
        return (model, .mac)
        #else
        let process = ProcessInfo.processInfo
        let model = process.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine()
        return (model, process.isiOSAppOnMac ? .mac : DeviceFamily(model: model))
        #endif
    }

    #if os(macOS)
    /// A text value of the system, such as the Mac's model identifier `Mac16,10`; nil when the system gives none.
    private static func sysctlText(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
    #else
    /// The model identifier of the hardware, such as `iPhone17,1`
    private static func machine() -> String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
    #endif
}
