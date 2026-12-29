#if canImport(Darwin)   // outbound adapter: platform code is allowed here (R11)
import BankSigning
import Foundation

/// The adapter of `IncomingFiles`: a file of the system's file picker, which the app may read only between two
/// calls.
public struct PickedFiles: IncomingFiles {
    public init() {}

    @concurrent
    public func bytes(of file: URL, limit: Int) async throws -> Data {
        // The address of a site is none: Foundation has readers that take either.
        guard file.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        // False for a file of the app's own, which needs no permission.
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: file)
        defer { handle.closeFile() }
        return try handle.read(upToCount: limit + 1) ?? Data()
    }
}
#endif
