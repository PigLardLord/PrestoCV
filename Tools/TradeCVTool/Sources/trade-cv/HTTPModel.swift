import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import TradeCVGeneration

/// The provider over HTTPS: one POST of the body with the key in the authorization header. A redirect is not followed,
/// so that the key never reaches another address: the run stops on the redirect's status.
struct HTTPModel: ModelPort {
    /// A whole CV takes minutes to write.
    private static let timeout: TimeInterval = 600

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.timeout
        configuration.timeoutIntervalForResource = Self.timeout
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    func send(_ body: Data, to endpoint: URL, key: APIKey) async throws(TransportFailure) -> HTTPReply {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key.value, forHTTPHeaderField: "Authorization")
        request.httpBody = body
        let answer: (Data, URLResponse)
        do {
            answer = try await session.data(for: request)
        } catch {
            throw TransportFailure(message: error.localizedDescription)
        }
        guard let response = answer.1 as? HTTPURLResponse else {
            throw TransportFailure(message: "the answer is not an HTTP answer")
        }
        return HTTPReply(status: response.statusCode, body: answer.0)
    }
}

/// Refuses every redirect: the session gives back the redirect itself.
private final class NoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
