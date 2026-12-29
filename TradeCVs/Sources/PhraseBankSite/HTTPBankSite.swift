#if canImport(Darwin)   // outbound adapter: platform code is allowed here (R11)
import Foundation
import PhraseBankUpdates

/// The adapter of `BankSite`: the static files of our site, over HTTPS (ADR 0048, section 1).
///
/// Each request has a session of its own, made for it and ended with it, so nothing the host sent for one can come back
/// to it with another: no cookie, cache, credential, validator, connection or TLS session is kept. The request carries
/// the fixed headers and those that the system needs for HTTP. The signatures decide what is trusted, never the site.
///
/// Every request ends: after a time, at the first byte over the limit, or when its task is cancelled.
public struct HTTPBankSite: BankSite {
    private let address: SiteAddress
    private let times: SiteTimes

    /// Nil unless `site` is `https`, a host and nothing else.
    /// - Parameter generation: that of the recovery key the release pins, which has a folder of its own.
    public init?(_ site: URL, generation: Int) {
        guard let address = SiteAddress(site, generation: generation, scheme: "https") else { return nil }
        self.init(address, times: SiteTimes())
    }

    init(_ address: SiteAddress, times: SiteTimes) {
        self.address = address
        self.times = times
    }

    @concurrent
    public func rootMessage(epoch: Int, limit: Int) async throws -> Data? {
        try await answer(at: address.rootMessage(epoch: epoch), limit: limit)
    }

    @concurrent
    public func manifest(limit: Int) async throws -> Data? {
        try await answer(at: address.manifest, limit: limit)
    }

    @concurrent
    public func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        try await answer(at: address.file(hash), limit: limit)
    }

    @concurrent
    private func answer(at url: URL, limit: Int) async throws -> Data? {
        try Task.checkCancellation()
        let session = URLSession(
            configuration: Self.configuration(times), delegate: SameSiteRedirects(), delegateQueue: nil)
        // It also ends a body that is not read to its end.
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: Self.request(url))
            guard let status = (response as? HTTPURLResponse)?.statusCode else { throw BankSiteFailure.noAnswer(0) }
            guard try SiteRules.answer(status: status) == .body else { return nil }
            let body = try await SiteRules.first(limit, of: bytes)
            // A cancelled read may end as if the body had.
            try Task.checkCancellation()
            return body
        } catch let error as URLError {
            try Task.checkCancellation()
            throw error.networkUnavailableReason == .constrained
                ? BankSiteFailure.lowDataMode : BankSiteFailure.noAnswer(error.errorCode)
        }
    }

    static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        for (name, value) in SiteRules.headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    static func configuration(_ times: SiteTimes) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.allowsConstrainedNetworkAccess = false
        // Without a connection a request fails at once: the next start of the coach asks again.
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = times.silence
        configuration.timeoutIntervalForResource = times.whole
        return configuration
    }
}

/// Follows a redirect only within the site. One that is not followed leaves its own answer, whose status is refused.
private final class SameSiteRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard let origin = task.originalRequest?.url, let target = request.url,
              SiteRules.follows(from: origin, to: target)
        else { return completionHandler(nil) }
        completionHandler(request)
    }
}
#endif
