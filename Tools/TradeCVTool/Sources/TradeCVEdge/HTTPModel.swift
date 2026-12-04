import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Synchronization
import TradeCVGeneration

/// The provider over HTTPS: one POST of the body with the key in the authorization header. A redirect is not followed,
/// so that the key never reaches another address: the run stops on the redirect's status. The body is counted as it
/// arrives, and the transfer is cancelled once it holds `Limits.replyBytes` and one byte more, so a body over the limit
/// is never read whole: the reply carries that one byte too many, which the run refuses.
public struct HTTPModel: ModelPort {
    /// A whole CV takes minutes to write.
    private static let timeout: TimeInterval = 600

    public init() {}

    public func send(_ body: Data, to endpoint: URL, key: APIKey) async throws(TransportFailure) -> HTTPReply {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key.value, forHTTPHeaderField: "Authorization")
        request.httpBody = body
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.timeout
        configuration.timeoutIntervalForResource = Self.timeout
        let collector = Collector(keeping: Limits.replyBytes + 1)
        let session = URLSession(configuration: configuration, delegate: collector, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with: request)
        let ended: Collector.Ended = await withCheckedContinuation { continuation in
            collector.wait(for: continuation)
            task.resume()
        }
        switch ended {
        case .answered(let status, let bytes): return HTTPReply(status: status, body: bytes)
        case .failed(let message): throw TransportFailure(message: message)
        }
    }
}

/// Receives one answer: refuses every redirect (the session gives back the redirect itself), keeps at most `limit`
/// bytes of the body and cancels the transfer when it has them.
private final class Collector: NSObject, URLSessionDataDelegate, Sendable {
    enum Ended: Sendable {
        case answered(status: Int, body: Data)
        case failed(String)
    }

    private struct State {
        var status: Int?
        var body = Data()
        var cut = false
        var continuation: CheckedContinuation<Ended, Never>?
    }

    private let limit: Int
    private let state = Mutex(State())

    init(keeping limit: Int) {
        self.limit = limit
    }

    func wait(for continuation: CheckedContinuation<Ended, Never>) {
        state.withLock { $0.continuation = continuation }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        state.withLock { $0.status = (response as? HTTPURLResponse)?.statusCode }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let reached = state.withLock { state -> Bool in
            guard !state.cut else { return false }
            state.body.append(data.prefix(limit - state.body.count))
            state.cut = state.body.count >= limit
            return state.cut
        }
        if reached { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let finished = state.withLock { state -> (CheckedContinuation<Ended, Never>?, Ended) in
            let continuation = state.continuation
            state.continuation = nil
            guard let status = state.status, error == nil || state.cut else {
                return (continuation, .failed(error?.localizedDescription ?? "the answer is not an HTTP answer"))
            }
            return (continuation, .answered(status: status, body: state.body))
        }
        finished.0?.resume(returning: finished.1)
    }
}
