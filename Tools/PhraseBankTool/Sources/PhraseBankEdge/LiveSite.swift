import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import PhraseBankPublishing
import Synchronization

/// The live site for the monitor: one GET for each path, in a session of its own. It follows no redirect at all, since
/// the set is served from its own paths, and ends a body at the first byte over its limit.
public struct LiveSite: PublishedSite {
    private let address: URL
    /// The longest a request may take, in seconds.
    private let timeout: TimeInterval

    /// Nil unless the address is `https` and a host, perhaps with a port, and nothing else. `http` is for a server on
    /// this machine.
    public init?(_ address: String) {
        self.init(address, timeout: 60)
    }

    init?(_ address: String, timeout: TimeInterval) {
        guard let parts = URLComponents(string: address), let host = parts.host, !host.isEmpty,
              parts.scheme == "https" || (parts.scheme == "http" && host == "127.0.0.1"),
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/", let url = parts.url
        else { return nil }
        self.address = url
        self.timeout = timeout
    }

    public func answer(to path: String, limit: Int) async throws -> Data? {
        var request = URLRequest(
            url: address.appendingPathComponent(path), cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: timeout)
        request.setValue("PrestoCV", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let collector = Collector(limit: limit)
        let session = URLSession(configuration: configuration, delegate: collector, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request)
        // On Linux the session's own limit does not end a body that comes a byte at a time.
        let timer = Task {
            try await Task.sleep(for: .seconds(timeout))
            task.cancel()
        }
        defer { timer.cancel() }
        let ended = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                collector.wait(for: continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
        switch ended {
        case .answered(200, let body): return body
        case .answered(404, _), .answered(410, _): return nil
        case .answered(let status, _): throw EdgeFailure("\(path): the site answers \(status)")
        case .failed(let reason): throw EdgeFailure("\(path): \(reason)")
        }
    }
}

/// Takes one answer, up to `limit` plus one byte of its body.
private final class Collector: NSObject, URLSessionDataDelegate, Sendable {
    enum Ended: Sendable {
        case answered(Int, Data)
        case failed(String)
    }

    private struct State {
        var status: Int?
        var body = Data()
        var isCut = false
        var continuation: CheckedContinuation<Ended, Never>?
    }

    private let limit: Int
    private let state = Mutex(State())

    init(limit: Int) { self.limit = limit }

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
        let isOver = state.withLock { state in
            state.body.append(data.prefix(limit + 1 - state.body.count))
            state.isCut = state.body.count > limit
            return state.isCut
        }
        if isOver { dataTask.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (continuation, ended) = state.withLock { state in
            defer { state.continuation = nil }
            guard let status = state.status, error == nil || state.isCut else {
                return (state.continuation, Ended.failed(error?.localizedDescription ?? "no HTTP answer"))
            }
            return (state.continuation, .answered(status, state.body))
        }
        continuation?.resume(returning: ended)
    }
}
