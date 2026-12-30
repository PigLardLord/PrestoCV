/// What a correction needs, and nothing else about the person: the text of one field and its language (ADR 0047).
public struct CorrectionRequest: Sendable, Equatable {
    public let text: String
    public let language: CorrectionLanguage

    public init(text: String, language: CorrectionLanguage) {
        self.text = text
        self.language = language
    }
}

/// A model that corrects the spelling, the grammar and the punctuation of one text on the device.
public protocol TextCorrecting: Sendable {
    /// The text as the model writes it, not checked. It throws a `CorrectionError`, or `CancellationError` when the
    /// task is cancelled.
    func corrected(_ request: CorrectionRequest) async throws -> String
}

/// Why a model gave no correction.
public enum CorrectionError: Error, Sendable, Equatable, CaseIterable {
    /// The device has no model, or the model is off, not ready or without this language.
    case unavailable
    /// The model would not work on this text.
    case refused
    case failed
}
