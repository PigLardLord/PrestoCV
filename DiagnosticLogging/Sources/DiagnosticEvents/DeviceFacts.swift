/// The build and the device a report names, so that support knows which app and which kind of device it comes from
/// (ADR 0043). The composition root reads them once, at launch; nothing here reads the device.
public struct DeviceFacts: Sendable, Equatable {
    /// The version the person sees, such as `1.1`
    public let appVersion: String
    /// The build number, such as `205`
    public let build: String
    /// The version of the system, such as `26.5`
    public let systemVersion: String
    public let family: DeviceFamily
    /// The model identifier, such as `iPhone17,1`. The trace of a test build names it; the support file never does, it
    /// names the family only.
    public let model: String

    public init(appVersion: String, build: String, systemVersion: String, family: DeviceFamily, model: String) {
        self.appVersion = appVersion
        self.build = build
        self.systemVersion = systemVersion
        self.family = family
        self.model = model
    }

    /// The system and its version, such as `iPadOS 26.5`
    public var system: String {
        "\(family.systemName) \(systemVersion)"
    }
}

/// The kind of device, never the model: an iPhone, an iPad, a Mac, a Vision Pro, or another device.
public enum DeviceFamily: String, Sendable, CaseIterable {
    case iPhone, iPad, mac, vision, other

    /// The family of a model identifier: `iPhone17,1` is an iPhone, `iPad16,3` an iPad, `Mac16,10`, `MacBookPro18,1`,
    /// `iMac21,1` and `Macmini9,1` are Macs, `RealityDevice14,1` a Vision Pro; anything else, such as `arm64`, is another.
    public init(model: String) {
        let families: [(prefix: String, family: DeviceFamily)] = [
            ("iPhone", .iPhone), ("iPad", .iPad), ("Mac", .mac), ("iMac", .mac), ("RealityDevice", .vision),
        ]
        self = families.first { model.hasPrefix($0.prefix) && Self.isVersion(model.dropFirst($0.prefix.count)) }?.family
            ?? .other
    }

    /// Whether the rest of an identifier is a model's version, such as `17,1` or `BookPro18,1`: letters, then digits, a
    /// comma and digits.
    private static func isVersion(_ rest: Substring) -> Bool {
        let digits = rest.drop { $0.isASCII && $0.isLetter }
        let parts = digits.split(separator: ",", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    /// The name of the system the family runs: iPadOS on an iPad, macOS on a Mac.
    public var systemName: String {
        switch self {
        case .iPhone, .other: "iOS"
        case .iPad: "iPadOS"
        case .mac: "macOS"
        case .vision: "visionOS"
        }
    }

    /// The family as the report writes it
    var reportName: String {
        switch self {
        case .iPhone: "iPhone"
        case .iPad: "iPad"
        case .mac: "Mac"
        case .vision: "Vision Pro"
        case .other: "other"
        }
    }
}
